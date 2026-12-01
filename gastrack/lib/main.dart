import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'gastrack_model.dart';
import 'visuals.dart';
import 'live_shell.dart';

void main() => runApp(const GasTrackApp());

const background = Color(0xFF0B1421);
const panel = Color(0xFF142235);
const accent = Color(0xFF49C9ED);
const good = Color(0xFF4ADE80);
const warning = Color(0xFFFBBF24);
const danger = Color(0xFFF87171);
const muted = Color(0xFF9CB0C6);
const sensorColors = [
  Color(0xFF49C9ED),
  Color(0xFFFBBF24),
  Color(0xFFA78BFA),
  Color(0xFF4ADE80),
];

String statusText(GasTrackModel m) => !m.connected
    ? 'SIN CONEXIÓN'
    : switch (m.status) {
        GasStatus.normal => 'NORMAL',
        GasStatus.alert => 'ALERTA',
        GasStatus.emergency => 'EMERGENCIA',
      };
Color statusColor(GasTrackModel m) => !m.connected
    ? muted
    : switch (m.status) {
        GasStatus.normal => good,
        GasStatus.alert => warning,
        GasStatus.emergency => danger,
      };
String hour(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

class GasTrackApp extends StatelessWidget {
  const GasTrackApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'GasTrack',
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: Brightness.dark,
        surface: panel,
      ),
    ),
    home: GasTrackLiveShell(simulationBuilder: (_) => const GasTrackShell()),
  );
}

class GasTrackShell extends StatefulWidget {
  const GasTrackShell({super.key});
  @override
  State<GasTrackShell> createState() => _GasTrackShellState();
}

class _GasTrackShellState extends State<GasTrackShell> {
  final model = GasTrackModel();
  Timer? timer;
  int page = 0;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => model.tick());
  }

  @override
  void dispose() {
    timer?.cancel();
    model.dispose();
    super.dispose();
  }

  static const labels = [
    'Inicio',
    'Sensores',
    'Control',
    'Historial',
    'Diagnóstico',
  ];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.show_chart,
    Icons.tune,
    Icons.history,
    Icons.settings_outlined,
  ];
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 850;
      return ListenableBuilder(
        listenable: model,
        builder: (context, _) {
          final content = SingleChildScrollView(
            key: PageStorageKey(page),
            padding: EdgeInsets.all(wide ? 24 : 14),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1250),
                child: switch (page) {
                  0 => Dashboard(model: model),
                  1 => SensorsPage(model: model),
                  2 => ControlPage(model: model),
                  3 => HistoryPage(model: model),
                  _ => DiagnosticPage(model: model),
                },
              ),
            ),
          );
          return Scaffold(
            appBar: AppBar(
              backgroundColor: panel,
              title: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shield_outlined, color: accent),
                  SizedBox(width: 8),
                  Text(
                    'GasTrack',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Volver a datos reales'),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Chip(
                    label: Text(model.connected ? 'SIMULACIÓN' : 'SIN ENLACE'),
                    avatar: Icon(
                      model.connected ? Icons.science_outlined : Icons.wifi_off,
                      size: 16,
                      color: model.connected ? accent : warning,
                    ),
                  ),
                ),
              ],
            ),
            body: Row(
              children: [
                if (wide)
                  NavigationRail(
                    backgroundColor: panel,
                    selectedIndex: page,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: (v) => setState(() => page = v),
                    destinations: List.generate(
                      labels.length,
                      (i) => NavigationRailDestination(
                        icon: Icon(icons[i]),
                        label: Text(labels[i]),
                      ),
                    ),
                  ),
                Expanded(child: content),
              ],
            ),
            bottomNavigationBar: wide
                ? null
                : NavigationBar(
                    backgroundColor: panel,
                    selectedIndex: page,
                    onDestinationSelected: (v) => setState(() => page = v),
                    destinations: List.generate(
                      labels.length,
                      (i) => NavigationDestination(
                        icon: Icon(icons[i]),
                        label: labels[i],
                      ),
                    ),
                  ),
          );
        },
      );
    },
  );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFF263B51)),
    ),
    child: child,
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, this.subtitle, {super.key});
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 4),
      Text(subtitle, style: const TextStyle(color: muted)),
      const SizedBox(height: 16),
    ],
  );
}

