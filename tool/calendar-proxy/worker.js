// Fetches calendar (.ics) links for Rest UI's web version. Browsers can't
// read most calendar servers directly (they send no CORS headers), so the
// app asks this worker instead: GET /?url=<calendar link>.
//
// Only calendars pass through, so it can't serve as an open web proxy.
// Set ALLOWED_ORIGIN (e.g. https://choicezero.github.io) to accept requests
// from that site only.
export default {
  async fetch(request, env = {}) {
    const cors = {
      'Access-Control-Allow-Origin': env.ALLOWED_ORIGIN || '*',
      'Access-Control-Allow-Methods': 'GET, OPTIONS',
      Vary: 'Origin',
    };
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
    if (request.method !== 'GET') return new Response('Only GET', { status: 405, headers: cors });

    const target = new URL(request.url).searchParams.get('url');
    if (!target || !/^https?:\/\//i.test(target)) {
      return new Response('Pass ?url=https://… (a calendar link)', { status: 400, headers: cors });
    }
    let res;
    try {
      res = await fetch(target, { headers: { Accept: 'text/calendar, */*' }, redirect: 'follow' });
    } catch {
      return new Response('Could not reach the calendar', { status: 502, headers: cors });
    }
    const body = await res.text();
    if (!res.ok) return new Response(`The calendar server answered ${res.status}`, { status: res.status, headers: cors });
    if (!body.includes('BEGIN:VCALENDAR')) return new Response('Not a calendar', { status: 422, headers: cors });
    return new Response(body, {
      headers: { ...cors, 'Content-Type': 'text/calendar; charset=utf-8', 'Cache-Control': 'private, max-age=300' },
    });
  },
};
