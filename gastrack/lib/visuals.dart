import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'gastrack_model.dart';

const _colors = [
  Color(0xFF49C9ED),
  Color(0xFFFBBF24),
  Color(0xFFA78BFA),
  Color(0xFF4ADE80),
];
const _muted = Color(0xFF9CB0C6);
void _label(
  Canvas canvas,
  String text,
  Offset offset, {
  Color color = _muted,
  double size = 12,
  bool center = false,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w500,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(
    canvas,
    center ? offset - Offset(painter.width / 2, 0) : offset,
  );
}

class SensorChart extends CustomPainter {
  SensorChart(this.samples);
  final List<GasSample> samples;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 60 || size.height < 60) return;
    final rect = Rect.fromLTRB(38, 12, size.width - 12, size.height - 28);
    final grid = Paint()
      ..color = const Color(0xFF31465D)
      ..strokeWidth = 1;
    for (final n in [0, 1000, 2000, 3000, 4095]) {
      final y = rect.bottom - rect.height * n / 4095;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), grid);
      _label(canvas, '$n', Offset(0, y - 7), size: 10);
    }
    final threshold = rect.bottom - rect.height * 1800 / 4095;
    canvas.drawLine(
      Offset(rect.left, threshold),
      Offset(rect.right, threshold),
      Paint()
        ..color = const Color(0xFFFBBF24).withValues(alpha: .6)
        ..strokeWidth = 1.2,
    );
    canvas.save();
    canvas.clipRect(rect);
    for (var ch = 0; ch < 4; ch++) {
      final path = Path();
      for (var i = 0; i < samples.length; i++) {
        final x = rect.right - (samples.length - 1 - i) * rect.width / 119;
        final y = rect.bottom - samples[i].values[ch] * rect.height / 4095;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        if (i == samples.length - 1)
          canvas.drawCircle(Offset(x - 1, y), 3, Paint()..color = _colors[ch]);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = _colors[ch]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.restore();
    _label(
      canvas,
      '-119 muestras',
      Offset(rect.left, size.height - 19),
      size: 10,
    );
    _label(
      canvas,
      'Última',
      Offset(rect.right - 36, size.height - 19),
      size: 10,
    );
  }

  @override
  bool shouldRepaint(covariant SensorChart oldDelegate) => true;
}

class InstallationView extends StatefulWidget {
  const InstallationView({
    super.key,
    required this.connected,
    required this.valve,
    required this.fan,
    required this.values,
  });
  final bool connected, valve, fan;
  final List<int> values;
  @override
  State<InstallationView> createState() => _InstallationViewState();
}

class _InstallationViewState extends State<InstallationView>
    with SingleTickerProviderStateMixin {
  late final AnimationController animation;
  @override
  void initState() {
    super.initState();
    animation = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 2.05,
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _InstallationPainter(
          animation,
          widget.connected,
          widget.valve,
          widget.fan,
          widget.values,
        ),
      ),
    ),
  );
}

