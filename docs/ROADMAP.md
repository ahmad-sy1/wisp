# Roadmap

What is planned, roughly in order. Every item becomes its own branch and pull request; bigger ones get a GitHub issue first.

## Next

| Item | Notes | Tracking |
|---|---|---|
| **Files tab** | The drop zone, restyled. | |
| **Focus task rules: sites and defaults** | Adding app/project rules is done; browser sites as a source (needs Automation) and *Default* rules are left. Board 10.6. | [#27](https://github.com/ahmad-sy1/wisp/issues/27) |
| **Integrations rework** | The last pieces are in review: Notion ([#77](https://github.com/ahmad-sy1/wisp/pull/77)), n8n ([#78](https://github.com/ahmad-sy1/wisp/pull/78)), the *Focus* tile ([#84](https://github.com/ahmad-sy1/wisp/pull/84)), and WHOOP's Settings page and tile ([#85](https://github.com/ahmad-sy1/wisp/pull/85)). Everything else on boards 0.2, 10.1–10.3, 10.10, 11.1–11.3 and 16–23 is done. | |
| **Own sounds** | Short, quiet system-like sounds. The app icon is done (board 0.1). | |
| **First signed release** | `./scripts/release.sh` once the main tabs are in. See [RELEASING.md](RELEASING.md) and the [launch checklist](LAUNCH.md). | |

## Later

- **Departure**: NDW open data for the road a jam is on; a choice of route for repeated trips; other countries' providers behind `TravelProvider`.

## Decided against

- **Song lyrics** (LRCLIB): built and removed again. The spectrum is enough, and no song data needs to leave the Mac.
- **"Up next" in the Music tab**: macOS doesn't expose the queue of Spotify or YouTube.
- **Tab bar next to the camera**: would save about 38 pt of height, but the space under the camera stays as it is.
- **System alerts in the notch** (AirPods connected, low battery, audio switching, volume): macOS doesn't let an app hide its own alerts or other apps' notifications, so they would show twice. To get mail only in the notch, switch off the Gmail or Mail notifications in System Settings; wisp's own peek stays.
