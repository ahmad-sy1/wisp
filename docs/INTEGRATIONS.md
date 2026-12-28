# Integrations

Golden rule: **check the official documentation when you build or change an integration.** The formats below describe how wisp uses them today, not a guarantee from the other side.

| Integration | Status | Needs |
|---|---|---|
| Claude Code | ✓ live | hooks, installed from Settings |
| Gmail | ✓ live | address + Google app password |
| Now Playing | ✓ live | nothing |
| Live spectrum | ✓ live | one-time *System Audio Recording* permission |
| GitHub | planned | sign in with GitHub |
| WHOOP | ✓ live | your own WHOOP developer app, then sign in with WHOOP |
| Docker | ✓ live | nothing: the engine's Unix socket on this Mac |
| Vercel | ✓ live | a personal token |
| Stripe | ✓ live | a restricted key with Read on Charges |
| Resend | ✓ live | an API key with Full access (read-only use) |
| Cal.com | ✓ live | an API key (read-only use) |
| Notion (internal integration) | ✓ live | an internal integration secret; OAuth later |
| Agenda | ✓ live | macOS Calendar access (EventKit) |
| Weather | ✓ live | nothing (Open-Meteo, no key) |
| System info | ✓ live | nothing; Location access only to show the Wi-Fi name |
| Shortcuts (Focus mode) | ✓ live | two Shortcuts you make yourself, only for *Do not disturb* |

## Claude Code

Docs: <https://code.claude.com/docs/en/hooks>

### Events

wisp registers `wisp-hook` for these events (timeout 10 s, 120 s for permission requests):

| Hook | Effect in wisp |
|---|---|
| `SessionStart` | creates the session: host app, project folder, branch |
| `UserPromptSubmit` | state *Bezig* |
| `PreToolUse` | state *Bezig · ‹tool›* |
| `PostToolUse`, `PostToolUseFailure` | stays *Bezig* |
| `Notification` | "…permission…" → *Wacht op toestemming*; a message ending in `?` → *Heeft een vraag* |
| `PermissionRequest` | opens the notch with the approval card (see below) |
| `Stop` | *Klaar · ‹time› gefocust* |
| `StopFailure` | *Gestopt met een fout* |
| `SessionEnd` | removes the session |

### What reaches the app

`wisp-hook` forwards `hook_event_name`, `session_id`, `cwd`, `tool_name`, `message` and, from `tool_input`, only `command`, `file_path`, `path`, `pattern`, `url` and `description`, each cut to 300 characters. It adds `wisp_term_program` and `wisp_bundle_id` from its environment. Tool output and file contents never leave Claude Code.

### Permission requests

`wisp-hook` waits for one line from wisp:

| wisp answers | `wisp-hook` prints | Claude Code |
|---|---|---|
| `allow` | `{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}` | runs the tool |
| `deny` | the same with `"behavior":"deny"` and a message | does not run it |
| `ask`, nothing, or wisp not running | nothing | asks in the terminal as usual |

### Which app a session runs in

