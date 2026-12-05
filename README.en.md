# Hermes in your pocket

An iPhone client and a small HTTP channel to talk to your own
[Hermes](https://github.com/NousResearch/hermes-agent) agent from your phone.

It is not a service, it is a recipe: your server, your Hermes, your key. Nobody
in between.

```
 iPhone  ──HTTPS──►  channel (Python, ~200 lines)  ──►  hermes chat -c <session>
```

*Leer en español: [README.md](README.md) · En français : [README.fr.md](README.fr.md)*

---

## What it does

Hermes lives on a machine. This app gives you a chat screen on your phone with
voice notes and files, against that same agent: same memory, same tools, same
permissions.

| Yes | No |
|---|---|
| Persistent conversation thread | Multiple users per server |
| Voice notes, transcribed | Voice replies (yet) |
| Files in both directions | Push notifications |
| Several Hermes profiles | Accounts or billing |
| Long jobs queued and cancellable | Encryption beyond HTTPS |

One key, one owner. The channel is not meant to be shared: whoever holds the
token holds the whole agent, with access to the machine.

## What you need

On the server: Hermes installed (`hermes --version`), Python 3.9+ (standard
library only, no dependencies), and a domain with HTTPS in front — iOS will not
talk to anything else.

On the Mac: Xcode 16+, iOS 17 on the simulator or the phone.

## Install the server

```bash
git clone <this repo>
cd hermes-mobile/server
./install.sh
```

The installer generates the key, writes the config and leaves a user systemd
service called `hermes-canal`. It prints the token and a `curl` check at the end.

Settings live in `~/.hermes-canal/config.env`: port, sessions, working directory,
timeouts. Voice transcription is optional and uses OpenRouter; without a key the
app still works for text and files.

### HTTPS

With Caddy, two lines:

```
app.yourdomain.com {
    reverse_proxy 127.0.0.1:8770
}
```

With Traefik, a router pointing to `http://127.0.0.1:8770`. No domain handy?
`your-ip.nip.io` resolves to your IP and works for day one.

## Build the app

```bash
cd ios
xcodegen generate
open HermesPhone.xcodeproj
```

No XcodeGen? Create a blank iOS app in Xcode and drag the files from
`ios/Sources/`. Then enter the server address and the key; both are stored in the
phone keychain.

To install it on the iPhone without the App Store, use an Ad Hoc profile with your
developer account. Steps in `ios/README.md`.

The interface follows the phone language: Spanish, English and French.


### Installing on the iPhone

| Route | Duration | Who does it |
|---|---|---|
| Simulator on the Mac | as long as the session | anyone, no account |
| Free Apple ID | 7 days, reinstall | anyone with a Mac |
| Ad Hoc profile | 1 year, up to 100 devices | a $99 account |
| TestFlight | 90 days per build | a $99 account |

TestFlight is best for sharing: one developer account lets a hundred people install
without a Mac, without an account and without the seven-day limit. Each build
expires after 90 days and a new one must be uploaded.

For your own stable use, the Ad Hoc profile is the least bother: signed once,
valid for a year.

The app always asks for the server address and key on first launch, so one build
works for any channel installation.

## API, if you want your own client

Every route asks for `Authorization: Bearer <token>` except `/salud` and
`/descarga`.

| Route | What it does |
|---|---|
| `GET /salud` | Health check |
| `POST /hablar` | `{"texto": "...", "sesion": "iphone", "adjuntos": [paths]}` and waits |
| `POST /trabajo` | Same, answers an id immediately |
| `GET /trabajo/<id>` | Job status and result |
| `POST /trabajo/<id>/cancelar` | Cancel a running job |
| `POST /adjuntar` | `{"nombre": "...", "datos": "<base64>"}` |
| `GET /archivos` | File list |
| `GET /descarga/<path>` | Download a file |

Voice notes are transcribed automatically: send audio in `adjuntos` with no
`texto` and the server turns it into text before the agent sees it.

## Security

- The token is the only door. 48 characters, mode `600`. If it leaks, delete the
  file and restart the service to rotate it.
- Uploads and downloads are confined to the channel's two folders.
- The agent runs with your permissions. If your user can wipe the machine, so can
  the channel. Do not expose it without HTTPS and do not hand out the token.

## Status

It works and gets used daily, but it is deliberately small: one Python file and a
SwiftUI app. No dependencies, no database, no third-party services.

Missing, in order of usefulness: push notifications, token-by-token streaming,
and voice replies.

## Translations

Spanish, English and French are in. More languages are welcome: the strings live
in `ios/Sources/Textos.swift`, one dictionary per language. Send a pull request
and it goes in.

## License

MIT. Use it, change it, publish it.
