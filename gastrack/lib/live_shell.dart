import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'gastrack_model.dart';
import 'visuals.dart';

const _accent = Color(0xFF49C9ED);
const _panel = Color(0xFF142235);
const _muted = Color(0xFF9CB0C6);
const _colors = [
  Color(0xFF49C9ED),
  Color(0xFFFBBF24),
  Color(0xFFA78BFA),
  Color(0xFF4ADE80),
];
const _states = [
  'INICIALIZANDO',
  'NORMAL',
  'PARO',
  'ALERTA',
  'EMERGENCIA',
  'FALLO',
];
const _buttonNames = [
  'Arranque general',
  'Paro general',
  'Abrir válvula',
  'Cerrar válvula',
  'Arrancar ventilador',
  'Parar ventilador',
];
const _pins = [25, 26, 27, 14, 13, 12];

/// Strict parsing: never present simulated or stale values as live telemetry.
class LiveSnapshot {
  LiveSnapshot(Map<String, dynamic> json)
    : state = json['state'] as String,
      values = List<int>.unmodifiable(List<int>.from(json['mq2'] as List)),
      buttons = List<bool>.unmodifiable(
        List<bool>.from(json['buttons'] as List),
      ),
      general = json['general'] as bool,
      valve = json['valve'] as bool,
      fan = json['fan'] as bool,
      buzzer = json['buzzer'] as bool,
      oled = json['oled'] as bool,
      outputsEnabled = json['outputsEnabled'] as bool,
      canReset = json['canReset'] as bool,
      ready = json['ready'] as bool,
      level = json['levelChannels'] == null
          ? null
          : List<int>.unmodifiable(
              List<int>.from(json['levelChannels'] as List),
            ),
      uptime = json['uptimeMs'] as int,
      sequence = json['sequence'] as int,
      rssi = json['rssi'] as int {
    if (json['mode'] != 'bench' ||
        json['version'] != '0.4' ||
        !_states.contains(state) ||
        values.length != 4 ||
        values.any((v) => v < 0 || v > 4095) ||
        buttons.length != 6 ||
        (level != null &&
            (level!.length != 3 || level!.any((v) => v != 0 && v != 1)))) {
      throw const FormatException('Telemetría V0.4 incompatible');
    }
  }
  final String state;
  final List<int> values;
  final List<bool> buttons;
  final bool general, valve, fan, buzzer, oled, outputsEnabled, canReset, ready;
  final List<int>? level;
  final int uptime, sequence, rssi;
  String get signature =>
      '$state/$general/$valve/$fan/$buzzer/$oled/$outputsEnabled';
}

class GasTrackLiveShell extends StatefulWidget {
  const GasTrackLiveShell({super.key, required this.simulationBuilder});
  final WidgetBuilder simulationBuilder;
  @override
  State<GasTrackLiveShell> createState() => _GasTrackLiveShellState();
}

class _GasTrackLiveShellState extends State<GasTrackLiveShell> {
  final _ip = TextEditingController();
  final _token = TextEditingController();
  final _client = http.Client();
  final List<GasSample> _samples = [];
  final List<String> _events = [];
  SharedPreferences? _prefs;
  bool _storageOk = false;
  Timer? _timer;
  Uri? _base;
  String _key = '';
  LiveSnapshot? _data;
  String _message = 'Conecta el ESP32 desde Diagnóstico.';
  bool _busy = false, _enabled = false;
  int _generation = 0, _page = 0;
  DateTime? _received;
  static const _labels = [
    'Inicio',
    'Sensores',
    'Control',
    'Historial',
    'Diagnóstico',
  ];
  static const _icons = [
    Icons.dashboard_outlined,
    Icons.show_chart,
    Icons.tune,
    Icons.history,
    Icons.settings_outlined,
  ];

  @override
  void initState() {
    super.initState();
    _loadEvents();
  }

