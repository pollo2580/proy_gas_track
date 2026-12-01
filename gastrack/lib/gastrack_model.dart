import 'package:flutter/foundation.dart';

enum GasStatus { normal, alert, emergency }

class GasEvent {
  const GasEvent(this.time, this.message);
  final DateTime time;
  final String message;
}

class GasSample {
  GasSample(this.time, List<int> values) : values = List.unmodifiable(values);
  final DateTime time;
  final List<int> values;
}

/// Simulation only. The future ESP32 remains the safety authority.
class GasTrackModel extends ChangeNotifier {
  static const alertThreshold = 1200;
  static const recoveryThreshold = 900;
  static const confirmationSeconds = 5;
  static const recoverySeconds = 5;
  final List<int> _values = [77, 82, 75, 80];
  final List<GasEvent> _events = [];
  final List<GasSample> _samples = [];
  GasStatus _status = GasStatus.normal;
  bool _connected = true;
  bool _valve = false;
  bool _fan = false;
  int _alertSeconds = 0;
  int _safeSeconds = 0;

  GasTrackModel() {
    _log('Simulador iniciado; válvula cerrada.');
    _record();
  }

  List<int> get values => List.unmodifiable(_values);
  List<GasEvent> get events => List.unmodifiable(_events);
  List<GasSample> get samples => List.unmodifiable(_samples);
  GasStatus get status => _status;
  bool get connected => _connected;
  bool get valve => _valve;
  bool get fan => _fan;
  bool get buzzer => _status == GasStatus.emergency;
  int get peak => _values.reduce((a, b) => a > b ? a : b);
  int get alertSeconds => _alertSeconds;
  int get safeSeconds => _safeSeconds;
  bool get canReset =>
      _connected &&
      _status == GasStatus.emergency &&
      _safeSeconds >= recoverySeconds;
  bool get canOpenValve =>
      _connected && _status == GasStatus.normal && peak < recoveryThreshold;
  bool get canStopFan => _connected && _status == GasStatus.normal;

  void _log(String message) {
    _events.insert(0, GasEvent(DateTime.now(), message));
    if (_events.length > 250) _events.removeLast();
  }

  void _record() {
    _samples.add(GasSample(DateTime.now(), _values));
    if (_samples.length > 120) _samples.removeAt(0);
  }

  void setSensor(int index, int value) {
    _values[index] = value.clamp(0, 4095).toInt();
    _evaluate();
    notifyListeners();
  }

  void scenario(int index, int value) {
    for (var i = 0; i < 4; i++) {
      _values[i] = [77, 82, 75, 80][i];
    }
    if (index >= 0 && index < 4) _values[index] = value.clamp(0, 4095).toInt();
    _log(
      index < 0
          ? 'Escenario: ambiente normal.'
          : 'Escenario: zona ${index + 1}, $value ADC.',
    );
    _evaluate();
    notifyListeners();
  }

  void _evaluate() {
    if (peak >= recoveryThreshold) _safeSeconds = 0;
    if (_status == GasStatus.emergency) return;
    if (_status == GasStatus.normal && peak >= alertThreshold) {
      _status = GasStatus.alert;
      _alertSeconds = 0;
      _log('ALERTA: una o más zonas superaron el umbral didáctico.');
    } else if (_status == GasStatus.alert && peak < recoveryThreshold) {
      _status = GasStatus.normal;
      _alertSeconds = 0;
      _log('NORMAL: lectura por debajo del umbral de recuperación.');
    }
    if (peak < alertThreshold) _alertSeconds = 0;
  }

  /// A deterministic, one-second tick for simulation and unit tests.
  void tick() {
    _evaluate();
    if (_status == GasStatus.alert && peak >= alertThreshold) {
      _alertSeconds++;
      if (_alertSeconds >= confirmationSeconds) {
        _status = GasStatus.emergency;
        _valve = false;
        _fan = true;
        _safeSeconds = 0;
        _log(
          'EMERGENCIA enclavada: cierre de válvula y ventilación simulados.',
        );
      }
    }
    if (_status == GasStatus.emergency) {
      _safeSeconds = peak < recoveryThreshold ? _safeSeconds + 1 : 0;
      if (_safeSeconds > recoverySeconds) _safeSeconds = recoverySeconds;
    }
    if (_connected) _record();
    notifyListeners();
  }

  bool commandValve(bool open) {
    if (!_connected || (open && !canOpenValve)) return false;
    if (_valve != open) {
      _valve = open;
      _log('Orden simulada: válvula ${open ? "abierta" : "cerrada"}.');
    }
    notifyListeners();
    return true;
  }

  bool commandFan(bool on) {
    if (!_connected || (!on && !canStopFan)) return false;
    if (_fan != on) {
      _fan = on;
      _log('Orden simulada: ventilador ${on ? "activado" : "apagado"}.');
    }
    notifyListeners();
    return true;
  }

  bool resetEmergency() {
    if (!canReset) return false;
    _status = GasStatus.normal;
    _alertSeconds = 0;
    _safeSeconds = 0;
    _valve = false;
    _log('Rearme simulado autorizado; válvula permanece cerrada.');
    notifyListeners();
    return true;
  }

  void setConnected(bool value) {
    if (_connected == value) return;
    _connected = value;
    _log(
      value
          ? 'Enlace simulado restablecido.'
          : 'Enlace simulado perdido; lógica local continúa.',
    );
    notifyListeners();
  }

  String csv() {
    String quote(String s) => '"${s.replaceAll('"', '""')}"';
    return 'fecha,eventos_simulados\n${_events.reversed.map((e) => '${e.time.toIso8601String()},${quote(e.message)}').join('\n')}';
  }
}