From `__CFBundleIdentifier` and `TERM_PROGRAM`: any `com.jetbrains.*` bundle is a JetBrains IDE (the app's own name is shown: IntelliJ IDEA, Rider…), anything with `vscode` is VS Code, everything else is a terminal (Terminal, iTerm, Warp, Ghostty). *Open project* opens the session's folder in that IDE, or brings the terminal forward.

## Gmail

- IMAP at `imap.gmail.com:993` over TLS, with a Google **app password** (<https://myaccount.google.com/apppasswords>, needs 2-step verification). No Google Cloud project, no OAuth review.
- Read-only: `EXAMINE` and `BODY.PEEK`. wisp never sets a flag.
- Gmail extensions used: `X-GM-THRID` to open the thread in the browser (`https://mail.google.com/mail/u/?authuser=‹address›#all/‹thread id in hex›`).
- Keychain accounts: `gmail-address`, `gmail-app-password`.
- The Manage window signs in once before anything is stored, and gives up after 15 seconds.

If wisp is shared with more people later, "Sign in with Google" (OAuth) is friendlier than app passwords, but Gmail scopes require Google's app verification. Until then app passwords are the simpler path.

### Moving to the trash

*Delete* in the mail peek is the one change wisp makes to the mailbox: on a separate connection it runs `LIST "" "*"`, takes the mailbox with the `\Trash` special-use flag (RFC 6154; Gmail translates its name), then `SELECT INBOX` and `UID MOVE <uid> <trash>`. Gmail keeps trashed mail for 30 days.

## Now Playing

- Source: MediaRemote (private framework), through the perl-loaded bridge described in [ARCHITECTURE.md](ARCHITECTURE.md#music).
- Works with anything that shows up in Control Center: Spotify, Music, Podcasts, YouTube and other video in Safari, Brave, Chrome…
- Commands: play/pause, next, previous. Volume and output device come from Core Audio, not from the playing app.
- Source label: the app's name (Spotify, Muziek, Brave Browser…). macOS reports which *app* plays, not which website, so a browser shows the browser's name rather than "YouTube".
- Not available: an "up next" queue, the stream's bitrate, the codec, AirPods battery. macOS does not expose these reliably, so wisp only shows what it can measure.

## Live spectrum (system audio)

- Core Audio process taps (macOS 14.2+): wisp listens to the playing app's audio while the spectrum is visible. See [ARCHITECTURE.md](ARCHITECTURE.md#live-spectrum).
- Permission: macOS's *System Audio Recording* (Privacy & Security). wisp asks inside the Music tab first (board 9.5); *Niet nu*, or Settings → Music → *Live spectrum*, turns it off.
- Nothing is recorded, written to disk or sent anywhere: each block of samples goes through the FFT and is dropped.

## GitHub (CI & PR radar)

Docs: <https://docs.github.com/en/rest>

- **Sign-in:** after a click wisp copies the login of the GitHub CLI (`gh auth token`) to its own Keychain item, or you paste a personal access token (classic with `repo` and `read:user`, or fine-grained with read access to pull requests, checks and commit statuses). Nothing is saved anywhere else. OAuth with PKCE (below) can replace this once wisp is registered as an OAuth app.
- **Each round:** `GET /search/issues` twice (`is:pr is:open author:@me`, `is:pr is:open review-requested:@me`) and, per pull request of yours, `GET /repos/{repo}/commits/{sha}/check-runs` and `/status`. The head commit (`/pulls/{n}`) and comments (`/issues/{n}/comments`, `/pulls/{n}/comments`, `/pulls/{n}/reviews`) are only fetched when the search says `updated_at` moved.
- **Rate limits:** every GET sends `If-None-Match`; a 304 doesn't count against the limit. wisp reads `x-ratelimit-remaining` and `-reset`, waits for the reset below 100 requests left, and obeys `Retry-After`.
- **Polling:** 25 s while a run is going, 60 s for five minutes after a change, otherwise 3 min. Failures back off from 1 to 15 min. Nothing runs while disconnected, asleep or with the screen locked.
- **Contribution graph:** one GraphQL `POST /graphql`, at most every 30 min and only while the tab is open.

## Departure: travel times

Apart from the one key check described below, nothing here runs without a home address, and only during a trip: from three hours before an event with a location, or from 20 minutes (Settings) before your last one ends. What leaves the Mac: the home address and event locations to Apple, coordinates to NS, a rounded coordinate to Buienradar or Open-Meteo, stop codes to OVapi. Only the mode you use is asked.

| Mode | Service | Notes |
|---|---|---|
| Place lookup | Apple Maps (`MKLocalSearch`) | Addresses and event locations to coordinates, kept in memory. A calendar pin is used as it is. |
| Public transport | [NS Reisinformatie](https://apiportal.ns.nl) `GET /reisinformatie-api/api/v3/trips` with `originLat/Lng`, `destinationLat/Lng`, `dateTime`, `searchForArrival` | Needs a free key, added under Settings → Integrations and kept in the Keychain. The Manage window first asks for one fixed trip (Utrecht to Amsterdam) to see whether NS accepts the key, and only stores it if so. Sent as `Ocp-Apim-Subscription-Key`. Gives door-to-door advice with buses and trams, tracks and delays. **Not yet checked against the real API**: written from public examples, the parser is tolerant. |
| Live buses | [OVapi](http://v0.ovapi.nl) `GET /stopareacode` and `/stopareacode/{code}` | Community run, no key, non-commercial use: asked only for bus legs within 90 minutes. HTTP only, hence the exception for this one domain in `Info.plist`. Stop names are matched to NS's by name; no match means no live time. Failures are ignored. |
| Public transport without a key | Apple Maps `calculateETA` with `.transit` | A total time, without lines or delays. |
| Car | Apple Maps `MKDirections` with `departureDate` | Traffic is included. The trip at 03:00 tomorrow stands in for no traffic, asked once a day per route. *Now or later* asks +30 and +60 min, at most every 15 min. |
| Bike | Apple Maps walking route at 16 km/h | MapKit has no cycling directions. |
| Rain | [Buienradar](https://www.buienradar.nl) `gpsgadget.buienradar.nl/data/raintext`, then Open-Meteo `minutely_15` | Buienradar is the radar, for the Netherlands and Belgium; free for non-commercial use with a mention, which Settings → Departure has. Open-Meteo answers elsewhere or when it fails. |

## WHOOP

Docs: <https://developer.whoop.com/docs/developing/oauth>, <https://developer.whoop.com/api/>

- **Why your own app**: WHOOP only gives data to a registered app, and its token exchange needs the app's client secret, which can't ship inside a public app. So each person creates an app once at <https://developer-dashboard.whoop.com> (redirect URL `wisp://oauth/whoop`; scopes `read:recovery`, `read:sleep`, `read:cycles`, `read:profile`, `offline`) and enters its client ID and secret in the Manage window.
- **Sign-in**: OAuth 2.0 authorization code. *Connect* opens `https://api.prod.whoop.com/oauth/oauth2/auth` in the browser with an eight-character `state`; WHOOP sends the browser to `wisp://oauth/whoop?code=…&state=…` (`CFBundleURLTypes` in `project.yml`), and wisp trades the code at `/oauth/oauth2/token`. Nothing is stored unless that works; the window gives up after five minutes or when you close it.
- **Tokens**: the access token lasts an hour. `offline` brings a refresh token; every refresh hands out a new pair and the old refresh token stops working, so refreshes never overlap (`WhoopClient` is an actor) and each new pair goes to the Keychain at once. A refused refresh means WHOOP signed wisp out: the tab says since when and offers *Reconnect*, which signs in again with the stored client.
- **Data** (`/developer/v2/`): `recovery?limit=7` (score, HRV, resting heart rate, the bars), `activity/sleep?limit=5` (the last night that isn't a nap), `cycle?limit=1` (today's strain and kilojoules), `user/profile/basic` (the first name in Settings). Only records with `score_state` `SCORED` count. Every 30 minutes while connected, on waking if the last answer is older, and when you open the tab if it's stale. Nothing is written to disk.
- **Disconnect** calls `DELETE /developer/v2/user/access` and deletes the client ID, secret and tokens from the Keychain.

## Docker

- **Where**: the engine's Unix socket, nothing over the network. wisp looks for, in this order, OrbStack (`~/.orbstack/run/docker.sock`), Docker Desktop (`~/.docker/run/docker.sock`), Colima (`~/.colima/default/docker.sock`), Rancher Desktop (`~/.rd/docker.sock`) and `/var/run/docker.sock`; Settings → Docker can pin one. The Engine API (`/v1.41`, Docker 20.10 and newer) is spoken by hand: HTTP/1.1 with `Connection: close`, chunked bodies decoded as they arrive (`DockerWire`).
- **Reading**: `GET /containers/json?all=1` (Compose groups come from the `com.docker.compose.project`, `…service` and `…project.working_dir` labels; health and exit code from the status text), `/containers/{id}/logs?timestamps=1&tail=…` (the 8-byte frames of a container without a TTY are taken apart), `/containers/{id}/json` for when it started or stopped, and `/containers/{id}/stats?stream=false` for CPU and memory, worked out as `docker stats` does. Logs, times and usage are only read while a container's detail is open, every 3 s.
- **Listening**: `GET /events` filtered to container events (`create`, `start`, `restart`, `kill`, `stop`, `die`, `oom`, `destroy`, `health_status`; not the `exec_*` of health checks). One background thread waits in `read`, so it costs nothing; after an event the list is read once more. A `die` with a non-zero exit code is a crash unless a `kill` or `stop` came within 15 s before it (that's `docker stop` or `compose down`). A container that keeps crashing peeks once every five minutes. When the stream ends because the engine quit, wisp asks again only when the tab opens, after waking, or for a minute after *Start OrbStack*.
- **Writing**, only after a click: `POST /containers/{id}/restart|start|stop`. Starting a project starts its containers one by one through the API, not through `docker compose`, so `depends_on` isn't waited for. *Shell* (`docker exec -it … sh`, bash when there is one) and *Full logs* (`docker logs -f`) are a `.command` file in the temporary folder that Terminal opens, with `DOCKER_HOST` set to the socket in use and `docker` from your own login shell; that way wisp needs no Automation permission.

## Vercel

- **Token**: a personal token from <https://vercel.com/account/settings/tokens>, pasted in the Deploys tab or the Manage window. `GET /v2/user` checks it (and gives the name in the tab bar); it is stored only when Vercel accepts it. A 401 or 403 later means Vercel stopped accepting it: wisp stops asking and the tab shows since when.
- **Reading**: `GET /v6/deployments?limit=20` for the account and for each team from `GET /v2/teams` (`teamId=…`); a team the token can't read is skipped. The newest deployment of each project is shown. Git details come from `meta` (`githubCommitRef`, `githubCommitMessage`, `githubPrId`, and the commit link from `githubOrg`, `githubRepo`, `githubCommitSha`; GitLab and Bitbucket branches too). The build log is `GET /v3/deployments/{id}/events?builds=1&direction=backward&limit=200`, only for the peek and while a deploy's detail is open (every 3 s while it builds).
- **How often**: every 60 s, every 5 s while something is queued or building; nothing while the Mac sleeps or the screen is off, and once 3 s after waking. Opening the tab asks at once.
- **What's new**: the first answer only sets the scene. After that, a newest deploy that turns `ERROR` peeks once (the failures you've seen are saved in `vercelSeenFailures`, IDs only), and a production deploy that turns `READY` shows *live* for ten seconds.
- **Writing**, only after a click: *Redeploy* is `POST /v13/deployments?forceNew=1` with `name`, `deploymentId` and, for production, `target: production`.

## Keyed services (Stripe, and the ones that follow)

Services wisp reads with one key share `Wisp/Integrations/Core/KeyedService.swift` and `KeyedPoller`:

- **Requests** go through `KeyedRequester`, which only sends GET (and a read-only search where a service needs POST for it). 2xx is an answer, 401 and 403 mean the key was refused, anything else is *try again later*.
- **The key** is entered under *Settings → <service>* and checked with *Test*; it is stored in the Keychain only when the service accepts it. A 401 or 403 later stops the checks and shows since when.
- **How often** (`KeyedPollPlan`): every 60 s while the tab or the Home tile shows, every 5 minutes with the notch closed only while one of its closed-notch statuses is switched on, never while the Mac sleeps or the screen is off or locked (each ends on its own: a screen that wakes on the lock screen waits for unlocking), and once 3 s after waking. Opening the tab again within 20 s doesn't ask again. With the statuses off and the notch closed it costs 0 % CPU.
- **What's new**: the first answer after connecting only sets the mark, so nothing old shows up as news; opening the tab counts as having looked.
- **Live testing**: a debug build reads `WISP_<SERVICE>_KEY` from its environment (for example `WISP_STRIPE_KEY`) and keeps it in memory only, never in the Keychain. `-<service>Demo YES` shows made-up data without a key.

## Stripe

Docs: <https://docs.stripe.com/api/charges/list>, <https://docs.stripe.com/keys#limit-access>

- **Key**: a restricted key (`rk_live_…` or `rk_test_…`) from <https://dashboard.stripe.com/apikeys> with Read on Charges (board 23 also names Balance and PaymentIntents, for later). A secret key (`sk_…`) is refused before anything is sent: it could change or refund things. `rk_test_` shows *Test mode*.
- **Reading**: `GET /v1/charges?limit=100&created[gte]=<six days ago at midnight>`, following `has_more` with `starting_after`, five pages (500 charges) at most; beyond that the revenue shows *≥*. Revenue is what succeeded minus what was refunded, in the currency most of the range's charges use (other currencies aren't converted). A failure shows its `failure_code` in words (*card declined*).
- **Closed notch**: a payment that failed since you last looked (red *Stripe* and the amount, urgent; on by default), and money that came in (green *Stripe* and *+$20*, calm; off by default). What you've seen is `stripeSeenCharges`: the IDs of settled charges of the last seven days, nothing else. A pending charge (SEPA, ACH) that fails later is news then. Looking is the tab or the Home tile on screen, *Settings → Stripe*, or (with the tab off) a click on the Stripe status; the panel opening for something else is not.

## Resend

Docs: <https://resend.com/docs/api-reference/emails/list-emails>

- **Key**: an API key from <https://resend.com/api-keys> with Full access, because a key with sending access only can't list emails (Resend answers 401). wisp still only reads: `GET /emails?limit=1` checks it.
- **Reading**: `GET /emails?limit=100`, following `has_more` with `after=<last id>` while the page still reaches into the last 24 hours, three pages at most. `created_at` comes as `2026-12-02 00:08:13.577000+00`. `last_event` is the outcome: `delivered`, `opened` and `clicked` are *Delivered*; `bounced` is *Bounced*; `failed`, `suppressed` and `canceled` count as bounced too; `complained` is *Spam*; the rest is *Sending*.
- **Closed notch**: orange *Bounce* with how many bounced since you last looked (urgent, on by default). What you've seen is `resendSeenBounces`, email IDs only. Looking is the tab or the Home tile on screen, *Settings → Resend*, or (with the tab off) a click on the status.
- **Testing**: send test mail only to `delivered@resend.dev` and `bounced@resend.dev`.

## Cal.com

Docs: <https://cal.com/docs/api-reference/v2/bookings/get-all-bookings>

- **Key**: an API key from <https://app.cal.com/settings/developer/api-keys>. `GET /v2/me` checks it and gives the name for Settings. Every request sends `cal-api-version: 2024-08-13`.
- **Reading**: `GET /v2/bookings?status=upcoming&take=10&sortStart=asc`. Cancelled and rejected bookings are left out. The title drops Cal.com's *between host and attendee* (and its Dutch, German and Spanish versions). *Join* is `meetingUrl` (or `location` when it is a web address); the place is named from the link (Cal Video, Zoom, Google Meet, Teams, Whereby) or is the location's text.
- **Closed notch**: from ten minutes before a booking until five minutes after it began, *10 min* (then *now*) with a blue *Join* when there is a video link. It needs no polling: one wake-up when a booking comes within ten minutes, one a minute while it shows. Polling every 5 minutes with the notch closed only keeps the list fresh while this is on.

## Notion

Docs: <https://developers.notion.com/reference/post-search>, <https://developers.notion.com/docs/authorization#internal-integration-auth-flow-set-up>

- **Secret**: an internal integration from <https://www.notion.so/profile/integrations> with *Read content*. It only sees pages shared with it (••• → *Connections* in Notion), which the tab says. `GET /v1/users/me` checks it and gives the workspace's name. Every request sends `Notion-Version: 2022-06-28`.
- **Reading**: `POST /v1/search` with `filter: {property: object, value: page}` and `sort: {timestamp: last_edited_time, direction: descending}`, 25 at a time, following `next_cursor` while the page still reaches into today, three pages at most. The search is a POST but only reads; it is the one POST `KeyedRequester` sends. Pages in the trash are left out. The title is the property of type `title`; an untitled page says *Untitled*. Who edited comes from `GET /v1/users/{id}` when the integration may read user information; without it, the name is left out.
- **Limit**: three pages (75 results) at most; beyond that the count shows a *+*.
- **How often**: only while the tab or the Home tile shows, every minute. There is no closed-notch status (board 22: an edited page is never urgent), so nothing runs while the notch is closed.
- **Later**: a public release needs OAuth (*Sign in with Notion*) instead of a secret per user; the planned flow is below.

## Later: Notion with OAuth

For a public release, instead of a secret per user: like WHOOP, Notion's token exchange needs a client secret, so it follows the same flow: the client ID and secret of your own Notion integration in the Manage window, then Notion's sign-in in the browser, back on `wisp://oauth/notion`. Tokens are stored in the Keychain.

| Service | Home tile | Data |
|---|---|---|
| Notion | *2 bijgewerkt* | pages edited today |

## Agenda (EventKit)

Docs: <https://developer.apple.com/documentation/eventkit>

- Source: the macOS Calendar app, so every account in it counts (iCloud, Google, Exchange…). No key or sign-in of its own.
- Permission: *Agenda's* under Privacy & Security, asked from the Agenda tab or Settings → Calendar & weather (`NSCalendarsFullAccessUsageDescription`). Reading needs full access; wisp never writes.
- Read: today's events (title, start, end, all-day, calendar and its colour) from the calendars that are switched on in Settings. Nothing is stored or sent.
- The focus timer asks for the timed event that is on right now, to name the task.

## System info

- Battery: IOKit power sources. Storage: `URLResourceValues` of `/`. CPU: Mach host statistics and `proc_pid_rusage`. All local, nothing stored or sent.
- AirPods: `system_profiler SPBluetoothDataType -json` reports `device_batteryLevelLeft / Right / Case` for Apple headphones. Undocumented; if the keys change, the card says *Not connected*.
- Wi-Fi: `CWWiFiClient.shared().interface()?.ssid()` is nil without Location access. wisp asks only from Settings, with `NSLocationUsageDescription` explaining why.

## Shortcuts (Focus mode)

Docs: <https://support.apple.com/guide/shortcuts-mac/run-shortcuts-from-the-command-line-apd455c82f02/mac>

- macOS has no API for apps to turn a Focus mode on or off. *Do not disturb during focus* therefore runs two Shortcuts by name with `/usr/bin/shortcuts run`: **wisp Focus On** when a session starts and **wisp Focus Off** when it ends or is reset.
- The user makes them once in the Shortcuts app, each with the action *Set Focus* (*Do Not Disturb* on / off). If they don't exist, nothing happens.

## Weather (Open-Meteo)

Docs: <https://open-meteo.com/en/docs>, <https://open-meteo.com/en/docs/geocoding-api>

- Forecast: `GET https://api.open-meteo.com/v1/forecast` with `latitude`, `longitude`, `current=temperature_2m,weather_code,is_day`, `hourly=precipitation_probability,precipitation`, `daily=temperature_2m_max,temperature_2m_min`, `timezone=auto`, `timeformat=unixtime`, `forecast_days=2`.
- Places: `GET https://geocoding-api.open-meteo.com/v1/search?name=…&count=5&language=nl`, only when you search in Settings.
- Free for non-commercial use, no key, no account. Only the coordinates of the chosen place are sent; no location permission is needed. Default: Nijmegen.
- `weather_code` is a WMO code; wisp maps it to a Dutch description and an SF Symbol (`WeatherCode` in `Wisp/Agenda/Weather.swift`).