  Future<void> _loadEvents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _storageOk = true;
        _events.addAll(prefs.getStringList('gastrack04.events') ?? []);
        if (_events.length > 250) _events.removeRange(250, _events.length);
      });
    } catch (_) {
      if (mounted) setState(() => _storageOk = false);
    }
  }

  void _log(String message) {
    _events.insert(0, '${DateTime.now().toIso8601String()} | $message');
    if (_events.length > 250) _events.removeLast();
    final prefs = _prefs;
    if (prefs != null) {
      prefs
          .setStringList('gastrack04.events', List<String>.of(_events))
          .then((ok) {
            if (!ok && mounted) setState(() => _storageOk = false);
          })
          .catchError((Object _) {
            if (mounted) setState(() => _storageOk = false);
          });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _client.close();
    _ip.dispose();
    _token.dispose();
    super.dispose();
  }

  void _disconnect() {
    _timer?.cancel();
    _generation++;
    setState(() {
      if (_base != null) _log('Desconexión solicitada.');
      _base = null;
      _key = '';
      _data = null;
      _enabled = false;
      _busy = false;
      _message = 'Desconectado. Estado remoto desconocido.';
    });
  }

  void _connect() {
    final address = _ip.text.trim();
    final parts = address.split('.');
    final valid =
        parts.length == 4 &&
        parts.every(
          (p) =>
              RegExp(r'^\d{1,3}$').hasMatch(p) &&
              (int.tryParse(p) ?? 256) <= 255,
        );
    if (!valid ||
        !(address.startsWith('192.168.') ||
            address.startsWith('10.') ||
            (parts[0] == '172' &&
                int.parse(parts[1]) >= 16 &&
                int.parse(parts[1]) <= 31))) {
      setState(() => _message = 'Escribe una dirección IPv4 privada.');
      return;
    }
    if (_token.text.trim().isEmpty) {
      setState(() => _message = 'Introduce la clave del banco.');
      return;
    }
    _timer?.cancel();
    _generation++;
    setState(() {
      _base = Uri(scheme: 'http', host: address);
      _key = _token.text.trim();
      _data = null;
      _busy = false;
      _enabled = false;
      _samples.clear();
      _received = null;
      _message = 'Conectando…';
    });
    _request();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _request());
  }

  Future<void> _request([String? command]) async {
    if (_base == null ||
        _busy ||
        (command != null && (_data == null || !_enabled)))
      return;
    final generation = _generation;
    final uri = _base!.replace(path: command == null ? '/status' : '/command');
    final headers = {'X-Bench-Key': _key};
    setState(() => _busy = true);
    try {
      final response =
          await (command == null
                  ? _client.get(uri, headers: headers)
                  : _client.post(
                      uri,
                      headers: headers,
                      body: {'command': command},
                    ))
              .timeout(const Duration(seconds: 3));
      if (!mounted || generation != _generation) return;
      if (response.statusCode != 200 && response.statusCode != 409)
        throw Exception('HTTP ${response.statusCode}');
      final snapshot = LiveSnapshot(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
      setState(() {
        final previous = _data;
        if (previous == null) _log('Enlace establecido con ${_base!.host}.');
        if (previous?.signature != snapshot.signature)
          _log(
            '${snapshot.state} | General=${snapshot.general} | Orden válvula=${snapshot.valve} | Orden ventilador=${snapshot.fan} | Buzzer=${snapshot.buzzer}',
          );
        if (previous != null && snapshot.uptime < previous.uptime) {
          _log('Posible reinicio del ESP32.');
          _samples.clear();
          _enabled = false;
        }
        if (command != null)
          _log(
            'Solicitud $command: ${response.statusCode == 200 ? "aceptada" : "rechazada"}.',
          );
        _data = snapshot;
        _received = DateTime.now();
        if (command == null) {
          _samples.add(GasSample(_received!, snapshot.values));
          if (_samples.length > 120) _samples.removeAt(0);
        }
        _message = response.statusCode == 409
            ? 'Orden rechazada por la lógica local del ESP32.'
            : 'Telemetría actualizada.';
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        if (_data != null) _log('Enlace perdido o respuesta no válida.');
        _data = null;
        _enabled = false;
        _message =
            'Sin respuesta válida: $e. Revisa la IP, clave y permisos de red.';
      });
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Widget _card(Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFF263B51)),
    ),
    child: child,
  );
  Widget _section(String title, String subtitle) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        Text(subtitle, style: const TextStyle(color: _muted)),
      ],
    ),
  );
  Widget _stack(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final child in children)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: child),
    ],
  );
  Widget _cards(List<Widget> children) => LayoutBuilder(
    builder: (context, c) {
      final columns = (c.maxWidth / 195).floor().clamp(1, 4).toInt();
      final width = (c.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [for (final w in children) SizedBox(width: width, child: w)],
      );
    },
  );
  Color get _stateColor => switch (_data?.state) {
    'EMERGENCIA' || 'FALLO' => Colors.redAccent,
    'ALERTA' => Colors.amber,
    'NORMAL' => Colors.greenAccent,
    'INICIALIZANDO' => _accent,
    _ => _muted,
  };
  String _bool(bool? value, String yes, String no) => value == null
      ? 'SIN DATOS'
      : value
      ? yes
      : no;
  Widget _metric(
    String title,
    String value,
    IconData icon, {
    Color color = _accent,
  }) => _card(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(color: _muted)),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    ),
  );
  Widget _sensor(int i) {
    final v = _data?.values[i];
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('MQ-2 · Zona ${i + 1}', style: const TextStyle(color: _muted)),
          const SizedBox(height: 8),
          Text(
            v == null ? '—' : '$v ADC',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: _colors[i],
            ),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: v == null ? 0 : v / 4095,
            color: _colors[i],
          ),
          const SizedBox(height: 8),
          const Text(
            'Sin calibrar',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _level() {
    final channels = _data?.level;
    return _card(
      _stack([
        const Text(
          'Nivel ultrasónico experimental',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        Container(
          height: 64,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: _muted),
            gradient: const LinearGradient(
              colors: [Color(0xFF405569), Color(0xFF233447), Color(0xFF405569)],
            ),
          ),
          alignment: Alignment.center,
          child: const Text(
            '— %',
            style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
          ),
        ),
        Text(
          channels == null
              ? 'Sin datos del módulo de nivel.'
              : 'Canales recibidos: ${channels.join(" · ")}',
          style: const TextStyle(color: _muted),
        ),
        const Text(
          'Los estados 0/1 no equivalen a nivel ni volumen hasta validar el método.',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
      ]),
    );
  }

  Widget _dashboard() => _stack([
    _section(
      'Panel de seguridad',
      'V0.4 · Banco físico aislado · datos recibidos del ESP32',
    ),
    _card(
      _stack([
        Text(
          _data?.state ?? 'SIN CONEXIÓN',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: _stateColor,
          ),
        ),
        Text(
          _data == null
              ? _message
              : _data!.outputsEnabled
              ? 'Órdenes físicas habilitadas en banco; sin realimentación.'
              : 'Órdenes virtuales; GPIO de actuadores deshabilitados.',
          style: const TextStyle(color: _muted),
        ),
        if (_data == null)
          FilledButton.icon(
            onPressed: () => setState(() => _page = 4),
            icon: const Icon(Icons.wifi),
            label: const Text('Conectar ESP32'),
          ),
      ]),
    ),
    _card(
      _stack([
        const Text(
          'Instalación · representación animada',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        InstallationView(
          connected: _data != null,
          valve: _data?.valve ?? false,
          fan: _data?.fan ?? false,
          values: _data?.values ?? [0, 0, 0, 0],
        ),
        const Text(
          'Esquema pseudo-3D: representa órdenes y zonas con lecturas elevadas, no flujo medido ni localización exacta de fugas.',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
      ]),
    ),
    _cards([for (int i = 0; i < 4; i++) _sensor(i)]),
    _cards([
      _metric(
        'General',
        _bool(_data?.general, 'HABILITADO', 'PARO'),
        Icons.power,
      ),
      _metric(
        'Orden válvula',
        _bool(_data?.valve, 'ABRIR', 'CERRAR'),
        Icons.lock_outline,
      ),
      _metric(
        'Orden ventilador',
        _bool(_data?.fan, 'ARRANQUE', 'PARO'),
        Icons.air,
      ),
      _metric(
        'Orden buzzer',
        _bool(_data?.buzzer, 'ACTIVO', 'INACTIVO'),
        Icons.notifications_active_outlined,
      ),
    ]),
    _card(
      _stack([
        const Text(
          'Tira NeoPixel · estado ordenado',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (int i = 0; i < 8; i++)
              Container(
                width: 22,
                height: 18,
                decoration: BoxDecoration(
                  color: _data == null
                      ? Colors.grey
                      : _data!.state == 'PARO'
                      ? Colors.blueGrey
                      : _stateColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ]),
    ),
    _level(),
  ]);
  Widget _sensors() => _stack([
    _section('Monitoreo de sensores', 'Cuatro MQ-2 · ADC filtrado, no ppm'),
    _cards([for (int i = 0; i < 4; i++) _sensor(i)]),
    _card(
      _stack([
        Text(
          _data == null
              ? 'Histórico de la sesión · sin enlace'
              : 'Tendencias · últimas 120 muestras',
        ),
        SizedBox(
          height: 240,
          child: CustomPaint(
            painter: SensorChart(_samples),
            size: Size.infinite,
          ),
        ),
        const Text(
          'Línea amarilla: umbral didáctico de 1800 ADC. No representa un límite de seguridad.',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
        Wrap(
          spacing: 14,
          children: [
            for (int i = 0; i < 4; i++)
              Text('Zona ${i + 1}', style: TextStyle(color: _colors[i])),
          ],
        ),
      ]),
    ),
    _level(),
  ]);
  Widget _pair(
    String title,
    bool? status,
    String on,
    String off, {
    required bool onAllowed,
    required bool offAllowed,
  }) => _card(
    _stack([
      Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      Text(
        _bool(status, 'ORDEN DE ARRANQUE', 'ORDEN DE PARO'),
        style: const TextStyle(color: _muted),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(
            onPressed: _enabled && !_busy && onAllowed
                ? () => _request(on)
                : null,
            child: const Text('Arranque'),
          ),
          OutlinedButton(
            onPressed: _enabled && !_busy && offAllowed
                ? () => _request(off)
                : null,
            child: const Text('Paro'),
          ),
        ],
      ),
    ]),
  );
  Widget _control() {
    final d = _data;
    final safe =
        d != null &&
        d.ready &&
        (d.state == 'NORMAL' || d.state == 'PARO') &&
        d.values.every((v) => v < 1400);
    return _stack([
      _section(
        'Control manual',
        'Solicitudes al ESP32; la lógica local decide',
      ),
      _card(
        _stack([
          Text(
            d?.state ?? 'SIN CONEXIÓN',
            style: TextStyle(
              color: _stateColor,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Habilitar órdenes de banco'),
            subtitle: const Text('Solo sin gas combustible'),
            value: _enabled,
            onChanged: d == null ? null : (v) => setState(() => _enabled = v),
          ),
          Text(_message, style: const TextStyle(color: _muted)),
        ]),
      ),
      _pair(
        'Sistema general',
        d?.general,
        'general_on',
        'general_off',
        onAllowed: safe,
        offAllowed: d != null,
      ),
      _pair(
        'Válvula NC (orden)',
        d?.valve,
        'valve_on',
        'valve_off',
        onAllowed: safe && d!.general,
        offAllowed: d != null,
      ),
      _pair(
        'Ventilador (orden)',
        d?.fan,
        'fan_on',
        'fan_off',
        onAllowed: safe && d!.general,
        offAllowed: d != null && d.state != 'EMERGENCIA',
      ),
      _card(
        _stack([
          const Text(
            'Rearme de emergencia',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const Text(
            'No abre la válvula ni habilita automáticamente el sistema.',
          ),
          OutlinedButton(
            onPressed: _enabled && !_busy && d?.canReset == true
                ? () => _request('reset')
                : null,
            child: const Text('Solicitar rearme'),
          ),
        ]),
      ),
    ]);
  }

  String _csv() {
    String q(String s) => '"${s.replaceAll('"', '""')}"';
    return 'fecha_evento,mensaje\n${_events.reversed.map((e) {
      final i = e.indexOf(' | ');
      return i < 0 ? q(e) : '${q(e.substring(0, i))},${q(e.substring(i + 3))}';
    }).join('\n')}';
  }

  Widget _history() => _stack([
    _section(
      'Historial',
      'Eventos recibidos por la aplicación · no es un registro completo del ESP32',
    ),
    _card(
      _stack([
        Text(
          _storageOk
              ? 'Almacenamiento local disponible (250 eventos).'
              : 'Almacenamiento no disponible; solo sesión.',
          style: const TextStyle(color: _muted),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await Clipboard.setData(ClipboardData(text: _csv()));
              if (mounted)
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('CSV copiado.')));
            } catch (_) {
              if (mounted)
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('No se pudo copiar.')),
                );
            }
          },
          icon: const Icon(Icons.copy),
          label: const Text('Copiar CSV'),
        ),
        if (_events.isEmpty) const Text('Sin eventos.'),
        for (final e in _events)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.history, color: _accent),
            title: Text(e),
          ),
      ]),
    ),
  ]);
  Widget _diagnostic() => _stack([
    _section('Diagnóstico', 'Configuración de red y estado del prototipo'),
    _card(
      _stack([
        TextField(
          controller: _ip,
          decoration: const InputDecoration(
            labelText: 'IP privada ESP32',
            hintText: '192.168.100.59',
          ),
        ),
        TextField(
          controller: _token,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Clave temporal del monitor serie',
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(onPressed: _connect, child: const Text('Conectar')),
            OutlinedButton(
              onPressed: _base == null ? null : _disconnect,
              child: const Text('Desconectar'),
            ),
          ],
        ),
        Text(_message, style: const TextStyle(color: _muted)),
        if (_data != null)
          Text(
            'RSSI: ${_data!.rssi} dBm · uptime: ${_data!.uptime ~/ 1000} s · secuencia: ${_data!.sequence}',
          ),
        if (_received != null)
          Text('Última respuesta: ${_received!.toLocal()}'),
      ]),
    ),
    _card(
      _stack([
        const Text(
          'Pulsadores físicos',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        for (int i = 0; i < 6; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_buttonNames[i]),
            subtitle: Text('GPIO ${_pins[i]}'),
            trailing: Text(_bool(_data?.buttons[i], 'PRESIONADO', 'LIBERADO')),
          ),
      ]),
    ),
    _metric(
      'OLED SSD1315',
      _bool(_data?.oled, 'I2C INICIALIZADA', 'NO DETECTADA'),
      Icons.monitor,
    ),
    _metric(
      'Salidas de banco',
      _bool(_data?.outputsEnabled, 'HABILITADAS', 'VIRTUALES'),
      Icons.electrical_services,
    ),
    _level(),
    const Text(
      'No conectar a gas LP. El firmware es de demostración, no una protección certificada.',
    ),
  ]);
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final wide = c.maxWidth >= 850;
      return Scaffold(
        appBar: AppBar(
          title: const Text('GasTrack V0.4'),
          actions: [
            TextButton.icon(
              onPressed: () {
                setState(() => _enabled = false);
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: widget.simulationBuilder));
              },
              icon: const Icon(Icons.science_outlined),
              label: const Text('Simulación'),
            ),
          ],
        ),
        body: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: _page,
                labelType: NavigationRailLabelType.all,
                onDestinationSelected: (v) => setState(() => _page = v),
                destinations: [
                  for (int i = 0; i < 5; i++)
                    NavigationRailDestination(
                      icon: Icon(_icons[i]),
                      label: Text(_labels[i]),
                    ),
                ],
              ),
            Expanded(
              child: SingleChildScrollView(
                key: PageStorageKey('live-$_page'),
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: switch (_page) {
                      0 => _dashboard(),
                      1 => _sensors(),
                      2 => _control(),
                      3 => _history(),
                      _ => _diagnostic(),
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _page,
                onDestinationSelected: (v) => setState(() => _page = v),
                destinations: [
                  for (int i = 0; i < 5; i++)
                    NavigationDestination(
                      icon: Icon(_icons[i]),
                      label: _labels[i],
                    ),
                ],
              ),
      );
    },
  );
}
