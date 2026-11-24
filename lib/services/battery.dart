import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';

/// Battery level and charging state (Android app only).
class BatteryService extends ChangeNotifier {
  BatteryService() {
    if (kIsWeb) return;
    _sub = _battery.onBatteryStateChanged.listen((s) {
      state = s;
      _readLevel();
    }, onError: (_) {});
    _readLevel();
    _poll = Timer.periodic(const Duration(minutes: 1), (_) => _readLevel());
  }

  final _battery = Battery();
  StreamSubscription<BatteryState>? _sub;
  Timer? _poll;

  int? level;
  BatteryState state = BatteryState.unknown;

  bool get charging => state == BatteryState.charging || state == BatteryState.full;

  Future<void> _readLevel() async {
    try {
      level = await _battery.batteryLevel;
      notifyListeners();
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    _poll?.cancel();
    super.dispose();
  }
}
