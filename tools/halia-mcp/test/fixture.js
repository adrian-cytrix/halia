// Builds a small Halia database the way Cocoon lays it out: one table per
// collection, documents as canonical protobuf with the field numbers from
// cocoon.lock, prefs in _cocoon_prefs.
import { DatabaseSync } from 'node:sqlite';
import { mkdtempSync, mkdirSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';

import { collections, schemaVersion } from '../src/schema.generated.js';
import { tableName } from '../src/cocoon.js';

function varint(out, v) {
  let n = BigInt.asUintN(64, BigInt(v));
  do {
    let byte = Number(n & 0x7fn);
    n >>= 7n;
    if (n) byte |= 0x80;
    out.push(byte);
  } while (n);
}

const zig = (v) => (BigInt(v) << 1n) ^ (BigInt(v) >> 63n);

export function encode(model, doc) {
  const out = [];
  const fields = Object.entries(collections[model].fields).sort((a, b) => a[1].number - b[1].number);
  for (const [name, f] of fields) {
    const v = doc[name];
    if (v === undefined || v === null) continue;
    const t = f.type.replace(/\?$/, '');
    if (t === 'int' || t === 'DateTime') {
      varint(out, (f.number << 3) | 0);
      varint(out, zig(t === 'DateTime' ? BigInt(new Date(v).getTime()) * 1000n : v));
    } else if (t === 'bool') {
      varint(out, (f.number << 3) | 0);
      varint(out, v ? 1 : 0);
    } else {
      const bytes = new TextEncoder().encode(String(v));
      varint(out, (f.number << 3) | 2);
      varint(out, bytes.length);
      out.push(...bytes);
    }
  }
  return Uint8Array.from(out);
}

const at = (s) => new Date(s).toISOString();
const ts = { createdAt: at('2026-12-01T00:00:00Z'), updatedAt: at('2026-12-01T00:00:00Z') };

/** Writes the fixture and returns the path of halia.cocoon. */
export function makeFixture() {
  const dir = mkdtempSync(path.join(os.tmpdir(), 'halia-mcp-'));
  const file = path.join(dir, 'halia.cocoon');
  const db = new DatabaseSync(file);
  db.exec('PRAGMA journal_mode = WAL');
  db.exec('CREATE TABLE _cocoon_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
  db.exec('CREATE TABLE _cocoon_prefs (key TEXT PRIMARY KEY NOT NULL, kind INTEGER NOT NULL, value BLOB NOT NULL) WITHOUT ROWID');
  db.prepare('INSERT INTO _cocoon_meta VALUES (?, ?)').run('schema_version', String(schemaVersion));
  db.prepare('INSERT INTO _cocoon_prefs VALUES (?, ?, ?)').run('default_currency', 1, Uint8Array.from([0x0a, 3, 0x50, 0x48, 0x50]));
  for (const model of Object.keys(collections)) {
    db.exec(`CREATE TABLE ${tableName(model)} (id TEXT NOT NULL, data BLOB NOT NULL)`);
  }
  const put = (model, id, doc) =>
    db.prepare(`INSERT INTO ${tableName(model)} (id, data) VALUES (?, ?)`).run(id, encode(model, doc));

  put('AccountDoc', 'a-cash', { name: 'Cash', type: 'cash', balanceMinor: 150050, currency: 'PHP', ...ts });
  put('AccountDoc', 'a-bank', { name: 'GoTyme', type: 'bank', balanceMinor: 1000000, currency: 'PHP', ...ts });
  put('AccountDoc', 'a-usd', { name: 'Wise USD', type: 'bank', balanceMinor: 5000, currency: 'USD', ...ts });
  put('ExpenseCategoryDoc', 'cat-coffee', { name: 'Coffee', iconKey: 'cup', builtIn: false, hidden: false });
  put('BudgetDoc', 'b-food', { name: 'Food Dec', targetAmountMinor: 500000, currency: 'PHP', startDate: at('2026-12-01T00:00:00'), endDate: at('2026-12-31T00:00:00'), ...ts });
  const exp = (id, amountMinor, categoryId, on, extra = {}) => put('ExpenseDoc', id, {
    amountMinor, currency: 'PHP', categoryId, accountId: 'a-cash', occurredAt: at(`${on.slice(0, 4)}-${on.slice(4, 6)}-${on.slice(6)}T04:00:00Z`), occurredOn: Number(on), note: '', ...ts, ...extra,
  });
  exp('e1', 12550, 'c1', '20261201', { budgetId: 'b-food', note: 'Jollibee lunch' });
  exp('e2', 20000, 'c1', '20261205', { budgetId: 'b-food', note: 'Groceries' });
  exp('e3', 15000, 'cat-coffee', '20261207', { note: 'Coffee beans' });
  exp('e4', 372500, 'c4', '20261110', { accountId: '', loanId: 'l-sam', paidByLender: true, note: 'Rent paid by Sam' });
  exp('e5', 9999, 'c2', '20261115', { currency: 'USD', accountId: 'a-usd', note: 'Uber abroad' });
  put('IncomeDoc', 'i1', { amountMinor: 3000000, currency: 'PHP', categoryId: 'inc_c1', accountId: 'a-bank', occurredAt: at('2026-11-30T02:00:00Z'), occurredOn: 20261130, note: 'November salary', ...ts });
  put('IncomeDoc', 'i2', { amountMinor: 2500000, currency: 'PHP', categoryId: 'inc_c1', accountId: 'a-bank', occurredAt: at('2026-12-15T02:00:00Z'), occurredOn: 20261215, note: 'December salary', ...ts });
  put('IncomeDoc', 'i3', { amountMinor: 1234, currency: 'PHP', categoryId: 'inc_c5', accountId: 'a-bank', occurredAt: at('2026-12-10T02:00:00Z'), occurredOn: 20261210, note: 'COL dividend', stockSymbol: 'COL', ...ts });
  put('TransferDoc', 't1', { fromAccountId: 'a-bank', toAccountId: 'a-cash', amountMinor: 200000, currency: 'PHP', occurredAt: at('2026-12-02T02:00:00Z'), occurredOn: 20261202, note: 'ATM', ...ts });
  put('LoanDoc', 'l-sam', { name: 'Sam', currency: 'PHP', openingMinor: 100000, openingDate: at('2026-11-01T00:00:00Z'), monthlyPaymentMinor: 50000, dueDay: 30, note: '', ...ts });
  put('LoanEntryDoc', 'le1', { loanId: 'l-sam', kind: 'borrow', accountId: 'a-cash', amountMinor: 50000, currency: 'PHP', occurredAt: at('2026-11-05T02:00:00Z'), occurredOn: 20261105, note: '', ...ts });
  put('LoanEntryDoc', 'le2', { loanId: 'l-sam', kind: 'repay', accountId: 'a-bank', amountMinor: 120000, currency: 'PHP', occurredAt: at('2026-12-03T02:00:00Z'), occurredOn: 20261203, note: '', ...ts });
  const P = 10n ** 12n;
  put('StockTransactionDoc', 's1', { symbol: 'COL', shares: 1000, priceMinor: 30n * P / 1n, averageCostMinor: 0, totalWithFeesMinor: 3010000, currency: 'PHP', type: 'buy', accountId: 'a-bank', occurredAt: at('2026-11-02T02:00:00Z'), ...ts });
  put('StockTransactionDoc', 's2', { symbol: 'COL', shares: 400, priceMinor: 35n * P, averageCostMinor: 0, totalWithFeesMinor: 1390000, currency: 'PHP', type: 'sell', accountId: 'a-bank', occurredAt: at('2026-12-02T02:00:00Z'), ...ts });
  put('AssetDoc', 'as1', { name: 'Laptop', costMinor: 3600000, currency: 'PHP', acquiredAt: at('2026-01-10T00:00:00'), usefulLifeMonths: 36, expenseId: '', note: '', soldOn: 0, saleProceedsMinor: 0, saleIncomeId: '', ...ts });
  put('AttachmentDoc', 'att1', { ownerId: 'e1', fileName: 'receipt.png', storedName: 'att1.png', sizeBytes: 67, addedAt: at('2026-12-01T05:00:00Z') });
  db.close();

  mkdirSync(path.join(dir, 'halia-attachments'));
  // A 1x1 PNG.
  writeFileSync(path.join(dir, 'halia-attachments', 'att1.png'), Buffer.from(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64'));
  return file;
}
