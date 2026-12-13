'use strict';
// Arbeitet die Bilder einer (oder aller) Galerie einmal durch und erzeugt
// dabei alle Thumbnails (400px) und Großbild-Vorschauen (1000px) – mit
// Fortschrittsanzeige pro Bild. Bereits aktuelle Dateien werden übersprungen,
// dadurch ist ein erneuter Aufruf cheap.
//
// Aufgerufen automatisch von add-gallery.sh (für die gerade angelegte Galerie),
// manuell auch für bestehende Galerien:
//   node generate-images.js          (alle Galerien)
//   node generate-images.js <slug>   (nur eine Galerie)

const fs = require('fs');
const path = require('path');
const { scanImages, resolveImage, derivedPath, ensureDerived } = require('./lib/images');

const CONFIG_PATH = path.join(__dirname, 'config.json');

// Ist die generierte Datei für dieses Bild schon aktuell (nicht älter als das Original)?
function isFresh(gallery, img, kind) {
  const src = resolveImage(gallery, img.id);
  if (!src || !fs.existsSync(src)) return false;
  const stSrc = fs.statSync(src);
  const dest = derivedPath(gallery, img, kind);
  return fs.existsSync(dest) && fs.statSync(dest).mtimeMs >= stSrc.mtimeMs;
}

async function main() {
  if (!fs.existsSync(CONFIG_PATH)) {
    console.error('Keine config.json gefunden – nichts zu tun.');
    process.exit(1);
  }
  const cfg = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
  const all = cfg.galleries || [];

  const slugArg = process.argv[2];
  let targets;
  if (slugArg) {
    targets = all.filter((g) => g.slug === slugArg);
    if (targets.length === 0) {
      console.error(`Galerie '${slugArg}' ist in der config.json nicht vorhanden.`);
      process.exit(1);
    }
  } else {
    targets = all;
  }

  if (targets.length === 0) {
    console.log('Keine Galerien in der config.json – nichts zu tun.');
    return 0;
  }

  let totalMade = 0;
  let totalSkipped = 0;
  let totalFailed = 0;

  for (const raw of targets) {
    if (!raw.slug || !raw.imageDir) {
      console.warn(`Galerie-Eintrag ohne slug oder imageDir – übersprungen: ${JSON.stringify(raw)}`);
      continue;
    }
    // gleiche Form wie server.js (Pfad auflösen, thumb/preview-Ordner ableiten)
    const gallery = { slug: raw.slug, imageDir: path.resolve(raw.imageDir) };
    gallery.thumbDir = path.join(gallery.imageDir, 'thumb');
    gallery.previewDir = path.join(gallery.imageDir, 'preview');

    const images = scanImages(gallery);
    console.log(`\nGalerie '/${gallery.slug}' – ${images.length} ${images.length === 1 ? 'Bild' : 'Bilder'}`);
    if (images.length === 0) {
      console.log('  (keine Bilder gefunden – nichts zu erzeugen)');
      continue;
    }

    const width = String(images.length).length;
    let made = 0;
    let skipped = 0;
    let failed = 0;

    for (let i = 0; i < images.length; i++) {
      const img = images[i];
      const counter = `[${String(i + 1).padStart(width)}/${images.length}]`;
      const thumbFresh = isFresh(gallery, img, 'thumb');
      const previewFresh = isFresh(gallery, img, 'preview');
      if (thumbFresh && previewFresh) {
        skipped++;
        console.log(`${counter} ${img.name} – bereits aktuell`);
        continue;
      }
      const thumb = await ensureDerived(gallery, img, 'thumb', true);
      const preview = await ensureDerived(gallery, img, 'preview', true);
      if (thumb && preview) {
        made++;
        console.log(`${counter} ${img.name} – erzeugt (thumb + preview)`);
      } else {
        failed++;
        console.log(`${counter} ${img.name} – FEHLER bei der Erzeugung`);
      }
    }

    console.log(`  → ${made} erzeugt, ${skipped} bereits aktuell, ${failed} Fehler`);
    totalMade += made;
    totalSkipped += skipped;
    totalFailed += failed;
  }

  console.log(`\nGesamt: ${totalMade} erzeugt, ${totalSkipped} bereits aktuell, ${totalFailed} Fehler`);
  return totalFailed > 0 ? 1 : 0;
}

main().then((code) => process.exit(code)).catch((err) => {
  console.error(`Unerwarteter Fehler: ${err.message}`);
  process.exit(1);
});