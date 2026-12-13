# Webpic

Kompakter lokaler Bilder-Viewer: Eine kleine Webseite mit einer übersichtlichen
Thumbnail-Galerie. Der Bilder-Pfad wird beim Setup gewählt, neue Bilder im Ordner
werden automatisch erkannt. Klick auf ein Thumbnail öffnet das Bild im Vollbild –
mit Download-Button für das Original.

## Features

- Kompakte Grid-Übersicht mit Thumbnails (werden vom Server selbst erzeugt und gecacht)
- Bilder können jederzeit ergänzt werden – „Neu scannen" bzw. der nächste Aufruf zeigt sie
- Klick auf ein Bild → Vollbild-Ansicht mit dem Original
- Download-Button liefert das Original als Datei
- Läuft als systemd-User-Service (startete bei jedem Login automatisch)
- Nur lokal erreichbar (127.0.0.1), keine Daten gehen nach außen

## Setup

```bash
./setup.sh
```

Das Skript fragt den Bilder-Pfad und den Port ab, schreibt `config.json`,
installiert die Abhängigkeiten (`express`, `sharp`) und richtet den
systemd-User-Service `webpic.service` ein.

Danach ist die Seite unter `http://127.0.0.1:<Port>` erreichbar
(Standard-Port: 8420).

## Bedienung

| Befehl | Wirkung |
|---|---|
| `./setup.sh` | Einrichtung (einmalig) |
| `systemctl --user start webpic.service` | Dienst starten |
| `systemctl --user stop webpic.service` | Dienst stoppen |
| `journalctl --user -u webpic.service -f` | Logs anzeigen |

Bilder-Formate: `.jpg` `.jpeg` `.png` `.webp` `.gif` `.bmp` `.tif` `.tiff` `.avif`
(recursiv im konfigurierten Ordner).

## technische Details

- `server.js` – Express-Server; scannt den Bildpfad, erzeugt mit [sharp](https://sharp.pixelplumbing.com/)
  Thumbnails (max. 400 px, WebP) und cached sie in `thumbs/` (neu erzeugt nur bei geänderter Datei)
- `public/index.html` – die komplette Webseite (HTML/CSS/JS, kein Build-Schritt)
- API: `GET /api/images`, `POST /api/scan`, `GET /thumb/:id`, `GET /img/:id`, `GET /download/:id`