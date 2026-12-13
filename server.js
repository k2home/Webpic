'use strict';

const express = require('express');
const fs = require('fs');
const path = require('path');
const dns = require('dns');
const net = require('net');
// Gemeinsame Bild-Logik (Scan, Auflösung, Thumbnail-/Vorschau-Erzeugung)
const { scanImages, resolveImage, ensureDerived } = require('./lib/images');

const CONFIG_PATH = path.join(__dirname, 'config.json');
const PAGE_PATH = path.join(__dirname, 'public', 'index.html');

const SLUG_RE = /^[a-z0-9]+(-[a-z0-9]+)*$/;
const RESERVED_SLUGS = new Set(['api']);

function loadConfig() {
  // Ohne config.json oder ohne Galerien startet der Server trotzdem
  // (Übersichtsseite mit 0 Galerien); Galerien kommen per add-gallery.sh dazu.
  if (!fs.existsSync(CONFIG_PATH)) {
    console.warn('Keine config.json gefunden – starte ohne Galerien. Galerie anlegen: ./add-gallery.sh');
    return { port: 8420, bindAddress: '127.0.0.1', galleries: [] };
  }
  const cfg = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
  const galleries = (cfg.galleries || []).map((g, i) => {
    if (!g.slug || !SLUG_RE.test(g.slug)) {
      console.error(`config.json: Galerie ${i} hat einen ungültigen slug '${g.slug}'. Erlaubt: a-z, 0-9, Bindestrich (nicht am Anfang/Ende).`);
      process.exit(1);
    }
    if (RESERVED_SLUGS.has(g.slug)) {
      console.error(`config.json: slug '${g.slug}' ist reserviert.`);
      process.exit(1);
    }
    if (!g.imageDir) {
      console.error(`config.json: Galerie '${g.slug}' hat keinen imageDir.`);
      process.exit(1);
    }
    const imageDir = path.resolve(g.imageDir);
    // Anzeigename/Beschreibung sind optional; ohne Anzeigename wird der slug verwendet
    const displayName = typeof g.displayName === 'string' && g.displayName.trim() ? g.displayName.trim() : g.slug;
    const description = typeof g.description === 'string' ? g.description.trim() : '';
    return {
      slug: g.slug,
      displayName,
      description,
      imageDir,
      // Generierte Dateien liegen im Galerie-Ordner selbst (thumb/ + preview/)
      thumbDir: path.join(imageDir, 'thumb'),
      previewDir: path.join(imageDir, 'preview'),
    };
  });
  // Doppelte Slugs abfangen
  const seen = new Set();
  for (const g of galleries) {
    if (seen.has(g.slug)) {
      console.error(`config.json: doppelter slug '${g.slug}'.`);
      process.exit(1);
    }
    seen.add(g.slug);
  }
  // Bind-Adresse: ohne Feld (oder leer) nur lokal; sonst IP oder Domain
  // (wird beim Start aufgelöst – siehe startServer)
  const bindAddress = typeof cfg.bindAddress === 'string' && cfg.bindAddress.trim()
    ? cfg.bindAddress.trim()
    : '127.0.0.1';
  return { port: cfg.port || 8420, bindAddress, galleries };
}

const config = loadConfig();
const app = express();

// Router für eine einzelne Galerie (schließt über die Galerie ein)
function buildGalleryRouter(gallery) {
  const router = express.Router();

  // Galerie-Startseite (mit und ohne Trailing-Slash)
  router.get('/', (req, res) => res.sendFile(PAGE_PATH));

  // Liste aller Bilder dieser Galerie
  router.get('/api/images', (req, res) => {
    res.json(scanImages(gallery));
  });

  // Neu scannen (Thumbnails werden bei Bedarf lazy erzeugt)
  router.post('/api/scan', (req, res) => {
    res.json(scanImages(gallery));
  });

  // Thumbnail ausliefern (400px, wird in thumb/ erzeugt)
  router.get('/thumb/:id', async (req, res) => {
    const images = scanImages(gallery);
    const img = images.find((i) => i.id === req.params.id);
    if (!img) return res.status(404).json({ error: 'Bild nicht gefunden' });
    const dest = await ensureDerived(gallery, img, 'thumb');
    if (!dest) return res.status(500).json({ error: 'Thumbnail konnte nicht erzeugt werden' });
    res.sendFile(dest);
  });

  // Großbild-Vorschau ausliefern (1000px, wird in preview/ erzeugt)
  router.get('/preview/:id', async (req, res) => {
    const images = scanImages(gallery);
    const img = images.find((i) => i.id === req.params.id);
    if (!img) return res.status(404).json({ error: 'Bild nicht gefunden' });
    const dest = await ensureDerived(gallery, img, 'preview');
    if (!dest) return res.status(500).json({ error: 'Großbild-Vorschau konnte nicht erzeugt werden' });
    res.sendFile(dest);
  });

  // Original ausliefern
  router.get('/img/:id', (req, res) => {
    const target = resolveImage(gallery, req.params.id);
    if (!target || !fs.existsSync(target)) return res.status(404).json({ error: 'Bild nicht gefunden' });
    res.sendFile(target);
  });

  // Original als Download anbieten
  router.get('/download/:id', (req, res) => {
    const target = resolveImage(gallery, req.params.id);
    if (!target || !fs.existsSync(target)) return res.status(404).json({ error: 'Bild nicht gefunden' });
    res.download(target, path.basename(target));
  });

  return router;
}

// --- Globale Routes (vor den Galerie-Mounts registriert) ---

// Liste aller Galerien mit Bildanzahl
app.get('/api/galleries', (req, res) => {
  const list = config.galleries.map((g) => ({
    slug: g.slug,
    displayName: g.displayName,
    description: g.description,
    count: scanImages(g).length,
  }));
  res.json(list);
});

// Übersicht-Seite (Root)
app.get('/', (req, res) => res.sendFile(PAGE_PATH));

// --- Pro Galerie einen Router unter /<slug> mounten ---
for (const g of config.galleries) {
  app.use('/' + g.slug, buildGalleryRouter(g));
}

// Bind-Adresse: IP direkt lauschen; bei einer Domain auflösen und die
// aufgelöste IP lauschen. Ohne bindAddress ist der Standard 127.0.0.1 (nur lokal).
function startServer() {
  const host = config.bindAddress;
  const start = (bindHost) => {
    const server = app.listen(config.port, bindHost);
    server.on('error', (err) => {
      console.error(`Webpic konnte auf ${bindHost}:${config.port} nicht lauschen: ${err.message}`);
      console.error('Bitte Bind-Adresse in der config.json (feld "bindAddress") prüfen.');
      process.exit(1);
    });
    server.on('listening', () => {
      const addr = server.address().address;
      const local = addr === '127.0.0.1' || addr === '::1';
      console.log(`Webpic lauscht auf ${addr}:${config.port}`);
      if (!local) {
        console.log('  Hinweis: im Netzwerk erreichbar – ohne Authentifizierung!');
        console.log('  Nur im vertrauten Netzwerk nutzen oder Reverse-Proxy mit Absicherung davor stellen.');
      }
      for (const g of config.galleries) {
        console.log(`  /${g.slug}  →  ${g.imageDir}`);
      }
    });
  };
  if (net.isIP(host)) {
    start(host);
  } else {
    dns.lookup(host, (err, addr) => {
      if (err) {
        console.error(`Bind-Adresse '${host}' ist nicht auflösbar – der Server startet nicht.`);
        process.exit(1);
      }
      start(addr);
    });
  }
}

startServer();