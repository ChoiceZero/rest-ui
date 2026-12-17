import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rest_ui/services/calendar.dart';
import 'package:rest_ui/settings/settings.dart';

String _ics(List<String> body) => ['BEGIN:VCALENDAR', ...body, 'END:VCALENDAR'].join('\r\n');

void main() {
  test('reads timed, all-day and folded events', () {
    final data = parseIcs(_ics([
      'BEGIN:VEVENT',
      'SUMMARY:Team sync\\, weekly',
      ' and long',
      'DTSTART;TZID="Europe/Madrid":20261217T100000',
      'DTEND;TZID="Europe/Madrid":20261217T103000',
      'LOCATION:Room 4',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'SUMMARY:Holiday',
      'DTSTART;VALUE=DATE:20261218',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'SUMMARY:Called off',
      'STATUS:CANCELLED',
      'DTSTART:20261217T120000',
      'END:VEVENT',
    ]));
    final events = data.between(DateTime(2026, 12, 17), DateTime(2026, 12, 19));
    expect(events, [
      CalendarEvent(title: 'Team sync, weeklyand long', start: DateTime(2026, 12, 17, 10), end: DateTime(2026, 12, 17, 10, 30)),
      CalendarEvent(title: 'Holiday', start: DateTime(2026, 12, 18), end: DateTime(2026, 12, 19), allDay: true),
    ]);
    expect(events.first.location, 'Room 4');
    expect(events.last.allDay, isTrue);
  });

  test('UTC times become local', () {
    final data = parseIcs(_ics(['BEGIN:VEVENT', 'SUMMARY:Call', 'DTSTART:20261217T090000Z', 'DURATION:PT45M', 'END:VEVENT']));
    final e = data.between(DateTime(2026, 12, 16), DateTime(2026, 12, 19)).single;
    expect(e.start, DateTime.utc(2026, 12, 17, 9).toLocal());
    expect(e.end.difference(e.start), const Duration(minutes: 45));
  });

  test('weekly repeats on given days, skipping exceptions and moved ones', () {
    final data = parseIcs(_ics([
      'BEGIN:VEVENT',
      'UID:standup',
      'SUMMARY:Standup',
      'DTSTART:20261130T090000', // a Monday
      'DTEND:20261130T091500',
      'RRULE:FREQ=WEEKLY;BYDAY=MO,WE;UNTIL=20261231T000000Z',
      'EXDATE:20261209T090000',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'UID:standup',
      'RECURRENCE-ID:20261214T090000',
      'SUMMARY:Standup (late)',
      'DTSTART:20261214T110000',
      'DTEND:20261214T111500',
      'END:VEVENT',
    ]));
    final starts = [for (final e in data.between(DateTime(2026, 12, 1), DateTime(2026, 12, 17))) (e.title, e.start)];
    expect(starts, [
      ('Standup', DateTime(2026, 12, 2, 9)),
      ('Standup', DateTime(2026, 12, 7, 9)),
      ('Standup (late)', DateTime(2026, 12, 14, 11)),
      ('Standup', DateTime(2026, 12, 16, 9)),
    ]);
    // UNTIL ends it.
    expect(data.between(DateTime(2027, 1, 1), DateTime(2027, 2, 1)), isEmpty);
  });

  test('daily, monthly and counted repeats', () {
    final data = parseIcs(_ics([
      'BEGIN:VEVENT',
      'SUMMARY:Pills',
      'DTSTART:20261201T080000',
      'RRULE:FREQ=DAILY;INTERVAL=2;COUNT=3',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'SUMMARY:Rent',
      'DTSTART;VALUE=DATE:20260131',
      'RRULE:FREQ=MONTHLY',
      'END:VEVENT',
    ]));
    final dec = data.between(DateTime(2026, 12, 1), DateTime(2027, 1, 1));
    expect([for (final e in dec.where((e) => e.title == 'Pills')) e.start.day], [1, 3, 5]);
    // Months without a 31st are skipped.
    expect([for (final e in dec.where((e) => e.title == 'Rent')) e.start], [DateTime(2026, 12, 31)]);
    expect(data.between(DateTime(2026, 11, 1), DateTime(2026, 12, 1)).where((e) => e.title == 'Rent'), isEmpty);
  });

  test('to-dos come with their due date and state', () {
    final data = parseIcs(_ics([
      'BEGIN:VTODO',
      'SUMMARY:Send the invoice',
      'DUE;VALUE=DATE:20261220',
      'END:VTODO',
      'BEGIN:VTODO',
      'SUMMARY:Old',
      'STATUS:COMPLETED',
      'END:VTODO',
    ]));
    expect(data.tasks.first.title, 'Send the invoice');
    expect(data.tasks.first.due, DateTime(2026, 12, 20));
    expect(data.tasks.last.done, isTrue);
  });

  test('times in a feed time zone follow its daylight saving', () {
    final data = parseIcs(_ics([
      ..._newYork,
      'BEGIN:VEVENT',
      'SUMMARY:NY standup',
      'DTSTART;TZID=America/New_York:20260302T090000',
      'DTEND;TZID=America/New_York:20260302T093000',
      'RRULE:FREQ=WEEKLY',
      'END:VEVENT',
    ]));
    final events = data.between(DateTime(2026, 2, 27), DateTime(2026, 3, 20));
    // 9:00 in New York is 14:00 UTC before 8 March, 13:00 UTC after.
    expect([for (final e in events) e.start], [
      DateTime.utc(2026, 3, 2, 14).toLocal(),
      DateTime.utc(2026, 3, 9, 13).toLocal(),
      DateTime.utc(2026, 3, 16, 13).toLocal(),
    ]);
    expect(events.first.end.difference(events.first.start), const Duration(minutes: 30));
  });

  test('monthly and yearly rules by weekday position, month day and set position', () {
    final from = DateTime(2026, 1, 1), to = DateTime(2026, 7, 1);
    // The second Monday.
    expect(_starts(['DTSTART:20260112T100000', 'RRULE:FREQ=MONTHLY;BYDAY=2MO;COUNT=3'], from, to),
        [DateTime(2026, 1, 12, 10), DateTime(2026, 2, 9, 10), DateTime(2026, 3, 9, 10)]);
    // The last Friday.
    expect(_starts(['DTSTART:20260130T170000', 'RRULE:FREQ=MONTHLY;BYDAY=-1FR'], from, DateTime(2026, 4, 1)),
        [DateTime(2026, 1, 30, 17), DateTime(2026, 2, 27, 17), DateTime(2026, 3, 27, 17)]);
    // The last day of the month.
    expect(_starts(['DTSTART;VALUE=DATE:20260131', 'RRULE:FREQ=MONTHLY;BYMONTHDAY=-1'], from, DateTime(2026, 4, 1)),
        [DateTime(2026, 1, 31), DateTime(2026, 2, 28), DateTime(2026, 3, 31)]);
    // The last weekday of the month.
    expect(
        _starts(['DTSTART:20260130T090000', 'RRULE:FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1'], from,
            DateTime(2026, 6, 1)),
        [DateTime(2026, 1, 30, 9), DateTime(2026, 2, 27, 9), DateTime(2026, 3, 31, 9), DateTime(2026, 4, 30, 9),
          DateTime(2026, 5, 29, 9)]);
    // Twice a year, and Thanksgiving.
    expect(_starts(['DTSTART;VALUE=DATE:20260115', 'RRULE:FREQ=YEARLY;BYMONTH=1,6'], from, DateTime(2027, 1, 1)),
        [DateTime(2026, 1, 15), DateTime(2026, 6, 15)]);
    expect(_starts(['DTSTART;VALUE=DATE:20261126', 'RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=4TH'], DateTime(2027, 1, 1),
        DateTime(2028, 1, 1)), [DateTime(2027, 11, 25)]);
  });

  test('in a browser, links the server refuses go through the proxy', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsController.load();
    const feed = 'https://calendar.example.com/basic.ics';
    settings.update((s) => s.copyWith(calendarFeeds: [feed]));
    final asked = <Uri>[];
    final client = MockClient((req) async {
      asked.add(req.url);
      // What a CORS refusal looks like to the app.
      if (req.url.host == 'calendar.example.com') throw http.ClientException('XMLHttpRequest error');
      return http.Response(_ics(['BEGIN:VEVENT', 'SUMMARY:Via proxy', 'DTSTART:20261217T100000', 'END:VEVENT']), 200);
    });
    final calendar = CalendarService(settings, client: client, web: true);
    await calendar.refresh();
    expect(calendar.errors[feed], contains('calendar proxy'));

    settings.update((s) => s.copyWith(calendarProxy: () => 'https://proxy.example.dev/'));
    await calendar.refresh();
    expect(calendar.errors, isEmpty);
    expect(calendar.counts[feed], 1);
    expect(asked.last, Uri.parse('https://proxy.example.dev/?url=${Uri.encodeQueryComponent(feed)}'));
    calendar.dispose();
  });

  test('calendar links: webcal becomes https, junk is refused', () {
    expect(normalizeFeedUrl('webcal://p01.icloud.com/x.ics'), 'https://p01.icloud.com/x.ics');
    expect(normalizeFeedUrl('https://calendar.google.com/a/basic.ics'), 'https://calendar.google.com/a/basic.ics');
    expect(normalizeFeedUrl('not a link'), isNull);
  });

  test('tasks and calendar links survive a JSON round trip', () {
    const s = Settings(
      tasks: [TaskItem(title: 'A'), TaskItem(title: 'B', done: true)],
      calendarFeeds: ['https://example.com/a.ics'],
    );
    final back = Settings.fromJson(s.toJson());
    expect(back.tasks, s.tasks);
    expect(back.calendarFeeds, s.calendarFeeds);
    expect(Settings.fromJson({'tasks': ['junk', {'title': 'Ok'}]}).tasks, const [TaskItem(title: 'Ok')]);
  });
}

const _newYork = [
  'BEGIN:VTIMEZONE',
  'TZID:America/New_York',
  'BEGIN:DAYLIGHT',
  'TZOFFSETFROM:-0500',
  'TZOFFSETTO:-0400',
  'DTSTART:19700308T020000',
  'RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=2SU',
  'END:DAYLIGHT',
  'BEGIN:STANDARD',
  'TZOFFSETFROM:-0400',
  'TZOFFSETTO:-0500',
  'DTSTART:19701101T020000',
  'RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU',
  'END:STANDARD',
  'END:VTIMEZONE',
];

List<DateTime> _starts(List<String> event, DateTime from, DateTime to) =>
    [for (final e in parseIcs(_ics(['BEGIN:VEVENT', ...event, 'END:VEVENT'])).between(from, to)) e.start];
