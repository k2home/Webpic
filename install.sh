#!/usr/bin/env bash
# Webpic One-Click-Installation.
#
# Aufruf (z. B. aus dem README):
#   curl -fsSL https://raw.githubusercontent.com/k2home/Webpic/main/install.sh | bash
#
# Dieses Skript installiert ALLE Abhängigkeiten selbstständig (git,
# Node.js + npm – per System-Paketmanager oder, falls nötig, als
# offizieller Node.js-Binary nach ~/.local), holt das Repo, fragt den
# Port und optional die Bind-Adresse für externen Zugriff (IP oder
# Domain) ab und richtet den systemd-User-Service ein.
# Galerien werden NICHT angelegt – das macht danach ./add-gallery.sh.
set -euo pipefail

REPO_URL="https://github.com/k2home/Webpic.git"
INSTALL_DIR="${WEBPIC_DIR:-$HOME/.local/share/webpic}"

echo "=== Webpic Installation ==="

# sudo nur wenn nötig und verfügbar (der Node.js-Binary-Fallback läuft ohne sudo)
SUDO=""
if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
fi

# --- 1. Abhängigkeiten selbstständig installieren ---

# Ein Kommando per System-Paketmanager nachinstallieren (falls einer existiert)
ensure_cmd() {
  command -v "$1" >/dev/null 2>&1 && return 0
  echo "  '$1' fehlt – Versuch der Installation..."
  if command -v apt-get >/dev/null 2>&1; then
    $SUDO apt-get update -qq && $SUDO apt-get install -y "$1" && return 0
  elif command -v dnf >/dev/null 2>&1; then
    $SUDO dnf install -y "$1" && return 0
  elif command -v pacman >/dev/null 2>&1; then
    $SUDO pacman -S --noconfirm "$1" && return 0
  elif command -v zypper >/dev/null 2>&1; then
    $SUDO zypper --non-interactive install "$1" && return 0
  elif command -v apk >/dev/null 2>&1; then
    $SUDO apk add "$1" && return 0
  fi
  return 1
}

# nodejs+npm per Paketmanager installieren. Distro-Pakete sind manchmal
# für sharp zu alt – dann greift der Binary-Fallback in ensure_node.
pm_install_node() {
  if command -v apt-get >/dev/null 2>&1; then
    $SUDO apt-get update -qq && $SUDO apt-get install -y nodejs npm && return 0
  elif command -v dnf >/dev/null 2>&1; then
    $SUDO dnf install -y nodejs npm && return 0
  elif command -v pacman >/dev/null 2>&1; then
    $SUDO pacman -S --noconfirm nodejs && return 0   # npm ist bei nodejs enthalten
  elif command -v zypper >/dev/null 2>&1; then
    $SUDO zypper --non-interactive install nodejs && return 0
  elif command -v apk >/dev/null 2>&1; then
    $SUDO apk add nodejs npm && return 0
  fi
  return 1
}

ensure_node() {
  if command -v node >/dev/null 2>&1 && command -v npm >/dev/null 2>&1; then
    echo "Node.js $(node --version) und npm sind schon installiert – nichts zu tun."
    return 0
  fi
  echo "Node.js/npm fehlt – Versuch der Installation..."
  if pm_install_node 2>/dev/null; then
    local major
    major=$(node --version 2>/dev/null | sed 's/^v\([0-9]*\).*/\1/' || echo 0)
    if [ "${major:-0}" -ge 20 ] && command -v npm >/dev/null 2>&1; then
      echo "Node.js $(node --version) per Paketmanager installiert."
      return 0
    fi
    echo "  Distro-Node.js ist zu alt oder unvollständig – offizieller Binary wird versucht."
  fi
  # Fallback: offizieller Node.js-Binary nach ~/.local (sudo-frei)
  local arch
  case "$(uname -m)" in
    x86_64)         arch="x64" ;;
    aarch64|arm64)  arch="arm64" ;;
    *) echo "FEHLER: Für $(uname -m) gibt es keinen Node.js-Binary."; return 1 ;;
  esac
  local ver
  ver=$(curl -fsSL https://nodejs.org/dist/index.json | grep -oE '"version":"v[0-9]+\.[0-9]+\.[0-9]+"' | head -n1 | cut -d'"' -f4 || true)
  if [ -z "$ver" ]; then
    echo "FEHLER: Konnte die aktuelle Node.js-Version nicht ermitteln."
    return 1
  fi
  local dir="$HOME/.local/share/nodejs"
  local tmp
  tmp=$(mktemp -d)
  echo "Lade Node.js $ver herunter (linux-$arch)..."
  curl -fsSL "https://nodejs.org/dist/$ver/node-$ver-linux-$arch.tar.xz" -o "$tmp/node.tar.xz"
  mkdir -p "$dir" "$HOME/.local/bin"
  tar -xJf "$tmp/node.tar.xz" -C "$dir" --strip-components=1
  rm -rf "$tmp"
  ln -sf "$dir/bin/node" "$HOME/.local/bin/node"
  ln -sf "$dir/bin/npm"  "$HOME/.local/bin/npm"
  ln -sf "$dir/bin/npx"  "$HOME/.local/bin/npx"
  export PATH="$HOME/.local/bin:$PATH"
  echo "Node.js $ver installiert in $dir (nach $HOME/.local/bin verlinkt)."
}

