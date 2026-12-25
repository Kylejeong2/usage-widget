# Usage Widget

A macOS menu bar app that shows how much of each AI coding plan's usage you have left.

| Provider | Data source | Sign-in |
| --- | --- | --- |
| Claude | `api.anthropic.com/api/oauth/usage` with the Claude Code login from the Keychain | Run `claude` and sign in |
| ChatGPT Codex | `chatgpt.com/backend-api/wham/usage` with `~/.codex/auth.json` | Run `codex login` |
| Grok | grok.com, loaded in a background web view | Click **Sign In…** under Grok in the panel |

Usage refreshes every 5 minutes, and again when you open the panel if the data is more than a minute old. Each provider has its own refresh button, and **Refresh All** (⌘R) refreshes every provider.

## Install

```sh
./install.sh
```

This builds the app, copies it to `/Applications/UsageWidget.app`, and adds a launch agent at `~/Library/LaunchAgents/dev.local.usagewidget.plist`. The agent starts the app at login and restarts it if it crashes. **Quit Usage** in the panel keeps it closed until your next login. Run `./install.sh` again after you change the code.

To remove the app and the launch agent:

```sh
./install.sh --uninstall
```

## Build without installing

```sh
./build.sh
open build/UsageWidget.app
```

To render the panel to `panel-light.png` and `panel-dark.png` without opening the menu bar, run:

```sh
build/UsageWidget.app/Contents/MacOS/UsageWidget --snapshot <dir>
```

## Troubleshooting

- After a token expires, run `claude` or `codex` once to refresh it. The app only reads tokens and never writes them.
- Grok has no documented usage API. After each Grok refresh, the app writes what it found to `~/Library/Application Support/UsageWidget/grok-debug.json`. Use that file to adjust `GrokParser` if no numbers appear.
