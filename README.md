# Webpic

Kompakter lokaler Bilder-Viewer mit **mehreren Galerien**: Eine kleine Webseite
mit einer übersichtlichen Thumbnail-Galerie pro Bild-Ordner. Jede Galerie ist
unter einem eigenen Sub-Pfad erreichbar, z. B.:

```
http://127.0.0.1:8420/                          → Übersicht aller Galerien
http://127.0.0.1:8420/hochzeitsbilder/          → Bilder aus einem Ordner
http://127.0.0.1:8420/bilder-vom-wochenende/    → eine weitere Galerie
```

## One-Click-Installation

Eine Kommandozeile zum Kopieren – holt das Repo, richtet den
systemd-User-Service ein und startet ihn:

```bash
curl -fsSL https://raw.githubusercontent.com/k2home/Webpic/main/install.sh | bash
```

Das Skript fragt nur den **Port** ab (Standard: 8420), installiert alle
Abhängigkeiten selbstständig (git, Node.js + npm – per Paketmanager oder,
falls nötig, als offizieller Node.js-Binary nach `~/.local`) und legt
**keine** Galerien an. Nach der Installation richtest du deine Galerien
mit dem Galerie-Wizard ein:

```bash
~/.local/share/webpic/add-gallery.sh
```

Der Wizard fragt pro Galerie den **technischen Namen** (erreichbar unter
`/<name>/`) und den **Bildpfad** ab, optional auch einen **Anzeigennamen**
(erscheint in der Überschrift und im Browser-Tab) und eine kleine
**Beschreibung** – und trägt sie in die `config.json` ein. Der Service wird
automatisch neu gestartet – die Galerie ist sofort erreichbar. Bestehende
Galerien lassen sich danach jederzeit mit dem Galerie-Editor anpassen:

```bash
~/.local/share/webpic/edit-gallery.sh
```

> Alternative ohne `curl | bash`: Repo manuell klonen und lokal installieren:
>
> ```bash
> git clone https://github.com/k2home/Webpic.git
> cd Webpic
> ./install.sh
> ```

## Update

Eine bestehende Installation (inkl. aller Galerien) lässt sich mit einem
Befehl aktualisieren:

```bash
~/.local/share/webpic/update.sh
```

Das Skript holt den neuesten Stand, aktualisiert die npm-Abhängigkeiten
und übersetzt die `config.json` bei Formatänderungen ins aktuelle Format –
bestehende Galerien bleiben dabei immer erhalten. Vorher wird ein
timestampiertes Backup der config angelegt (z. B.
`config.json.backup-20261214-001500`).

## Features

- Mehrere Galerien in einem Server-Prozess, jede unter eigenem Sub-Pfad (`/<name>/`)
- Jede Galerie hat einen technischen Namen, optional einen **Anzeigennamen**
  (Überschrift + Browser-Tab-Titel) und eine kleine **Beschreibung** (Text unter
  der Überschrift bzw. auf der Galerie-Karte der Übersicht)
- Kompakte Grid-Übersicht mit 400px-Thumbnails (werden vom Server selbst erzeugt)
- Die generierten Dateien liegen direkt im Galerie-Ordner: `thumb/` (400px) und
  `preview/` (1000px) – der Galerie-Ordner muss dafür beschreibbar sein
- Bilder können jederzeit ergänzt werden – „Neu scannen" bzw. der nächste Aufruf zeigt sie
- Klick auf ein Bild → Vollbild-Ansicht: bei >1200px Fensterbreite das Original,
  sonst die 1000px-Vorschau (das Original ist dann nur per Download verfügbar)
- Download-Button liefert das Original als Datei
- Läuft als systemd-User-Service (startete bei jedem Login automatisch)
- Nur lokal erreichbar (127.0.0.1), keine Daten gehen nach außen

## Bedienung

| Befehl | Wirkung |
|---|---|
| `curl -fsSL …/install.sh \| bash` | One-Click-Installation (Port abfragen, Service einrichten) |
| `~/.local/share/webpic/add-gallery.sh` | Galerie-Wizard (Neue Galerie anlegen) |
| `~/.local/share/webpic/edit-gallery.sh` | Galerie-Editor: Einstellungen bestehender Galerien ändern (Name, Pfad, Anzeigename, Beschreibung) |
| `~/.local/share/webpic/update.sh` | Update: neuester Stand, Galerien bleiben erhalten, Config wird übersetzt |
| `systemctl --user start webpic.service` | Dienst starten |
| `systemctl --user stop webpic.service` | Dienst stoppen |
| `systemctl --user restart webpic.service` | Nach Config-Änderung neu starten |
| `journalctl --user -u webpic.service -f` | Logs anzeigen |