class AdaptiveCards extends StatelessWidget {
  const AdaptiveCards({super.key, required this.children, this.maxColumns = 4});
  final List<Widget> children;
  final int maxColumns;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final columns = (c.maxWidth / 210).floor().clamp(1, maxColumns).toInt();
      final width = (c.maxWidth - 12 * (columns - 1)) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

class Dashboard extends StatelessWidget {
  const Dashboard({super.key, required this.model});
  final GasTrackModel model;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle(
        'Panel de seguridad',
        'Prototipo digital · datos y actuadores simulados',
      ),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  model.connected
                      ? (model.status == GasStatus.normal
                            ? Icons.verified_user_outlined
                            : Icons.warning_amber_rounded)
                      : Icons.wifi_off,
                  color: statusColor(model),
                  size: 36,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    statusText(model),
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: statusColor(model),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              !model.connected
                  ? 'Telemetría no disponible; no se conoce el estado remoto.'
                  : model.status == GasStatus.alert
                  ? 'Confirmación: ${model.alertSeconds}/${GasTrackModel.confirmationSeconds} s por encima del umbral.'
                  : model.status == GasStatus.emergency
                  ? 'Emergencia enclavada. Rearme solo tras lecturas seguras simuladas.'
                  : 'Sin alarma activa en el simulador.',
              style: const TextStyle(color: muted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Instalación · esquema animado',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            InstallationView(
              connected: model.connected,
              valve: model.valve,
              fan: model.fan,
              values: model.values,
            ),
            const SizedBox(height: 8),
            const Text(
              'Visualización pseudo-3D. Partículas ilustrativas, sin medición de flujo; las zonas indican lecturas elevadas, no el origen exacto de una fuga.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      AdaptiveCards(
        children: [
          for (var i = 0; i < 4; i++)
            SensorCard(
              index: i,
              value: model.connected ? model.values[i] : null,
            ),
        ],
      ),
      const SizedBox(height: 12),
      AdaptiveCards(
        children: [
          ActuatorCard(
            icon: Icons.settings_input_component,
            title: 'Válvula NC',
            value: !model.connected
                ? 'DESCONOCIDA'
                : model.valve
                ? 'ABIERTA'
                : 'CERRADA',
            color: accent,
          ),
          ActuatorCard(
            icon: Icons.air,
            title: 'Ventilador 12 V',
            value: !model.connected
                ? 'DESCONOCIDO'
                : model.fan
                ? 'ACTIVADO'
                : 'APAGADO',
            color: accent,
          ),
          ActuatorCard(
            icon: Icons.notifications_active_outlined,
            title: 'Buzzer',
            value: !model.connected
                ? 'DESCONOCIDO'
                : model.buzzer
                ? 'ACTIVO'
                : 'APAGADO',
            color: model.connected && model.buzzer ? danger : muted,
          ),
          ActuatorCard(
            icon: Icons.lightbulb_outline,
            title: 'Tira RGB',
            value: !model.connected
                ? 'DESCONOCIDA'
                : switch (model.status) {
                    GasStatus.normal => 'VERDE',
                    GasStatus.alert => 'NARANJA',
                    GasStatus.emergency => 'ROJA',
                  },
            color: statusColor(model),
          ),
        ],
      ),
      const SizedBox(height: 12),
      const Panel(
        child: Text(
          'Nivel del tanque: sensor pendiente de definición.',
          style: TextStyle(color: muted),
        ),
      ),
    ],
  );
}

class SensorCard extends StatelessWidget {
  const SensorCard({super.key, required this.index, required this.value});
  final int index;
  final int? value;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.sensors, color: sensorColors[index], size: 19),
            const SizedBox(width: 6),
            Text(
              'MQ-2 · Zona ${index + 1}',
              style: const TextStyle(color: muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          value == null ? '—' : '$value ADC',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: (value ?? 0) / 4095,
          color: value == null
              ? muted
              : value! >= 1200
              ? warning
              : sensorColors[index],
          backgroundColor: background,
        ),
        const SizedBox(height: 8),
        Text(
          value == null
              ? 'Sin datos'
              : value! >= 1200
              ? 'Lectura elevada'
              : 'Lectura simulada',
          style: const TextStyle(color: muted, fontSize: 12),
        ),
      ],
    ),
  );
}

class ActuatorCard extends StatelessWidget {
  const ActuatorCard({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
  });
  final IconData icon;
  final String title, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(color: muted)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
      ],
    ),
  );
}

