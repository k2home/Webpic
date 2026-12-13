#!/usr/bin/env bash
# Webpic One-Click-Installation.
#
# Aufruf (z. B. aus dem README):
#   curl -fsSL https://raw.githubusercontent.com/k2home/Webpic/main/install.sh | bash
#
# This Skript holt das Repo, fragt nur den Port ab, installiert die
# Abhängigkeiten und richtet den systemd-User-Service ein.
# Galerien werden NICHT angelegt – das macht danach ./add-gallery.sh.
set -euo pipefail

REPO_URL="https://github.com/k2home/Webpic.git"
INSTALL_DIR="${WEBPIC_DIR:-$HOME/.local/share/webpic}"

echo "=== Webpic Installation ==="

# --- 1. Repo holen (neu klonen oder aktualisieren) ---
if [ -d "$INSTALL_DIR/.git" ]; then
  echo "Vorhandene Installation unter $INSTALL_DIR wird aktualisiert..."
  git -C "$INSTALL_DIR" pull --ff-only
else
  echo "Clone $REPO_URL nach $INSTALL_DIR ..."
  mkdir -p "$(dirname "$INSTALL_DIR")"
  git clone "$REPO_URL" "$INSTALL_DIR"
fi
cd "$INSTALL_DIR"

# --- 2. Node.js prüfen ---
if ! command -v node >/dev/null 2>&1; then
  echo "FEHLER: Node.js ist nicht installiert. Bitte zuerst Node.js nachrüsten (z. B. 'sudo apt install nodejs npm')."
  exit 1
fi

# --- 3. Port abfragen ---
read -rp "Port [8420]: " PORT
PORT="${PORT:-8420}"

# --- 4. config.json anlegen (nur wenn nicht vorhanden, keine Galerien) ---
if [ ! -f config.json ]; then
  PORT="$PORT" node -e '
    const fs = require("fs");
    fs.writeFileSync("config.json", JSON.stringify({ port: Number(process.env.PORT), galleries: [] }, null, 2) + "\n");
  '
  echo "config.json angelegt (Port $PORT, noch keine Galerien)"
else
  echo "config.json vorhanden – wird nicht überschrieben."
fi

# --- 5. Abhängigkeiten installieren ---
echo "Installiere npm-Abhängigkeiten (express, sharp)..."
npm install

# --- 6. systemd-User-Service einrichten und starten ---
UNIT_DIR="$HOME/.config/systemd/user"
mkdir -p "$UNIT_DIR"
cat > "$UNIT_DIR/webpic.service" <<EOF
[Unit]
Description=Webpic Bilder-Viewer
After=network.target

[Service]
WorkingDirectory=$INSTALL_DIR
ExecStart=$(command -v node) server.js
Restart=on-failure

[Install]
WantedBy=default.target
EOF

if systemctl --user daemon-reload 2>/dev/null && systemctl --user enable --now webpic.service 2>/dev/null; then
  echo ""
  echo "=== Fertig ==="
  echo "Webpic läuft als systemd-User-Service unter: http://127.0.0.1:$PORT"
  echo "Logs:  journalctl --user -u webpic.service -f"
  echo "Galerie anlegen:  $INSTALL_DIR/add-gallery.sh"
else
  echo ""
  echo "=== Installation abgeschlossen ==="
  echo "Der systemd-User-Service konnte nicht (automatisch) gestartet werden"
  echo "(z. B. ohne offene User-Session). Manuell starten:"
  echo "  cd $INSTALL_DIR && node server.js"
  echo "Galerie anlegen:  $INSTALL_DIR/add-gallery.sh"
fi