'use strict';
// Gemeinsame Bild-Logik für server.js und generate-images.js:
// Scannen, ID-Auflösung (traversal-gesichert) und Erzeugen der
// Thumbnail-Dateien (400px) und Großbild-Vorschauen (1000px).

const fs = require('fs');
const path = require('path');
const sharp = require('sharp');

const IMAGE_EXT = new Set(['.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp', '.tif', '.tiff', '.avif']);
const THUMB_SIZE = 400;
const PREVIEW_SIZE = 1000;
const GENERATED_DIRS = new Set(['thumb', 'preview']);

// Alle Bilder in einem Galerie-Ordner (rekursiv) einsammeln
function scanImages(gallery) {
  const results = [];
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

// ID (base64url des relativen Pfads) sicher zu einem Pfad INNERHALB des
// Galerie-Ordners auflösen (Schutz gegen Pfad-Traversal)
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
// Unterordner-Struktur wird gespiegelt.
// z. B. ring.jpg → thumb/ring.webp und preview/ring-1000.webp
function derivedPath(gallery, img, kind) {
  const parsed = path.parse(img.name);
  const suffix = kind === 'preview' ? '-1000.webp' : '.webp';
  const baseDir = kind === 'preview' ? gallery.previewDir : gallery.thumbDir;
  return path.join(baseDir, parsed.dir, parsed.name + suffix);
}

// Bei Bedarf erzeugen; neu erzeugen, wenn das Original neuer ist als die
// generierte Datei. quiet=true unterdrückt die Fehler-Ausgabe (der Aufrufend
// meldet selbst, z. B. generate-images.js mit Fortschrittsanzeige).
async function ensureDerived(gallery, img, kind, quiet = false) {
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
    if (!quiet) console.error(`${kind} fehlgeschlagen für ${gallery.slug}/${img.name}: ${err.message}`);
    return null;
  }
}

module.exports = { IMAGE_EXT, THUMB_SIZE, PREVIEW_SIZE, scanImages, resolveImage, derivedPath, ensureDerived };