# Usage Widget

See how much Claude, ChatGPT Codex, or Grok usage you have left and when each limit resets. Usage Widget runs in the macOS menu bar. You can use any combination of the three services.

## Try it locally

You need macOS 14 or later and Swift 5.9 or later. If you don't have Xcode or the Command Line Tools, run `xcode-select --install` first.

From the repository root, build and open the app.

```sh
./build.sh
open build/UsageWidget.app
```

Click the gauge in the menu bar, then **Choose Providers**. Select the services you use. The app remembers your choices. To change them later, open **Providers**.

| Provider | How to sign in | What the widget reads |
| --- | --- | --- |
| Claude | Run `claude` and sign in to Claude Code. | The `Claude Code-credentials` Keychain item through `/usr/bin/security`. macOS may ask for permission. |
| ChatGPT Codex | Run `codex login` and sign in with ChatGPT. | The access token and account ID in `~/.codex/auth.json`. Keychain-only and API key logins are unsupported. |
| Grok | Click **Sign In…** under Grok. Sign in to grok.com and close the window. | The Grok session in the app's own WebKit storage. |

A full bar means you have the entire allowance left. The widget checks enabled providers every five minutes. Opening the panel refreshes results more than a minute old. Click the circular arrow to refresh one provider or press **⌘R** to refresh all enabled providers.

## Start at login

If you opened the local build, choose **Quit Usage** first. Run the installer from the repository root.

```sh
./install.sh
```

The installer builds the app, copies it to `~/Applications/UsageWidget.app`, and starts it with a per-user launch agent. If your existing launch agent points to `/Applications/UsageWidget.app`, the installer updates that copy in place.

To update, pull the latest changes and run `./install.sh` again. If you upgraded from a version without a provider picker, choose your providers once.

After a crash, macOS restarts the app. **Quit Usage** keeps it closed until your next login. To restart it sooner, run this command.

```sh
launchctl kickstart "gui/$(id -u)/dev.local.usagewidget"
```

## Remove the app

```sh
./install.sh --uninstall
```

This removes the installed app and `~/Library/LaunchAgents/dev.local.usagewidget.plist`. It leaves your provider choices, Grok session, and CLI logins intact. Older builds may have saved dashboard data in `~/Library/Application Support/UsageWidget/grok-debug.json`. Delete that file if you no longer need it.

## Data access and troubleshooting

Usage Widget is an unofficial client. It checks only the providers you enable. Disabling a provider stops future checks and leaves its login intact.

- Claude and Codex requests go to `api.anthropic.com/api/oauth/usage` and `chatgpt.com/backend-api/wham/usage`, respectively. The widget reads existing tokens. If a token expires, run the corresponding CLI to renew it, then refresh the panel.
- Grok loads `grok.com/dashboard` in a hidden WebKit view and reads the `get-sand-usage-status` response. For accounts without included usage, it checks `/rest/rate-limits`. If prompted, sign in again inside the widget.

These endpoints can change without notice. If the widget can't read a limit, click the arrow next to the provider to check its dashboard. When reporting a problem, omit tokens, cookies, and raw dashboard responses.

## Development

`./build.sh` packages the Swift release binary as an ad hoc signed app. To render the panel in light and dark mode, quit any running copy and run the following command.

```sh
build/UsageWidget.app/Contents/MacOS/UsageWidget --snapshot build
```

The images in `build/panel-light.png` and `build/panel-dark.png` show live data for your enabled providers. Review them before sharing.

## License

[MIT](LICENSE)
