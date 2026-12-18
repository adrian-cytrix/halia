import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js';

import { parseLock, render, lockPath, outPath } from '../scripts/gen-schema.js';
import { readDatabase, tableName, resolveDatabasePath } from '../src/cocoon.js';
import { buildSnapshot, SnapshotCache, formatMinor } from '../src/snapshot.js';
import * as tools from '../src/tools.js';
import { makeFixture } from './fixture.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const file = makeFixture();
const hash = (f) => createHash('sha256').update(readFileSync(f)).digest('hex');

test('schema.generated.js matches cocoon.lock (run npm run gen-schema)', () => {
  // Git may check files out with CRLF on Windows.
  const lf = (t) => t.replace(/\r\n/g, '\n');
  assert.equal(lf(readFileSync(outPath, 'utf8')), render(parseLock(readFileSync(lockPath, 'utf8'))));
});

test('table names follow Cocoon', () => {
  assert.equal(tableName('ExpenseDoc'), 'expense_doc');
  assert.equal(tableName('StockTransactionDoc'), 'stock_transaction_doc');
});

test('database path: --db, then HALIA_DB', () => {
  assert.equal(resolveDatabasePath(['--db', '/x/halia.cocoon'], {}), path.resolve('/x/halia.cocoon'));
  assert.equal(resolveDatabasePath([], { HALIA_DB: '/y/h.cocoon' }), path.resolve('/y/h.cocoon'));
});

test('formatMinor is exact', () => {
  assert.equal(formatMinor(12345, 2), '123.45');
  assert.equal(formatMinor(-5, 2), '-0.05');
  assert.equal(formatMinor(10330375000000, 12), '10.330375');
  assert.equal(formatMinor(700, 0), '700');
});

test('decodes documents and leaves the file unchanged', () => {
  const before = hash(file);
  const raw = readDatabase(file);
  assert.equal(hash(file), before);
  assert.equal(raw.prefs.default_currency, 'PHP');
  const e4 = raw.docs.ExpenseDoc.find((e) => e.id === 'e4');
  assert.equal(e4.amountMinor, 372500);
  assert.equal(e4.paidByLender, true);
  assert.equal(e4.budgetId, '');
  const s1 = raw.docs.StockTransactionDoc.find((s) => s.id === 's1');
  assert.equal(s1.priceMinor, 30 * 10 ** 12);
  assert.equal(s1.type, 'buy');
});

const snap = () => new SnapshotCache(file).get();

test('overview totals cover the default currency only', () => {
  const o = tools.overview(snap());
  assert.equal(o.default_currency, 'PHP');
  assert.equal(o.totals.in_accounts, '11500.50');
  assert.equal(o.totals.loans_owed, '4025.00');
  assert.equal(o.records.expenses, 5);
});

test('summarize resolves built-in and custom categories', () => {
  const s = tools.summarize(snap(), { from: '2026-12-01', to: '2026-12-31' });
  assert.equal(s.total, '475.50');
  assert.deepEqual(s.groups.map((g) => [g.category, g.total]), [['Food', '325.50'], ['Coffee', '150.00']]);
});

test('cash flow leaves out transfers, loans and other currencies', () => {
  const c = tools.cashFlow(snap(), {});
  assert.deepEqual(c.months.map((m) => [m.month, m.income, m.expenses, m.net]), [
    ['2026-11', '30000.00', '3725.00', '26275.00'],
    ['2026-12', '25012.34', '475.50', '24536.84'],
  ]);
});

test('search finds transactions by text, kind and amount', () => {
  const s = snap();
  assert.deepEqual(tools.searchTransactions(s, { text: 'salary' }).transactions.map((t) => t.id), ['i2', 'i1']);
  assert.equal(tools.searchTransactions(s, { kinds: ['transfer'] }).transactions[0].account, 'GoTyme -> Cash');
  assert.deepEqual(tools.searchTransactions(s, { kinds: ['expense'], min_amount: 150, order: 'largest' }).transactions.map((t) => t.id), ['e4', 'e2', 'e3']);
});

