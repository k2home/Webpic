#!/usr/bin/env bash
# Webpic Setup: fragt Port + mehrere Galerien (Name/Pfad) ab, schreibt config.json,
# installiert Abhängigkeiten und richtet einen systemd-User-Service ein.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

echo "=== Webpic Setup (Mehrfache Galerien) ==="

# --- Port abfragen ---
read -rp "Port [8420]: " PORT
PORT="${PORT:-8420}"

# --- Galerien abfragen ---
GALLERIES=()
declare -A DIRS

echo ""
echo "Jede Galerie ist unter http://127.0.0.1:$PORT/<name> erreichbar."
echo "Beispiel: /hochzeitsbilder, /bilder-vom-wochenende"
echo ""

first=true
while true; do
  echo "--- Neue Galerie ---"

  # Slug abfragen und prüfen
  while true; do
    read -rp "Name der Galerie (a-z, 0-9, Bindestrich): " SLUG
    if ! [[ "$SLUG" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
      echo "  Ungültiger Name. Bitte nur a-z, 0-9 und Bindestrich (nicht am Anfang/Ende)."
      continue
    fi
    if [[ " ${GALLERIES[*]:-} " == *" $SLUG "* ]]; then
      echo "  Name '$SLUG' ist bereits vergeben."
      continue
    fi
    if [[ "$SLUG" == "api" ]]; then
      echo "  Name 'api' ist reserviert. Bitte einen anderen Namen wählen."
      continue
    fi
    break
  done

  # Bildpfad abfragen und prüfen
  while true; do
    read -rp "Pfad zu den Bildern dieser Galerie: " IMAGE_DIR
    IMAGE_DIR="${IMAGE_DIR/#\~/$HOME}"
    if [ ! -d "$IMAGE_DIR" ]; then
      echo "  Pfad '$IMAGE_DIR' existiert nicht. Bitte erneut eingeben."
      continue
    fi
    FOUND=$(find "$IMAGE_DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.tif' -o -iname '*.tiff' -o -iname '*.avif' \) 2>/dev/null | head -1)
    if [ -z "$FOUND" ]; then
      echo "  Warnung: In '$IMAGE_DIR' wurden (noch) keine Bilder gefunden."
      echo "  Das ist ok – neue Bilder werden beim nächsten Scan automatisch angezeigt."
    fi
    break
  done

  GALLERIES+=("$SLUG")
  DIRS[$SLUG]="$IMAGE_DIR"
  echo "  Galerie '/$SLUG' → $IMAGE_DIR"
  echo ""

  read -rp "Weitere Galerie hinzufügen? [j/N] " MORE
  [[ "$MORE" =~ ^[Jj]$ ]] || break
done

if [ ${#GALLERIES[@]} -eq 0 ]; then
  echo "Abbrechen: keine Galerien konfiguriert."
  exit 1
fi

# --- config.json schreiben (JSON sicher mit node erzeugen) ---
export PORT
GALLERY_DATA=""
for i in "${!GALLERIES[@]}"; do
  GALLERY_DATA+="${GALLERIES[$i]}	${DIRS[${GALLERIES[$i]}]}"$'\n'
done
export GALLERY_DATA
node -e '
  const fs = require("fs");
  const port = Number(process.env.PORT);
  const galleries = [];
  for (const line of process.env.GALLERY_DATA.split("\n")) {
    if (!line.trim()) continue;
    const [slug, dir] = line.split("\t");
    galleries.push({ slug, imageDir: dir });
  }
  fs.writeFileSync("config.json", JSON.stringify({ port, galleries }, null, 2) + "\n");
'

echo "config.json geschrieben mit ${#GALLERIES[@]} Galerie(n):"
for i in "${!GALLERIES[@]}"; do
  echo "  /${GALLERIES[$i]}  →  ${DIRS[${GALLERIES[$i]}]}"
done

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
echo "Galerien:"
for i in "${!GALLERIES[@]}"; do
  echo "  http://127.0.0.1:$PORT/${GALLERIES[$i]}/"
done
echo "Logs:  journalctl --user -u webpic.service -f"
echo "Stop:  systemctl --user stop webpic.service"