import 'package:flutter_test/flutter_test.dart';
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
