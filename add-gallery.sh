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

# --- Optional: Anzeigename und Beschreibung (Enter = leer lassen) ---
read -rp "Anzeigename der Galerie (erscheint in der Überschrift & im Browser-Tab) [Enter = technischer Name]: " DISPLAY_NAME
read -rp "Beschreibung der Galerie (kleiner Text unter der Überschrift) [Enter = keine]: " DESCRIPTION

# --- Galerie in config.json eintragen (JSON sicher mit node) ---
SLUG="$SLUG" IMAGE_DIR="$IMAGE_DIR" DISPLAY_NAME="$DISPLAY_NAME" DESCRIPTION="$DESCRIPTION" node -e '
  const fs = require("fs");
  const cfg = JSON.parse(fs.readFileSync("config.json", "utf8"));
  cfg.galleries = cfg.galleries || [];
  const entry = { slug: process.env.SLUG, imageDir: process.env.IMAGE_DIR };
  if (process.env.DISPLAY_NAME.trim()) entry.displayName = process.env.DISPLAY_NAME.trim();
  if (process.env.DESCRIPTION.trim()) entry.description = process.env.DESCRIPTION.trim();
  cfg.galleries.push(entry);
  fs.writeFileSync("config.json", JSON.stringify(cfg, null, 2) + "\n");
'

echo ""
echo "Galerie '/$SLUG' → $IMAGE_DIR eingetragen."

# --- Alle Bilder der neuen Galerie einmal durchgearbeitet:
# Thumbnails (400px) + Großbild-Vorschauen (1000px) werden jetzt schon
# erzeugt, mit Fortschrittsanzeige pro Bild – damit die Galerie sofort
# vollständig angezeigt werden kann. Einzelne Fehler sind unkritisch:
# der Server erzeugt sie beim Anzeigen erneut automatisch.
node generate-images.js "$SLUG" || echo "Hinweis: Nicht alle Bilder konnten erzeugt werden – siehe Ausgabe oben."

# --- Service neu starten, damit die neue Galerie geladen wird ---
PORT=$(node -e 'console.log(JSON.parse(require("fs").readFileSync("config.json","utf8")).port || 8420)')
HOST=$(node -e 'console.log(JSON.parse(require("fs").readFileSync("config.json","utf8")).bindAddress || "127.0.0.1")')
if ./restart-service.sh; then
  echo "Jetzt erreichbar unter: http://$HOST:$PORT/$SLUG/"
else
  echo "Hinweis: Der Service wurde nicht (automatisch) neu gestartet."
  echo "Nach einem Start von 'node server.js' ist die Galerie unter"
  echo "http://$HOST:$PORT/$SLUG/ erreichbar."
fi
