'use strict';

const express = require('express');
const fs = require('fs');
const path = require('path');
const sharp = require('sharp');

const CONFIG_PATH = path.join(__dirname, 'config.json');
const PAGE_PATH = path.join(__dirname, 'public', 'index.html');

const SLUG_RE = /^[a-z0-9]+(-[a-z0-9]+)*$/;
const RESERVED_SLUGS = new Set(['api']);

function loadConfig() {
  // Ohne config.json oder ohne Galerien startet der Server trotzdem
  // (Übersichtsseite mit 0 Galerien); Galerien kommen per add-gallery.sh dazu.
  if (!fs.existsSync(CONFIG_PATH)) {
    console.warn('Keine config.json gefunden – starte ohne Galerien. Galerie anlegen: ./add-gallery.sh');
    return { port: 8420, galleries: [] };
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
  return { port: cfg.port || 8420, galleries };
}

const config = loadConfig();
const app = express();

const IMAGE_EXT = new Set(['.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp', '.tif', '.tiff', '.avif']);
const THUMB_SIZE = 400;
const PREVIEW_SIZE = 1000;

// Alle Bilder in einem Galerie-Ordner (rekursiv) einsammeln
function scanImages(gallery) {
  const results = [];
  const GENERATED_DIRS = new Set(['thumb', 'preview']);
  function walk(dir, isRoot) {
    let entries;
    try {
      entries = fs.readdirSync(dir, { withFileTypes: true });
    } catch {
      return;
    }
    for (const entry of entries) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        // Generierte Ordner an der Galerie-Wurzel überspringen
        if (!(isRoot && GENERATED_DIRS.has(entry.name))) walk(full, false);
      } else if (IMAGE_EXT.has(path.extname(entry.name).toLowerCase())) {
        try {
          const st = fs.statSync(full);
          const rel = path.relative(gallery.imageDir, full);
          results.push({
            id: Buffer.from(rel).toString('base64url'),
            name: rel,
            size: st.size,
            mtime: st.mtimeMs,
          });
        } catch { /* Datei vanished zwischen listing und stat */ }
      }
    }
  }
  walk(gallery.imageDir, true);
  results.sort((a, b) => a.name.localeCompare(b.name, 'de'));
  return results;
}

// ID (base64url des relativen Pfads) sicher zu einem Pfad INNERHALB des Galerie-Ordners auflösen
function resolveImage(gallery, id) {
  let rel;
  try {
    rel = Buffer.from(id, 'base64url').toString('utf8');
  } catch {
    return null;
  }
  const target = path.resolve(gallery.imageDir, rel);
  const root = gallery.imageDir + path.sep;
  if (!target.startsWith(root)) return null;
  return target;
}

// Pfade der generierten Dateien: im Galerie-Ordner selbst (thumb/ bzw. preview/),
// Unterordner-Struktur wird gespiegelt. z. B. ring.jpg → thumb/ring.webp und preview/ring-1000.webp
function derivedPath(gallery, img, kind) {
  const parsed = path.parse(img.name);
  const suffix = kind === 'preview' ? '-1000.webp' : '.webp';
  const baseDir = kind === 'preview' ? gallery.previewDir : gallery.thumbDir;
  return path.join(baseDir, parsed.dir, parsed.name + suffix);
}

// Bei Bedarf erzeugen; neu erzeugen, wenn das Original neuer ist als die generierte Datei
async function ensureDerived(gallery, img, kind) {
  const target = resolveImage(gallery, img.id);
  if (!target) return null;
  const st = fs.statSync(target);
  const dest = derivedPath(gallery, img, kind);
  if (fs.existsSync(dest) && fs.statSync(dest).mtimeMs >= st.mtimeMs) return dest;
  const size = kind === 'preview' ? PREVIEW_SIZE : THUMB_SIZE;
  try {
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    await sharp(target)
      .rotate()
      .resize({ width: size, height: size, fit: 'inside', withoutEnlargement: true })
      .webp({ quality: 80 })
      .toFile(dest);
    return dest;
  } catch (err) {
    console.error(`${kind} fehlgeschlagen für ${gallery.slug}/${img.name}: ${err.message}`);
    return null;
  }
}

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

app.listen(config.port, '127.0.0.1', () => {
  console.log(`Webpic läuft auf http://127.0.0.1:${config.port}`);
  for (const g of config.galleries) {
    console.log(`  /${g.slug}  →  ${g.imageDir}`);
  }
});