import 'dart:async';
import 'dart:math' as math;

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

/// A wall-clock time as a feed writes it, turned into this device's time.
typedef _ToLocal = DateTime Function(DateTime wall);

DateTime _floating(DateTime wall) => wall;
DateTime _utc(DateTime w) => DateTime.utc(w.year, w.month, w.day, w.hour, w.minute, w.second).toLocal();

/// An event as the feed describes it, with its repeat rule.
class _Master {
  _Master(this.title, this.start, this.length, this.allDay, this.location, this.rule, this.zone, this.until, this.skip);

  final String title;

  /// DTSTART in the event's own zone; [zone] turns it into local time.
  final DateTime start;
  final Duration length;
  final bool allDay;
  final String? location;
  final Map<String, String>? rule;
  final _ToLocal zone;

  /// The rule's UNTIL, in local time.
  final DateTime? until;

  /// Local starts not to show: EXDATEs and occurrences moved by a RECURRENCE-ID.
  final Set<DateTime> skip;

  /// Every occurrence that overlaps [from, to).
  Iterable<CalendarEvent> between(DateTime from, DateTime to) sync* {
    final rule = this.rule;
    // Zones are at most a day apart, so a day's slack covers the wall clock.
    final walls = rule == null ? [start] : expandRule(start, rule, to.add(const Duration(days: 1)));
    for (final wall in walls) {
      final s = zone(wall);
      if (until != null && s.isAfter(until!)) return;
      if (skip.contains(s)) continue;
      final e = allDay ? zone(wall.add(length)) : s.add(length);
      final overlaps = length == Duration.zero ? !s.isBefore(from) && s.isBefore(to) : s.isBefore(to) && e.isAfter(from);
      if (overlaps) yield CalendarEvent(title: title, start: s, end: e, allDay: allDay, location: location);
    }
  }
}

const _weekdays = {'MO': 1, 'TU': 2, 'WE': 3, 'TH': 4, 'FR': 5, 'SA': 6, 'SU': 7};

/// BYDAY entries such as `MO`, `2TU` or `-1FR`: (position or null, weekday).
List<(int?, int)> _byDay(String? v) => [
      for (final part in (v ?? '').split(','))
        if (RegExp(r'^([+-]?\d{1,2})?(MO|TU|WE|TH|FR|SA|SU)$').firstMatch(part.trim().toUpperCase()) case final m?)
          (m.group(1) == null ? null : int.parse(m.group(1)!), _weekdays[m.group(2)]!),
    ];

List<int> _ints(String? v) => [for (final p in (v ?? '').split(',')) ?int.tryParse(p.trim())];

/// Days from [first] to [last] (inclusive) that match [byDay]: every such
/// weekday, or only the nth (counting from the end when negative).
List<DateTime> _matchDays(DateTime first, DateTime last, List<(int?, int)> byDay) {
  final out = <DateTime>{};
  for (final (pos, wd) in byDay) {
    final all = [
      for (var d = first; !d.isAfter(last); d = DateTime(d.year, d.month, d.day + 1))
        if (d.weekday == wd) d,
    ];
    if (pos == null) {
      out.addAll(all);
    } else {
      final i = pos > 0 ? pos - 1 : all.length + pos;
      if (i >= 0 && i < all.length) out.add(all[i]);
    }
  }
  return out.toList()..sort();
}

