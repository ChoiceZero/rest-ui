import 'dart:async';

import 'package:flutter/foundation.dart';

/// Wall-clock time that ticks exactly on each second boundary.
///
/// One shared instance drives every clock so they never drift apart.
class ClockTicker extends ValueNotifier<DateTime> {
  ClockTicker() : super(DateTime.now()) {
    _schedule();
  }

  Timer? _timer;

  void _schedule() {
    final now = DateTime.now();
    final untilNext = Duration(milliseconds: 1000 - now.millisecond);
    _timer = Timer(untilNext, () {
      value = DateTime.now();
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
