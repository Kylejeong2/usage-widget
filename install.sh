#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"

LABEL=dev.local.usagewidget
APP=/Applications/UsageWidget.app
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
pkill -x UsageWidget 2>/dev/null || true

if [[ "${1:-}" == "--uninstall" ]]; then
    rm -f "$AGENT"
    rm -rf "$APP"
    echo "Uninstalled Usage Widget"
    exit 0
fi

./build.sh
rm -rf "$APP"
cp -R build/UsageWidget.app "$APP"

mkdir -p "$(dirname "$AGENT")"
cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>Program</key><string>$APP/Contents/MacOS/UsageWidget</string>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key>
    <dict>
        <key>SuccessfulExit</key><false/>
    </dict>
    <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST

launchctl bootstrap "$DOMAIN" "$AGENT"
echo "Installed $APP and started it at login via $AGENT"
