import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const _mqColors = [
  Colors.cyanAccent,
  Colors.amber,
  Colors.purpleAccent,
  Colors.greenAccent,
];

/// Only for the isolated fan/OLED bench, not the safety system.
class BenchPage extends StatefulWidget {
  const BenchPage({super.key});
  @override
  State<BenchPage> createState() => _BenchPageState();
}

class _BenchPageState extends State<BenchPage> {
  final _ip = TextEditingController();
  final _token = TextEditingController();
  final _client = http.Client();
  Timer? _timer;
  Uri? _base;
  String _key = '';
  Map<String, dynamic>? _data;
  final List<List<int>> _mqHistory = [];
  List<int>? _mq;

  List<int>? _readMq(dynamic raw) {
    if (raw is! List ||
        raw.length != 4 ||
        raw.any((v) => v is! int || v < 0 || v > 4095))
      return null;
    return List<int>.from(raw);
  }

  String _message = 'Introduce la IP y la clave del monitor serie.';
  bool _busy = false;
  bool _connected = false;
  bool _enabled = false;
  int _generation = 0;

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
      _base = null;
      _data = null;
      _mq = null;
      _mqHistory.clear();
      _enabled = false;
      _connected = false;
      _busy = false;
      _message = 'Desconectado. El ESP32 conserva el control local.';
    });
  }

  void _connect() {
    final address = _ip.text.trim();
    final parts = address.split('.');
    final valid =
        parts.length == 4 &&
        parts.every((p) {
          final n = int.tryParse(p);
          return RegExp(r'^\d{1,3}$').hasMatch(p) &&
              n != null &&
              n >= 0 &&
              n <= 255;
        });
    // Restrict this bench to private IPv4 networks.
    if (!valid ||
        !(address.startsWith('192.168.') ||
            address.startsWith('10.') ||
            (parts[0] == '172' &&
                int.parse(parts[1]) >= 16 &&
                int.parse(parts[1]) <= 31))) {
      setState(
        () => _message = 'Escribe una dirección IPv4 privada del ESP32.',
      );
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
      _mq = null;
      _mqHistory.clear();
      _enabled = false;
      _busy = false;
      _connected = false;
      _message = 'Conectando…';
    });
    _request();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _request());
  }

  Future<void> _request([String? command]) async {
    if (_base == null || _busy) return;
    if (command != null && (!_connected || !_enabled)) return;
    final generation = _generation;
    final uri = _base!.replace(path: command == null ? '/status' : '/fan');
    final headers = {'X-Bench-Key': _key};
    setState(() => _busy = true);
    try {
      final response =
          await (command == null
                  ? _client.get(uri, headers: headers)
                  : _client.post(
                      uri,
                      headers: {
                        ...headers,
                        'Content-Type': 'application/x-www-form-urlencoded',
                      },
                      body: {'command': command},
                    ))
              .timeout(const Duration(seconds: 3));
      if (!mounted || generation != _generation) return;
      if (response.statusCode != 200 && response.statusCode != 409) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> ||
          decoded['mode'] != 'bench' ||
          decoded['fan'] is! bool ||
          decoded['stop'] is! bool ||
          decoded['start'] is! bool ||
          decoded['oled'] is! bool) {
        throw const FormatException('Respuesta del firmware no compatible');
      }
      setState(() {
        _data = decoded;
        _mq = _readMq(decoded['mq2']);
        if (_mq == null) {
          _mqHistory.clear();
        } else if (command == null) {
          _mqHistory.add(List<int>.of(_mq!));
          if (_mqHistory.length > 120) _mqHistory.removeAt(0);
        }
        _connected = true;
        _message = response.statusCode == 409
            ? 'Orden rechazada por el ESP32: paro o arranque físico activo.'
            : 'Telemetría actualizada.';
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _data = null;
        _mq = null;
        _mqHistory.clear();
        _enabled = false;
        _connected = false;
        _message =
            'Sin respuesta válida: $e. Revisa IP, red, permisos de Chrome y clave.';
      });
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fan = _data?['fan'] as bool?;
    final stop = _data?['stop'] as bool?;
    final start = _data?['start'] as bool?;
    final oled = _data?['oled'] as bool?;
    String state(bool? v, String on, String off) => v == null
        ? 'Sin datos'
        : v
        ? on
        : off;
    return Scaffold(
      appBar: AppBar(title: const Text('GasTrack · Banco físico')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Banco V0.3: ventilador, OLED y cuatro entradas MQ-2. Solo pruebas sin gas combustible. No es un sistema de seguridad.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ip,
            enabled: _base == null,
            decoration: const InputDecoration(
              labelText: 'IP del ESP32',
              hintText: '192.168.1.100',
            ),
          ),
          TextField(
            controller: _token,
            enabled: _base == null,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Clave del banco (monitor serie)',
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: _base == null ? _connect : null,
                child: const Text('Conectar'),
              ),
              OutlinedButton(
                onPressed: _base != null ? _disconnect : null,
                child: const Text('Desconectar'),
              ),
            ],
          ),
          Text(_message),
          const Divider(),
          ListTile(
            leading: Icon(_connected ? Icons.wifi : Icons.wifi_off),
            title: Text(_connected ? 'ESP32 conectado' : 'Sin conexión'),
          ),
          ListTile(
            leading: const Icon(Icons.air),
            title: const Text('Ventilador · orden GPIO 18'),
            subtitle: Text(state(fan, 'ENCENDIDO', 'APAGADO')),
          ),
          ListTile(
            title: const Text('Pulsador ARRANQUE · GPIO 13'),
            trailing: Text(state(start, 'PRESIONADO', 'LIBERADO')),
          ),
          ListTile(
            title: const Text('Pulsador PARO · GPIO 12'),
            trailing: Text(state(stop, 'PRESIONADO', 'LIBERADO')),
          ),
          ListTile(
            leading: const Icon(Icons.monitor),
            title: const Text('OLED SSD1315'),
            subtitle: Text(
              state(oled, 'Detectada en I2C al iniciar', 'No detectada'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Text('Vista de los datos enviados a la OLED'),
                  const SizedBox(height: 10),
                  Container(
                    width: 256,
                    height: 128,
                    color: const Color(0xff03090b),
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'GASTRACK',
                          style: TextStyle(
                            color: Colors.cyanAccent,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Divider(color: Colors.cyanAccent),
                        Text(
                          state(fan, 'VENT. ENCENDIDO', 'VENT. APAGADO'),
                          style: const TextStyle(color: Colors.cyanAccent),
                        ),
                        Text(
                          state(fan, 'GPIO18: HIGH', 'GPIO18: LOW'),
                          style: const TextStyle(color: Colors.cyanAccent),
                        ),
                      ],
                    ),
                  ),
                  const Text(
                    'Representación de los datos, no lectura óptica de la pantalla.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Cuatro MQ-2 · telemetría real',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const Text(
            'ADC de 12 bits (0–4095), promedio de 8 lecturas. Sin calibración; no equivale a ppm ni confirma la presencia del sensor.',
          ),
          if (_mq == null)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Sin lecturas MQ-2. Verifica la conexión y utiliza firmware V0.3.',
              ),
            )
          else ...[
            for (var i = 0; i < 4; i++)
              Card(
                child: ListTile(
                  leading: Icon(Icons.sensors, color: _mqColors[i]),
                  title: Text('MQ-2 ${i + 1} · GPIO ${32 + i}'),
                  trailing: Text(
                    '${_mq![i]} ADC',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: LinearProgressIndicator(
                    value: _mq![i] / 4095,
                    color: _mqColors[i],
                  ),
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tendencia real · últimas 120 consultas de estado',
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 190,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _MqChart(List<List<int>>.of(_mqHistory)),
                      ),
                    ),
                    Wrap(
                      spacing: 16,
                      runSpacing: 4,
                      children: [
                        for (var i = 0; i < 4; i++)
                          Text(
                            'S${i + 1}',
                            style: TextStyle(color: _mqColors[i]),
                          ),
                      ],
                    ),
                    const Text(
                      'Eje horizontal: muestras recibidas; intervalo nominal 1 s.',
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SwitchListTile(
            title: const Text('Habilitar órdenes remotas de banco'),
            subtitle: const Text(
              'Confirma que el ventilador está aislado de cualquier instalación de gas.',
            ),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed:
                    _enabled &&
                        _connected &&
                        !_busy &&
                        stop == false &&
                        start == false
                    ? () => _request('on')
                    : null,
                child: const Text('ARRANQUE'),
              ),
              OutlinedButton(
                onPressed: _enabled && _connected && !_busy
                    ? () => _request('off')
                    : null,
                child: const Text('PARO'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'El estado es la orden eléctrica del GPIO, no una confirmación de giro. Si se pierde la conexión, utiliza el paro físico.',
          ),
        ],
      ),
    );
  }
}

class _MqChart extends CustomPainter {
  _MqChart(this.samples);
  final List<List<int>> samples;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 65 || size.height < 40) return;
    final rect = Rect.fromLTRB(38, 10, size.width - 8, size.height - 18);
    for (final tick in [0, 1000, 2000, 3000, 4095]) {
      final y = rect.bottom - rect.height * tick / 4095;
      canvas.drawLine(
        Offset(rect.left, y),
        Offset(rect.right, y),
        Paint()..color = const Color(0xff546575),
      );
      final label = TextPainter(
        text: TextSpan(
          text: '$tick',
          style: const TextStyle(fontSize: 10, color: Color(0xffa0b4c7)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(0, y - 6));
    }
    canvas.save();
    canvas.clipRect(rect.inflate(1));
    for (var channel = 0; channel < 4; channel++) {
      final path = Path();
      for (var i = 0; i < samples.length; i++) {
        final x = rect.right - (samples.length - 1 - i) * rect.width / 119;
        final y = rect.bottom - samples[i][channel] * rect.height / 4095;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        if (i == samples.length - 1)
          canvas.drawCircle(
            Offset(x, y),
            2,
            Paint()..color = _mqColors[channel],
          );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = _mqColors[channel]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MqChart oldDelegate) => true;
}