/// The starts an RRULE gives, in [start]'s wall clock, up to [to]: daily,
/// weekly, monthly and yearly, with INTERVAL, COUNT, UNTIL-free BYDAY
/// (positions too), BYMONTHDAY, BYMONTH and BYSETPOS.
List<DateTime> expandRule(DateTime start, Map<String, String> rule, DateTime to) {
  final freq = rule['FREQ'];
  final interval = math.max(1, int.tryParse(rule['INTERVAL'] ?? '') ?? 1);
  final count = int.tryParse(rule['COUNT'] ?? '');
  final until = rule['UNTIL'] == null ? null : _parseDate(rule['UNTIL']!, null).$1;
  final byDay = _byDay(rule['BYDAY']);
  final byMonthDay = _ints(rule['BYMONTHDAY']);
  final byMonth = _ints(rule['BYMONTH']);
  final bySetPos = _ints(rule['BYSETPOS']);
  DateTime at(DateTime d) => DateTime(d.year, d.month, d.day, start.hour, start.minute, start.second);
  bool monthDayOk(DateTime d) {
    if (byMonthDay.isEmpty) return true;
    final len = DateTime(d.year, d.month + 1, 0).day;
    return byMonthDay.any((n) => n > 0 ? d.day == n : d.day == len + n + 1);
  }

  /// The candidate days of the [n]th period after the start's.
  List<DateTime> period(int n) {
    switch (freq) {
      case 'DAILY':
        final d = DateTime(start.year, start.month, start.day + n * interval);
        final ok = (byMonth.isEmpty || byMonth.contains(d.month)) &&
            (byDay.isEmpty || byDay.any((b) => b.$2 == d.weekday)) &&
            monthDayOk(d);
        return ok ? [d] : [];
      case 'WEEKLY':
        final monday = DateTime(start.year, start.month, start.day - (start.weekday - 1) + 7 * n * interval);
        final days = byDay.isEmpty ? [start.weekday] : [for (final b in byDay) b.$2];
        return [
          for (final wd in days.toSet().toList()..sort())
            if (DateTime(monday.year, monday.month, monday.day + wd - 1) case final d
                when byMonth.isEmpty || byMonth.contains(d.month))
              d,
        ];
      case 'MONTHLY':
        final first = DateTime(start.year, start.month + n * interval);
        if (byMonth.isNotEmpty && !byMonth.contains(first.month)) return [];
        return _monthDays(first, byDay, byMonthDay, start.day);
      case 'YEARLY':
        final year = start.year + n * interval;
        if (byDay.isNotEmpty && byMonth.isEmpty && byMonthDay.isEmpty) {
          // "The 20th Monday of the year".
          return _matchDays(DateTime(year), DateTime(year, 12, 31), byDay);
        }
        final months = byMonth.isEmpty ? [start.month] : (byMonth..sort());
        return [for (final m in months) ..._monthDays(DateTime(year, m), byDay, byMonthDay, start.day)];
      default:
        return n == 0 ? [DateTime(start.year, start.month, start.day)] : [];
    }
  }

  final out = <DateTime>[];
  var seen = 0;
  for (var n = 0; n < 5000; n++) {
    var days = period(n);
    if (bySetPos.isNotEmpty && days.isNotEmpty) {
      days = [
        for (final p in bySetPos)
          if ((p > 0 ? p - 1 : days.length + p) case final i when i >= 0 && i < days.length) days[i],
      ]..sort();
    }
    for (final d in days) {
      final s = at(d);
      if (s.isBefore(start)) continue;
      if (until != null && s.isAfter(until)) return out;
      if (count != null && seen >= count) return out;
      if (s.isAfter(to)) return out;
      seen++;
      out.add(s);
    }
    if (freq == null || !['DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY'].contains(freq)) return out;
    // A period past [to] can't add anything more.
    if (DateTime(start.year, start.month, start.day + n * interval).isAfter(to) && freq == 'DAILY') return out;
    if (DateTime(start.year, start.month, start.day + 7 * n * interval).isAfter(to.add(const Duration(days: 7))) &&
        freq == 'WEEKLY') {
      return out;
    }
    if (DateTime(start.year, start.month + n * interval).isAfter(to) && freq == 'MONTHLY') return out;
    if (start.year + n * interval > to.year && freq == 'YEARLY') return out;
  }
  return out;
}

/// The days of [first]'s month a monthly rule picks: by BYMONTHDAY, then
/// BYDAY (positions within the month), else the [day] of the start (none
/// in months without it).
List<DateTime> _monthDays(DateTime first, List<(int?, int)> byDay, List<int> byMonthDay, int day) {
  final last = DateTime(first.year, first.month + 1, 0);
  if (byMonthDay.isNotEmpty) {
    final days = [
      for (final n in byMonthDay)
        if ((n > 0 ? n : last.day + n + 1) case final d when d >= 1 && d <= last.day) DateTime(first.year, first.month, d),
    ];
    return (byDay.isEmpty ? days : days.where((d) => byDay.any((b) => b.$2 == d.weekday)).toList())..sort();
  }
  if (byDay.isNotEmpty) return _matchDays(first, last, byDay);
  return day >= 1 && day <= last.day ? [DateTime(first.year, first.month, day)] : [];
}

/// A VTIMEZONE: when its standard and daylight offsets start.
class _Zone {
  _Zone(this.observances);

  /// (onset in the zone's old wall clock, rule, offset from, offset to).
  final List<(DateTime, Map<String, String>?, Duration, Duration)> observances;

  /// The offset from UTC in force at [wall] in this zone.
  Duration offsetAt(DateTime wall) {
    DateTime? best;
    Duration? offset;
    for (final (onset, rule, _, to) in observances) {
      final starts = rule == null ? [onset] : expandRule(onset, rule, wall);
      final last = starts.lastWhere((s) => !s.isAfter(wall), orElse: () => DateTime(-9999));
      if (last.year != -9999 && (best == null || last.isAfter(best))) {
        best = last;
        offset = to;
      }
    }
    // Before the first change: the offset the earliest one changed from.
    return offset ?? (observances.toList()..sort((a, b) => a.$1.compareTo(b.$1))).first.$3;
  }

