#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"

LABEL=dev.local.usagewidget
APP="$HOME/Applications/UsageWidget.app"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

if (( $# > 1 )) || [[ $# == 1 && "$1" != "--uninstall" ]]; then
    echo "Usage: ./install.sh [--uninstall]" >&2
    exit 2
fi

if [[ -f "$AGENT" ]]; then
    program=$(plutil -extract Program raw "$AGENT")
    if [[ "$program" == "/Applications/UsageWidget.app/Contents/MacOS/UsageWidget" ]]; then
        APP=/Applications/UsageWidget.app
    fi
fi

if [[ -e "$APP" ]]; then
    identifier=$(plutil -extract CFBundleIdentifier raw "$APP/Contents/Info.plist")
    if [[ "$identifier" != "$LABEL" || ! -w "${APP:h}" ]]; then
        echo "Cannot safely replace or remove $APP" >&2
        exit 1
    fi
fi

if (( $# == 0 )); then
    ./build.sh
    mkdir -p "${APP:h}" "${AGENT:h}"
fi

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true

if [[ "${1:-}" == "--uninstall" ]]; then
    rm -f "$AGENT"
    rm -rf "$APP"
    echo "Uninstalled Usage Widget"
    exit 0
fi

rm -rf "$APP"
cp -R build/UsageWidget.app "$APP"

cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>Program</key><string></string>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key>
    <dict>
        <key>SuccessfulExit</key><false/>
    </dict>
    <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST

plutil -replace Program -string "$APP/Contents/MacOS/UsageWidget" "$AGENT"
launchctl bootstrap "$DOMAIN" "$AGENT"
echo "Installed $APP and started it at login via $AGENT"
