#!/usr/bin/env bash
# Webpic Galerie-Editor: ändert die Einstellungen bestehender Galerien in der
# config.json (technischer Name, Bildpfad, Anzeigename, Beschreibung).
# wird aufgerufen nach der One-Click-Installation (install.sh).
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

echo "=== Webpic Galerie-Editor ==="

if [ ! -f config.json ]; then
  echo "FEHLER: Keine config.json gefunden. Bitte zuerst install.sh ausführen."
  exit 1
fi

COUNT=$(node -e 'console.log((JSON.parse(require("fs").readFileSync("config.json","utf8")).galleries||[]).length)')
if [ "$COUNT" -eq 0 ]; then
  echo "Keine Galerien vorhanden. Bitte zuerst ./add-gallery.sh ausführen."
  exit 1
fi

# --- Vorhandene Galerien zur Auswahl auflisten ---
echo ""
echo "Bestehende Galerien:"
for ((i = 1; i <= COUNT; i++)); do
  INFO=$(node -e '
    const cfg = JSON.parse(require("fs").readFileSync("config.json","utf8"));
    const g = cfg.galleries[Number(process.argv[1]) - 1];
    const name = g.displayName && g.displayName !== g.slug ? `  (Anzeigename: ${g.displayName})` : "";
    const desc = g.description ? ` – ${g.description}` : "";
    console.log(`${g.slug}${name}  →  ${g.imageDir}${desc}`);
  ' "$i")
  echo "  $i) $INFO"
done
echo ""

# --- Auswahl ---
while true; do
  read -rp "Nummer der Galerie zum Bearbeiten [Enter = Abbruch]: " IDX
  if [ -z "$IDX" ]; then
    echo "Abbruch – nichts geändert."
    exit 0
  fi
  if [[ "$IDX" =~ ^[0-9]+$ ]] && [ "$IDX" -ge 1 ] && [ "$IDX" -le "$COUNT" ]; then
    break
  fi
  echo "  Ungültige Nummer. Bitte eine Zahl von 1 bis $COUNT eingeben (oder Enter zum Abbruch)."
done

# --- Aktuelle Werte der ausgewählten Galerie lesen ---
export IDX
get_field() {
  node -e '
    const cfg = JSON.parse(require("fs").readFileSync("config.json","utf8"));
    const g = cfg.galleries[Number(process.env.IDX) - 1] || {};
    const v = g[process.argv[1]];
    process.stdout.write(typeof v === "string" ? v : "");
  ' "$1"
}

CUR_SLUG=$(get_field slug)
CUR_DIR=$(get_field imageDir)
CUR_NAME=$(get_field displayName)
CUR_DESC=$(get_field description)

echo ""
echo "Aktuelle Einstellungen von '$CUR_SLUG':"
echo "  Technischer Name:  $CUR_SLUG"
echo "  Bildpfad:          $CUR_DIR"
echo "  Anzeigename:       ${CUR_NAME:-(nicht gesetzt – wird der technische Name verwendet)}"
echo "  Beschreibung:      ${CUR_DESC:-(nicht gesetzt)}"
echo ""
echo "Änderungen: Enter behält den aktuellen Wert, '-' löscht den Text."

# --- Technischer Name (slug) ---
while true; do
  read -rp "Technischer Name [aktuell: $CUR_SLUG, Enter = behalten]: " NEW_SLUG
  [ -z "$NEW_SLUG" ] && break
  if ! [[ "$NEW_SLUG" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
    echo "  Ungültiger Name. Bitte nur a-z, 0-9 und Bindestrich (nicht am Anfang/Ende)."
    continue
  fi
  if [[ "$NEW_SLUG" == "api" ]]; then
    echo "  Name 'api' ist reserviert. Bitte einen anderen Namen wählen."
    continue
  fi
  if node -e '
    const cfg = JSON.parse(require("fs").readFileSync("config.json","utf8"));
    const taken = (cfg.galleries || []).some((g, i) => g.slug === process.argv[1] && i !== Number(process.env.IDX) - 1);
    process.exit(taken ? 0 : 1);
  ' "$NEW_SLUG"; then
    echo "  Name '$NEW_SLUG' ist bereits vergeben."
    continue
  fi
  break
done
NEW_SLUG="${NEW_SLUG:-$CUR_SLUG}"

# --- Bildpfad ---
while true; do
  read -rp "Bildpfad [aktuell: $CUR_DIR, Enter = behalten]: " NEW_DIR
  [ -z "$NEW_DIR" ] && break
  NEW_DIR="${NEW_DIR/#\~/$HOME}"
  if [ ! -d "$NEW_DIR" ]; then
    echo "  Pfad '$NEW_DIR' existiert nicht. Bitte erneut eingeben."
    continue
  fi
  FOUND=$(find "$NEW_DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.tif' -o -iname '*.tiff' -o -iname '*.avif' \) 2>/dev/null | head -1)
  if [ -z "$FOUND" ]; then
    echo "  Warnung: In '$NEW_DIR' wurden (noch) keine Bilder gefunden."
  fi
  break
done
NEW_DIR="${NEW_DIR:-$CUR_DIR}"

# --- Anzeigename und Beschreibung ('-' löscht den Wert) ---
read -rp "Anzeigename [aktuell: ${CUR_NAME:-nicht gesetzt}, Enter = behalten, '-' = löschen]: " NEW_NAME
read -rp "Beschreibung [aktuell: ${CUR_DESC:-nicht gesetzt}, Enter = behalten, '-' = löschen]: " NEW_DESC

# --- Änderungen in config.json schreiben (unbekannte Felder bleiben erhalten) ---
IDX="$IDX" NEW_SLUG="$NEW_SLUG" NEW_DIR="$NEW_DIR" NEW_NAME="$NEW_NAME" NEW_DESC="$NEW_DESC" node -e '
  const fs = require("fs");
  const cfg = JSON.parse(fs.readFileSync("config.json", "utf8"));
  const i = Number(process.env.IDX) - 1;
  const out = { ...cfg.galleries[i] };
  out.slug = process.env.NEW_SLUG || out.slug;
  out.imageDir = process.env.NEW_DIR || out.imageDir;
  const name = process.env.NEW_NAME;
  if (name === "-") delete out.displayName;
  else if (name.trim()) out.displayName = name.trim();
  const desc = process.env.NEW_DESC;
  if (desc === "-") delete out.description;
  else if (desc.trim()) out.description = desc.trim();
  cfg.galleries[i] = out;
  fs.writeFileSync("config.json", JSON.stringify(cfg, null, 2) + "\n");
'

# --- Kurze Zusammenfassung + Service-Neustart ---
PORT=$(node -e 'console.log(JSON.parse(require("fs").readFileSync("config.json","utf8")).port || 8420)')
HOST=$(node -e 'console.log(JSON.parse(require("fs").readFileSync("config.json","utf8")).bindAddress || "127.0.0.1")')
SUMMARY=$(node -e '
  const cfg = JSON.parse(require("fs").readFileSync("config.json", "utf8"));
  const g = cfg.galleries[Number(process.env.IDX) - 1];
  console.log(`/${g.slug} → ${g.imageDir}` + (g.displayName ? ` (Anzeigename: ${g.displayName})` : "") + (g.description ? ` – ${g.description}` : ""));
')
echo ""
echo "Galerie aktualisiert:"
echo "  $SUMMARY"

if ./restart-service.sh; then
  echo "Jetzt erreichbar unter: http://$HOST:$PORT/$NEW_SLUG/"
else
  echo "Hinweis: Der Service wurde nicht (automatisch) neu gestartet."
  echo "Nach einem Start von 'node server.js' gilt die Änderung"
  echo "(erreichbar unter http://$HOST:$PORT/$NEW_SLUG/)."
fi