ensure_cmd git || { echo "FEHLER: git konnte nicht installiert werden. Bitte git manuell nachinstallieren."; exit 1; }
ensure_node

# --- 2. Repo holen (neu klonen oder aktualisieren) ---
if [ -d "$INSTALL_DIR/.git" ]; then
  echo "Vorhandene Installation unter $INSTALL_DIR wird aktualisiert..."
  git -C "$INSTALL_DIR" pull --ff-only
else
  echo "Clone $REPO_URL nach $INSTALL_DIR ..."
  mkdir -p "$(dirname "$INSTALL_DIR")"
  git clone "$REPO_URL" "$INSTALL_DIR"
fi
cd "$INSTALL_DIR"

# --- 3. Port und Bind-Adresse abfragen (funktioniert auch bei curl | bash via /dev/tty) ---
PORT=""
# /dev/tty nur benutzen, wenn es sich tatsächlich öffnen lässt
# (in tty-freien Umgebungen sonst eine Fehlermeldung; dann defaults)
if (exec 3</dev/tty) 2>/dev/null; then
  read -rp "Port [8420]: " PORT </dev/tty || true
fi
PORT="${PORT:-8420}"

BIND_ADDRESS=""
if (exec 3</dev/tty) 2>/dev/null; then
  read -rp "Bind-Adresse für externen Zugriff (IP oder Domain) [Enter = 127.0.0.1, nur lokal]: " BIND_ADDRESS </dev/tty || true
fi
if [ -n "$BIND_ADDRESS" ]; then
  # Adresse prüfen: IP ist ok, Domain muss auflösbar sein.
  # Nicht auflösbar → Warnung (wird trotzdem übernommen; der Server
  # startet erst, wenn die Auflösung funktioniert).
  # Ungültige Schreibweise → Abbruch.
  CHECK_OUT=$(node check-host.js "$BIND_ADDRESS" 2>&1) && CHECK_RC=0 || CHECK_RC=$?
  if [ "$CHECK_RC" -eq 2 ]; then
    echo "  Warnung: '$BIND_ADDRESS' ist (noch) nicht auflösbar – der Server startet erst, wenn die Auflösung funktioniert."
  elif [ "$CHECK_RC" -ne 0 ]; then
    echo "FEHLER: $CHECK_OUT"
    echo "Installation abgebrochen."
    exit 1
  fi
  if [ "$BIND_ADDRESS" != "127.0.0.1" ] && [ "$BIND_ADDRESS" != "localhost" ]; then
    echo "  Hinweis: Der Server lauscht dann auf $BIND_ADDRESS und ist im Netzwerk erreichbar."
    echo "  Webpic hat keine Authentifizierung – nur im vertrauten Netzwerk nutzen oder"
    echo "  einen Reverse-Proxy (z. B. Caddy/nginx) mit Absicherung davor stellen."
  fi
fi

# --- 4. config.json anlegen (nur wenn nicht vorhanden, keine Galerien) ---
if [ ! -f config.json ]; then
  PORT="$PORT" BIND_ADDRESS="$BIND_ADDRESS" node -e '
    const fs = require("fs");
    const cfg = { port: Number(process.env.PORT), galleries: [] };
    if (process.env.BIND_ADDRESS) cfg.bindAddress = process.env.BIND_ADDRESS;
    fs.writeFileSync("config.json", JSON.stringify(cfg, null, 2) + "\n");
  '
  echo "config.json angelegt (Port $PORT${BIND_ADDRESS:+, Bind-Adresse $BIND_ADDRESS}, noch keine Galerien)"
else
  echo "config.json vorhanden – wird nicht überschrieben."
  if [ -n "$BIND_ADDRESS" ]; then
    # Bind-Adresse wird auch bei bestehender config übernommen
    BIND_ADDRESS="$BIND_ADDRESS" node -e '
      const fs = require("fs");
      const cfg = JSON.parse(fs.readFileSync("config.json", "utf8"));
      cfg.bindAddress = process.env.BIND_ADDRESS;
      fs.writeFileSync("config.json", JSON.stringify(cfg, null, 2) + "\n");
    '
    echo "Bind-Adresse in config.json gesetzt: $BIND_ADDRESS"
  fi
fi

# --- 5. Abhängigkeiten installieren (npm-Pakete: express, sharp) ---
echo "Installiere npm-Abhängigkeiten (express, sharp)..."
npm install

# --- 6. config.json ins aktuelle Format übersetzen (Galerien bleiben erhalten) ---
node migrate-config.js config.json

# --- 7. systemd-User-Service einrichten und starten ---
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
  echo "Webpic läuft als systemd-User-Service unter: http://${BIND_ADDRESS:-127.0.0.1}:$PORT"
  echo "Logs:  journalctl --user -u webpic.service -f"
  echo "Galerie anlegen:  $INSTALL_DIR/add-gallery.sh"
  echo "Update:           $INSTALL_DIR/update.sh"
else
  echo ""
  echo "=== Installation abgeschlossen ==="
  echo "Der systemd-User-Service konnte nicht (automatisch) gestartet werden"
  echo "(z. B. ohne offene User-Session). Manuell starten:"
  echo "  cd $INSTALL_DIR && node server.js"
  echo "Galerie anlegen:  $INSTALL_DIR/add-gallery.sh"
  echo "Update:           $INSTALL_DIR/update.sh"
fi