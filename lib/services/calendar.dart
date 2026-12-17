import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../settings/settings.dart';

/// One occurrence of an event, ready to show.
@immutable
class CalendarEvent {
  const CalendarEvent({required this.title, required this.start, required this.end, this.allDay = false, this.location});

  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? location;

  @override
  bool operator ==(Object other) =>
      other is CalendarEvent && other.title == title && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(title, start, end);

  @override
  String toString() => 'CalendarEvent($title, $start – $end)';
}

/// A to-do from a calendar feed (VTODO). Read-only: feeds can't be written.
@immutable
class FeedTask {
  const FeedTask({required this.title, this.due, this.done = false});

  final String title;
  final DateTime? due;
  final bool done;
}

/// An event as the feed describes it, with its repeat rule.
class _Master {
  _Master(this.title, this.start, this.length, this.allDay, this.location, this.rule, this.skip);

  final String title;
  final DateTime start;
  final Duration length;
  final bool allDay;
  final String? location;
  final Map<String, String>? rule;

  /// Starts not to show: EXDATEs and occurrences moved by a RECURRENCE-ID.
  final Set<DateTime> skip;

  /// Every occurrence that overlaps [from, to).
  Iterable<CalendarEvent> between(DateTime from, DateTime to) sync* {
    CalendarEvent at(DateTime s) =>
        CalendarEvent(title: title, start: s, end: s.add(length), allDay: allDay, location: location);
    bool wanted(DateTime s) => !skip.contains(s) && s.isBefore(to) && s.add(length).isAfter(from);

    final rule = this.rule;
    if (rule == null) {
      if (wanted(start) || (length == Duration.zero && !start.isBefore(from) && start.isBefore(to))) yield at(start);
      return;
    }
    final interval = int.tryParse(rule['INTERVAL'] ?? '') ?? 1;
    final count = int.tryParse(rule['COUNT'] ?? '');
    final until = rule['UNTIL'] == null ? null : _parseDate(rule['UNTIL']!, null).$1;
    const days = {'MO': 1, 'TU': 2, 'WE': 3, 'TH': 4, 'FR': 5, 'SA': 6, 'SU': 7};
    // shortcut: BYDAY is read for weekly rules only ("2MO"-style monthly days are ignored), upgrade if feeds need it.
    final byDay = rule['FREQ'] == 'WEEKLY' && rule['BYDAY'] != null
        ? ([for (final d in rule['BYDAY']!.split(',')) ?days[d.trim()]]..sort())
        : <int>[];

    DateTime shift(int n) {
      final s = start;
      return switch (rule['FREQ']) {
        'DAILY' => DateTime(s.year, s.month, s.day + n * interval, s.hour, s.minute, s.second),
        'WEEKLY' => DateTime(s.year, s.month, s.day + 7 * n * interval, s.hour, s.minute, s.second),
        'MONTHLY' => DateTime(s.year, s.month + n * interval, s.day, s.hour, s.minute, s.second),
        'YEARLY' => DateTime(s.year + n * interval, s.month, s.day, s.hour, s.minute, s.second),
        _ => n == 0 ? s : DateTime(10000),
      };
    }

    var seen = 0;
    for (var n = 0; n < 20000; n++) {
      final base = shift(n);
      // A week's earlier days can still fall in range, hence the slack.
      if (base.isAfter(to.add(const Duration(days: 7)))) return;
      final List<DateTime> starts;
      if (byDay.isEmpty) {
        // A month without that day (the 31st) has no occurrence.
        if (rule['FREQ'] == 'MONTHLY' && base.day != start.day) continue;
        starts = [base];
      } else {
        final monday = DateTime(base.year, base.month, base.day - (base.weekday - 1), base.hour, base.minute, base.second);
        starts = [
          for (final d in byDay)
            if (!DateTime(monday.year, monday.month, monday.day + d - 1, monday.hour, monday.minute, monday.second)
                .isBefore(start))
              DateTime(monday.year, monday.month, monday.day + d - 1, monday.hour, monday.minute, monday.second),
        ];
      }
      for (final s in starts) {
        if (until != null && s.isAfter(until)) return;
        if (count != null && seen >= count) return;
        seen++;
        if (wanted(s)) yield at(s);
      }
    }
  }
}

/// What one or more feeds hold.
class CalendarData {
  CalendarData._(this._masters, this.tasks);

