import 'dart:async';

import 'package:flutter/foundation.dart';

import '../settings/settings.dart';
import 'audio.dart';

/// A pausable countdown measured against the wall clock, so it stays exact
/// even when timers are throttled (background tabs, dozing devices).
class _Countdown {
  Duration total = Duration.zero;
  Duration _remainingWhenPaused = Duration.zero;
  DateTime? _endsAt;

  bool get running => _endsAt != null;

  Duration remaining([DateTime? now]) {
    final end = _endsAt;
    if (end == null) return _remainingWhenPaused;
    final r = end.difference(now ?? DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  double progress([DateTime? now]) => total.inMilliseconds == 0
      ? 0
      : 1 - remaining(now).inMilliseconds / total.inMilliseconds;

  void reset(Duration d) {
    total = d;
    _remainingWhenPaused = d;
    _endsAt = null;
  }

  void start() {
    if (running || _remainingWhenPaused <= Duration.zero) return;
    _endsAt = DateTime.now().add(_remainingWhenPaused);
  }

  void pause() {
    if (!running) return;
    _remainingWhenPaused = remaining();
    _endsAt = null;
  }

  void add(Duration d) {
    total += d;
    if (running) {
      _endsAt = _endsAt!.add(d);
    } else {
      _remainingWhenPaused += d;
    }
  }
}

enum TimerStatus { ready, running, paused, done }

/// Kitchen-style countdown timer.
class CountdownService extends ChangeNotifier {
  CountdownService(this._settings, this._chime) {
    _c.reset(Duration(minutes: _settings.value.timerMinutes));
  }

  final SettingsController _settings;
  final Chime _chime;
  final _c = _Countdown();
  Timer? _watch;
  TimerStatus status = TimerStatus.ready;

  Duration get total => _c.total;
  Duration remaining([DateTime? now]) => _c.remaining(now);
  double progress([DateTime? now]) => _c.progress(now);
  bool get running => status == TimerStatus.running;

  void setMinutes(int minutes) {
    minutes = minutes.clamp(1, 180);
    _settings.update((s) => s.copyWith(timerMinutes: minutes));
    _chime.stop();
    _watch?.cancel();
    _c.reset(Duration(minutes: minutes));
    status = TimerStatus.ready;
    notifyListeners();
  }

  void start() {
    if (status == TimerStatus.done) _c.reset(_c.total);
    _c.start();
    status = TimerStatus.running;
    _watch?.cancel();
    _watch = Timer.periodic(const Duration(milliseconds: 250), (_) => _check());
    notifyListeners();
  }

  void pause() {
    _c.pause();
    _watch?.cancel();
    status = TimerStatus.paused;
    notifyListeners();
  }

  void addMinute() {
    _c.add(const Duration(minutes: 1));
    if (status == TimerStatus.done) {
      _chime.stop();
      start();
    }
    notifyListeners();
  }

  void reset() => setMinutes(_settings.value.timerMinutes);

  void _check() {
    if (_c.remaining() > Duration.zero) return;
    _watch?.cancel();
    _c.pause();
    status = TimerStatus.done;
    _chime.ring(times: 5);
    notifyListeners();
  }

  /// Silences the alarm and resets.
  void dismiss() {
    _chime.stop();
    reset();
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }
}

/// Stopwatch with laps.
class StopwatchService extends ChangeNotifier {
  final _sw = Stopwatch();
  final List<Duration> laps = [];

  Duration get elapsed => _sw.elapsed;
  bool get running => _sw.isRunning;
  bool get started => _sw.elapsedTicks > 0;

  void toggle() {
    running ? _sw.stop() : _sw.start();
    notifyListeners();
  }

  void lap() {
    if (!running) return;
    laps.insert(0, _sw.elapsed);
    notifyListeners();
  }

  void reset() {
    _sw
      ..stop()
      ..reset();
    laps.clear();
    notifyListeners();
  }
}

enum PomodoroPhase { focus, shortBreak, longBreak }

extension PomodoroPhaseX on PomodoroPhase {
  String get label => switch (this) {
        PomodoroPhase.focus => 'Focus',
        PomodoroPhase.shortBreak => 'Short break',
        PomodoroPhase.longBreak => 'Long break',
      };
}

/// Focus / break cycles.
class PomodoroService extends ChangeNotifier {
  PomodoroService(this._settings, this._chime) {
    _c.reset(_lengthOf(phase));
    _settings.addListener(_onSettings);
  }

  final SettingsController _settings;
  final Chime _chime;
  final _c = _Countdown();
  Timer? _watch;

  PomodoroPhase phase = PomodoroPhase.focus;

  /// Focus sessions finished in the current cycle.
  int completed = 0;
  int _lastFocus = 0, _lastShort = 0, _lastLong = 0;

  bool get running => _c.running;
  bool get started => running || _c.remaining() != _c.total;
  int get rounds => _settings.value.pomodoroRounds;
  Duration remaining([DateTime? now]) => _c.remaining(now);
  double progress([DateTime? now]) => _c.progress(now);

  Duration _lengthOf(PomodoroPhase p) {
    final s = _settings.value;
    _lastFocus = s.pomodoroFocus;
    _lastShort = s.pomodoroShort;
    _lastLong = s.pomodoroLong;
    return Duration(
      minutes: switch (p) {
        PomodoroPhase.focus => s.pomodoroFocus,
        PomodoroPhase.shortBreak => s.pomodoroShort,
        PomodoroPhase.longBreak => s.pomodoroLong,
      },
    );
  }

  void _onSettings() {
    final s = _settings.value;
    final changed = s.pomodoroFocus != _lastFocus || s.pomodoroShort != _lastShort || s.pomodoroLong != _lastLong;
    // Apply new lengths right away unless a session is under way.
    if (changed && !started) {
      _c.reset(_lengthOf(phase));
      notifyListeners();
    }
  }

  void toggle() {
    if (running) {
      _c.pause();
      _watch?.cancel();
    } else {
      _chime.stop();
      _c.start();
      _watch?.cancel();
      _watch = Timer.periodic(const Duration(milliseconds: 250), (_) => _check());
    }
    notifyListeners();
  }

  void _check() {
    if (_c.remaining() > Duration.zero) return;
    _chime.ring(times: 2);
    _advance(autoStart: _settings.value.pomodoroAutoStart);
  }

  /// Moves to the next phase.
  void skip() {
    _chime.stop();
    _advance(autoStart: running);
  }

  void _advance({required bool autoStart}) {
    _watch?.cancel();
    if (phase == PomodoroPhase.focus) {
      completed++;
      phase = completed >= rounds ? PomodoroPhase.longBreak : PomodoroPhase.shortBreak;
    } else {
      if (phase == PomodoroPhase.longBreak) completed = 0;
      phase = PomodoroPhase.focus;
    }
    _c.reset(_lengthOf(phase));
    if (autoStart) {
      _c.start();
      _watch = Timer.periodic(const Duration(milliseconds: 250), (_) => _check());
    }
    notifyListeners();
  }

  void reset() {
    _watch?.cancel();
    _chime.stop();
    phase = PomodoroPhase.focus;
    completed = 0;
    _c.reset(_lengthOf(phase));
    notifyListeners();
  }

  @override
  void dispose() {
    _watch?.cancel();
    _settings.removeListener(_onSettings);
    super.dispose();
  }
}