  DateTime toLocal(DateTime w) =>
      DateTime.utc(w.year, w.month, w.day, w.hour, w.minute, w.second).subtract(offsetAt(w)).toLocal();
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

/// One BEGIN…END block's properties: name to (parameters, value), with
/// repeated ones (EXDATE) kept in order.
class _Block {
  _Block(this.kind);

  final String kind;
  final props = <String, List<(Map<String, String>, String)>>{};
  final children = <_Block>[];

  (Map<String, String>, String)? operator [](String name) => props[name]?.first;
}

/// Parses an iCalendar (.ics) file: events, their repeats, their time
/// zones, and to-dos.
CalendarData parseIcs(String text) {
  // Long lines are folded onto the next line, which starts with a space.
  final lines = text.replaceAll('\r\n', '\n').replaceAll(RegExp(r'\n[ \t]'), '').split('\n');
  final root = _Block('ROOT');
  final stack = [root];
  for (final line in lines) {
    final colon = _valueColon(line);
    if (colon < 0) continue;
    final head = line.substring(0, colon).split(';');
    final name = head.first.toUpperCase();
    final value = line.substring(colon + 1).trim();
    if (name == 'BEGIN') {
      final b = _Block(value.toUpperCase());
      stack.last.children.add(b);
      stack.add(b);
    } else if (name == 'END') {
      if (stack.length > 1) stack.removeLast();
    } else {
      final params = {
        for (final p in head.skip(1))
          if (p.contains('=')) p.substring(0, p.indexOf('=')).toUpperCase(): p.substring(p.indexOf('=') + 1).replaceAll('"', ''),
      };
      stack.last.props.putIfAbsent(name, () => []).add((params, value));
    }
  }
  final blocks = [for (final c in root.children) ...(c.kind == 'VCALENDAR' ? c.children : [c])];

  final zones = <String, _Zone>{};
  for (final z in blocks.where((b) => b.kind == 'VTIMEZONE')) {
    final id = z['TZID']?.$2;
    final obs = [
      for (final o in z.children)
        if (o['DTSTART'] != null && o['TZOFFSETTO'] != null)
          (
            _parseDate(o['DTSTART']!.$2, null).$1,
            _parseRule(o['RRULE']?.$2),
            _parseOffset(o['TZOFFSETFROM']?.$2 ?? o['TZOFFSETTO']!.$2),
            _parseOffset(o['TZOFFSETTO']!.$2),
          ),
    ];
    if (id != null && obs.isNotEmpty) zones[id] = _Zone(obs);
  }

  /// A date property: its wall-clock time, whether it's a whole day, and
  /// how to turn it into local time.
  (DateTime, bool, _ToLocal) date((Map<String, String>, String) p) {
    final (wall, allDay) = _parseDate(p.$2, p.$1);
    if (allDay) return (wall, true, _floating);
    if (p.$2.trim().endsWith('Z')) return (wall, false, _utc);
    final zone = zones[p.$1['TZID']];
    // shortcut: a TZID with no VTIMEZONE in the file is read as local time, upgrade with a zone database if feeds skip VTIMEZONE.
    return (wall, false, zone == null ? _floating : zone.toLocal);
  }

  final tasks = <FeedTask>[];
  final moved = <String, Set<DateTime>>{};
  final pending = <(String?, _Master)>[];
  for (final b in blocks) {
    final title = _unescape(b['SUMMARY']?.$2 ?? '').trim();
    if (b.kind == 'VTODO') {
      final due = b['DUE'];
      DateTime? dueAt;
      if (due != null) {
        final (wall, _, zone) = date(due);
        dueAt = zone(wall);
      }
      tasks.add(FeedTask(
        title: title.isEmpty ? 'Untitled' : title,
        due: dueAt,
        done: b['STATUS']?.$2 == 'COMPLETED' || b['COMPLETED'] != null,
      ));
      continue;
    }
    if (b.kind != 'VEVENT' || b['DTSTART'] == null || b['STATUS']?.$2 == 'CANCELLED') continue;
    final (start, allDay, zone) = date(b['DTSTART']!);
    Duration length;
    if (b['DTEND'] != null) {
      final (end, _, endZone) = date(b['DTEND']!);
      // Measured in the start's wall clock, so a repeat keeps its length across DST.
      length = allDay ? end.difference(start) : endZone(end).difference(zone(start));
    } else {
      length = _parseDuration(b['DURATION']?.$2) ?? (allDay ? const Duration(days: 1) : Duration.zero);
    }
    final uid = b['UID']?.$2;
    final rid = b['RECURRENCE-ID'];
    if (rid != null && uid != null) {
      final (wall, _, z) = date(rid);
      moved.putIfAbsent(uid, () => {}).add(z(wall));
    }
    final rule = rid == null ? _parseRule(b['RRULE']?.$2) : null;
    DateTime? until;
    if (rule?['UNTIL'] case final u?) {
      final (wall, isDate, z) = date(({}, u));
      until = isDate ? DateTime(wall.year, wall.month, wall.day, 23, 59, 59) : z(wall);
    }
    final skip = <DateTime>{
      for (final ex in b.props['EXDATE'] ?? const <(Map<String, String>, String)>[])
        for (final v in ex.$2.split(','))
          if (date((ex.$1, v)) case (final wall, final isDate, final z))
            isDate ? DateTime(wall.year, wall.month, wall.day, start.hour, start.minute, start.second) : z(wall),
    };
    pending.add((
      rule == null ? null : uid,
      _Master(title.isEmpty ? 'Busy' : title, start, length, allDay, _emptyToNull(_unescape(b['LOCATION']?.$2 ?? '')),
          rule, zone, until, skip),
    ));
  }
  final masters = <_Master>[];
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

/// Parses `20261217`, `20261217T090000Z` or `20261217T090000` as written,
/// with no zone applied, and whether it's a whole day.
(DateTime, bool) _parseDate(String v, Map<String, String>? params) {
  final s = v.trim();
  final y = int.parse(s.substring(0, 4)), mo = int.parse(s.substring(4, 6)), d = int.parse(s.substring(6, 8));
  if (s.length < 15 || params?['VALUE'] == 'DATE') return (DateTime(y, mo, d), true);
  final h = int.parse(s.substring(9, 11)), mi = int.parse(s.substring(11, 13)), se = int.parse(s.substring(13, 15));
  return (DateTime(y, mo, d, h, mi, se), false);
}

/// Parses a UTC offset such as `+0100` or `-0530`.
Duration _parseOffset(String v) {
  final m = RegExp(r'^([+-])(\d{2})(\d{2})(\d{2})?$').firstMatch(v.trim());
  if (m == null) return Duration.zero;
  final d = Duration(hours: int.parse(m.group(2)!), minutes: int.parse(m.group(3)!), seconds: int.parse(m.group(4) ?? '0'));
  return m.group(1) == '-' ? -d : d;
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

/// The address that asks the proxy at [proxy] for the feed at [url].
Uri calendarProxyUri(String proxy, String url) {
  final base = Uri.parse(proxy);
  return base.replace(queryParameters: {...base.queryParameters, 'url': url});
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
  CalendarService(this._settings, {http.Client? client, bool? web})
      : _client = client ?? http.Client(),
        web = web ?? kIsWeb {
    _settings.addListener(_onSettings);
    _feeds = _settings.value.calendarFeeds;
    _proxy = _settings.value.calendarProxy;
    refresh();
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => refresh());
  }

  final SettingsController _settings;
  final http.Client _client;
  Timer? _timer;
  late List<String> _feeds;
  String? _proxy;

  /// Running in a browser, where most calendar servers refuse direct reads
  /// (CORS) and a proxy has to fetch them.
  final bool web;

  CalendarData data = CalendarData.merge(const []);

  /// Feeds that failed on the last sync, with why.
  Map<String, String> errors = const {};

  /// Events each feed held on the last sync.
  Map<String, int> counts = const {};
  DateTime? syncedAt;
  bool syncing = false;

  void _onSettings() {
    final feeds = _settings.value.calendarFeeds;
    final proxy = _settings.value.calendarProxy;
    if (listEquals(feeds, _feeds) && proxy == _proxy) return;
    _feeds = feeds;
    _proxy = proxy;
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
        _download(url, _proxy).then((body) {
          if (!body.contains('BEGIN:VCALENDAR')) throw 'Not a calendar link';
          final data = parseIcs(body);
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

  /// The feed at [url]; in a browser, through [proxy] when the server
  /// refuses the browser.
  Future<String> _download(String url, String? proxy) async {
    Future<String> get(Uri uri) async {
      final res = await _client.get(uri).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) throw 'The server answered ${res.statusCode}';
      return res.body;
    }

    try {
      return await get(Uri.parse(url));
    } on String {
      rethrow;
    } catch (_) {
      if (!web) throw 'Could not reach it';
      if (proxy == null) throw 'Your browser can’t read this link. Add a calendar proxy below';
      return get(calendarProxyUri(proxy, url));
    }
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
