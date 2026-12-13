#!/usr/bin/env bash
# Webpic Galerie-Wizard: legt eine neue Galerie in der config.json an.
# wird aufgerufen nach der One-Click-Installation (install.sh).
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

echo "=== Webpic Galerie-Wizard ==="

# --- config.json sicherstellen (nur falls der Server schon mit Port existiert) ---
if [ ! -f config.json ]; then
  echo "FEHLER: Keine config.json gefunden. Bitte zuerst install.sh ausführen."
  exit 1
fi

# --- Slug abfragen und prüfen ---
EXISTING=$(node -e '
  const cfg = JSON.parse(require("fs").readFileSync("config.json", "utf8"));
  console.log((cfg.galleries || []).map(g => g.slug).join("\n"));
')

while true; do
  read -rp "Name der Galerie (a-z, 0-9, Bindestrich): " SLUG
  if ! [[ "$SLUG" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
    echo "  Ungültiger Name. Bitte nur a-z, 0-9 und Bindestrich (nicht am Anfang/Ende)."
    continue
  fi
  if [[ "$SLUG" == "api" ]]; then
    echo "  Name 'api' ist reserviert. Bitte einen anderen Namen wählen."
    continue
  fi
  if grep -qx "$SLUG" <<< "$EXISTING"; then
    echo "  Name '$SLUG' ist bereits vergeben."
    continue
  fi
  break
done

# --- Bildpfad abfragen und prüfen ---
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

# --- Galerie in config.json eintragen (JSON sicher mit node) ---
SLUG="$SLUG" IMAGE_DIR="$IMAGE_DIR" node -e '
  const fs = require("fs");
  const cfg = JSON.parse(fs.readFileSync("config.json", "utf8"));
  cfg.galleries = cfg.galleries || [];
  cfg.galleries.push({ slug: process.env.SLUG, imageDir: process.env.IMAGE_DIR });
  fs.writeFileSync("config.json", JSON.stringify(cfg, null, 2) + "\n");
'

echo ""
echo "Galerie '/$SLUG' → $IMAGE_DIR eingetragen."

# --- Service neu starten, damit die neue Galerie geladen wird ---
PORT=$(node -e 'console.log(JSON.parse(require("fs").readFileSync("config.json","utf8")).port || 8420)')
if systemctl --user restart webpic.service 2>/dev/null; then
  echo "Service neu gestartet."
  echo "Jetzt erreichbar unter: http://127.0.0.1:$PORT/$SLUG/"
else
  echo "Hinweis: systemd-Service nicht gestartet (kein User-Service aktiv?)."
  echo "Nach einem Neustart von 'node server.js' ist die Galerie unter"
  echo "http://127.0.0.1:$PORT/$SLUG/ erreichbar."
fi