# Webpic

Kompakter lokaler Bilder-Viewer mit **mehreren Galerien**: Eine kleine Webseite
mit einer übersichtlichen Thumbnail-Galerie pro Bild-Ordner. Jede Galerie ist
unter einem eigenen Sub-Pfad erreichbar, z. B.:

```
http://127.0.0.1:8420/                          → Übersicht aller Galerien
http://127.0.0.1:8420/hochzeitsbilder/          → Bilder aus einem Ordner
http://127.0.0.1:8420/bilder-vom-wochenende/    → eine weitere Galerie
```

Der Bilder-Pfad jeder Galerie wird beim Setup abgefragt. Neue Bilder im Ordner
werden automatisch erkannt. Klick auf ein Thumbnail öffnet das Bild im
Vollbild – mit Download-Button für das Original.

## Features

- Mehrere Galerien in einem Server-Prozess, jede unter eigenem Sub-Pfad (`/<name>/`)
- Jede Galerie hat ihren eigenen Bildpfad und eigenen Thumbnail-Cache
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

Das Skript fragt interaktiv ab:

1. den Port (Standard: 8420)
2. für jede Galerie: den Namen (erreichbar unter `/<name>/`) und den Bildpfad

Jede durchlaufene Runde fügt eine weitere Galerie hinzu. Am Ende werden
`config.json` geschrieben, die Abhängigkeiten installiert (`express`, `sharp`)
und der systemd-User-Service `webpic.service` eingerichtet und gestartet.

Danach ist die Übersicht unter `http://127.0.0.1:<Port>/` und jede Galerie
unter `http://127.0.0.1:<Port>/<name>/` erreichbar.

### config.json

```json
{
  "port": 8420,
  "galleries": [
    { "slug": "hochzeitsbilder", "imageDir": "/pfad/zur/hochzeit" },
    { "slug": "bilder-vom-wochenende", "imageDir": "/pfad/zu/bildern" }
  ]
}
```

Galerien können auch manuell in der `config.json` ergänzt werden
(Namen: nur `a-z`, `0-9`, Bindestrich), danach den Service neu starten:
`systemctl --user restart webpic.service`.

## Bedienung

| Befehl | Wirkung |
|---|---|
| `./setup.sh` | Einrichtung (Galerien interaktiv abfragen) |
| `systemctl --user start webpic.service` | Dienst starten |
| `systemctl --user stop webpic.service` | Dienst stoppen |
| `systemctl --user restart webpic.service` | Nach Config-Änderung neu starten |
| `journalctl --user -u webpic.service -f` | Logs anzeigen |

Bilder-Formate: `.jpg` `.jpeg` `.png` `.webp` `.gif` `.bmp` `.tif` `.tiff` `.avif`
(recursiv im jeweiligen Galerie-Ordner).

## technische Details

- `server.js` – Express-Server; pro Galerie ein Sub-Router unter `/<slug>/`.
  Thumbnails werden mit [sharp](https://sharp.pixelplumbing.com/) erzeugt
  (max. 400 px, WebP) und in `thumbs/<slug>/` gecacht (neu erzeugt nur bei
  geänderter Datei). Bild-IDs sind base64url-kodierte relative Pfade –
  Pfad-Traversals outside des Galerie-Ordners werden blockiert.
- `public/index.html` – die komplette Webseite (HTML/CSS/JS, kein Build-Schritt);
  rendert unter `/` die Galerien-Übersicht und unter `/<slug>/` die Bild-Galerie
- API pro Galerie: `GET /<slug>/api/images`, `POST /<slug>/api/scan`,
  `GET /<slug>/thumb/:id`, `GET /<slug>/img/:id`, `GET /<slug>/download/:id`
- Global: `GET /api/galleries` (Liste aller Galerien mit Bildanzahl)