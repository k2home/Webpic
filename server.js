'use strict';

const express = require('express');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const sharp = require('sharp');

const CONFIG_PATH = path.join(__dirname, 'config.json');

function loadConfig() {
  if (!fs.existsSync(CONFIG_PATH)) {
    console.error('Keine config.json gefunden. Bitte zuerst ./setup.sh ausführen.');
    process.exit(1);
  }
  const cfg = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
  if (!cfg.imageDir) {
    console.error('config.json: imageDir fehlt.');
    process.exit(1);
  }
  return {
    port: cfg.port || 8420,
    imageDir: path.resolve(cfg.imageDir),
    thumbDir: path.resolve(cfg.thumbDir || path.join(__dirname, 'thumbs')),
  };
}

const config = loadConfig();
const app = express();

// Thumbnail-Cache-Ordner sicherstellen
fs.mkdirSync(config.thumbDir, { recursive: true });

const IMAGE_EXT = new Set(['.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp', '.tif', '.tiff', '.avif']);
const THUMB_SIZE = 400;

// Alle Bilder im imageDir (rekursiv) einsammeln
function scanImages() {
  const results = [];
  function walk(dir) {
    let entries;
    try {
      entries = fs.readdirSync(dir, { withFileTypes: true });
    } catch {
      return;
    }
    for (const entry of entries) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(full);
      } else if (IMAGE_EXT.has(path.extname(entry.name).toLowerCase())) {
        try {
          const st = fs.statSync(full);
          const rel = path.relative(config.imageDir, full);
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
  walk(config.imageDir);
  results.sort((a, b) => a.name.localeCompare(b.name, 'de'));
  return results;
}

// ID (base64url des relativen Pfads) sicher zu einem Pfad innerhalb von imageDir auflösen
function resolveImage(id) {
  let rel;
  try {
    rel = Buffer.from(id, 'base64url').toString('utf8');
  } catch {
    return null;
  }
  const target = path.resolve(config.imageDir, rel);
  const root = config.imageDir + path.sep;
  if (!target.startsWith(root) && target !== config.imageDir) return null;
  return target;
}

// Thumbnail-Dateiname: Deterministisch aus Pfad + mtime + Größe (nur bei Änderung neu erzeugen)
function thumbPathFor(rel, st) {
  const key = `${rel}|${st.mtimeMs}|${st.size}`;
  const hash = crypto.createHash('sha256').update(key).digest('hex').slice(0, 32);
  return path.join(config.thumbDir, `${hash}.webp`);
}

async function ensureThumb(img) {
  const target = resolveImage(img.id);
  if (!target) return null;
  const st = fs.statSync(target);
  const dest = thumbPathFor(img.name, st);
  if (fs.existsSync(dest)) return dest;
  try {
    const info = await sharp(target)
      .rotate()
      .resize({ width: THUMB_SIZE, height: THUMB_SIZE, fit: 'inside', withoutEnlargement: true })
      .webp({ quality: 80 })
      .toFile(dest);
    return dest;
  } catch (err) {
    console.error(`Thumbnail fehlgeschlagen für ${img.name}: ${err.message}`);
    return null;
  }
}

app.use(express.static(path.join(__dirname, 'public')));

// Liste aller Bilder
app.get('/api/images', (req, res) => {
  const images = scanImages();
  res.json(images);
});

// Neu scannen (aktualisiert Liste, Thumbnails werden bei Bedarf lazy erzeugt)
app.post('/api/scan', (req, res) => {
  const images = scanImages();
  res.json(images);
});

// Thumbnail ausliefern
app.get('/thumb/:id', async (req, res) => {
  const images = scanImages();
  const img = images.find((i) => i.id === req.params.id);
  if (!img) return res.status(404).json({ error: 'Bild nicht gefunden' });
  const dest = await ensureThumb(img);
  if (!dest) return res.status(500).json({ error: 'Thumbnail konnte nicht erzeugt werden' });
  res.sendFile(dest);
});

// Original ausliefern
app.get('/img/:id', (req, res) => {
  const target = resolveImage(req.params.id);
  if (!target || !fs.existsSync(target)) return res.status(404).json({ error: 'Bild nicht gefunden' });
  res.sendFile(target);
});

// Original als Download anbieten
app.get('/download/:id', (req, res) => {
  const target = resolveImage(req.params.id);
  if (!target || !fs.existsSync(target)) return res.status(404).json({ error: 'Bild nicht gefunden' });
  res.download(target);
});

app.listen(config.port, '127.0.0.1', () => {
  console.log(`Webpic läuft auf http://127.0.0.1:${config.port} (Bilder: ${config.imageDir})`);
});