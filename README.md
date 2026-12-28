<div align="center">

<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/media/mark-on-light.svg">
  <img src="docs/media/mark.svg" width="88" alt="wisp">
</picture>

# wisp

**A small light at the top of your screen.**

wisp lives in your MacBook's notch and keeps your day within reach: your Claude Code sessions, your mail, your music, your agenda and the weather, a focus timer, your clipboard, quick notes and system stats. One click away, and out of sight the rest of the time.

![macOS 15+](https://img.shields.io/badge/macOS-15%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-native-0A84FF)
![No dependencies](https://img.shields.io/badge/dependencies-none-30D158)
![Build](https://github.com/ahmad-sy1/wisp/actions/workflows/build.yml/badge.svg)

<img src="docs/media/home.png" width="720" alt="wisp: the Home tab">

</div>

---

## Why

The notch is the one bit of screen you never use. wisp turns it into a quiet dashboard: pure black like the hardware around it, no mascot, no emoji, no gradients. It stays the size of the notch until you need it, opens into a 600-point panel when you click, and folds back the moment you move on.

## Features

- **Claude Code, live**: every session in IntelliJ, Rider, VS Code or a terminal shows up under *In progress* with its project, branch and what it is doing right now. *Open project* takes you straight back to the right IDE window.
- **Approve from the notch**: when Claude Code asks for permission, the notch opens with the command and three buttons: *Allow*, *Deny*, *In terminal*. wisp never approves anything on its own; no click within 110 s means Claude asks in the terminal as usual.
- **Mail**: your Gmail inbox, with an *All / Unread* filter and an unread badge on the tab. New mail arrives by push (IMAP IDLE), not by polling. wisp never marks anything as read. New mail peeks out of the notch with *Open / Delete / Later*, and the closed notch shows the unread count.
- **Music**: whatever your Mac is playing (Spotify, Music, YouTube in the browser), with artwork, progress and glass controls. Next to it, a **live spectrum** of what you hear: 24 bands from bass to treble, the bass/mid/treble mix and the loudness. While music plays, the closed notch grows a little wing on each side: artwork on the left, a mini spectrum on the right.
- **Calendar & weather**: today's timeline from the macOS Calendar app (and so from Google Calendar too), with what's done struck through, what's on now in its own card with a bar that fills up, a red *now* line and a countdown to what's next; in the evening it already shows how tomorrow starts. Next to it the weather where you are and, on a work day, when to leave for your shift and whether it stays dry.
- **Focus timer**: 25, 50 or 90 minutes with a ring that keeps counting in the closed notch. It guesses what you work on (the calendar event that's on, or the app and Claude Code project in front) and learns from your corrections; today's focus sits in the tab bar, and a click on it shows the week: a bar per day, with the tasks of the day you pick. Settings → Focus shows the history: your streak against a daily goal, a year of days, and your tasks per week, month or year. It stays on your Mac.
- **Departure**: when to leave, from your calendar: for an event with a location, or home after your last one. By public transport with line numbers and tracks, by car with traffic and whether waiting helps, by bike with the rain. A countdown on the closed notch, and nothing when there is no trip.
- **More than one thing at once**: the closed notch shows the most important alert, and a swipe with the mouse on it shows the others (a failed run behind a trip, a review, music, unread mail).
- **GitHub**: your open pull requests with the state of their checks, requested reviews and your contribution graph. The closed notch stays empty until something matters: a run going, a failed job, a review request, a new comment.
- **WHOOP**: today's recovery with the last week of scores, last night's sleep by stage and today's strain, in a tab of its own that appears once you connect.
- **Vercel**: the latest deploy of each project, a build's timer on the closed notch, and a failed deploy's build log with *Redeploy*. A failure peeks with the error; a production deploy that goes live says so for ten seconds.
- **Stripe**: today's revenue (or the week's), the latest payments and why one failed, a Home tile, and a red status on the closed notch when a payment fails. Read-only, with a restricted key.
- **Resend**: the emails your app sent in the last 24 hours and whether each arrived or bounced, a Home tile, and an orange *Bounce* on the closed notch. Read-only.
- **Cal.com**: your next bookings with a *Join* key for video calls, a Home tile, and a countdown on the closed notch ten minutes before one starts. Read-only.
- **Docker**: your Compose projects with a dot per container, a container's last log lines, and restart, start, stop, a shell and the full logs one click away. A crashed container peeks with its error; unhealthy containers and a starting project show on the closed notch. OrbStack, Docker Desktop, Colima and Rancher Desktop all work.
- **Clipboard**: the last 20 texts you copied, searchable, one click to copy again. Stored only on your Mac; passwords and one-time codes are never kept.
- **Notes**: jot something down without leaving what you're doing; click a note to edit it. Stored only on your Mac.
- **System**: battery and time left, your AirPods' batteries, CPU with the busiest app, free storage and the Wi-Fi network, read only while you look.
- **Keyboard**: ⌥Space opens the notch from anywhere (change it in Settings); ← → walk through the tabs, Esc closes.
- **English and Dutch**: wisp follows your Mac's language, or pick one in Settings.
- **Calm by default**: the closed notch draws nothing extra and uses 0 % CPU. The exceptions are the ones you connect: checking GitHub, Vercel, WHOOP and travel times, adaptively and never while the Mac sleeps.
- **Any Mac**: on a screen without a notch, wisp sits in a small bar at the top centre.
- **Private by design**: no telemetry, no account. Passwords live in your macOS Keychain. wisp only talks to the services you connect.

<table>
<tr>
<td><img src="docs/media/home.png" alt="Home with a live Claude Code session"></td>
<td><img src="docs/media/approval.png" alt="A permission request in the notch"></td>
</tr>
<tr>
<td align="center"><sub>Home: the current Claude Code session</sub></td>
<td align="center"><sub>Approving a command without leaving what you're doing</sub></td>
</tr>
<tr>
<td colspan="2"><img src="docs/media/music.png" alt="The Music tab with the live spectrum"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Music: what's playing, and a live spectrum of what you hear</sub></td>
</tr>
<tr>
<td colspan="2"><img src="docs/media/agenda.png" alt="The Agenda tab with today's timeline and the weather"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Calendar: today's timeline, the weather, and when to leave for your shift</sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/media/mail-peek.png" width="420" alt="New mail peeking out of the notch"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>New mail: open it, move it to the trash, or leave it for later</sub></td>
</tr>
<tr>
<td colspan="2"><img src="docs/media/focus.png" alt="The Focus tab with a running session"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Focus: a session that keeps counting in the closed notch</sub></td>
</tr>
<tr>
<td colspan="2"><img src="docs/media/focus-week.png" alt="The Focus tab's Week page"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Focus: your week, with the tasks of the day you pick (sample data)</sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/media/focus-history.png" width="560" alt="Settings: Focus history"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Focus history in Settings: streaks, a year of days, tasks and sessions (sample data)</sub></td>
</tr>
<tr>
<td colspan="2"><img src="docs/media/stripe.png" alt="The Stripe tab"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Stripe: today's revenue and the latest payments (Stripe test mode)</sub></td>
</tr>
<tr>
<td colspan="2"><img src="docs/media/resend.png" alt="The Resend tab"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Resend: the last 24 hours, delivered and bounced (Resend's test addresses)</sub></td>
</tr>
<tr>
<td colspan="2"><img src="docs/media/calcom.png" alt="The Cal.com tab"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Cal.com: the next booking with Join, and what comes after</sub></td>
</tr>
<tr>
<td colspan="2"><img src="docs/media/clipboard.png" alt="The Clipboard tab"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Clipboard: what you copied, ready to copy again</sub></td>
</tr>
<tr>
<td colspan="2"><img src="docs/media/notes.png" alt="The Notes tab"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Notes: a quick thought, saved on your Mac</sub></td>
</tr>
<tr>
<td colspan="2"><img src="docs/media/system.png" alt="The System tab"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>System: battery, AirPods, CPU and storage at a glance</sub></td>
</tr>
<tr>
<td colspan="2" align="center"><img src="docs/media/settings.png" width="560" alt="Settings: the Notch page"></td>
</tr>
<tr>
<td colspan="2" align="center"><sub>Settings: a page per topic, each tab's options under Notch</sub></td>
</tr>
</table>

### On the way

A restyled file drop, and WHOOP and Notion on the Home tab. What comes next is in [`docs/ROADMAP.md`](docs/ROADMAP.md); the designs are in [`design/boards/`](design/boards).

## Install

### Download

Signed and notarized builds go on the [Releases](https://github.com/ahmad-sy1/wisp/releases) page (the first one is still to come). Unzip, move **wisp.app** to `/Applications` and open it.

### Build from source

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone git@github.com:ahmad-sy1/wisp.git
cd wisp
./scripts/install.sh
```

`install.sh` builds a Release version, replaces `/Applications/wisp.app` and starts it. Local builds are signed with a Developer ID, so change `DEVELOPMENT_TEAM` in `project.yml` if you build with your own account.

## Setup

Open **Settings**: click the notch, then the sliders icon on the right. On a full menu bar the wisp icon can hide behind the notch; opening wisp again from Spotlight also brings up Settings. The window has a page per topic: *General*, *Notch* (which tabs show, their order by drag and drop, each tab's options, and which tabs go under *More* when there are over 8), *Integrations*, *Calendar & weather*, *Music* and *Focus*.

| What | Why | How |
|---|---|---|
| **Claude Code hooks** | live sessions and approvals | *General → Claude Code → Install…* shows exactly which lines it adds to `~/.claude/settings.json`. Nothing is written until you click *Install*, and a dated backup is made first. Restart running Claude Code sessions afterwards. *Remove…* takes them out again. |
| **Gmail** | the Mail tab and unread badge | *Integrations → Add integration → Gmail*: your address and a Google [app password](https://myaccount.google.com/apppasswords). Both are stored in the Keychain only. |
| **Calendar & weather** | the Agenda tab | Calendar access (macOS asks once), which calendars count, how a shift is recognised (the word *dienst* or a calendar), and the place for the weather (Nijmegen by default). |
| **Departure** | the Departure tab and countdown | *Settings → Departure*: your home address (nothing runs without one) and how you travel. For lines, tracks and delays, add a free [NS key](https://apiportal.ns.nl) under *Integrations*. Your home address and event locations go to Apple for routes. |
| **GitHub** | the GitHub tab and closed-notch states | *Settings → Integrations → Add integration*, then GitHub: use your `gh` login with one click, or add a token. It is stored in the Keychain only. |
| **Docker** | the Docker tab, the crash peek and closed-notch states | *Integrations → Add integration → Docker*. Nothing to fill in: wisp finds the engine's socket; *Settings → Docker* picks another source and what may reach the notch. |
| **Vercel** | the Deploys tab, the failure peek and closed-notch states | *Integrations → Add integration → Vercel*, then paste a [token](https://vercel.com/account/settings/tokens) in the Deploys tab or under *Manage*. It is stored in the Keychain only. *Redeploy* needs a token that may deploy. |
| **Stripe** | the Stripe tab, its Home tile and closed-notch states | *Integrations → Add integration → Stripe*, then paste a [restricted key](https://dashboard.stripe.com/apikeys) with Read on Charges under *Settings → Stripe* and press *Test*. It is stored in the Keychain only; a secret key is refused. The tab starts switched off: turn it on under *Settings → Notch*. |
| **Resend** | the Resend tab, its Home tile and the bounce status | *Integrations → Add integration → Resend*, then paste an [API key](https://resend.com/api-keys) with Full access (a sending-only key can't read emails) under *Settings → Resend* and press *Test*. It is stored in the Keychain only. The tab starts switched off: turn it on under *Settings → Notch*. |
| **Cal.com** | the Cal.com tab, its Home tile and the countdown | *Integrations → Add integration → Cal.com*, then paste an [API key](https://app.cal.com/settings/developer/api-keys) under *Settings → Cal.com* and press *Test*. It is stored in the Keychain only. The tab starts switched off: turn it on under *Settings → Notch*. |
| **WHOOP** | the WHOOP tab | WHOOP only hands out data to a registered app, so you make your own once at [developer-dashboard.whoop.com](https://developer-dashboard.whoop.com) with redirect URL `wisp://oauth/whoop` and the scopes `read:recovery`, `read:sleep`, `read:cycles`, `read:profile` and `offline`. Enter its client ID and secret under *Integrations → Add integration → WHOOP*; *Connect* opens WHOOP's sign-in in your browser. Everything is stored in the Keychain only. |
| **Accent colour** | buttons, unread dots, highlights | Blue, green, orange or purple. |
| **Open at login** | wisp is always there | One toggle. |

Music needs no setup. The live spectrum asks once for macOS's *System Audio Recording* permission; *Settings → Music* turns it on or off.

## Uninstall

1. **First remove the hooks**: *Settings → General → Claude Code → Remove…*, check the list and click *Remove*. Skip this and Claude Code reports an error for every hook, because `wisp-hook` is gone. Restart running Claude Code sessions afterwards.
2. Disconnect your integrations under *Settings → Integrations*, so their keys leave the Keychain, and switch off *Open at login*.
3. Quit wisp and delete `/Applications/wisp.app`.
4. For the rest of its data (notes, clipboard and focus history, settings): delete `~/Library/Application Support/wisp` and run `defaults delete com.ahmadalasmi.wisp`.

Already deleted wisp? Open `~/.claude/settings.json` and take out the entries under `hooks` whose command contains `wisp-hook`, or install wisp again and start at step 1.

## Things to try

| Do this | wisp does that |
|---|---|
| Hover the notch | it swells a little |
| Click it | the panel opens on the last tab you used |
| Move the mouse away | it folds back after the delay you set |
| Let Claude Code run a command that needs permission | the notch opens with *Allow / Deny / In terminal* |
| Click a mail | it opens in Gmail and stays unread in your inbox |
| Press play in Spotify | the closed notch gets artwork and a mini spectrum |
| Open the Music tab during a song | the spectrum moves with what you hear, from bass to treble |
| Open the Agenda tab | today at a glance, the weather, and when to leave for your shift |
| Click the artwork in the Music tab | the app that is playing comes to the front |

## How it works

- **Notch**: a borderless, non-activating `NSPanel` that is always exactly as big as what it draws, so nothing around the notch is ever blocked and no polling is needed. Hover comes from a tracking area, clicks from SwiftUI.
- **Claude Code**: a small compiled helper, `wisp-hook`, ships inside the app. Claude Code runs it for each hook event; it forwards a trimmed copy over a Unix socket. If wisp isn't running, it exits in about 30 ms, so Claude Code never waits.
- **Mail**: a minimal IMAP client on `Network.framework` (LOGIN, EXAMINE, SEARCH, FETCH with `BODY.PEEK`, IDLE; LIST, SELECT and UID MOVE only for *Delete*).
- **Music**: MediaRemote only answers Apple-signed processes since macOS 15.4, so the system `perl` loads a tiny bundled dylib that streams "now playing" changes as JSON lines. The spectrum comes from a Core Audio process tap and an FFT (Accelerate), and only runs while it is on screen.
- **Agenda & weather**: EventKit reads today's events, only while the tab is open. The weather comes from [Open-Meteo](https://open-meteo.com) (no key, no account) at most every 15 minutes, and only when you open the tab.
- **No dependencies**: native Swift 6, SwiftUI and AppKit.

The details are in [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) and [`docs/INTEGRATIONS.md`](docs/INTEGRATIONS.md).

## Documentation

| Document | What's in it |
|---|---|
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | how the app is put together, file by file |
| [INTEGRATIONS.md](docs/INTEGRATIONS.md) | Claude Code hooks, Gmail, Now Playing, and the plan for the next integrations |
| [DESIGN.md](docs/DESIGN.md) | colours, sizes, typography and the rules every screen follows |
| [RELEASING.md](docs/RELEASING.md) | signing, notarization and publishing a release |
| [LAUNCH.md](docs/LAUNCH.md) | everything to sort out before a public download: Apple, licence, privacy, domain |
| [CONTRIBUTING.md](CONTRIBUTING.md) | how to build, branch and open a pull request |
| [SPEC.md](docs/SPEC.md) | what every tab should do (in Dutch) |
| [ROADMAP.md](docs/ROADMAP.md) | what's planned next, and what was decided against |
| [CHANGELOG.md](CHANGELOG.md) | what changed |

## Privacy

wisp has no servers and no analytics. It connects to Gmail, GitHub, NS, WHOOP, Vercel, Stripe, Resend and Cal.com only after you add them, talks to Docker only through its socket on your Mac, and reads Now Playing, your calendar and your Claude Code sessions locally on your Mac. Your calendar is only read and never leaves the Mac; for the weather, only the coordinates of the place you chose go to Open-Meteo. The live spectrum analyses the sound on your Mac and never records, stores or sends it. Tool output and file contents from Claude Code never reach the app: `wisp-hook` strips them before forwarding. Your WHOOP scores are only kept in memory and never leave the Mac. Passwords are stored in the macOS Keychain and nowhere else.

## Credits

Designed and built by Ahmad Alasmi.

## License

Copyright © 2026 Ahmad Alasmi. All rights reserved. See [LICENSE](LICENSE).