  final List<_Master> _masters;
  final List<FeedTask> tasks;

  int get eventCount => _masters.length;

  /// Occurrences overlapping [from, to), soonest first.
  List<CalendarEvent> between(DateTime from, DateTime to) {
    final all = [for (final m in _masters) ...m.between(from, to)];
    return all..sort((a, b) => a.start.compareTo(b.start));
  }

  static CalendarData merge(Iterable<CalendarData> parts) =>
      CalendarData._([for (final p in parts) ...p._masters], [for (final p in parts) ...p.tasks]);
}

/// Parses an iCalendar (.ics) file: events, their repeats, and to-dos.
CalendarData parseIcs(String text) {
  // Long lines are folded onto the next line, which starts with a space.
  final lines = text.replaceAll('\r\n', '\n').replaceAll(RegExp(r'\n[ \t]'), '').split('\n');
  final masters = <_Master>[];
  final tasks = <FeedTask>[];
  final moved = <String, Set<DateTime>>{};
  final pending = <(String?, _Master)>[];
  Map<String, (Map<String, String>, String)>? props;
  List<DateTime>? exdates;
  String? kind;

  for (final line in lines) {
    if (line == 'BEGIN:VEVENT' || line == 'BEGIN:VTODO') {
      kind = line.substring(6);
      props = {};
      exdates = [];
      continue;
    }
    if (props == null) continue;
    if (line == 'END:$kind') {
      final p = props;
      final title = _unescape(p['SUMMARY']?.$2 ?? '').trim();
      if (kind == 'VTODO') {
        final due = p['DUE'];
        tasks.add(FeedTask(
          title: title.isEmpty ? 'Untitled' : title,
          due: due == null ? null : _parseDate(due.$2, due.$1).$1,
          done: p['STATUS']?.$2 == 'COMPLETED' || p.containsKey('COMPLETED'),
        ));
      } else if (p['DTSTART'] != null && p['STATUS']?.$2 != 'CANCELLED') {
        final (start, allDay) = _parseDate(p['DTSTART']!.$2, p['DTSTART']!.$1);
        final end = p['DTEND'] == null ? null : _parseDate(p['DTEND']!.$2, p['DTEND']!.$1).$1;
        final length = end != null
            ? end.difference(start)
            : _parseDuration(p['DURATION']?.$2) ?? (allDay ? const Duration(days: 1) : Duration.zero);
        final uid = p['UID']?.$2;
        final rid = p['RECURRENCE-ID'];
        if (rid != null && uid != null) moved.putIfAbsent(uid, () => {}).add(_parseDate(rid.$2, rid.$1).$1);
        final rule = rid == null ? _parseRule(p['RRULE']?.$2) : null;
        pending.add((
          rule == null ? null : uid,
          _Master(title.isEmpty ? 'Busy' : title, start, length, allDay, _emptyToNull(_unescape(p['LOCATION']?.$2 ?? '')),
              rule, {...exdates!}),
        ));
      }
      props = null;
      continue;
    }
    final colon = _valueColon(line);
    if (colon < 0) continue;
    final head = line.substring(0, colon).split(';');
    final name = head.first.toUpperCase();
    final params = {
      for (final p in head.skip(1))
        if (p.contains('=')) p.substring(0, p.indexOf('=')).toUpperCase(): p.substring(p.indexOf('=') + 1),
    };
    final value = line.substring(colon + 1);
    if (name == 'EXDATE') {
      exdates!.addAll([for (final v in value.split(',')) _parseDate(v, params).$1]);
    } else {
      props[name] ??= (params, value);
    }
  }
  for (final (uid, m) in pending) {
    m.skip.addAll(moved[uid] ?? const {});
    masters.add(m);
  }
  return CalendarData._(masters, tasks);
}

/// The colon between a property's name and value; colons inside quoted
/// parameters (TZID="a:b") don't count.
int _valueColon(String line) {
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '"') quoted = !quoted;
    if (c == ':' && !quoted) return i;
  }
  return -1;
}

