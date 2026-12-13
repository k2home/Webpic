'use strict';
// Prüft eine Bind-Adresse (IP oder Domain) für den Server.
// Wird von install.sh und update.sh aufgerufen, um --ip / die Bind-Adresse
// zu validieren, bevor sie in die config.json geschrieben wird.
//
// Aufruf:  node check-host.js <adresse>
// Exit-Codes: 0 = gültig (bei Domains: auflösbar), 1 = ungültige Schreibweise,
//             2 = gültische Domain, aber (noch) nicht auflösbar

const net = require('net');
const dns = require('dns');

const value = process.argv[2];
if (!value || value.length > 253) {
  console.error('Keine gültige Adresse übergeben.');
  process.exit(1);
}

// reine IP-Adresse (IPv4 oder IPv6) → sofort gültig
if (net.isIP(value)) {
  console.log(value);
  process.exit(0);
}

// Domain-Schreibweise prüfen (keine Leerzeichen/Sonderzeichen, keine
// Labels am Anfang/Ende mit Bindestrich)
if (!/^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?)*$/.test(value)) {
  console.error(`'${value}' ist keine gültige IP oder Domain.`);
  process.exit(1);
}

// Domain auflösen – erst wenn es auflösbar ist, kann der Server lauschen
dns.lookup(value, (err, addr) => {
  if (err) {
    console.error(`'${value}' ist (noch) nicht auflösbar.`);
    process.exit(2);
  }
  console.log(`${value} → ${addr}`);
  process.exit(0);
});