test('budgets and loans', () => {
  const s = snap();
  assert.deepEqual({ ...tools.budgets(s).budgets[0] }, {
    name: 'Food Dec', currency: 'PHP', target: 5000, spent: 325.5, remaining: 4674.5, start_date: '2026-12-01', end_date: '2026-12-31',
  });
  const sam = tools.loans(s).loans[0];
  assert.equal(sam.borrowed, 4225);
  assert.equal(sam.repaid, 1200);
  assert.equal(sam.remaining, 4025);
});

test('portfolio uses the average-cost ledger', () => {
  const p = tools.portfolio(snap());
  assert.deepEqual(p.holdings[0], {
    symbol: 'COL', shares: 600, average_cost: '30.1', cost_basis: '18060.00', total_bought: '30100.00',
    total_sold: '13900.00', realized_gain: '1860.00', realized_gain_this_year: p.holdings[0].realized_gain_this_year,
    dividends: '12.34', currency: 'PHP',
  });
});

test('assets depreciate by whole months', () => {
  const db = buildSnapshot(readDatabase(file), new Date(2026, 11, 18));
  const a = db.prepare('SELECT months_used, accumulated, net FROM assets').get();
  assert.deepEqual({ ...a }, { months_used: 11, accumulated: 11000, net: 25000 });
});

test('query_sql reads but never writes', () => {
  const s = snap();
  const r = tools.querySql(s, { sql: "SELECT category, SUM(amount_minor) t FROM expenses WHERE currency = 'PHP' GROUP BY category ORDER BY t DESC" });
  assert.equal(r.rows[0].category, 'Bills');
  for (const sql of ['DELETE FROM expenses', "ATTACH 'x.db' AS x", 'SELECT 1; DROP TABLE expenses', 'PRAGMA table_info(expenses)',
    'WITH x AS (SELECT 1) DELETE FROM expenses', 'WITH x AS (SELECT 1) REPLACE INTO expenses (id) VALUES (1)']) {
    assert.throws(() => tools.querySql(s, { sql }), undefined, sql);
  }
  assert.equal(tools.querySql(s, { sql: "SELECT 'drop; delete' AS s" }).rows[0].s, 'drop; delete');
  assert.equal(tools.querySql(s, { sql: "SELECT replace(note, 'x', 'y') n FROM expenses LIMIT 1" }).row_count, 1);
});

test('attachments list and open as images', () => {
  const s = snap();
  assert.equal(tools.attachment(s, { owner_id: 'e1' }).value.attachments[0].file_name, 'receipt.png');
  const img = tools.attachment(s, { id: 'att1' });
  assert.equal(img.kind, 'image');
  assert.equal(img.mimeType, 'image/png');
});

test('MCP over stdio: lists read-only tools and answers', async () => {
  const transport = new StdioClientTransport({
    command: process.execPath,
    args: [path.join(here, '..', 'src', 'server.js'), '--db', file],
    stderr: 'ignore',
  });
  const client = new Client({ name: 'test', version: '1' });
  await client.connect(transport);
  try {
    const { tools: list } = await client.listTools();
    assert.ok(list.length >= 10);
    assert.ok(list.every((t) => t.annotations?.readOnlyHint === true));
    const r = await client.callTool({ name: 'get_overview', arguments: {} });
    assert.equal(JSON.parse(r.content[0].text).totals.in_accounts, '11500.50');
    const img = await client.callTool({ name: 'get_attachment', arguments: { id: 'att1' } });
    assert.equal(img.content[1].type, 'image');
    const bad = await client.callTool({ name: 'query_sql', arguments: { sql: 'DELETE FROM expenses' } });
    assert.equal(bad.isError, true);
  } finally {
    await client.close();
  }
});
