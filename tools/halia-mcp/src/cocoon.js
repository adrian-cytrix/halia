// Reads a Halia Cocoon file without changing it.
//
// Cocoon stores each collection as an SQLite table with an `id` and a `data`
// blob holding the document as canonical protobuf, with field numbers pinned
// in the app's cocoon.lock (see schema.generated.js). This module opens the
// file with SQLite's read-only mode, so nothing here can write to it, and
// decodes each document by field number.
import { DatabaseSync } from 'node:sqlite';
import { existsSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';

import { collections, schemaVersion } from './schema.generated.js';

/** Constructor defaults that are not the proto3 zero value. */
const DEFAULTS = {
  AccountDoc: { type: 'bank', iconKey: 'wallet' },
  StockTransactionDoc: { type: 'buy', currency: 'PHP' },
};

/** Where the app keeps halia.cocoon on each desktop platform. */
export function defaultDatabasePaths() {
  const home = os.homedir();
  switch (process.platform) {
    case 'win32': {
      const appData = process.env.APPDATA ?? path.join(home, 'AppData', 'Roaming');
      return [path.join(appData, 'com.example', 'Halia', 'halia.cocoon')];
    }
    case 'darwin':
      return [
        path.join(home, 'Library', 'Containers', 'com.example.zerosum', 'Data',
          'Library', 'Application Support', 'com.example.zerosum', 'halia.cocoon'),
        path.join(home, 'Library', 'Application Support', 'com.example.zerosum', 'halia.cocoon'),
      ];
    default: {
      const data = process.env.XDG_DATA_HOME ?? path.join(home, '.local', 'share');
      return [path.join(data, 'com.example.zerosum', 'halia.cocoon')];
    }
  }
}

/** The database path: `--db <path>`, then HALIA_DB, then the app's default. */
export function resolveDatabasePath(argv = process.argv.slice(2), env = process.env) {
  const i = argv.indexOf('--db');
  if (i >= 0 && argv[i + 1]) return path.resolve(argv[i + 1]);
  const eq = argv.find((a) => a.startsWith('--db='));
  if (eq) return path.resolve(eq.slice('--db='.length));
  if (env.HALIA_DB) return path.resolve(env.HALIA_DB);
  const candidates = defaultDatabasePaths();
  return candidates.find((p) => existsSync(p)) ?? candidates[0];
}

/** Snake-cased model name, as Cocoon names tables (ExpenseDoc -> expense_doc). */
export function tableName(model) {
  return model.replace(/([a-z0-9])([A-Z])/g, '$1_$2').replace(/([A-Z]+)([A-Z][a-z])/g, '$1_$2').toLowerCase();
}

// ---------------------------------------------------------------------------
// Protobuf wire decoding (the subset Cocoon's generator writes).

class Reader {
  constructor(bytes) {
    this.b = bytes;
    this.i = 0;
  }
  get atEnd() {
    return this.i >= this.b.length;
  }
  varint() {
    let result = 0n;
    let shift = 0n;
    for (;;) {
      if (this.i >= this.b.length) throw new Error('Truncated varint');
      const byte = this.b[this.i++];
      result |= BigInt(byte & 0x7f) << shift;
      if ((byte & 0x80) === 0) return BigInt.asUintN(64, result);
      shift += 7n;
      if (shift > 63n) throw new Error('Varint too long');
    }
  }
  bytes() {
    const n = Number(this.varint());
    const out = this.b.subarray(this.i, this.i + n);
    this.i += n;
    return out;
  }
  skip(wireType) {
    switch (wireType) {
      case 0: this.varint(); break;
      case 1: this.i += 8; break;
      case 2: this.bytes(); break;
      case 5: this.i += 4; break;
      default: throw new Error(`Unsupported wire type ${wireType}`);
    }
  }
}

const utf8 = new TextDecoder();

function zigzag(u) {
  return Number((u >> 1n) ^ -(u & 1n));
}

function zeroOf(type) {
  const t = type.replace(/\?$/, '');
  if (type.endsWith('?')) return null;
  if (t === 'int' || t === 'double') return 0;
  if (t === 'bool') return false;
  if (t === 'String' || t.startsWith('enum:')) return '';
  if (t === 'DateTime') return new Date(0);
  if (t.startsWith('List<')) return [];
  return null;
}

function readValue(r, wireType, type) {
  const t = type.replace(/\?$/, '');
  switch (t) {
    case 'int':
      return zigzag(r.varint());
    case 'DateTime':
      return new Date(Math.trunc(zigzag(r.varint()) / 1000));
    case 'bool':
      return r.varint() !== 0n;
    case 'double': {
      const view = new DataView(r.b.buffer, r.b.byteOffset + r.i, 8);
      r.i += 8;
      return view.getFloat64(0, true);
    }
    case 'String':
      return utf8.decode(r.bytes());
    default:
      if (t.startsWith('enum:')) return utf8.decode(r.bytes());
      r.skip(wireType); // lists, maps and bytes are not used by Halia's docs
      return undefined;
  }
}

/** Decodes one document blob of [model] into a plain object. */
export function decodeDoc(model, bytes) {
  const spec = collections[model];
  const byNumber = new Map();
  for (const [name, f] of Object.entries(spec.fields)) byNumber.set(f.number, [name, f.type]);
  const out = {};
  for (const [name, f] of Object.entries(spec.fields)) out[name] = zeroOf(f.type);
  Object.assign(out, DEFAULTS[model] ?? {});
  const r = new Reader(bytes);
  while (!r.atEnd) {
    const tag = Number(r.varint());
    const number = tag >>> 3;
    const wireType = tag & 7;
    const known = byNumber.get(number);
    if (!known) {
      r.skip(wireType);
      continue;
    }
    const v = readValue(r, wireType, known[1]);
    if (v !== undefined) out[known[0]] = v;
  }
  return out;
}

// ---------------------------------------------------------------------------

/** Decodes a pref value (field 1 of a tiny protobuf message). */
function decodePref(kind, bytes) {
  const r = new Reader(bytes);
  while (!r.atEnd) {
    const tag = Number(r.varint());
    const wireType = tag & 7;
    if (tag >>> 3 !== 1) {
      r.skip(wireType);
      continue;
    }
    if (wireType === 2) return utf8.decode(r.bytes());
    if (wireType === 0) {
      const u = r.varint();
      return kind === 3 ? u !== 0n : zigzag(u);
    }
    r.skip(wireType);
  }
  return null;
}

/**
 * Reads every document of every collection from the Cocoon file at [file].
 *
 * Returns `{ path, schemaVersion, fileSchemaVersion, prefs, docs }` where
 * `docs[model]` is an array of `{ id, ...fields }`.
 */
export function readDatabase(file) {
  if (!existsSync(file)) {
    throw new Error(
      `Halia database not found at ${file}. Open Halia once, or pass --db <path to halia.cocoon> ` +
        '(or set HALIA_DB).',
    );
  }
  const db = new DatabaseSync(file, { readOnly: true });
  try {
    const tables = new Set(
      db.prepare("SELECT name FROM sqlite_master WHERE type = 'table'").all().map((r) => r.name),
    );
    const meta = Object.fromEntries(
      tables.has('_cocoon_meta')
        ? db.prepare('SELECT key, value FROM _cocoon_meta').all().map((r) => [r.key, r.value])
        : [],
    );
    const prefs = {};
    if (tables.has('_cocoon_prefs')) {
      for (const row of db.prepare('SELECT key, kind, value FROM _cocoon_prefs').all()) {
        if (row.kind < 16) prefs[row.key] = decodePref(row.kind, row.value);
      }
    }
    const docs = {};
    for (const model of Object.keys(collections)) {
      const table = tableName(model);
      docs[model] = tables.has(table)
        ? db.prepare(`SELECT id, data FROM ${table}`).all().map((row) => ({
            id: row.id,
            ...decodeDoc(model, row.data),
          }))
        : [];
    }
    return {
      path: file,
      schemaVersion,
      fileSchemaVersion: meta.schema_version ? Number(meta.schema_version) : null,
      prefs,
      docs,
    };
  } finally {
    db.close();
  }
}
