# Privacy policy (draft)

> Draft, not published and not checked by a lawyer. Fill in what stands between ‹ ›.

*Last changed: ‹date›*

wisp is a Mac app made by Ahmad Alasmi. It has no account, no servers and no analytics. I don't receive any of your data.

## What stays on your Mac

| What | Where |
|---|---|
| Keys, passwords and tokens of the services you connect | your macOS Keychain |
| Notes, the last 20 texts you copied, your focus history | `~/Library/Application Support/wisp`, readable only by your user account |
| Settings, including your home address if you enter one | wisp's preferences file |
| Calendar events, Claude Code sessions, what is playing | read while wisp needs them, not stored |
| Sound, for the live spectrum | analysed in memory, never recorded |

**Clipboard history** is on until you switch it off in Settings. wisp skips what password managers mark as secret, but it can't recognise every password: one you copy from an ordinary text or web page is kept like any other text until you remove it or 20 newer ones push it out.

## What leaves your Mac

wisp talks directly to these services, and only for the features you use. What they do with it is in their own privacy policies.

| Service | When | What it gets |
|---|---|---|
| Google (Gmail) | after you connect it | your address and app password to sign in; *Delete* moves a message to the trash |
| GitHub, Vercel, Stripe, Resend, Cal.com, WHOOP ‹Notion, n8n› | after you connect them | your key or token, and the requests for what wisp shows; *Redeploy* asks Vercel to deploy again |
| Open-Meteo | weather in the Calendar tab, a place search, rain on a trip | coordinates; the name you search for |
| Apple Maps | departure times, only with a home address set | your home address, event locations and travel times |
| NS | departure times by public transport, only with your own NS key | the coordinates of start and destination |
| OVapi | live bus and tram times | stop codes. This service has no encryption, so others on your network could read them |
| Buienradar | rain during a trip | a rounded location |

Like any internet service, they also see your IP address. Docker is read through a socket on your own Mac.

## Permissions

wisp asks macOS for Calendar (to show your day), System Audio Recording (for the spectrum) and Location (only because macOS needs it to give the name of your Wi-Fi network; wisp doesn't read where you are). You can refuse each one.

## Removing your data

Disconnect a service in Settings and wisp deletes its key. To remove the rest, delete the app, the folder `~/Library/Application Support/wisp` and wisp's preferences (`defaults delete com.ahmadalasmi.wisp`).

## The website and downloads

‹The website has no cookies and no analytics.› Downloads come from GitHub, which sees your IP address.

## Questions

Write to ‹contact address›. In the Netherlands you can also complain to the Autoriteit Persoonsgegevens.
