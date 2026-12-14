#!/usr/bin/env bash
# Startet bzw. startet neu den Webpic-Service.
#
# Wird von update.sh, add-gallery.sh und edit-gallery.sh aufgerufen;
# manuell auch möglich:  ./restart-service.sh
#
# Ein installierter und laufender System-Service hat Vorrang (der
# User-Service sonst eine zweite Instanz auf demselben Port starten
# könnte). Sonst wird zuerst der User-Service versucht; greift der
# nicht (z. B. root per SSH ohne User-Session-Bus), der System-Service.
# Exit-Codes: 0 = Service gestartet/neu gestartet,
#             1 = nicht (automatisch) möglich (dann setup-service.sh)
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v systemctl >/dev/null 2>&1; then
  echo "systemctl wurde nicht gefunden (kein systemd?) – der Service kann nicht automatisch gestartet werden."
  exit 1
fi

SUDO=""
if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
fi

SYSTEM_UNIT="/etc/systemd/system/webpic.service"

# System-Service, der eingerichtet und aktiv ist: Vorrang
if [ -f "$SYSTEM_UNIT" ] && systemctl is-active --quiet webpic.service 2>/dev/null; then
  if $SUDO systemctl restart webpic.service 2>/dev/null; then
    echo "Service webpic (System-Service) neu gestartet."
    exit 0
  fi
fi

# User-Service (Standardfall)
if systemctl --user restart webpic.service 2>/dev/null; then
  echo "Service webpic (User-Service) neu gestartet."
  exit 0
fi

# System-Service als letzte Chance (z. B. nach Reboot, vor dem Login)
if [ -f "$SYSTEM_UNIT" ]; then
  if $SUDO systemctl restart webpic.service 2>/dev/null; then
    echo "Service webpic (System-Service) neu gestartet."
    exit 0
  fi
fi

echo "Der Service konnte nicht (automatisch) gestartet werden."
echo "Einmalig einrichten:  $DIR/setup-service.sh"
exit 1