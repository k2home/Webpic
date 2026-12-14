#!/usr/bin/env bash
# Richtet den systemd-Service für Webpic ein und startet ihn.
#
# Wird von install.sh und update.sh aufgerufen; manuell auch möglich:
#   ./setup-service.sh
#
# Strategie (der Service soll immer automatisch starten):
#   1. systemd-USER-Service (~/.config/systemd/user/webpic.service):
#      der Standardfall. Zusätzlich wird enable-linger gesetzt, damit
#      der Service auch nach dem Logout und nach dem Reboot läuft.
#   2. Fallback systemd-SYSTEM-Service
#      (/etc/systemd/system/webpic.service), wenn der User-Service nicht
#      startet – z. B. root per SSH ohne User-Session-Bus. Dafür muss
#      root oder sudo verfügbar sein.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

if ! command -v systemctl >/dev/null 2>&1; then
  echo "FEHLER: systemctl wurde nicht gefunden (kein systemd?)."
  echo "Der Service kann hier nicht automatisch eingerichtet werden."
  echo "Manuell starten:  cd $DIR && node server.js"
  exit 1
fi

NODE_BIN="$(command -v node)"
if [ -z "$NODE_BIN" ]; then
  echo "FEHLER: node wurde nicht gefunden. Bitte install.sh erneut ausführen."
  exit 1
fi

SUDO=""
if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
fi

# --- 1. User-Service (Standardfall) ---
UNIT_DIR="$HOME/.config/systemd/user"
mkdir -p "$UNIT_DIR"
cat > "$UNIT_DIR/webpic.service" <<EOF
[Unit]
Description=Webpic Bilder-Viewer
After=network.target

[Service]
WorkingDirectory=$DIR
ExecStart=$NODE_BIN server.js
Restart=on-failure

[Install]
WantedBy=default.target
EOF

if systemctl --user daemon-reload 2>/dev/null && systemctl --user enable --now webpic.service 2>/dev/null; then
  # Linger: der User-Service startet auch ohne aktive Login-Session
  # (und nach dem Reboot) – damit "automatisch starten" wirklich gilt.
  loginctl enable-linger "$(id -un)" 2>/dev/null || true
  # Älteren System-Service (falls vorhanden) entfernen, damit nicht
  # zwei Instanzen auf demselben Port laufen
  if [ -f /etc/systemd/system/webpic.service ]; then
    $SUDO systemctl disable --now webpic.service 2>/dev/null || true
    $SUDO rm -f /etc/systemd/system/webpic.service 2>/dev/null || true
    $SUDO systemctl daemon-reload 2>/dev/null || true
  fi
  echo "Service webpic (User-Service) eingerichtet und gestartet."
  echo "Logs:  journalctl --user -u webpic.service -f"
  exit 0
fi

echo "User-Service nicht verfügbar – System-Service wird eingerichtet..."

# --- 2. System-Service (root oder sudo nötig) ---
if [ "$(id -u)" -ne 0 ] && ! command -v sudo >/dev/null 2>&1; then
  echo "FEHLER: Weder root noch sudo verfügbar – der System-Service kann nicht eingerichtet werden."
  echo "Manuell starten:  cd $DIR && node server.js"
  exit 1
fi

if ! {
  echo "[Unit]"
  echo "Description=Webpic Bilder-Viewer"
  echo "After=network.target"
  echo ""
  echo "[Service]"
  echo "WorkingDirectory=$DIR"
  echo "ExecStart=$NODE_BIN server.js"
  echo "Restart=on-failure"
  if [ "$(id -u)" -ne 0 ]; then
    echo "User=$(id -un)"
    echo "Group=$(id -gn)"
  fi
  echo ""
  echo "[Install]"
  echo "WantedBy=multi-user.target"
} | $SUDO tee /etc/systemd/system/webpic.service >/dev/null 2>&1; then
  echo "FEHLER: /etc/systemd/system/webpic.service konnte nicht geschrieben werden."
  echo "Manuell starten:  cd $DIR && node server.js"
  exit 1
fi

if $SUDO systemctl daemon-reload 2>/dev/null && $SUDO systemctl enable --now webpic.service 2>/dev/null; then
  if [ -n "$SUDO" ]; then
    echo "Logs:  $SUDO journalctl -u webpic.service -f"
  else
    echo "Logs:  journalctl -u webpic.service -f"
  fi
  echo "Service webpic (System-Service) eingerichtet und gestartet."
  exit 0
fi

echo "FEHLER: Der Service konnte nicht gestartet werden."
echo "Logs:  journalctl -u webpic.service -e   (oder: journalctl --user -u webpic.service -e)"
exit 1