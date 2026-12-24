#!/usr/bin/env node
// One-time migration aid: converts src/i18n/locales/{en,zh-TW}/*.ts into
// RoshiKit/Sources/RoshiKit/Resources/Localizable.xcstrings.
// Usage: node scripts/i18n-to-xcstrings.mjs [--check]
import { readdirSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const outPath = join(root, 'RoshiKit/Sources/RoshiKit/Resources/Localizable.xcstrings');
const check = process.argv.includes('--check');

function unescapeString(raw, quote) {
  let out = '';
  for (let i = 0; i < raw.length; i++) {
    const c = raw[i];
    if (c !== '\\') {
      out += c;
      continue;
    }
    const n = raw[++i];
    if (n === 'n') out += '\n';
    else if (n === 't') out += '\t';
    else if (n === 'r') out += '\r';
    else if (n === '\\' || n === quote || n === "'" || n === '"') out += n;
    else if (n === 'u') {
      out += String.fromCharCode(parseInt(raw.slice(i + 1, i + 5), 16));
      i += 4;
    } else out += n;
  }
  return out;
}

/** Parse a flat `export const name = { key: 'value', ... }` module. */
function parseCatalog(source, file) {
  const entries = {};
  const re =
    /^\s*([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(?:\n\s*)?('(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*")\s*,?\s*$/gm;
  let match;
  let count = 0;
  while ((match = re.exec(source))) {
    const literal = match[2];
    entries[match[1]] = unescapeString(literal.slice(1, -1), literal[0]);
    count++;
  }
  // Every non-comment, non-brace line inside the object must have matched.
  const body = source.slice(source.indexOf('{') + 1, source.lastIndexOf('}'));
  const lines = body
    .split('\n')
    .map((l) => l.trim())
    .filter((l) => l && !l.startsWith('//'));
  const valueLines = lines.filter((l) => !/^[A-Za-z_][A-Za-z0-9_]*\s*:$/.test(l));
  if (valueLines.length !== count) {
    throw new Error(`${file}: parsed ${count} entries but found ${valueLines.length} value lines`);
  }
  return entries;
}

function loadLocale(dir) {
  const catalog = {};
  for (const file of readdirSync(dir).sort()) {
    if (!file.endsWith('.ts') || file === 'index.ts') continue;
    const namespace = file.replace(/\.ts$/, '');
    const entries = parseCatalog(readFileSync(join(dir, file), 'utf8'), file);
    for (const [key, value] of Object.entries(entries)) {
      catalog[`${namespace}.${key}`] = value;
    }
  }
  return catalog;
}

const en = loadLocale(join(root, 'src/i18n/locales/en'));
const zh = loadLocale(join(root, 'src/i18n/locales/zh-TW'));

const strings = {};
for (const key of Object.keys(en).sort()) {
  const localizations = {
    en: { stringUnit: { state: 'translated', value: en[key] } },
  };
  if (zh[key] !== undefined) {
    localizations['zh-Hant'] = { stringUnit: { state: 'translated', value: zh[key] } };
  }
  strings[key] = { extractionState: 'manual', localizations };
}

const catalog = { sourceLanguage: 'en', strings, version: '1.0' };
const text = JSON.stringify(catalog, null, 2) + '\n';

const missingZh = Object.keys(en).filter((k) => zh[k] === undefined);
const extraZh = Object.keys(zh).filter((k) => en[k] === undefined);
console.log(`${Object.keys(en).length} keys, ${missingZh.length} missing zh-TW, ${extraZh.length} extra zh-TW`);
if (missingZh.length) console.log('missing:', missingZh.join(', '));
if (extraZh.length) console.log('extra:', extraZh.join(', '));

if (check) {
  if (!existsSync(outPath) || readFileSync(outPath, 'utf8') !== text) {
    console.error('Localizable.xcstrings is out of date');
    process.exit(1);
  }
  console.log('Localizable.xcstrings is up to date');
} else {
  writeFileSync(outPath, text);
  console.log(`wrote ${outPath}`);
}
