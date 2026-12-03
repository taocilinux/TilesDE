#!/bin/sh
# Run on the phone with sudo from this directory: sudo sh install.sh
set -e
D="$(cd "$(dirname "$0")" && pwd)"
install -Dm755 "$D/hydrogende-session" /usr/local/bin/hydrogende-session
install -Dm755 "$D/hydrogende-shell" /usr/local/bin/hydrogende-shell
install -Dm644 "$D/sway.conf" /etc/hydrogende/sway.conf
install -Dm644 "$D/hydrogende.desktop" /usr/share/wayland-sessions/hydrogende.desktop
echo "HydrogenDE session installed. Log out and pick HydrogenDE at the greeter."
