'use strict';
// Übersetzt die config.json in das aktuelle Format (siehe CURRENT_VERSION).
// Bestehende Galerien bleiben IMMER erhalten: Alte Schreibweisen werden nur
// übersetzt, nichts wird gelöscht oder übersprungen.
//
// Aufruf:  node migrate-config.js [pfad/zur/config.json]

const fs = require('fs');
const path = require('path');
const os = require('os');

const CONFIG_PATH = process.argv[2] || path.join(__dirname, 'config.json');
const CURRENT_VERSION = 2;

function expandHome(p) {
  if (typeof p !== 'string') return p;
  return p.startsWith('~') ? path.join(os.homedir(), p.slice(1)) : p;
}

// Jeder Eintrag MIGRATIONS[n] übersetzt Version n → n+1.
// Für neue Config-Änderungen: hier einen neuen Schritt ergänzen und
// CURRENT_VERSION erhöhen.
const MIGRATIONS = {
  // v1 → v2: legacy-Notation ins aktuelle Format normalisieren:
  //   - fehlendes configVersion → setzen
  //   - 'name'/'id' statt 'slug', 'path'/'dir'/'images'/'imagesDir' statt 'imageDir'
  //   - fehlender port → 8420, '~'-Pfade → expandieren
  1(cfg) {
    // Unbekannte Top-Level-Felder (z. B. bindAddress) bleiben erhalten
    const out = { ...cfg };
    out.port = Number(cfg.port) || 8420;
    out.galleries = [];
    const list = Array.isArray(cfg.galleries) ? cfg.galleries : [];
    const warnings = [];
    for (const g of list) {
      const entry = { ...g }; // unbekannte Felder bleiben erhalten
      if (entry.slug == null) entry.slug = g.name ?? g.id;
      if (entry.imageDir == null) entry.imageDir = g.path ?? g.dir ?? g.images ?? g.imagesDir;
      if (typeof entry.imageDir === 'string') entry.imageDir = expandHome(entry.imageDir);
      if (!entry.slug || !entry.imageDir) {
        warnings.push(`  Galerie ohne slug oder imageDir wurde übernommen (der Server kann sie ggf. ablehnen): ${JSON.stringify(g)}`);
      }
      out.galleries.push(entry);
    }
    if (warnings.length) console.warn(warnings.join('\n'));
    return out;
  },
};

function translate() {
  if (!fs.existsSync(CONFIG_PATH)) {
    console.log('Keine config.json gefunden – nichts zu übersetzen.');
    return;
  }
  let raw;
  try {
    raw = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
  } catch (err) {
    console.error(`config.json ist kein gültiges JSON (${err.message}). Bitte manuell prüfen.`);
    process.exit(1);
  }
  const fromVersion = Number(raw.configVersion) || 1;
  if (fromVersion > CURRENT_VERSION) {
    console.warn(`Warnung: config.json hat Version ${fromVersion} und ist neuer als dieses Skript versteht (aktuell: ${CURRENT_VERSION}). Es wird nichts geändert.`);
    return;
  }
  let cfg = raw;
  const steps = [];
  let v = fromVersion;
  while (MIGRATIONS[v]) {
    cfg = MIGRATIONS[v](cfg);
    steps.push(`v${v} → v${v + 1}`);
    v++;
  }
  cfg.configVersion = CURRENT_VERSION;
  if (steps.length > 0 || raw.configVersion !== CURRENT_VERSION) {
    fs.writeFileSync(CONFIG_PATH, JSON.stringify(cfg, null, 2) + '\n');
    const count = Array.isArray(cfg.galleries) ? cfg.galleries.length : 0;
    const what = steps.length ? `übersetzt (${steps.join(', ')})` : 'Versions-Feld ergänzt';
    console.log(`config.json ${what}: ${count} ${count === 1 ? 'Galerie' : 'Galerien'} erhalten.`);
  } else {
    console.log('config.json ist im aktuellen Format – nichts zu tun.');
  }
}

translate();