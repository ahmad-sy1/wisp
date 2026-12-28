# Roadmap

What is planned, roughly in order. Every item becomes its own branch and pull request; bigger ones get a GitHub issue first.

## Next

| Item | Notes | Tracking |
|---|---|---|
| **Focus history** | Five steps: the history and its logic (done), the Week page in the Focus tab (boards 4.1, 4.2; done), Settings → Focus with History · Setup, goal and streak days (boards 18, 18.1; done), changing or deleting a session (this step), and the *Focus* Home tile (board 11.4). | |
| **Files tab** | The drop zone, restyled. | |
| **Focus task rules: sites and defaults** | Adding app/project rules is done; browser sites as a source (needs Automation) and *Default* rules are left. Board 10.6. | [#27](https://github.com/ahmad-sy1/wisp/issues/27) |
| **Integrations rework** | Boards 0.2, 10.1.1–10.1.3, 10.3.1–10.3.4, 10.9, 10.10 and 11.1–11.3, one pull request per step: the design system (colours, corners, buttons done; the rest arrives with the parts below), *Add integration*, one Manage window, the Integrations page and sidebar (done), the Notch page with *More*, Home with 1–4 places (done), the integration tab with WHOOP (this step); next WHOOP's Settings page and Home tile (boards 10.9, 11.2), then Notion, Resend, Cal.com, Stripe and n8n one by one (Stripe, Resend and Cal.com done; Notion: this step, boards 16, 20, 23). Docker and Vercel are done (boards 16–17.4). | |
| **Notion with OAuth** | The internal integration secret works now; a public release needs *Sign in with Notion*. See [INTEGRATIONS.md](INTEGRATIONS.md#later-notion-with-oauth). | |
| **Own sounds** | Short, quiet system-like sounds. The app icon is done (board 0.1). | |
| **First signed release** | `./scripts/release.sh` once the main tabs are in. See [RELEASING.md](RELEASING.md) and the [launch checklist](LAUNCH.md). | |

## Later

- **Departure**: NDW open data for the road a jam is on; a choice of route for repeated trips; other countries' providers behind `TravelProvider`.

## Decided against

- **Song lyrics** (LRCLIB): built and removed again. The spectrum is enough, and no song data needs to leave the Mac.
- **"Up next" in the Music tab**: macOS doesn't expose the queue of Spotify or YouTube.
- **Tab bar next to the camera**: would save about 38 pt of height, but the space under the camera stays as it is.
- **System alerts in the notch** (AirPods connected, low battery, audio switching, volume): macOS doesn't let an app hide its own alerts or other apps' notifications, so they would show twice. To get mail only in the notch, switch off the Gmail or Mail notifications in System Settings; wisp's own peek stays.
