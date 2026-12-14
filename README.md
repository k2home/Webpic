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
systemd-Service ein und startet ihn (als User-Service; auf Servern
ohne User-Session automatisch als System-Service):

```bash
curl -fsSL https://raw.githubusercontent.com/k2home/Webpic/main/install.sh | bash
```

Das Skript fragt den **Port** ab (Standard: 8420) und optional die
**Bind-Adresse** für externen Zugriff (IP oder Domain; Enter lässt sie
lokal), installiert alle Abhängigkeiten selbstständig (git, Node.js + npm –
per Paketmanager oder, falls nötig, als offizieller Node.js-Binary nach
`~/.local`) und legt **keine** Galerien an. Nach der Installation richtest du deine Galerien
mit dem Galerie-Wizard ein:

```bash
~/.local/share/webpic/add-gallery.sh
```

Der Wizard fragt pro Galerie den **technischen Namen** (erreichbar unter
`/<name>/`) und den **Bildpfad** ab, optional auch einen **Anzeigennamen**
(erscheint in der Überschrift und im Browser-Tab) und eine kleine
**Beschreibung** – und trägt sie in die `config.json` ein. Danach werden
alle Bilder der Galerie einmal durchgearbeitet: alle Thumbnails und
Vorschauen werden mit **Fortschrittsanzeige** erzeugt, damit die Galerie
sofort vollständig angezeigt werden kann. Der Service wird automatisch neu
gestartet – die Galerie ist sofort erreichbar. Bestehende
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
`config.json.backup-20261214-001500`). Der Service wird am Ende neu
gestartet – war er nicht (automatisch) gestartet worden, richtet das
Skript ihn neu ein (User-Service; auf Servern ohne User-Session als
System-Service).

Mit `--ip` lässt sich zusätzlich die **Bind-Adresse** setzen – die Adresse,
auf der der Server lauscht. Damit ist Webpic auch außerhalb des eigenen
Rechners erreichbar (z. B. aus dem lokalen Netzwerk oder per Domain):

```bash
~/.local/share/webpic/update.sh --ip 192.168.0.5
~/.local/share/webpic/update.sh --ip server.de
```

Die Adresse wird in der `config.json` (`bindAddress`) gespeichert und nach
dem Service-Neustart aktiv. Standard ist `127.0.0.1` (nur lokal).

> **Achtung:** Webpic hat keine Authentifizierung. Bei einer externen
> Bind-Adresse den Server nur im vertrauten Netzwerk freischalten oder
> einen Reverse-Proxy (z. B. Caddy/nginx) mit Absicherung davor stellen.

## Features

- Mehrere Galerien in einem Server-Prozess, jede unter eigenem Sub-Pfad (`/<name>/`)
- Jede Galerie hat einen technischen Namen, optional einen **Anzeigennamen**
  (Überschrift + Browser-Tab-Titel) und eine kleine **Beschreibung** (Text unter
  der Überschrift bzw. auf der Galerie-Karte der Übersicht)
- Kompakte Grid-Übersicht mit 400px-Thumbnails (werden vom Server selbst erzeugt)
- Die generierten Dateien liegen direkt im Galerie-Ordner: `thumb/` (400px) und
  `preview/` (1000px) – der Galerie-Ordner muss dafür beschreibbar sein
- Beim Anlegen einer Galerie werden alle Bilder einmal durchgearbeitet:
  alle Thumbnails + Vorschauen werden mit Fortschrittsanzeige erzeugt – die
  Galerie ist sofort vollständig verfügbar
- Bilder können jederzeit ergänzt werden – „Neu scannen" bzw. der nächste Aufruf zeigt sie
- Klick auf ein Bild → Vollbild-Ansicht: bei >1200px Fensterbreite das Original,
  sonst die 1000px-Vorschau (das Original ist dann nur per Download verfügbar)
- Download-Button liefert das Original als Datei
- Läuft als systemd-Service und startet automatisch: als User-Service
  (mit Linger – läuft auch nach dem Reboot) oder, auf Servern ohne
  User-Session (z. B. root per SSH), als System-Service
- Standardmäßig nur lokal erreichbar (127.0.0.1); per Bind-Adresse
  (`update.sh --ip …` bzw. `bindAddress` in der config.json) auch im
  Netzwerk freischaltbar – dann ohne Authentifizierung (siehe Update)

## Bedienung

| Befehl | Wirkung |
|---|---|
| `curl -fsSL …/install.sh \| bash` | One-Click-Installation (Port + optional Bind-Adresse abfragen, Service einrichten und starten) |
| `~/.local/share/webpic/add-gallery.sh` | Galerie-Wizard (Neue Galerie anlegen; alle Bilder werden mit Fortschritt vorgeneriert) |
| `~/.local/share/webpic/edit-gallery.sh` | Galerie-Editor: Einstellungen bestehender Galerien ändern (Name, Pfad, Anzeigename, Beschreibung) |
| `~/.local/share/webpic/update.sh` | Update: neuester Stand, Galerien bleiben erhalten, Config wird übersetzt; optional `--ip <adresse>` für externen Zugriff |
| `~/.local/share/webpic/setup-service.sh` | Service einrichten und starten: zuerst als User-Service (mit Linger), auf Servern ohne User-Session automatisch als System-Service (root/sudo) |
| `~/.local/share/webpic/restart-service.sh` | Service neu starten (je nach Service-Typ) |
| `node generate-images.js [slug]` | Thumbnails + Vorschauen einer (oder aller) Galerien (neu) erzeugen |
| `systemctl --user start/stop/restart webpic.service` | User-Service starten/stoppen/neu starten (falls User-Service eingerichtet) |
| `sudo systemctl start/stop/restart webpic.service` | System-Service starten/stoppen/neu starten (falls System-Service eingerichtet) |
| `journalctl --user -u webpic.service -f` | Logs des User-Services anzeigen |
| `sudo journalctl -u webpic.service -f` | Logs des System-Services anzeigen |

