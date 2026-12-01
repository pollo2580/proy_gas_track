import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastrack/gastrack_model.dart';
import 'package:gastrack/main.dart';
import 'package:gastrack/live_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Simulación: alerta, emergencia enclavada y rearme condicionado', () {
    final model = GasTrackModel();
    expect(model.valve, false);
    expect(model.commandValve(true), true);
    model.setSensor(1, 4050);
    expect(model.status, GasStatus.alert);
    for (var i = 0; i < 4; i++) {
      model.tick();
    }
    expect(model.status, GasStatus.alert);
    model.tick();
    expect(model.status, GasStatus.emergency);
    expect(model.valve, false);
    expect(model.fan, true);
    expect(model.buzzer, true);
    expect(model.commandValve(true), false);
    expect(model.commandFan(false), false);
    expect(model.resetEmergency(), false);
    model.scenario(-1, 0);
    for (var i = 0; i < 5; i++) {
      model.tick();
    }
    expect(model.canReset, true);
    expect(model.resetEmergency(), true);
    expect(model.valve, false);
    expect(model.status, GasStatus.normal);
    model.dispose();
  });
  test('Pérdida de enlace bloquea órdenes y no impide lógica local', () {
    final model = GasTrackModel();
    model.setConnected(false);
    expect(model.commandValve(true), false);
    model.setSensor(0, 3000);
    for (var i = 0; i < 5; i++) {
      model.tick();
    }
    expect(model.status, GasStatus.emergency);
    expect(model.samples.length, 1);
    model.setConnected(true);
    expect(model.commandValve(true), false);
    model.dispose();
  });
  test('Una lectura interrumpida no completa el temporizador de alerta', () {
    final model = GasTrackModel();
    model.setSensor(0, 1800);
    model.tick();
    model.tick();
    model.setSensor(0, 1000);
    expect(model.alertSeconds, 0);
    expect(model.status, GasStatus.alert);
    model.setSensor(0, 850);
    expect(model.status, GasStatus.normal);
    model.dispose();
  });
  test('Telemetría estricta V0.4', () {
    final json = <String, dynamic>{
      'mode': 'bench',
      'version': '0.4',
      'state': 'PARO',
      'mq2': [1, 2, 3, 4],
      'buttons': [false, false, false, false, false, false],
      'general': false,
      'valve': false,
      'fan': false,
      'buzzer': false,
      'oled': true,
      'outputsEnabled': false,
      'canReset': false,
      'ready': true,
      'levelChannels': null,
      'uptimeMs': 120000,
      'sequence': 1,
      'rssi': -50,
    };
    expect(LiveSnapshot(json).values, [1, 2, 3, 4]);
    expect(
      () => LiveSnapshot({
        ...json,
        'mq2': [1, 2],
      }),
      throwsFormatException,
    );
  });
  testWidgets('Panel real inicia sin conexión', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const GasTrackApp());
    await tester.pump();
    expect(find.text('SIN CONEXIÓN'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('La aplicación abre el panel inicial', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GasTrackShell()));
    expect(find.text('Panel de seguridad'), findsOneWidget);
    expect(find.text('NORMAL'), findsOneWidget);
    // Cancel periodic timer and scene animation before ending.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