class SensorsPage extends StatelessWidget {
  const SensorsPage({super.key, required this.model});
  final GasTrackModel model;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle(
        'Monitoreo de sensores',
        'Cuatro canales MQ-2 independientes · ADC sin calibración',
      ),
      AdaptiveCards(
        children: [
          for (var i = 0; i < 4; i++)
            SensorCard(
              index: i,
              value: model.connected ? model.values[i] : null,
            ),
        ],
      ),
      const SizedBox(height: 12),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              model.connected
                  ? 'Tendencia en tiempo real'
                  : 'Últimas muestras antes de perder el enlace',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 8),
            const Text(
              'Hasta 120 muestras de sesión · 1 muestra por segundo simulado',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 250,
              child: CustomPaint(
                painter: SensorChart(model.samples),
                size: Size.infinite,
              ),
            ),
            Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                for (var i = 0; i < 4; i++)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, color: sensorColors[i], size: 12),
                      const SizedBox(width: 5),
                      Text('Zona ${i + 1}'),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Banco de simulación',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const Text(
              'Modifica las entradas virtuales. La lógica local simulada sigue funcionando incluso sin enlace.',
              style: TextStyle(color: muted),
            ),
            for (var i = 0; i < 4; i++) ...[
              const SizedBox(height: 12),
              Text('Zona ${i + 1}: ${model.values[i]} ADC'),
              Slider(
                min: 0,
                max: 4095,
                value: model.values[i].toDouble(),
                onChanged: (v) => model.setSensor(i, v.round()),
              ),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => model.scenario(-1, 0),
                  child: const Text('Ambiente normal'),
                ),
                OutlinedButton(
                  onPressed: () => model.scenario(0, 1800),
                  child: const Text('Lectura alta zona 1'),
                ),
                OutlinedButton(
                  onPressed: () => model.scenario(1, 4050),
                  child: const Text('Lectura alta zona 2'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Umbrales didácticos: alerta ≥1200 ADC; confirmación de emergencia tras 5 s continuos; recuperación <900 ADC durante 5 s para rearme. No son límites de seguridad certificados.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
      ),
    ],
  );
}

class ControlPage extends StatelessWidget {
  const ControlPage({super.key, required this.model});
  final GasTrackModel model;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle(
        'Control manual',
        'Órdenes al simulador · ningún dispositivo físico conectado',
      ),
      Panel(
        child: Text(
          statusText(model),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 22,
            color: statusColor(model),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Válvula normalmente cerrada',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              !model.connected
                  ? 'Sin confirmación'
                  : model.valve
                  ? 'Orden: abierta'
                  : 'Orden: cerrada',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: model.canOpenValve
                      ? () => model.commandValve(true)
                      : null,
                  child: const Text('Abrir (simular)'),
                ),
                OutlinedButton(
                  onPressed: model.connected
                      ? () => model.commandValve(false)
                      : null,
                  child: const Text('Cerrar'),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ventilador 12 VDC',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              !model.connected
                  ? 'Sin confirmación'
                  : model.fan
                  ? 'Orden: activado'
                  : 'Orden: apagado',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: model.connected
                      ? () => model.commandFan(true)
                      : null,
                  child: const Text('Arranque (simular)'),
                ),
                OutlinedButton(
                  onPressed: model.canStopFan
                      ? () => model.commandFan(false)
                      : null,
                  child: const Text('Paro'),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Rearme de emergencia',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              'Recuperación simulada: ${model.safeSeconds}/${GasTrackModel.recoverySeconds} s. No abre la válvula.',
              style: const TextStyle(color: muted),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: model.canReset
                  ? () {
                      model.resetEmergency();
                    }
                  : null,
              child: const Text('Rearmar simulador'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      const Panel(
        child: Text(
          'La tira RGB y el buzzer se rigen por el estado automático. No se permite anular la emergencia. En una instalación real el ESP32 debe validar todas las órdenes; los indicadores aquí no son confirmaciones físicas.',
          style: TextStyle(color: muted),
        ),
      ),
    ],
  );
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.model});
  final GasTrackModel model;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle(
        'Historial de eventos',
        'Registro local temporal del simulador · se pierde al recargar',
      ),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: model.csv()));
                  if (context.mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('CSV copiado al portapapeles.'),
                      ),
                    );
                } catch (_) {
                  if (context.mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('No se pudo copiar el CSV.'),
                      ),
                    );
                }
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copiar eventos CSV'),
            ),
            const SizedBox(height: 8),
            for (final event in model.events)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.history, color: accent),
                title: Text(event.message),
                subtitle: Text(
                  '${event.time.day}/${event.time.month}/${event.time.year} · ${hour(event.time)}',
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class DiagnosticPage extends StatelessWidget {
  const DiagnosticPage({super.key, required this.model});
  final GasTrackModel model;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle(
        'Diagnóstico',
        'Estado de la versión y pruebas del enlace virtual',
      ),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Modo de demostración',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const Text(
              'Los datos de este modo son virtuales. Regresa al panel principal con el botón Atrás.',
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Comunicación simulada',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enlace virtual'),
              subtitle: const Text('No es una conexión Wi-Fi real'),
              value: model.connected,
              onChanged: model.setConnected,
            ),
            const Text(
              'Al perder el enlace se bloquean los comandos y se ocultan las lecturas actuales. La protección local simulada continúa.',
              style: TextStyle(color: muted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      const Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Alcance del simulador',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 10),
            Text(
              '• Simulación de cuatro zonas y alarmas\n• Sin órdenes a hardware\n• Regresa al panel real para conectar el ESP32',
            ),
          ],
        ),
      ),
    ],
  );
}