Bilder-Formate: `.jpg` `.jpeg` `.png` `.webp` `.gif` `.bmp` `.tif` `.tiff` `.avif`
(recursiv im jeweiligen Galerie-Ordner).

### config.json

Die Wizard- und Editor-Skripte schreiben die Galerien hier (manuell
editierbar, dann Service neu starten):

```json
{
  "port": 8420,
  "bindAddress": "127.0.0.1",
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
- `bindAddress` (optional): Adresse, auf der der Server lauscht – IP oder
  Domain; ohne Angabe `127.0.0.1` (nur lokal). Setzen via
  `update.sh --ip …` bzw. bei der Installation.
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
  `~/.local/share/webpic` (überschreibbar via `WEBPIC_DIR`), fragt den Port
  und optional die Bind-Adresse ab (Validierung via `check-host.js`),
  `npm install`, Service-Setup via `setup-service.sh`. Keine Galerien.
- `add-gallery.sh` – interaktiver Wizard: Slug-Validierung, Pfad-Prüfung,
  optional Anzeigename + Beschreibung, Eintrag in `config.json`, dann
  Vorgenerierung aller Thumbnails + Vorschauen der neuen Galerie
  (`generate-images.js`, mit Fortschrittsanzeige), Service-Neustart via
  `restart-service.sh`.
- `edit-gallery.sh` – interaktiver Editor: listet alle bestehenden Galerien
  (Auswahl per Nummer), ändert slug/imageDir/displayName/description der
  Auswahl (mit Validierung; `-` löscht optionale Felder, unbekannte Felder
  bleiben erhalten), Service-Neustart via `restart-service.sh`.
- `update.sh` – In-Place-Update: Backup der `config.json`, `git pull`,
  `npm install`, Config-Übersetzung via `migrate-config.js`, optional
  `--ip <adresse>` (setzt die Bind-Adresse, validiert via `check-host.js`),
  Service-Neustart via `restart-service.sh` (bei Fehler: neu einrichten via
  `setup-service.sh`). Bestehende Galerien bleiben immer erhalten.
- `setup-service.sh` – richtet den systemd-Service ein und startet ihn:
  zuerst als User-Service (`~/.config/systemd/user/webpic.service`, mit
  `loginctl enable-linger`, damit er auch nach dem Reboot läuft). Ist der
  User-Bus nicht verfügbar (z. B. root per SSH ohne User-Session),
  automatisch als System-Service (`/etc/systemd/system/webpic.service`,
  root oder sudo nötig; bei Non-Root-Installation mit `User=`/`Group=`).
  Von `install.sh`/`update.sh` aufgerufen, auch manuell ausführbar.
- `restart-service.sh` – startet den Service neu: den System-Service (wenn
  die zugehörige Unit-Datei existiert und er aktiv ist), sonst den
  User-Service. Schlägt fehl mit Hinweis auf `setup-service.sh`, wenn
  keiner der beiden läuft. Von `add-gallery.sh`/`edit-gallery.sh`/`update.sh`
  aufgerufen.
- `migrate-config.js` – übersetzt die `config.json` in das aktuelle Format
  (versionsbasierte Migrationen über das Feld `configVersion`). Alte
  Schreibweisen (`name`/`path`/`dir` statt `slug`/`imageDir`, `~`-Pfade)
  werden übersetzt; unbekannte Felder bleiben erhalten (auch Top-Level,
  z. B. `bindAddress`).
- `generate-images.js` – arbeitet die Bilder einer (oder aller) Galerien
  einmal durch und erzeugt alle Thumbnails (400px) + Großbild-Vorschauen
  (1000px) mit Fortschrittsanzeige pro Bild; bereits aktuelle Dateien werden
  übersprungen. Automatisch von `add-gallery.sh` aufgerufen; manuell via
  `node generate-images.js [slug]` nutzbar.
- `check-host.js` – prüft eine Bind-Adresse (IP oder Domain) und deren
  Auflösung; wird von `install.sh`/`update.sh` vor dem Schreiben in die
  `config.json` aufgerufen.
- `lib/images.js` – gemeinsame Bild-Logik (Scannen, ID-Auflösung mit
  Traversal-Schutz, Thumbnail-/Vorschau-Erzeugung) für `server.js` und
  `generate-images.js`.
- `server.js` – Express-Server; pro Galerie ein Sub-Router unter `/<slug>/`.
  Lauscht auf `bindAddress` aus der config.json (Standard `127.0.0.1`;
  Domains werden beim Start aufgelöst, nicht auflösbar → klarer Fehler).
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