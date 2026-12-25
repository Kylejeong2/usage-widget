# Usage Widget

A macOS menu bar app that shows how much usage you have left on Claude, ChatGPT Codex, and Grok. Click the gauge icon in the menu bar to see each limit, how much of it is left, and when it resets.

## Requirements

- macOS 14 or later
- A Swift 5.9 or later toolchain, from Xcode or the Xcode Command Line Tools (`xcode-select --install`)
- For Claude: Claude Code, signed in (`claude`)
- For Codex: the Codex CLI, signed in (`codex login`)
- For Grok: a grok.com account. You sign in inside the app.

## Install

From the repository root, run:

```sh
./install.sh
```

The script does four things:

1. Stops any running copy of the app.
2. Builds a release version with `build.sh`.
3. Copies the app to `/Applications/UsageWidget.app`.
4. Writes a launch agent to `~/Library/LaunchAgents/dev.local.usagewidget.plist` and loads it, which starts the app.

The gauge icon appears in the menu bar a few seconds later. To show Grok usage, click **Sign In…** under Grok and sign in to grok.com in the window that opens. When you close the window, the app refreshes Grok.

## How the app stays running

The launch agent keeps the app running in the background:

| Event | What happens |
| --- | --- |
| You log in | The app starts. |
| The app crashes or is force-quit | launchd starts it again within about 10 seconds. |
| You click **Quit Usage** (⌘Q) | The app stays closed until your next login. |

The app has no Dock icon or app menu. It lives only in the menu bar.

To start the app again after you quit it, without logging out:

```sh
launchctl kickstart gui/$(id -u)/dev.local.usagewidget
```

To check whether launchd is running the app:

```sh
launchctl print gui/$(id -u)/dev.local.usagewidget | grep -E "state|pid"
```

## Update

After you change the code or pull new commits, run the installer again:

```sh
git pull
./install.sh
```

The installer replaces the app in `/Applications` and restarts it. Your Grok sign-in is kept.

## Uninstall

```sh
./install.sh --uninstall
```

This stops the app, unloads the launch agent, and deletes both `/Applications/UsageWidget.app` and the launch agent file.

The Grok sign-in and the Grok debug file are kept. To delete them too, run:

```sh
rm -rf ~/Library/Application\ Support/UsageWidget \
  ~/Library/WebKit/dev.local.usagewidget \
  ~/Library/HTTPStorages/dev.local.usagewidget \
  ~/Library/HTTPStorages/dev.local.usagewidget.binarycookies \
  ~/Library/Caches/dev.local.usagewidget
```

## Using the panel

- Each provider shows one row per limit. The bar shows how much is left, so a full bar means the limit is unused.
- Text turns orange when less than 30% of a limit is left, and red when less than 10% is left. **Used up** means the limit is spent.
- The refresh icon next to a provider refreshes only that provider. Hover over it to see when it last updated.
- The open icon opens that provider's usage page in your browser.
- **Refresh All** (⌘R) refreshes every provider.

The app also refreshes every provider every 5 minutes. When you open the panel, it refreshes each provider whose data is more than a minute old.

## Where the data comes from

| Provider | Endpoint | Login used |
| --- | --- | --- |
| Claude | `https://api.anthropic.com/api/oauth/usage` | The Claude Code token in the macOS Keychain item `Claude Code-credentials`, read with `/usr/bin/security` |
| ChatGPT Codex | `https://chatgpt.com/backend-api/wham/usage` | The Codex token in `~/.codex/auth.json` |
| Grok | `https://grok.com/rest/rate-limits`, called from a hidden page of `https://grok.com/dashboard` | grok.com cookies stored in the app's own WebKit storage |

The app only reads the Claude and Codex tokens. It never refreshes them or writes them, and it sends each token only to the service it came from. The Claude and Codex endpoints are the ones their own apps use. They aren't documented and can change without notice.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| No gauge icon in the menu bar | Run `launchctl kickstart gui/$(id -u)/dev.local.usagewidget`. If the icon still doesn't appear, run `./install.sh` again. If the menu bar is crowded, the icon can be hidden behind the notch. |
| Claude or Codex says the token expired | Run `claude` or `codex` once so it refreshes its own token, then click the refresh icon. |
| macOS asks whether `security` can access the Keychain | Click **Always Allow**. The app reads the Claude Code token through `/usr/bin/security`. |
| Grok asks you to sign in again | Click **Sign In…** under Grok. Sessions on grok.com expire from time to time. |
| Grok says "Signed in, but no usage numbers found" | grok.com probably changed its API. The app writes what it received after each Grok refresh to `~/Library/Application Support/UsageWidget/grok-debug.json`. Use that file to update `GrokParser` in `Sources/UsageWidget/GrokClient.swift`. |

To see the app's log messages, run:

```sh
log stream --process UsageWidget
```

## Development

To build without installing:

```sh
./build.sh
open build/UsageWidget.app
```

`build.sh` runs `swift build -c release`, wraps the binary in `build/UsageWidget.app` with an `Info.plist` that hides the Dock icon, and signs the app ad hoc. If the installed copy is running, quit it first so you don't have two icons.

To render the panel with live data to `panel-light.png` and `panel-dark.png` without opening the menu bar, run:

```sh
build/UsageWidget.app/Contents/MacOS/UsageWidget --snapshot <dir>
```

The app writes both images to `<dir>` and quits.

| File | Contents |
| --- | --- |
| `UsageWidgetApp.swift` | The app entry point and the menu bar item |
| `UsagePanel.swift` | The panel UI |
| `UsageStore.swift` | Per-provider state, refresh scheduling |
| `ClaudeClient.swift`, `CodexClient.swift`, `GrokClient.swift` | One fetcher per provider |
| `Models.swift` | Shared types and helpers |
| `Snapshot.swift` | The `--snapshot` renderer |