Bilder-Formate: `.jpg` `.jpeg` `.png` `.webp` `.gif` `.bmp` `.tif` `.tiff` `.avif`
(recursiv im jeweiligen Galerie-Ordner).

### config.json

Die Wizard- und Editor-Skripte schreiben die Galerien hier (manuell
editierbar, dann Service neu starten):

```json
{
  "port": 8420,
  "configVersion": 2,
  "galleries": [
    {
      "slug": "hochzeitsbilder",
      "imageDir": "/pfad/zur/hochzeit",
      "displayName": "Hochzeitsbilder",
      "description": "Alle Fotos von unserer Hochzeit im Juni 2024"
    },
    { "slug": "bilder-vom-wochenende", "imageDir": "/pfad/zu/bildern" }
  ]
}
```

- `slug` (technischer Name, URL-Pfad): nur `a-z`, `0-9`, Bindestrich – nicht
  am Anfang/Ende
- `imageDir`: Ordner der Bilder (wird vom Server beschrieben: `thumb/`, `preview/`)
- `displayName` (optional): normaler Name für Überschrift und Browser-Tab –
  ohne Angabe wird der technische Name verwendet
- `description` (optional): kleiner Text unter der Überschrift der Galerie
  und auf der Karte in der Übersicht

Bequemer als manuelles Editieren: `edit-gallery.sh` (listet alle Galerien,
ändert die Auswahl, startet den Service neu).

## technische Details

- `install.sh` – One-Click-Installation: installiert alle Abhängigkeiten
  selbstständig (git + Node.js/npm per Paketmanager oder offizieller Binary
  nach `~/.local`), klont/aktualisiert das Repo nach
  `~/.local/share/webpic` (überschreibbar via `WEBPIC_DIR`), fragt den Port ab,
  `npm install`, systemd-User-Unit + Start. Keine Galerien.
- `add-gallery.sh` – interaktiver Wizard: Slug-Validierung, Pfad-Prüfung,
  optional Anzeigename + Beschreibung, Eintrag in `config.json`, Service-Neustart.
- `edit-gallery.sh` – interaktiver Editor: listet alle bestehenden Galerien
  (Auswahl per Nummer), ändert slug/imageDir/displayName/description der
  Auswahl (mit Validierung; `-` löscht optionale Felder, unbekannte Felder
  bleiben erhalten), Service-Neustart.
- `update.sh` – In-Place-Update: Backup der `config.json`, `git pull`,
  `npm install`, Config-Übersetzung via `migrate-config.js`, Service-Neustart.
  Bestehende Galerien bleiben immer erhalten.
- `migrate-config.js` – übersetzt die `config.json` in das aktuelle Format
  (versionsbasierte Migrationen über das Feld `configVersion`). Alte
  Schreibweisen (`name`/`path`/`dir` statt `slug`/`imageDir`, `~`-Pfade)
  werden übersetzt; unbekannte Felder bleiben erhalten.
- `server.js` – Express-Server; pro Galerie ein Sub-Router unter `/<slug>/`.
  Thumbnails (max. 400 px) und Großbild-Vorschau (max. 1000 px) werden mit
  [sharp](https://sharp.pixelplumbing.com/) als WebP erzeugt und liegen im
  Galerie-Ordner selbst (`<imageDir>/thumb/` bzw. `<imageDir>/preview/`,
  Unterordner-Struktur wird gespiegelt; neu erzeugt nur bei geänderter Datei).
  Bild-IDs sind base64url-kodierte relative Pfade – Pfad-Traversal-Aufgreife
  außerhalb des Galerie-Ordners werden blockiert.
- `public/index.html` – die komplette Webseite (HTML/CSS/JS, kein Build-Schritt);
  rendert unter `/` die Galerien-Übersicht (Karten mit Anzeigename +
  Beschreibung) und unter `/<slug>/` die Bild-Galerie mit Anzeigename als
  Überschrift, Browser-Tab-Titel und Beschreibungstext
- API pro Galerie: `GET /<slug>/api/images`, `POST /<slug>/api/scan`,
  `GET /<slug>/thumb/:id` (400px), `GET /<slug>/preview/:id` (1000px),
  `GET /<slug>/img/:id` (Original), `GET /<slug>/download/:id`
- Global: `GET /api/galleries` (Liste aller Galerien mit slug, displayName,
  description und Bildanzahl)