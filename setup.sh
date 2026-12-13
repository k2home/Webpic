#!/usr/bin/env bash
# Webpic Setup: fragt Bildpfad + Port ab, schreibt config.json,
# installiert Abhängigkeiten und richtet einen systemd-User-Service ein.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

echo "=== Webpic Setup ==="

# --- Bildpfad abfragen ---
while true; do
  read -rp "Pfad zu den Bildern: " IMAGE_DIR
  IMAGE_DIR="${IMAGE_DIR/#\~/$HOME}"
  if [ ! -d "$IMAGE_DIR" ]; then
    echo "  Pfad '$IMAGE_DIR' existiert nicht. Bitte erneut eingeben."
    continue
  fi
  # Kurz prüfen, ob der Ordner Bilder enthält
  FOUND=$(find "$IMAGE_DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.tif' -o -iname '*.tiff' -o -iname '*.avif' \) 2>/dev/null | head -1)
  if [ -z "$FOUND" ]; then
    echo "  Warnung: In '$IMAGE_DIR' wurden (noch) keine Bilder gefunden."
    echo "  Das ist ok – neue Bilder werden beim nächsten Scan automatisch angezeigt."
  fi
  break
done

# --- Port abfragen ---
read -rp "Port [8420]: " PORT
PORT="${PORT:-8420}"

# --- config.json schreiben ---
cat > config.json <<EOF
{
  "imageDir": "$IMAGE_DIR",
  "port": $PORT
}
EOF
echo "config.json geschrieben (Bildpfad: $IMAGE_DIR, Port: $PORT)"

# --- Abhängigkeiten installieren ---
echo "Installiere npm-Abhängigkeiten..."
npm install

# --- systemd-User-Service einrichten ---
UNIT_DIR="$HOME/.config/systemd/user"
mkdir -p "$UNIT_DIR"
cat > "$UNIT_DIR/webpic.service" <<EOF
[Unit]
Description=Webpic Bilder-Viewer
After=network.target

[Service]
WorkingDirectory=$DIR
ExecStart=$(command -v node) server.js
Restart=on-failure

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable --now webpic.service

echo ""
echo "=== Fertig ==="
echo "Webpic läuft als systemd-User-Service unter: http://127.0.0.1:$PORT"
echo "Logs:  journalctl --user -u webpic.service -f"
echo "Stop:  systemctl --user stop webpic.service"