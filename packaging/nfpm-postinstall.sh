#!/bin/sh
set -e

if command -v systemd-sysusers >/dev/null 2>&1; then
  systemd-sysusers /usr/lib/sysusers.d/alphactl.conf || true
fi

if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
  systemctl daemon-reload || true
fi

cat <<'EOF'
alphactl installed.
Add your user to the alphactl group and enable the socket:
  sudo usermod -aG alphactl "$USER"
  sudo systemctl enable --now alphactld.socket
Log out completely and back in for group membership to take effect.
Verify access with: alphactl status
EOF