class _InstallationPainter extends CustomPainter {
  _InstallationPainter(
    this.animation,
    this.connected,
    this.valve,
    this.fan,
    this.values,
  ) : super(repaint: animation);
  final Animation<double> animation;
  final bool connected, valve, fan;
  final List<int> values;
  final Color steel = const Color(0xFF8196AA);
  @override
  void paint(Canvas canvas, Size size) {
    const w = 720.0, h = 350.0;
    canvas.save();
    canvas.scale(size.width / w, size.height / h);
    final full = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, w, h),
      const Radius.circular(16),
    );
    canvas.drawRRect(
      full,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF101F30), Color(0xFF08111C)],
        ).createShader(full.outerRect),
    );
    // Isometric-style floor and shadows.
    final floor = Path()
      ..moveTo(26, 260)
      ..lineTo(260, 132)
      ..lineTo(699, 201)
      ..lineTo(465, 331)
      ..close();
    canvas.drawPath(floor, Paint()..color = const Color(0xFF1C3042));
    for (var i = 0; i < 8; i++) {
      final t = i / 7;
      canvas.drawLine(
        Offset.lerp(const Offset(26, 260), const Offset(260, 132), t)!,
        Offset.lerp(const Offset(465, 331), const Offset(699, 201), t)!,
        Paint()
          ..color = const Color(0xFF294256)
          ..strokeWidth = .8,
      );
    }
    // Tank body with metallic gradient and supports.
    final tank = RRect.fromRectAndRadius(
      const Rect.fromLTWH(36, 126, 189, 94),
      const Radius.circular(47),
    );
    canvas.drawOval(
      const Rect.fromLTWH(38, 218, 190, 19),
      Paint()..color = Colors.black.withValues(alpha: .45),
    );
    for (final x in [72.0, 177.0])
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 204, 22, 26),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xFF546A7F),
      );
    canvas.drawRRect(
      tank,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFCFD9E1),
            Color(0xFF71879B),
            Color(0xFF3D5063),
            Color(0xFF8296A7),
          ],
        ).createShader(tank.outerRect),
    );
    canvas.drawRRect(
      tank,
      Paint()
        ..color = const Color(0xFFB8C8D2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(110, 112, 40, 17),
        const Radius.circular(4),
      ),
      Paint()..color = steel,
    );
    _label(
      canvas,
      'GAS LP',
      const Offset(131, 162),
      center: true,
      color: const Color(0xFF142235),
      size: 17,
    );
    _label(
      canvas,
      'Tanque',
      const Offset(131, 242),
      center: true,
      color: Colors.white,
      size: 15,
    );
    // Pipe: tank to valve to distribution manifold.
    final pipe = Path()
      ..moveTo(130, 112)
      ..lineTo(130, 80)
      ..lineTo(280, 80)
      ..lineTo(330, 80)
      ..lineTo(330, 163)
      ..lineTo(602, 163)
      ..lineTo(602, 225);
    canvas.drawPath(
      pipe,
      Paint()
        ..color = const Color(0xFF050B13)
        ..strokeWidth = 21
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      pipe,
      Paint()
        ..color = steel
        ..strokeWidth = 16
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      pipe,
      Paint()
        ..color = const Color(0xFF263D51)
        ..strokeWidth = 8
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    // Valve body and lever.
    const valveAt = Offset(280, 80);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(256, 63, 48, 34),
        const Radius.circular(7),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFBACBD8), Color(0xFF596F84)],
        ).createShader(const Rect.fromLTWH(256, 63, 48, 34)),
    );
    final vc = !connected
        ? _muted
        : valve
        ? const Color(0xFF4ADE80)
        : const Color(0xFFF87171);
    canvas.drawCircle(valveAt, 13, Paint()..color = const Color(0xFF233C4D));
    canvas.drawLine(
      valveAt,
      connected && valve ? const Offset(301, 80) : const Offset(280, 51),
      Paint()
        ..color = vc
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );
    _label(
      canvas,
      'Válvula NC',
      const Offset(280, 28),
      center: true,
      color: Colors.white,
      size: 14,
    );
    _label(
      canvas,
      !connected
          ? 'Sin datos'
          : valve
          ? 'Abierta'
          : 'Cerrada',
      const Offset(280, 105),
      center: true,
      color: vc,
    );
    // Illustrative particles, not measurements.
    if (connected && valve) {
      final metric = pipe.computeMetrics().first;
      for (var i = 0; i < 18; i++) {
        final position = ((animation.value + i / 18) % 1) * metric.length;
        final tangent = metric.getTangentForOffset(position);
        if (tangent != null) {
          canvas.drawCircle(
            tangent.position,
            5,
            Paint()..color = const Color(0xFF49C9ED).withValues(alpha: .22),
          );
          canvas.drawCircle(
            tangent.position,
            2.5,
            Paint()..color = const Color(0xFF8CE8FF),
          );
        }
      }
    }
    // Four monitoring zones, rings indicate elevated simulated ADC.
    const zones = [
      Offset(208, 80),
      Offset(359, 163),
      Offset(447, 163),
      Offset(533, 163),
    ];
    for (var i = 0; i < 4; i++) {
      final p = zones[i];
      final elevated = connected && values[i] >= 1800;
      final color = !connected
          ? _muted
          : elevated
          ? const Color(0xFFFBBF24)
          : _colors[i];
      if (elevated) {
        for (var k = 0; k < 3; k++) {
          final phase = (animation.value + k / 3) % 1;
          canvas.drawCircle(
            p,
            14 + phase * 34,
            Paint()
              ..color = color.withValues(alpha: (1 - phase) * .23)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3,
          );
        }
        canvas.drawCircle(p, 26, Paint()..color = color.withValues(alpha: .12));
      }
      canvas.drawCircle(p, 10, Paint()..color = const Color(0xFF101C2A));
      canvas.drawCircle(p, 7, Paint()..color = color);
      _label(
        canvas,
        'S${i + 1}',
        p + const Offset(0, -30),
        center: true,
        color: Colors.white,
        size: 13,
      );
      _label(
        canvas,
        connected ? '${values[i]}' : '—',
        p + const Offset(0, 16),
        center: true,
        color: color,
        size: 12,
      );
    }
    // Fan housing, rotating blades when commanded in simulation.
    const fp = Offset(620, 64);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: fp, width: 82, height: 82),
        const Radius.circular(10),
      ),
      Paint()..color = const Color(0xFF425364),
    );
    canvas.drawCircle(fp, 35, Paint()..color = const Color(0xFF111B27));
    canvas.save();
    canvas.translate(fp.dx, fp.dy);
    canvas.rotate(connected && fan ? animation.value * math.pi * 12 : 0);
    for (var i = 0; i < 5; i++) {
      canvas.rotate(2 * math.pi / 5);
      final blade = Path()
        ..moveTo(0, -5)
        ..quadraticBezierTo(-29, -18, -19, -31)
        ..quadraticBezierTo(0, -37, 9, -14)
        ..close();
      canvas.drawPath(blade, Paint()..color = const Color(0xFF9AAEBD));
    }
    canvas.drawCircle(Offset.zero, 9, Paint()..color = steel);
    canvas.restore();
    _label(
      canvas,
      'Ventilador',
      fp + const Offset(0, 49),
      center: true,
      color: Colors.white,
      size: 13,
    );
    _label(
      canvas,
      !connected
          ? 'Sin datos'
          : fan
          ? 'Activo'
          : 'Apagado',
      fp + const Offset(0, 65),
      center: true,
      color: connected && fan ? const Color(0xFF4ADE80) : _muted,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(575, 224, 54, 39),
        const Radius.circular(5),
      ),
      Paint()..color = steel,
    );
    _label(
      canvas,
      'Consumo',
      const Offset(602, 271),
      center: true,
      color: Colors.white,
      size: 13,
    );
    _label(
      canvas,
      connected ? 'ESQUEMA SIMULADO' : 'SIN TELEMETRÍA',
      const Offset(16, 15),
      color: connected ? _muted : const Color(0xFFFBBF24),
      size: 12,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InstallationPainter oldDelegate) => true;
}
