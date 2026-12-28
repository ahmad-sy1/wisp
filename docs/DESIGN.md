# Design

The boards in [`design/boards/`](../design/boards) are the visual source of truth. When this document and a board disagree, the board wins. All values below live in code in [`Wisp/Design/Theme.swift`](../Wisp/Design/Theme.swift); use the tokens, never a hard-coded colour or size.

| Board | Screen |
|---|---|
| [0](../design/boards/0-brand.png) | brand: name in the notch (the mark and icon are replaced by 0.1) |
| [0.1](../design/boards/0.1-brand-logo.png) | brand: logo and app icon, direction D |
| [0.2](../design/boards/0.2-design-system.png) | design system: every shared part with its states; the same sections larger in [`0.2-design-system-boards/`](../design/boards/0.2-design-system-boards) |
| [1](../design/boards/1-home.png) | Home |
| [2](../design/boards/2-mail.png) | Mail |
| [3](../design/boards/3-agenda-weather.png) | Agenda & weather |
| [3.1](../design/boards/3.1-agenda-now.png) | Agenda: the event that is on now |
| [4](../design/boards/4-focus-timer.png) | Focus timer |
| [4.1](../design/boards/4.1-focus-week.png) | Focus: the Week page (focus history) |
| [4.2](../design/boards/4.2-focus-timer-summary.png) | Focus: the tab-bar summary as a button; only that changes on the Timer page (its single card is not built) |
| [4.3](../design/boards/4.3-closed-notch-focus-unchanged.png) | closed notch: unchanged by the focus history (reference) |
| [5](../design/boards/5-clipboard.png) | Clipboard |
| [6](../design/boards/6-notes.png) | Notes |
| [7](../design/boards/7-system.png) | System |
| [8](../design/boards/8-notifications-collapsed.png) | mail notification, closed-notch states |
| [9](../design/boards/9-music.png) | Music (first version, replaced by 9.1–9.6) |
| [9.1](../design/boards/9.1-music-spectrum.png) | Music: live spectrum |
| [9.2](../design/boards/9.2-music-video.png) | Music: video in a browser |
| [9.3](../design/boards/9.3-music-paused.png) | Music: paused |
| [9.4](../design/boards/9.4-music-nothing-playing.png) | Music: nothing playing |
| [9.5](../design/boards/9.5-music-permission.png) | Music: one-time permission |
| [9.6](../design/boards/9.6-closed-notch-mini-spectrum.png) | closed notch: mini spectrum, video, paused |
| [9.7](../design/boards/9.7-closed-notch-focus-music.png) | closed notch: focus and music together (planned) |
| [10.1](../design/boards/10.1-settings-notch.png) | Settings: Notch (tabs on/off and order, Home tiles); being replaced by 10.1.1 |
| [10.1.1](../design/boards/10.1.1-notch-page-new-design.png) | Settings: Notch with integrations and *More* (rows keep their options) |
| [10.1.2](../design/boards/10.1.2-tabbar-full-more.png) | tab bar: the *More* menu (compacted so it stays inside the panel) |
| [10.1.3](../design/boards/10.1.3-choosing-home-tab.png) | Settings: choosing what Home shows |
| [10.2](../design/boards/10.2-settings-general.png) | Settings: General |
| [10.3](../design/boards/10.3-settings-integrations.png) | Settings: Integrations; replaced by 10.3.4 |
| [10.3.1](../design/boards/10.3.1-integrations-modal.png) | *Add integration* window |
| [10.3.2](../design/boards/10.3.2-manage-integrations-single.png), [10.3.2.1](../design/boards/10.3.2.1-manage-modal.png) | Manage window, in the app and on its own |
| [10.3.3](../design/boards/10.3.3-manage-integrations.png) | Manage window: four services in four states |
| [10.3.4](../design/boards/10.3.4-integration-rows-status.png) | Settings: Integrations with status rows |
| [10.4](../design/boards/10.4-settings-calendar-weather.png) | Settings: Calendar & weather |
| [10.5](../design/boards/10.5-settings-music.png) | Settings: Music |
| [10.6](../design/boards/10.6-settings-focus.png) | Settings: Focus |
| [10.9](../design/boards/10.9-integration-page-template-whoop.png) | Settings: page template for an integration, with WHOOP (planned) |
| [10.10](../design/boards/10.10-sidemenu.png) | Settings: sidebar with few and many integrations (search and folding groups are planned) |
| [11](../design/boards/11-compact-notch-states.png) | closed notch: departure and GitHub states |
| [11.1](../design/boards/11.1-open-notch-home-layouts.png) | Home with 4, 3, 2 and 1 places |
| [11.2](../design/boards/11.2-home-items-three-sizes.png) | Home items in three sizes (the large *In progress* with focus time and last commit comes later) |
| [11.3](../design/boards/11.3-integration-tab-template.png) | template for an integration's tab: metrics (WHOOP), list, *No data yet*, *Connection lost* |
| [11.4](../design/boards/11.4-home-focus-tile.png) | Home: the *Focus* tile with a goal, without, during a session, and wide (planned) |
| [12](../design/boards/12-departure.png) | Departure |
| [13](../design/boards/13-github.png) | GitHub |
| [14](../design/boards/14-settings-departure.png) | Settings: Departure |
| [15](../design/boards/15-settings-github.png) | Settings: GitHub |
| [16](../design/boards/16-docker-overview.png) | Docker: Compose projects |
| [16.1](../design/boards/16.1-docker-container-detail.png) | Docker: a container's detail with its logs |
| [16.2](../design/boards/16.2-docker-not-running.png) | Docker: the engine isn't running |
| [16.3](../design/boards/16.3-docker-closed-notch.png) | closed notch: crashed, unhealthy, Compose starting, pull or build (not built: see below) |
| [16.4](../design/boards/16.4-docker-peek-crashed.png) | peek: a container crashed |
| [17](../design/boards/17-vercel-deploys.png) | Vercel: the latest deploy of each project |
| [17.1](../design/boards/17.1-vercel-failed-deploy.png) | Vercel: a failed deploy with its build log |
| [17.2](../design/boards/17.2-vercel-not-connected.png) | Vercel: not connected yet, paste a token |
| [17.3](../design/boards/17.3-vercel-closed-notch.png) | closed notch: building, failed, production live |
| [17.4](../design/boards/17.4-vercel-peek-failed.png) | peek: a deploy failed |
| [16 (tiles)](../design/boards/16-home-tiles.png) | Home: tiles for Stripe, Cal.com, n8n, Resend and Notion |
| [17 (Stripe)](../design/boards/17-stripe.png) | Stripe: revenue today and the latest payments |
| [18 (Resend)](../design/boards/18-resend.png) | Resend: the last 24 hours, delivered and bounced |
| [19](../design/boards/19-calcom.png) | Cal.com: the next booking with Join, and the ones after it |
| [21](../design/boards/21-n8n.png) | n8n: failed runs today and the workflows' last runs |
| [22](../design/boards/22-closed-notch-integrations.png) | closed notch: Stripe, Resend, Cal.com and n8n statuses |
| [23](../design/boards/23-settings-integrations.png) | Settings: a keyed integration (Stripe) with its key, *Test* and switches; the others follow it |
| [18](../design/boards/18-settings-focus-history.png) | Settings: Focus → History |
| [18.1](../design/boards/18.1-settings-focus-setup.png) | Settings: Focus → Setup: goal, streak days, *Clear history…* |

