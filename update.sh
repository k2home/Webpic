#!/usr/bin/env bash
# Webpic Update: holt den neuesten Stand, erhält die bestehenden Galerien
# und übersetzt die config.json bei Formatänderungen ins aktuelle Format.
#
# Aufruf:
#   ~/.local/share/webpic/update.sh                  (oder: WEBPIC_DIR=/pfad update.sh)
#   ~/.local/share/webpic/update.sh --ip server.de  (Bind-Adresse setzen, z. B. für externen Zugriff)
set -euo pipefail

# --- Optionen parsen: --ip <adresse> setzt die Bind-Adresse (IP oder Domain) ---
BIND_ADDRESS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --ip)
      if [ $# -lt 2 ]; then
        echo "FEHLER: --ip braucht einen Wert (z. B. --ip 192.168.0.5 oder --ip server.de)"
        exit 1
      fi
      BIND_ADDRESS="$2"
      shift 2
      ;;
    --ip=*)
      BIND_ADDRESS="${1#--ip=}"
      shift
      ;;
    *)
      echo "FEHLER: Unbekannte Option '$1'. Erlaubt: --ip <adresse>"
      exit 1
      ;;
  esac
done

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

# --- 5. Optional: Bind-Adresse setzen (--ip) ---
if [ -n "$BIND_ADDRESS" ]; then
  if [ ! -f config.json ]; then
    echo "FEHLER: --ip wurde übergeben, aber keine config.json gefunden. Bitte zuerst install.sh ausführen."
    exit 1
  fi
  # Adresse prüfen: IP ist ok, Domain muss auflösbar sein.
  # Nicht auflösbar → Warnung (wird trotzdem übernommen).
  # Ungültige Schreibweise → Abbruch (config bleibt unverändert).
  CHECK_OUT=$(node check-host.js "$BIND_ADDRESS" 2>&1) && CHECK_RC=0 || CHECK_RC=$?
  if [ "$CHECK_RC" -eq 2 ]; then
    echo "Warnung: '$BIND_ADDRESS' ist (noch) nicht auflösbar – der Service startet erst, wenn die Auflösung funktioniert."
  elif [ "$CHECK_RC" -ne 0 ]; then
    echo "FEHLER: $CHECK_OUT"
    echo "Die config.json wurde nicht geändert."
    exit 1
  fi
  BIND_ADDRESS="$BIND_ADDRESS" node -e '
    const fs = require("fs");
    const cfg = JSON.parse(fs.readFileSync("config.json", "utf8"));
    cfg.bindAddress = process.env.BIND_ADDRESS;
    fs.writeFileSync("config.json", JSON.stringify(cfg, null, 2) + "\n");
  '
  echo "Bind-Adresse gesetzt: $BIND_ADDRESS"
  if [ "$BIND_ADDRESS" != "127.0.0.1" ] && [ "$BIND_ADDRESS" != "localhost" ]; then
    echo "Hinweis: Der Server ist dann im Netzwerk erreichbar – ohne Authentifizierung."
    echo "  Nur im vertrauten Netzwerk nutzen oder Reverse-Proxy mit Absicherung davor stellen."
  fi
fi

# --- 6. Service neu starten (oder neu einrichten, falls er nicht startet) ---
if ! ./restart-service.sh; then
  echo "Der Service wurde (noch) nicht gestartet – er wird neu eingerichtet und gestartet..."
  ./setup-service.sh || echo "Hinweis: Der Service konnte nicht eingerichtet werden. Manuell starten: cd $INSTALL_DIR && node server.js"
fi

echo ""
echo "=== Update abgeschlossen ==="
if [ -n "$BIND_ADDRESS" ]; then
  echo "Bind-Adresse: $BIND_ADDRESS (aktiv nach dem Neustart des Services)"
fi
if [ -n "$BACKUP" ]; then
  echo "Sicherung der alten config: $BACKUP (nach Prüfung löschbar)"
fi