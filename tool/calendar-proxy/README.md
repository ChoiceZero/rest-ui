# Calendar proxy for the web version

Browsers can't read most calendar links themselves: Google, iCloud and
Outlook don't send the CORS headers a web page needs. The Android and
desktop apps don't have this problem. The web version can fetch the links
through this small proxy instead.

Your calendar links pass through it, so run your own:

1. Install [Wrangler](https://developers.cloudflare.com/workers/wrangler/)
   and sign in to a (free) Cloudflare account: `npx wrangler login`.
2. In this folder, run `npx wrangler deploy`. It prints the worker's address,
   such as `https://rest-ui-calendar-proxy.you.workers.dev`.
3. In Rest UI on the web, open Settings → Calendar & tasks → Calendar proxy
   and paste that address.

To accept requests from your Rest UI site only, set `ALLOWED_ORIGIN` in
`wrangler.toml`. The worker only passes calendars on, so it can't be used as
an open proxy for other pages.

Any server that answers `GET <proxy>?url=<calendar link>` with the calendar
and an `Access-Control-Allow-Origin` header works too.
