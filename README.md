# Usage Widget

A macOS menu bar app that shows how much of each AI coding plan's usage you have left.

| Provider | Data source | Sign-in |
| --- | --- | --- |
| Claude | `api.anthropic.com/api/oauth/usage` with the Claude Code login from the Keychain | Run `claude` and sign in |
| ChatGPT Codex | `chatgpt.com/backend-api/wham/usage` with `~/.codex/auth.json` | Run `codex login` |
| Grok | grok.com, loaded in a background web view | Click **Sign In…** under Grok in the panel |

Usage refreshes every 5 minutes, and again when you open the panel if the data is more than a minute old. Each provider has its own refresh button, and **Refresh All** (⌘R) refreshes every provider.

## Build and run

```sh
./build.sh
open build/UsageWidget.app
```

To keep it, move `build/UsageWidget.app` to `/Applications`. To start it at login, add it in System Settings → General → Login Items.

To render the panel to `panel-light.png` and `panel-dark.png` without opening the menu bar, run:

```sh
build/UsageWidget.app/Contents/MacOS/UsageWidget --snapshot <dir>
```

## Troubleshooting

- After a token expires, run `claude` or `codex` once to refresh it. The app only reads tokens and never writes them.
- Grok has no documented usage API. After each Grok refresh, the app writes what it found to `~/Library/Application Support/UsageWidget/grok-debug.json`. Use that file to adjust `GrokParser` if no numbers appear.