String _unescape(String s) =>
    s.replaceAll(r'\n', '\n').replaceAll(r'\N', '\n').replaceAll(r'\,', ',').replaceAll(r'\;', ';').replaceAll(r'\\', r'\');

String? _emptyToNull(String s) => s.trim().isEmpty ? null : s.trim();

/// Parses `20261217`, `20261217T090000Z` or `20261217T090000`, returning the
/// local time and whether it's a whole day.
// shortcut: times with a TZID are read as this device's local time, upgrade with a time zone database if feeds cross zones.
(DateTime, bool) _parseDate(String v, Map<String, String>? params) {
  final s = v.trim();
  final y = int.parse(s.substring(0, 4)), mo = int.parse(s.substring(4, 6)), d = int.parse(s.substring(6, 8));
  if (s.length < 15 || params?['VALUE'] == 'DATE') return (DateTime(y, mo, d), true);
  final h = int.parse(s.substring(9, 11)), mi = int.parse(s.substring(11, 13)), se = int.parse(s.substring(13, 15));
  if (s.endsWith('Z')) return (DateTime.utc(y, mo, d, h, mi, se).toLocal(), false);
  return (DateTime(y, mo, d, h, mi, se), false);
}

Map<String, String>? _parseRule(String? v) {
  if (v == null) return null;
  return {
    for (final part in v.split(';'))
      if (part.contains('=')) part.substring(0, part.indexOf('=')).toUpperCase(): part.substring(part.indexOf('=') + 1),
  };
}

/// Parses an ISO 8601 duration such as `PT1H30M` or `P1D`.
Duration? _parseDuration(String? v) {
  final m = RegExp(r'^P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$').firstMatch(v ?? '');
  if (m == null) return null;
  int g(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
  return Duration(days: g(1) * 7 + g(2), hours: g(3), minutes: g(4), seconds: g(5));
}

/// Turns a pasted calendar link into the https URL to fetch, or `null`.
String? normalizeFeedUrl(String input) {
  final text = input.trim();
  final https = text.startsWith(RegExp('webcals?://', caseSensitive: false))
      ? text.replaceFirst(RegExp('webcals?://', caseSensitive: false), 'https://')
      : text;
  return normalizeUrl(https);
}

/// Keeps the calendar feeds in Settings synced: on start, when the list
/// changes, and every 15 minutes.
class CalendarService extends ChangeNotifier {
  CalendarService(this._settings, {http.Client? client}) : _client = client ?? http.Client() {
    _settings.addListener(_onSettings);
    _feeds = _settings.value.calendarFeeds;
    refresh();
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => refresh());
  }

  final SettingsController _settings;
  final http.Client _client;
  Timer? _timer;
  late List<String> _feeds;

  CalendarData data = CalendarData.merge(const []);

  /// Feeds that failed on the last sync, with why.
  Map<String, String> errors = const {};

  /// Events each feed held on the last sync.
  Map<String, int> counts = const {};
  DateTime? syncedAt;
  bool syncing = false;

  void _onSettings() {
    final feeds = _settings.value.calendarFeeds;
    if (listEquals(feeds, _feeds)) return;
    _feeds = feeds;
    refresh();
  }

  Future<void> refresh() async {
    final feeds = _feeds;
    if (feeds.isEmpty) {
      data = CalendarData.merge(const []);
      errors = const {};
      notifyListeners();
      return;
    }
    syncing = true;
    notifyListeners();
    final errs = <String, String>{};
    final found = <String, int>{};
    final parts = await Future.wait([
      for (final url in feeds)
        _client.get(Uri.parse(url)).timeout(const Duration(seconds: 20)).then((res) {
          if (res.statusCode != 200) throw 'The server answered ${res.statusCode}';
          if (!res.body.contains('BEGIN:VCALENDAR')) throw 'Not a calendar link';
          final data = parseIcs(res.body);
          found[url] = data.eventCount;
          return data;
        }).catchError((Object e) {
          errs[url] = e is String ? e : 'Could not reach it';
          return CalendarData.merge(const []);
        }),
    ]);
    // The list changed while syncing: the newer refresh wins.
    if (!identical(feeds, _feeds)) return;
    data = CalendarData.merge(parts);
    errors = errs;
    counts = found;
    syncedAt = DateTime.now();
    syncing = false;
    notifyListeners();
  }

  /// Events from now (or earlier today) over the next [days] days.
  List<CalendarEvent> upcoming(DateTime now, {int days = 7}) {
    final today = DateTime(now.year, now.month, now.day);
    return data.between(today, today.add(Duration(days: days))).where((e) => !e.end.isBefore(now)).toList();
  }

  @override
  void dispose() {
    _settings.removeListener(_onSettings);
    _timer?.cancel();
    _client.close();
    super.dispose();
  }
}