## App icon

The icons live in `Wisp/Resources/Assets.xcassets`. `AppIcon` uses the 1024 × 1024 tile of board 0.1 from 128 pt up; 16 and 32 pt are rendered from [`docs/media/app-icon-small.svg`](media/app-icon-small.svg), which drops the outer ring and thickens the ring and dot. `MenuBarIcon` is a one-colour SVG marked as a template, so macOS colours it. The mark and wordmark are in `docs/media/`, each with a version for light backgrounds.

## Principles

- **Professional, Apple-like, quiet.** Pure black panel, flat cards, line icons (SF Symbols).
- **No mascot, no emoji, no gradients.** No glass or blur on the panel or cards; small keys may be glass (see [Glass](#glass)).
- **The notch never grows big.** One fixed panel size; content scrolls inside its card rather than stretching the panel.
- The name is always written in lower case: **wisp**.

## Size and layout

| | Value |
|---|---|
| Panel width | 600 pt |
| Inset top (below the camera) | 40 pt |
| Inset sides and bottom | 14 pt |
| Tab bar height | 28 pt, then 10 pt gap |
| Content area | 150 pt high, fixed for every tab |
| Panel height | 242 pt |
| Bottom corner radius | 26 pt open; about a third of the notch height when closed |
| Top corners | square, flush with the screen edge |

## Colour

| Role | Token | Value |
|---|---|---|
| Panel | `panel` | `#000000` |
| Card | `card` | `#141416` |
| Card border | `cardBorder` | `#1F1F22` |
| Button / pill idle | `control` | `#1C1C1E` |
| Hover | `controlHover` | `#222225` |
| Active tab | `activeTab` | `#2A2A2D` |
| Switch off, chosen segment | `trackOff` | `#3A3A3E` |
| Settings sidebar | `sidebar` | `#0B0B0D` |
| Modal | `modal` | `#0E0E10` |
| Row under the mouse | `rowHover` | `#18181B` |
| Border of fields, modals, chips | `lineStrong` | `#2A2A2D` |
| Text | `textPrimary` | `#FFFFFF` |
| Field labels, chip text | `textLabel` | `#D4D4D8` |
| Secondary text | `textSecondary` | `#A1A1AA` |
| Meta, section labels, placeholders | `textFaint` | `#71717A` |
| Disabled text | `textDisabled` | `#52525B` |
| Badge, dots | `badge` | `#FF453A` |
| Red text | `redText` | `#FF6961` |
| OK, music | `ok` | `#30D158` |
| Warning, shifts | `warning` | `#FF9F0A` |
| Review requests | `info` | `#0A84FF`, whatever the accent |
| Rain | `rain` | `#64D2FF` |
| NS badge | `nsYellow` | `#FFC917` |
| WHOOP deep sleep | `sleepDeep` | `#5E5CE6` |
| WHOOP REM sleep | `sleepREM` | `#BF5AF2` |
| WHOOP recovery 34–66 | `recoveryYellow` | `#FFD60A` |
| Accent (Settings) | `Accent` | `#0A84FF` (default), `#30D158`, `#FF9F0A`, `#BF5AF2`; each with a `hover` and a `pressed` shade |

## Shapes and type

- Radii: `smallCorner` 6 pt (a segment), `buttonCorner` 8 pt (buttons, fields, tabs, sidebar rows), `iconCorner` 11 pt, `cardCorner` 14 pt (cards and groups), `modalCorner` 16 pt, `panelCorner` 26 pt.
- Cards have a 1 pt border. Buttons are 28 pt high.
- Tab buttons: 32 × 28 pt, radius 8. Active: `activeTab` background and a white icon; idle: grey icon, no background.
- Badges: red capsule with the count, top right of the tab icon.
- Font: SF Pro (the system font). Titles 13–15 pt semibold, labels 11–12 pt, small meta 10–11 pt. Small labels above a title (*NU BEZIG*) are 10.5 pt medium with slight tracking.

## Tab bar

Left, in this order: **Home · Mail · Agenda · Vertrek · GitHub · Focus · Muziek · Klembord · Notities · Systeem · Bestanden**. Right: **Settings** (sliders icon). A tab may put its own controls just left of Settings, as Mail does with *Alles / Ongelezen / ↗*, Agenda with today's date and Music with the output device.

Opened with the shortcut (⌥Space, Settings → General, board 10.2) the panel stays until the shortcut again, Esc or a click elsewhere; ← and → walk through the visible tabs when no text field has the keyboard.

## Home tab

Settings → Notch (board 10.1) has a chip per tile: *Nu bezig*, GitHub, WHOOP, Muziek, Notion. The board switches Notion off to show the *+* chip; by default all five are on. At least one stays on. What is left fills the room, in the fixed 150 pt area: with *Nu bezig* on, one tile fills the column, two go below each other, three are two above one; with it off the tiles take the full width, and *Nu bezig* alone does too.

## Agenda tab

Three cards in the fixed 150 pt area (boards 3 and 3.1):

| Part | Spec |
|---|---|
| Left card (348 pt) | today's events in 28 pt rows: time (13 pt, grey), a 3 × 16 pt bar, title (13 pt semibold). Done: grey bar, struck-through grey title. A red (`badge`) *nu* line with the time between done and coming. The next event shows *over 2u 55m* in its bar colour. Scrolls when the day is full, starting at the *nu* line |
| Event on now (board 3.1) | a raised card just above the *nu* line (`control` fill, `cardBorder` hairline, radius 14, 15 pt from the card edges): a *NU* label (11 pt bold white on the accent colour, radius 6), the title (15 pt semibold), the times (13 pt grey), *nog 2u 22m* on the right (13 pt medium), and below a 5 pt bar (accent on `activeTab`) that fills up as the event runs. Shifts use `warning` instead of the accent. A long title pushes the times out rather than being cut off |
| Order | all-day, done (struck through), on now (card), *nu* line, coming |
| Bar colour | shifts `warning`, everything else its calendar's colour |
| Weather card (70 pt) | SF Symbol 28 pt light, temperature 22 pt semibold, *Nijmegen · half bewolkt* |
| Departure card (70 pt) | *Vertrek voor je dienst*, *16:25 · 22 min reizen* (15 pt semibold), *Droog tot 22:00* |
| Tab bar | *Vandaag · donderdag 29 oktober* just left of Settings |

States the board doesn't show, built in the style of the other tabs and open to a design:

- No Calendar access yet / refused: the calendar icon, a short line and *Toegang geven* or *Open Systeeminstellingen*, like Mail's empty states.
- Nothing left today: below the *nu* line a header *Morgen · vrijdag 30 oktober* (12 pt semibold, grey, with a thin grey rule) and tomorrow's first two timed events (or its all-day events when nothing is timed), in the normal row style without a countdown.
- Nothing today or tomorrow: *Niets gepland vandaag.*
- No shift left today: the departure card reads *Geen diensten meer vandaag* (as on board 3.1), the rain line, and today's low and high.
- Leaving time passed but the shift hasn't started: *Nu · 22 min reizen*.
- All-day events sit at the top as *hele dag*.

## Focus tab

Two cards in the fixed 150 pt area (board 4):

| Part | Spec |
|---|---|
| Left card (315 pt) | a 108 pt ring (7 pt, accent colour) that empties clockwise; the time left (26 pt bold) and the state (*gereed*, *focus*, *gepauzeerd*, *klaar*, 12 pt grey) inside. Next to it the task (15 pt semibold) with a pencil, *Start* / *Pauze* (accent) and *Reset*, and the source with a dot: green for *Automatisch · IntelliJ IDEA · wisp* and *Uit agenda*, grey for *Zelf gekozen* |
| Right card | *Duur* (12 pt grey), a segmented control *25 / 50 / 90 min* across the card (board 0.2 replaces the separate pills of board 4), two checkboxes |
| Tab bar | today's summary as an outlined button just left of Settings (board 4.2): *Today 1h 20m* (white) *of 2h* (grey) › with a goal, *Today 3 sessions · 1h 20m* › without; when room is short, *1h 20m of 2h*, then the time alone. It opens the Week page |
| Closed notch | while a session runs or is paused: a small ring left of the camera, the time left (10.5 pt semibold) right of it. It replaces the music wings; paused shows both in grey |

States the board doesn't show, built in the same style:

- Before a session: a full ring, the chosen duration and *gereed*. The durations can't change while a session runs.
- Done: an empty ring, *00:00* and *klaar*; the notch opens on the Focus tab and plays the *Glass* sound if sounds are on.
- Editing the task: the title becomes a text field; Return saves, Escape cancels.

The Week page (board 4.1). Opening the tab always shows the timer, also during a session; leaving the tab or closing the notch returns to it.

| Part | Spec |
|---|---|
| Tab bar | the summary as plain grey text and a *‹ Timer* key (secondary) that goes back |
| Left card (340 pt) | *This week* and the total (15 pt semibold); on the right *+1h 05m vs last week* (12 pt grey, never green or red: this week so far against last week up to the same weekday; just *+1h 05m* when the words don't fit, the sentence as a tooltip; hidden while there is no earlier week). Seven 26 pt bars Mon–Sun, radius 6, scaled to the highest day or the goal, whichever is higher; the chosen day (today at first) in the accent colour, the others `trackOff`; a day without focus is a 3 pt sliver, a coming day a 4 pt `textFaint` dot. Weekday letters below (12 pt; the chosen one white and semibold). With a goal, a dashed `textFaint` line at its height with *2h* (11 pt) at the end. A click on a bar chooses that day; its time is the tooltip |
| Right card | the chosen day (*Today*, *Yesterday*, or the weekday) and its total; its tasks, most time first, each with the source's symbol (calendar, terminal for a project, app, pencil for typed), the time, and a 3 pt bar for its share against the day's biggest task (accent on `control`). Scrolls inside the card. *No focus this day* when empty. *See history ›* (12.5 pt grey) at the bottom opens Settings → Focus → History on that day |

Settings → Focus has *History · Setup* at the top right (a segmented control in the page's action place); *See history ›* in the notch opens History on its day; otherwise History opens on today (the day is forgotten when the window closes or Focus is chosen in the sidebar), and the sidebar keeps the last History/Setup choice.

History (board 18), worked out when the page draws:

| Part | Spec |
|---|---|
| Numbers | four cards: *This week* (and the difference with last week so far, or *So far* in the first week), *Daily average* (*last 30 days*, or fewer days for a younger history), *Current streak* (*goal 2h · Mon–Fri*, or *25m a day · …* without a goal) and *Longest streak* (*95 active days*). Label 12 pt grey, value 20 pt bold, line 11.5 pt grey |
| Heatmap | 52 weeks, Monday at the top, a column per week, square cells sized to the card (about 7 pt, 2 pt apart, radius 1.5); month names above the column where a month starts (not over a half month at the left edge), *M W F* on the left. Five levels: `control` for none, then the accent at 30, 50, 75 and 100 % (100 % at or above the goal, or 25 minutes without one). Coming days are left out. The chosen day has a white outline; a click chooses another. Below: *Tue 1 Dec · 48m · 2 sessions* and *Less ▪▪▪▪ Goal* (*25m* without a goal) |
| Tasks | *Week · Month · Year* (the calendar week, month or year so far); each task with *6 sessions*, the time, and a 3 pt bar against the biggest task. *No focus in this period* when empty |
| Day | the chosen day and its total; a row per session: the task (13 pt) with *09:10–09:35* below it (11.5 pt grey), the time on the right, and a grey ···. The board puts the times in front on one line; below the task, a long task name keeps its room next to *23 of 25m*. Stopped early reads *23 of 25m* in grey. Sessions kept before the end time was stored show their start plus the focused time. *No focus this day* when empty |
| ··· | *Change task…* opens a popover (no board): the task field, for a session that came from an app the checkbox *Always for Xcode · wisp* (it becomes your own rule in Setup, replacing a learned one), *Cancel* and *Save*. *Delete* asks first; the time comes off the day |

Setup (board 18.1) keeps the timer settings and the task rules, and adds:

| Part | Spec |
|---|---|
| Goal and streak | *Daily goal*: *Off · 1h · 2h · 3h · 4h · Custom*, Off by default, with the board's explanation below. *Custom* adds a *Custom goal* row with a stepper (15 minutes to 12 hours, in quarters). After seven active days, while no goal is set, one row asks *You average 1h 15m. Set a goal?* with *Not now* and *Set 1h 15m*; either answer (or setting a goal) makes it go for good. *Count streak on*: seven 26 pt round keys, Monday first, chosen ones in the accent colour (Monday to Friday by default), with the board's explanation |
| History | *Focus history*, *Focus history is stored only on this Mac.*, and *Clear history…* (danger), which asks first and is off while there is nothing to clear |

Settings → Focus (board 10.6): each rule shows *Geleerd* or *Zelf ingesteld*. *+ Koppeling toevoegen* opens a form inside the card, which the board doesn't show: an app menu (the running apps and *Andere…*), an optional project, the task, *Annuleren* and *Toevoegen*. Not built yet: the board's *Standaard* rules and sites (*Safari · trello.com*).

## Clipboard tab

One scrolling card in the fixed 150 pt area (board 5):

| Part | Spec |
|---|---|
| Row (46 pt) | a 28 pt grey tile with *URL*, *</>* or *Aa* (bold, grey); the text on one line (13 pt, code 12 pt monospaced, line breaks as ⏎); how long ago (11 pt grey: *nu*, *2 min*, *1 u*, *3 d*); a *Kopieer* key that reads *Gekopieerd* in the accent colour for a moment |
| Tab bar | a 190 pt search field *Zoek in klembord* just left of Settings |

States the board doesn't show: nothing copied yet (*Kopieer iets en het verschijnt hier.*), nothing found for a search, and the history switched off in Settings, each as the clipboard icon with a short grey line.

## Notes tab

Two cards in the fixed 150 pt area (board 6):

| Part | Spec |
|---|---|
| Left card (241 pt) | the notes, newest first: the first line (14 pt) and when (12 pt grey: *13:50*, *gisteren*, *28 okt*). A click puts a note in the editor (its row turns `activeTab`); right-click offers *Kopieer* and *Verwijderen* |
| Right card | a text field with *Typ een notitie…*; at the bottom *Alleen op deze Mac* and *Opslaan* (accent; ⌘↩) |
| Tab bar | *3 notities* just left of Settings |

Differences from the board: the bottom line reads *Alleen op deze Mac* instead of *Synct naar Notion* until the Notion integration exists. While a note is being edited it reads *Notitie bewerken* with a cross to stop. No notes yet: the pencil icon and *Je notities verschijnen hier.*

## System tab

Four equal cards in the fixed 150 pt area (board 7), each with a label (12 pt grey), a big value (24 pt bold) and a line at the bottom (12 pt grey):

| Card | Spec |
|---|---|
| Batterij | percentage, a 6 pt bar (`ok`, `badge` at 20 % or less on battery), *nog 6u 10m*, *Vol over 1u*, *Aan de lader* or *Geen batterij* |
| AirPods | the model name; *Links / Rechts / Case* with percentages, below 20 % in `warning`. Not connected: the AirPods icon and *Niet gekoppeld* |
| CPU | percentage, a line through the last 40 seconds (accent), *IntelliJ IDEA gebruikt 11%* (may wrap to two lines) |
| Opslag | free space in whole GB, a bar for what is used (accent), *vrij van 512 GB* |
| Tab bar | the Wi-Fi icon and network name; *Wi‑Fi* without Location access, *Wifi uit* when off |

## Departure tab

Two cards in the fixed 150 pt area (board 12):

| Part | Spec |
|---|---|
| Left card (332 pt) | *NAAR HUIS* or *NAAR {AFSPRAAK}* (10.5 pt) with a switch for public transport, car and bike; *Vertrek over* with the minutes (34 pt bold, white, `warning` when tight, `badge` when late); right *Thuis 16:21* (13 pt semibold) and the status (`ok` *Op tijd*, otherwise the delay or jam in `warning` or `badge`) |
| Route | chips (22 pt, `control`) split by chevrons, at most three plus *+1*: a grey *loop*, a yellow `nsYellow` *NS* with the track, a white badge with the line number with time and stop |
| Right card, public transport | *ALTERNATIEVEN*: up to three rows of time, *Trein → Bus 300*, *op tijd* / *+4 min* / *uitval*. A cancelled time is grey |
| Right card, car | *NU OF STRAKS*: now, +30 and +60 with their minutes, and the advice (*Wacht 60 min, scheelt 15 min* in `warning`, *Ga nu, wachten helpt niet* in `ok`). The board doesn't draw this card; built in the same style |
| Right card, bike | *BUIEN*: *Regen over 10 min* and *Ga nu of wacht 25 min*, or *Droog onderweg*. Also built without a board |

Not on the board: *Geen reis in zicht*, the prompt for a home address, the prompt for calendar access, and without an NS key the card says so instead of listing alternatives. Closed notch (board 11): the mode icon and minutes left of the camera, right of it *15:42 spoor 3*, *+15 file A15* or *regen 10 min* (`rain`). A trip goes before a GitHub status.

## GitHub tab

Two cards in the fixed 150 pt area (board 13):

| Part | Spec |
|---|---|
| Left card (306 pt) | a switch *Mijn PR's · 4 / Reviews · 2* (22 pt pills on `control`); rows of 25 pt: an indicator, the title (12.5 pt), *wisp #43* (11 pt grey), the status (11 pt medium). Scrolls inside the card. A click opens the pull request |
| Indicator and status | spinner and *2/5*; red *gefaald*; green *klaar*; orange *3 reacties* until you've seen them |
| Right card | *CONTRIBUTIONS*, *16 weken*; a grid of 16 × 7 in green levels; *dagen streak*, *commits/week* and *gemerged* (15 pt bold above 10.5 pt grey) |
| Tab | the pull request glyph (`WispGlyph`, SF Symbols has no match) with a blue `info` count of requested reviews |

Not on the board, in the same style: a failed row gets a second line with the failed job and ↗, which opens that run. Reviews have a blue dot and no check status. *Geen open pull requests*, *Niets te reviewen*, and a *Koppel GitHub* state like Mail's.

## Closed notch and mail peek

A status only shows while its tab is switched on in Settings → Notch.

On the closed notch the wings show one thing at a time, in this order: a running focus session (ring and time), an urgent status (a trip, CI failed, review requested, new comments; board 11), music (artwork and mini spectrum, boards 9.6), a calm status (a CI run going), unread mail (an envelope and the red count, board 8). Unread mail can be switched off in Settings → Gmail.

The rest waits behind the first, and a swipe with the mouse on the closed notch shows it (no board; Ahmad's description):

| Part | Spec |
|---|---|
| Gesture | two fingers sideways on the trackpad, one finger on a Magic Mouse; to the left shows the next. Only with the mouse on the closed notch: scrolls anywhere else stay with the other apps. Vertical swipes do nothing |
| Following | the content moves with the fingers. Each wing works like a small carousel: what passes the camera can't be seen. When the fingers lift it settles on the nearest alert; past the first or last it stretches at most 14 pt and springs back |
| Width | every alert keeps its own wing width (at most 96 + 12 pt, both wings equal). During a drag the width goes between the two alerts in proportion; after settling it springs to the new width with the open/close spring. Never wider than the alert that shows needs |
| Scroll wheel | one click is one alert, down or right for the next, with a short rest so a fast spin doesn't race through the list |
| Back | about 4 s after the mouse left, the most important alert shows again |
| Urgent | an urgent alert (focus, a trip, CI failed, a review, comments) that arrives while you browse takes you to it with the tick (for a GitHub alert only with *Tik-animatie* on; one tick when the GitHub event ticks too), or when the fingers lift. Music, a run going and unread mail don't |
| Gone | when the alert that shows goes, the next one takes its place (the one before, if it was the last) |
| Click | opens the tab of the alert that shows |
| Reduce Motion | no sliding or following: it switches at the end of the gesture |
| Page dots | only with the mouse on the closed notch and more than one alert; not with *Niet storen*, under a permission request or during the mail peek. Gone at once with the hover animation when the mouse leaves |
| Dot size and place | 3 × 3 pt, round, 4 pt apart (`Theme.pageDot`, `pageDotGap`), centred on the camera in the 4 pt the notch grows on hover, 0.5 pt above its bottom edge (`pageDotBottom`, derived from the hover growth so the dots follow it), so they sit fully below the camera and the notch grows no more than on hover. Smaller than the 4 pt first described: a 4 pt dot 3 pt above the edge would sit mostly in the camera cut-out, where there are no pixels |
| Dot colour | the alert that shows: white (`textPrimary`), full opacity; the others white at 32 % (`pageDotInactiveOpacity`). No accent or colour per kind |
| Dot behaviour | one per alert, in the list's order. During a swipe the opacity follows the fingers (both about 66 % halfway); the stretch at the ends changes nothing. A dot fades in or out where its alert comes or goes and the row stays centred. Not clickable, no hover effect. Under Reduce Motion they switch with the alert |

A status (`StatusWings`, board 11) has an icon and short text left of the camera and short text right of it, 12 pt semibold. Both wings are as wide as the wider one, because the window is centred on the camera. So every status is a word or a number, shorter than board 11, and the tab has the details: *CI* and *3/4* for a run, *CI* and *#47* in red for a failure, the icon with a blue dot and *Review* (or the count in blue and *Reviews*), the pull request and a comment count, and for a trip the countdown with one time or delay. A wing is at most 96 pt, and digits are measured and drawn at equal width, so a countdown or *3/4* doesn't move the notch unless it gains a digit. The notch drops 2 pt and springs back on a new event (*Tik-animatie*); CI gets a short flash of red or green. A click opens the tab it comes from. Everything stays quiet during a focus session with *Niet storen* and under a permission request, browsing included.

New mail peeks out of the notch (board 8): 420 × 132 pt, corner radius 26.

| Part | Spec |
|---|---|
| Top | a 38 pt avatar, the sender (15 pt semibold), *nu* on the right (12 pt grey), the subject below (13 pt) |
| Keys | three equal 30 pt keys: *Openen* (white, black text), *Verwijderen* and *Later* (`control`) |
| Timing | closes after 6 s, or after the close delay once the mouse has been on it |

The peek shows the subject only, not the first line of the message: wisp fetches headers, not bodies. It stays away while the panel is open, while a permission request waits, and during a focus session with *Niet storen*.

## Music tab

Two cards in the fixed 150 pt area (boards 9.1–9.6):

| Part | Spec |
|---|---|
| Left card (331 pt) | artwork 120 pt (radius 14); source app in small caps; title 15 pt semibold; artist · album; progress with elapsed and remaining time; glass previous / play-pause / next |
| Right card | *SPECTRUM* label, output quality on the right ("48 kHz · 32-bit"); 24 green bars (`ok`) from bass to treble; "Bas · Mid · Hoog" shares and the loudness in dB; volume slider at the bottom |
| Tab bar | the output device ("AirPods Pro") just left of Settings; it appears nowhere else |
| Closed notch | artwork left of the camera, an 8-band mini spectrum right of it |

| State | Board | What changes |
|---|---|---|
| Playing | 9.1 | bars move with the sound |
| Video in a browser | 9.2 | same, the video thumbnail as artwork, or a dark red tile with a play icon |
| Paused | 9.3 | flat grey dashes and *Gepauzeerd*; closed notch: grey dots, gone after a minute |
| Nothing playing | 9.4 | empty artwork, *Er speelt niets*, a white *Open Spotify* button; right card waits (*Wacht op geluid*) |
| Before permission | 9.5 | the right card asks *Laat wisp meeluisteren?* with *Toestaan* and *Niet nu* |

Deliberate differences from the boards:

- The source label is the app's name (*SPOTIFY*, *BRAVE BROWSER*). macOS reports the app, not the website, so it can't say *YOUTUBE · SAFARI*.
- The loudness reads "−10 dB" without the word *Luid*, so the line fits the card on one row; the word shows as a tooltip.
- The playback keys are glass (see [Glass](#glass)), not the solid white key of the boards.

## Settings window

A 760 × 620 pt window with the title bar drawn over it (boards 10.1–10.6), always dark:

| Part | Spec |
|---|---|
| Sidebar | 196 pt, `sidebar` fill, a 1 pt `cardBorder` line on its right. The wisp dot and name (16 pt semibold) below the window buttons, then the pages in groups (*Features*, *Connected*, 11 pt `textFaint`): SF Symbol or service icon + 13 pt label in 30 pt rows; the active page on `activeTab`, radius 8 |
| Page | black, 31 pt side margin. Title 26 pt bold, optional subtitle 13 pt grey, an action top right (*Add integration*: accent fill, white semibold) |
| Group | a 12 pt grey header, then a card: `card` fill, `cardBorder` 1 pt, radius 14; rows at least 46 pt, split by 1 pt `cardBorder` lines, 15 pt inside |
| Row | title 13 pt, optional 11.5 pt grey line below; on the right a switch, a pop-up, or a secondary button |
| Note | 11.5 pt grey text under the last group |

Built in the same style, not on the boards (open to a design):

- **Notch**: a tab's options open below its row (indented under the title, small switches) when you click the row. Rows move out of the way while you drag one (whole row is the handle); a switched-off tab's icon and title are dimmed. The Home tiles of board 10.1 come once GitHub, Notion and WHOOP exist.
- **Integrations** (board 10.3.4): *Needs attention* above *Connected*. *Add integration* opens its own window; adding puts a service in the list as *Set up in Manage*. ✕ takes it out, asking first when it is connected. Music works by itself and has no buttons. Connected services with choices of their own get a place in the sidebar, by name, with a red dot on a problem; the Integrations row counts what needs attention.
- **Calendar & weather**: without access, one row with *Give access* or *Open System Settings*. *Change* opens a search sheet.
- **Music**: macOS doesn't tell apps whether system audio is allowed, so the dot shows wisp's own switch (*On* / *Off*).
- **Focus**: with no learned rules, one row *No rules yet*.
- **General**: after a language change, the grey line says to restart and a *Restart* button appears next to the pop-up.

Settings → Departure (board 14) follows the board, plus *Reistijd naar je dienst*, moved here from Calendar & weather, and a row for calendar access when it is missing. The bike-or-car choice moved too: there is one *Standaard vervoer*. *On foot* is gone from it, as on the board. An NS key is added under Integrations, like Gmail's password.

Settings → GitHub (board 15) follows the board. Not connected, the account row offers *Gebruik GitHub CLI-login* (if `gh` is installed) and *Token toevoegen…*; *Alle (6)* opens a sheet with a checkbox per repository.

Settings → Music (board 10.5): the system-audio row reads *Aan* / *Uit*, not *Toegestaan*, because macOS doesn't tell apps whether it granted access. *Mini spectrum* and *Battery saver* are dimmed while the live spectrum is off.

## Add integration (board 10.3.1)

A 680 × 556 pt window over all of Settings, which dims to 60 % black. Search (⌘K), filter chips, the list on the left, the chosen service on the right, and ↑↓, ↩ and esc from the keyboard.

- It lists only services that work, so the counts are lower than on the board and a category without a service has no chip. Music works automatically and isn't listed.
- *Add …* puts the service in the list; *Manage* opens the Manage window. GitHub still has its own page.
- *Request an integration* opens a new GitHub issue in the browser.

## Manage window (boards 10.3.2, 10.3.3)

One 460 × 500 pt window for every service: icon, name and status, the fields, a help link, a privacy line, the buttons. Only the fields come from the service (`ManageSpec`).

| State | Status | Buttons |
|---|---|---|
| Empty | *Not connected* | Cancel, Connect (grey until the fields are complete) |
| Checking | *Checking*, fields locked | Cancel, *Checking…* |
| Failed | *Couldn't connect*, a red field and what to do | Cancel, Try again |
| Connected | *Connected*, the secret only as dots | Disconnect on the left, Done on the right |

- A key is checked with the service first and only stored when it works.
- To change a key, disconnect and fill it in again; the board has no edit state.
- The board's *checked 2 min ago* isn't shown yet: wisp keeps no time of the last check.

## Buttons

All in `Wisp/Design/Buttons.swift`, 28 pt high, radius 8 (board 0.2):

| Style | For | Fill |
|---|---|---|
| `AccentButtonStyle` | the one next step in a view | accent, white semibold text |
| `SecondaryButtonStyle` (`.settings` in Settings) | every other action | `controlHover`; `activeTab` on hover, `control` when pressed |
| `DangerButtonStyle` (`.danger`) | *Disconnect* | none, `redText`; a faint red behind it on hover and press |

Disabled, the fill drops to `control` (none for danger) and the text to `textDisabled`.

`IconButtonStyle` is the 28 × 28 pt icon-only button. `ServiceIcon`, `FilterChip`, `SearchField`, `FormField`, `StatusPill` and `ModalBackdrop` are in `Wisp/Design/` too. Buttons in a modal are 32 pt high.

`SegmentedControl` (`Wisp/Design/SegmentedControl.swift`) holds two to four fixed choices: a `control` track with radius 8, the chosen segment on `trackOff` with radius 6. Segments show words or, with a tooltip, icons. Disabled, the text drops to `textDisabled` and the chosen segment to `activeTab`.

## Glass

Small controls may use glass: Liquid Glass (`glassEffect`) on macOS 26, a frosted material with a thin light edge on older systems (`Wisp/Design/Glass.swift`). Glass is for keys only; the panel and the cards stay flat and black.

## Tab bar with More (boards 10.1.1, 10.1.2)

Up to 8 tabs fit. With more, the last spot becomes *… 4 ⌄* and holds the rest, in tab order; the arrow keys still walk through every tab. Its menu is 26 pt rows inside the panel, four at most before it scrolls, without the board's *More tabs* title, so the panel never grows.

Settings → Notch shows Home apart as the fixed first tab, and marks the rows that end up in *More*. A row still opens for its options, which board 10.1.1 leaves out. An integration's tab shows its letters.

## Home with 1 to 4 places (boards 10.1.3, 11.1, 11.2)

Places in the 572 × 150 pt area: small 281 × 70, medium 281 × 150, large 572 × 150. Four is 2 × 2, three is medium left with two small, two is two medium, one is large. *In progress* is one of the things to place, so leaving it out hides it. Until you choose, Home shows *In progress*, GitHub and Music.

Less room means less information, never smaller text. Settings → Notch has the plan and *Edit*; the chooser is a popover. Each thing appears once: picking one that is elsewhere swaps the two.

Not on Home yet: WHOOP (board 11.2) comes with its Settings page (board 10.9), Notion with its integration. *In progress* large is the medium card at full width for now. The next event uses today's calendar and says *Nothing planned* otherwise.

## An integration's tab (board 11.3)

Every integration's tab is built the same way (`IntegrationTab`): a 28 pt header with the service's tile, name, a dot and a status (*Synced 5 min ago*, grey *Connected · waiting for data*, red *Connection lost · since 09:12*) and *Open <service> ↗* on the right, above a 572 × 114 area. That area holds up to three equal `IntegrationMetric` tiles, a list of up to three rows (with Vercel), or an `IntegrationStateCard`: *No data yet* with *Refresh*, or *signed wisp out* with *Manage* and *Reconnect*. An integration's tab only exists while it is connected.

WHOOP: recovery with the last seven scores as bars (only today's in its zone colour: green from 67, yellow from 34, red below), sleep as a bar of deep, light, REM and awake, strain on its 0–21 scale. The board's strain goal isn't in WHOOP's API, so the line under strain shows the calories instead.

## Docker (boards 16–16.4)

Docker's tab doesn't use the 28 pt header of board 11.3: a *Projects* line with the source and *6 of 7 running* on the right sits above one card per Compose project (a container on its own is a card too). Three cards share the width; a fourth makes them scroll sideways at 184 pt each. A card has the name, `n/total` (red when something in it crashed or is unhealthy, *Stopped* when nothing runs), the folder, one dot per container (green running, red crashed, orange unhealthy, grey starting, a ring when stopped) and two keys: red *Restart api* for the container in trouble, *Open :3000* (a port that serves a web page inside the container, else the lowest) or *Open folder*, white *Start* for a stopped project, and a square stop key. A click on a card or a dot opens that container.

The detail (16.1) takes the tab bar's row for its back key and *project / service*, as on the board: the state in colour, image, port, *Up* or *Stopped … ago*, four keys (*Restart*, *Shell*, *Open :port* or *Open folder*, *Full logs*) and the last lines of the log, coloured by what they say (red for errors and stack frames, orange for warnings and retries), with CPU and memory while it runs. *Shell* and *Full logs* open Terminal.

The tab shows a cube, as on board 16, not the letters of board 0.2; the board's wide active tab with its name isn't built, the tab bar stays as it is. New in these boards and kept: white filled keys for the next step and a red filled key for a restart that fixes something, in the tab and the peek (`FillButtonStyle`), where board 0.2 has the accent colour and red text only. The closed notch shows a cube with a red count (crashed) or an orange one (unhealthy), and a spinner with *3/4* while a Compose project starts. *Pull / build 62%* isn't built: the engine only tells the client that started a pull or build how far it is, so wisp can't know.

## Vercel (boards 17–17.4)

Like Docker, the tab drops the 28 pt header of board 11.3; it follows the newer boards. The tab is called *Deploys* with a cloud, and *ahmad-sy1 · 3 projects* sits on the right of the tab bar. One 44 pt row per project, its newest deploy: a spinner, red or green dot, *rihlah · Building* (*Failed* in red, *Live* for production, *Ready* for a preview), *Preview · branch · #PR* while it builds and *Production · main · 12 min ago* after, and on the right the build's timer with *Logs*, a red *Why?*, or *Open*. Builds come first, then failures. More than three rows scroll.

A deploy's detail (17.1) takes the tab bar's row like Docker's: *website* and *Production · main*, the state, commit, duration and what is live now, *Redeploy*, *Commit*, *Open in browser*, and the build log's last lines. Not connected (17.2), the tab has a token field with *Connect* and *Get token*; that's why Vercel's tab exists as soon as Vercel is added, not only once connected as board 11.3 says. A token Vercel stops accepting shows 11.3's *signed wisp out* card; *Reconnect* brings back the token field.

The closed notch: a spinner with the build's time (it counts each second while it shows), a red cloud with *fail* until you open the tab, and a green cloud with *live* for ten seconds after a production deploy went live. A preview that gets ready stays quiet.

## Keyed integrations (boards 16, 17 (Stripe), 22, 23)

These boards were numbered 16–23 by the canvas export, next to the older 16–18 boards; the file names tell them apart (`16-home-tiles`, `17-stripe`, …).

**Settings (23)**: the page has its own build, not `SettingsPage`: a 17 pt title, a grey line on what wisp does and doesn't do, and the status as a thin capsule top right (*Connected · test mode* in green). One card holds the key (*Restricted key* in bold, a black field, *Test*, help text in grey); a second card holds checkboxes, as on the board, not the switches of the older pages. A grey note under it says how often wisp checks. Not on the board and added: the result of *Test* under the field, and *Remove key* in red under the help text.

**Tab (17)**: the board's header row (*Stripe* with *Test mode*, *Today · 7 days* on the right) is the tab bar's row, so the tabs stay on the left and *Test mode* with the switch sits on the right as a toolbar. A 180 pt card with *Revenue today*, the amount at 29 pt bold and *2 succeeded · 1 failed* in green and red, and a card with up to three payments: a dot, the amount in bold, *Succeeded · Visa 4242* or *Failed · card declined*, and the time (the weekday for *7 days*).

**Home (16)**: a tile is *Stripe · today* in grey, the amount at 20 pt bold, and *1 failed* in red (or *2 succeeded*) on the right. Home still has 1–4 places (board 11.1), so a tile takes one of them; board 16's 3 × 2 grid with *+ Add tile* isn't built. *Show tile on Home* in Settings adds the tile at the end, or in the last place when Home is full.

**Closed notch (22)**: only words, no icon: red *Stripe* with the amount for a failed payment (urgent, until you look), green *Stripe* with *+$20* for money that came in (calm, off by default).

## Resend (boards 16, 18 (Resend), 22, 23)

The board's header row (*Resend · Last 24 hours*, *All · Bounced*) is the tab bar's row, so the tabs stay and *Last 24 hours* with the switch sits on the right. A 140 pt card counts *Sent*, *Delivered* (green) and *Bounced* (orange); the other card lists the two newest emails: the subject in bold, *to address · time*, and a thin *Bounced* or *Delivered* capsule. The Home tile is *Resend · 24 h*, how many went out, and *1 bounced* in orange. The closed notch shows orange *Bounce* and the count. Settings → Resend is board 23's page with an API key and two checkboxes.

## Cal.com (boards 16, 19, 22, 23)

The board's header row (*Bookings · Cal.com*, *Open Cal.com*) is the tab bar's row, so the tabs stay and *Open Cal.com* sits on the right. A 230 pt card for the next booking: *Next · today* with *in 9 h 46 min* in blue, the times at 21 pt bold, the title, *with Name · Cal Video*, and *Join* in the accent colour when there's a video link. The other card lists the next two after it with the weekday and day on the left. The Home tile is *Cal.com · next*, the start time (the day when it isn't today), and the length. The closed notch shows *10 min* and a blue *Join*. Settings → Cal.com is board 23's page with an API key and two checkboxes.

## n8n (boards 16, 21, 22, 23)

The board's header row (*n8n · localhost:5678*, *● Running*) is the tab bar's row, so the tabs stay and the server with *● Running* (red *Not reachable*) sits on the right. A 170 pt card with *Failed runs today*, the count at 40 pt bold (red when above zero) and *of 2 runs · last 00:30*; the other card lists the two workflows that ran last: a dot, the name in bold, *Error in Fout: test fout* or *Succeeded · manual*, and the time. The Home tile is *n8n · today*, the count in red and *failed run*. The closed notch shows red *n8n* and *Failed*. Settings → n8n is board 23's page with an API key; not on the board and added: a *Server* row above the checkboxes, because n8n runs wherever you host it.

## Language

The interface is English, with Dutch as the first translation; wisp follows the Mac's language unless one is picked in Settings ([#12](https://github.com/ahmad-sy1/wisp/issues/12)). The boards and the texts quoted in this document are the Dutch version; the English text is in `Wisp/Resources/Localizable.xcstrings`. Keep interface text short (Dutch runs about a third longer than English, so check that it fits) and don't build text into images. Code, comments, commit messages and these documents are in English.
