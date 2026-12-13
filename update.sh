#!/usr/bin/env bash
# Webpic Update: holt den neuesten Stand, erhält die bestehenden Galerien
# und übersetzt die config.json bei Formatänderungen ins aktuelle Format.
#
# Aufruf:
#   ~/.local/share/webpic/update.sh     (oder: WEBPIC_DIR=/pfad update.sh)
set -euo pipefail

INSTALL_DIR="${WEBPIC_DIR:-$HOME/.local/share/webpic}"

echo "=== Webpic Update ==="

# node kann nach dem install.sh-Fallback in ~/.local/bin liegen
export PATH="$HOME/.local/bin:$PATH"

if [ ! -d "$INSTALL_DIR" ]; then
  echo "FEHLER: Keine Webpic-Installation unter $INSTALL_DIR gefunden."
  echo "Bitte zuerst installieren:"
  echo "  curl -fsSL https://raw.githubusercontent.com/k2home/Webpic/main/install.sh | bash"
  exit 1
fi
if [ ! -d "$INSTALL_DIR/.git" ]; then
  echo "FEHLER: $INSTALL_DIR ist kein Git-Repo – ein automatisches Update ist nicht möglich."
  exit 1
fi
if ! command -v node >/dev/null 2>&1; then
  echo "FEHLER: Node.js wurde nicht gefunden. Bitte install.sh erneut ausführen."
  exit 1
fi

cd "$INSTALL_DIR"

# --- 1. config.json sichern (Galerien-Erhalt hat absolute Priorität) ---
BACKUP=""
if [ -f config.json ]; then
  BACKUP="config.json.backup-$(date +%Y%m%d-%H%M%S)"
  cp config.json "$BACKUP"
  echo "config.json gesichert als $BACKUP"
fi

# --- 2. Neuesten Code holen ---
if ! git pull --ff-only; then
  echo ""
  echo "git pull ist fehlgeschlagen (lokale Änderungen oder branch-Divergenz)."
  echo "Bitte in $INSTALL_DIR manuell klären und dieses Skript erneut ausführen."
  echo "Die config.json ist erhalten geblieben${BACKUP:+ (Sicherung: $BACKUP)}."
  exit 1
fi

# --- 3. npm-Abhängigkeiten (z. B. nach express/sharp-Updates) ---
echo "Prüfe npm-Abhängigkeiten..."
npm install

# --- 4. config.json ins aktuelle Format übersetzen (Galerien bleiben erhalten) ---
if [ -f config.json ]; then
  node migrate-config.js config.json
fi

# --- 5. Service neu starten ---
if systemctl --user restart webpic.service 2>/dev/null; then
  echo "Service webpic neu gestartet."
else
  echo "Hinweis: systemd-Service nicht (automatisch) neu gestartet."
  echo "Manuell starten:  cd $INSTALL_DIR && node server.js"
fi

echo ""
echo "=== Update abgeschlossen ==="
if [ -n "$BACKUP" ]; then
  echo "Sicherung der alten config: $BACKUP (nach Prüfung löschbar)"
fi