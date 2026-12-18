// The analysis tools, independent of the MCP transport so tests can call them.
import { readFileSync, existsSync } from 'node:fs';
import path from 'node:path';

import { SCHEMA_GUIDE, formatMinor, localDay, scaleOf, PRICE_SCALE } from './snapshot.js';

export const MAX_ROWS = 500;

/** Rejects anything but one SELECT (or WITH ... SELECT) statement. */
export function checkReadOnlySql(sql) {
  const text = sql.trim().replace(/;\s*$/, '');
  const stripped = text.replace(/'(?:[^']|'')*'/g, "''").replace(/--[^\n]*|\/\*[\s\S]*?\*\//g, ' ');
  if (!/^\s*(select|with)\b/i.test(stripped)) {
    throw new Error('Only SELECT queries are allowed (a WITH ... SELECT is fine).');
  }
  if (stripped.includes(';')) throw new Error('Send one statement at a time.');
  if (/\b(attach|detach|pragma|vacuum|insert|update|delete|create|drop|alter)\b|\breplace\s+into\b/i.test(stripped)) {
    throw new Error('Only reading queries are allowed.');
  }
  return text;
}

function rows(db, sql, ...params) {
  return db.prepare(sql).all(...params);
}

const isDay = (s) => /^\d{4}-\d{2}-\d{2}$/.test(s);

function defaultCurrency(raw) {
  return raw.prefs.default_currency || 'PHP';
}

/** Totals of a minor-unit column, formatted, per currency. */
function fmt(minor, currency) {
  return formatMinor(minor, scaleOf(currency));
}

function monthBounds(today = new Date()) {
  const first = new Date(today.getFullYear(), today.getMonth(), 1);
  return { from: localDay(first), to: localDay(today) };
}

export function overview({ raw, db }) {
  const currency = defaultCurrency(raw);
  const accounts = rows(db, 'SELECT name, type, currency, balance FROM accounts ORDER BY balance_minor DESC');
  const sum = (sql) => rows(db, sql, currency)[0]?.t ?? 0;
  const cash = sum('SELECT SUM(balance_minor) t FROM accounts WHERE currency = ?');
  const owed = sum('SELECT SUM(remaining_minor) t FROM loans WHERE currency = ? AND remaining_minor > 0');
  const assets = sum('SELECT SUM(net_minor) t FROM assets WHERE currency = ? AND sold_on IS NULL');
  const counts = Object.fromEntries(
    ['expenses', 'incomes', 'transfers', 'loan_entries', 'stock_trades', 'budgets', 'loans', 'assets', 'attachments']
      .map((t) => [t, rows(db, `SELECT COUNT(*) n FROM ${t}`)[0].n]),
  );
  const range = rows(db, 'SELECT MIN(date) first, MAX(date) last FROM transactions')[0];
  const { from, to } = monthBounds();
  const month = rows(db, `
    SELECT
      (SELECT COALESCE(SUM(amount_minor), 0) FROM incomes WHERE currency = ?1 AND date BETWEEN ?2 AND ?3) income,
      (SELECT COALESCE(SUM(amount_minor), 0) FROM expenses WHERE currency = ?1 AND date BETWEEN ?2 AND ?3) spent`,
  currency, from, to)[0];
  return {
    database: raw.path,
    schema: { file: raw.fileSchemaVersion, server: raw.schemaVersion },
    today: localDay(new Date()),
    default_currency: currency,
    note: `Totals below cover ${currency} only, as in the app.`,
    accounts,
    totals: {
      in_accounts: fmt(cash, currency),
      loans_owed: fmt(owed, currency),
      personal_assets_net: fmt(assets, currency),
      net_worth_excluding_stocks: fmt(cash - owed + assets, currency),
    },
    this_month: { from, to, income: fmt(month.income, currency), spent: fmt(month.spent, currency), left_over: fmt(month.income - month.spent, currency) },
    records: { ...counts, first_date: range.first, last_date: range.last },
    hint: 'Use query_sql for anything the other tools do not cover.',
  };
}

export function querySql({ db }, { sql, limit }) {
  const text = checkReadOnlySql(sql);
  const max = Math.min(limit ?? MAX_ROWS, MAX_ROWS);
  const stmt = db.prepare(text);
  const out = [];
  let truncated = false;
  for (const row of stmt.iterate()) {
    if (out.length >= max) {
      truncated = true;
      break;
    }
    out.push(row);
  }
  return { rows: out, row_count: out.length, truncated };
}

export function searchTransactions({ db }, args) {
  const where = [];
  const params = [];
  const kinds = args.kinds?.length ? args.kinds : null;
  if (kinds) {
    where.push(`kind IN (${kinds.map(() => '?').join(', ')})`);
    params.push(...kinds);
  }
  if (args.from) { where.push('date >= ?'); params.push(args.from); }
  if (args.to) { where.push('date <= ?'); params.push(args.to); }
  if (args.category) { where.push('category LIKE ?'); params.push(`%${args.category}%`); }
  if (args.account) { where.push('account LIKE ?'); params.push(`%${args.account}%`); }
  if (args.text) { where.push('(note LIKE ? OR category LIKE ? OR account LIKE ?)'); params.push(...Array(3).fill(`%${args.text}%`)); }
  if (args.currency) { where.push('currency = ?'); params.push(args.currency); }
  if (args.min_amount != null) { where.push('amount >= ?'); params.push(args.min_amount); }
  if (args.max_amount != null) { where.push('amount <= ?'); params.push(args.max_amount); }
  const order = {
    newest: 'date DESC, id', oldest: 'date ASC, id', largest: 'amount_minor DESC', smallest: 'amount_minor ASC',
  }[args.order ?? 'newest'];
  const limit = Math.min(args.limit ?? 100, MAX_ROWS);
  const filter = where.length ? `WHERE ${where.join(' AND ')}` : '';
  const total = rows(db, `SELECT COUNT(*) n FROM transactions ${filter}`, ...params)[0].n;
  const list = rows(db,
    `SELECT kind, id, date, amount, currency, account, category, note FROM transactions ${filter}
     ORDER BY ${order} LIMIT ? OFFSET ?`, ...params, limit, args.offset ?? 0);
  return { total_matches: total, returned: list.length, offset: args.offset ?? 0, transactions: list };
}

const GROUPS = {
  category: 'category',
  account: "COALESCE(account, '(paid by lender)')",
  month: 'month',
  week: "date(date, '-' || ((CAST(strftime('%w', date) AS INTEGER) + 6) % 7) || ' days')",
  day: 'date',
  weekday: "CASE strftime('%w', date) WHEN '0' THEN '7 Sun' WHEN '1' THEN '1 Mon' WHEN '2' THEN '2 Tue' WHEN '3' THEN '3 Wed' WHEN '4' THEN '4 Thu' WHEN '5' THEN '5 Fri' ELSE '6 Sat' END",
  note: "COALESCE(NULLIF(TRIM(note), ''), '(no note)')",
};

export function summarize({ raw, db }, args) {
  const kind = args.kind ?? 'expense';
  const table = kind === 'income' ? 'incomes' : 'expenses';
  const currency = args.currency ?? defaultCurrency(raw);
  const { from, to } = { ...monthBounds(), ...Object.fromEntries(Object.entries({ from: args.from, to: args.to }).filter(([, v]) => v)) };
  const groupBy = args.group_by ?? 'category';
  const key = GROUPS[groupBy];
  const list = rows(db, `
    SELECT ${key} AS grp, COUNT(*) AS count, SUM(amount_minor) AS total_minor,
      MAX(amount_minor) AS largest_minor
    FROM ${table} WHERE currency = ? AND date BETWEEN ? AND ?
    GROUP BY grp ORDER BY ${['month', 'week', 'day', 'weekday'].includes(groupBy) ? 'grp' : 'total_minor DESC'}`,
  currency, from, to);
  const total = list.reduce((s, r) => s + r.total_minor, 0);
  return {
    kind, currency, from, to, group_by: groupBy,
    total: fmt(total, currency),
    count: list.reduce((s, r) => s + r.count, 0),
    groups: list.map((r) => ({
      [groupBy]: groupBy === 'weekday' ? r.grp.slice(2) : r.grp,
      total: fmt(r.total_minor, currency),
      share_percent: total ? Math.round((r.total_minor / total) * 1000) / 10 : 0,
      count: r.count,
      average: fmt(Math.round(r.total_minor / r.count), currency),
      largest: fmt(r.largest_minor, currency),
    })),
  };
}

export function cashFlow({ raw, db }, args) {
  const currency = args.currency ?? defaultCurrency(raw);
  const from = args.from ?? '0000-01-01';
  const to = args.to ?? '9999-12-31';
  const list = rows(db, `
    WITH m AS (
      SELECT month, amount_minor AS inc, 0 AS exp FROM incomes WHERE currency = ?1 AND date BETWEEN ?2 AND ?3
      UNION ALL
      SELECT month, 0, amount_minor FROM expenses WHERE currency = ?1 AND date BETWEEN ?2 AND ?3)
    SELECT month, SUM(inc) inc, SUM(exp) exp FROM m GROUP BY month ORDER BY month`, currency, from, to);
  return {
    currency,
    note: 'Transfers, loan borrowing/repayments and stock trades are not income or spending, so they are left out.',
    months: list.map((r) => ({
      month: r.month,
      income: fmt(r.inc, currency),
      expenses: fmt(r.exp, currency),
      net: fmt(r.inc - r.exp, currency),
      savings_rate_percent: r.inc ? Math.round(((r.inc - r.exp) / r.inc) * 1000) / 10 : null,
    })),
  };
}

export function budgets({ db }) {
  return { budgets: rows(db, 'SELECT name, currency, target, spent, remaining, start_date, end_date FROM budgets ORDER BY start_date DESC') };
}

export function loans({ db }) {
  return {
    note: 'remaining = opening + borrowed - repaid. Borrowing and repayments are not income or spending.',
    loans: rows(db, `SELECT name, currency, opening, opening_date, borrowed, repaid, remaining,
      monthly_payment, due_day, first_due_date, note FROM loans ORDER BY remaining_minor DESC`),
  };
}

export function assets({ db }) {
  return {
    note: 'Straight-line depreciation by whole months, as of today.',
    assets: rows(db, `SELECT name, currency, cost, acquired_on, useful_life_months, months_used,
      accumulated, net, sold_on, sale_proceeds, note FROM assets ORDER BY acquired_on`),
  };
}

/** Half-even division of BigInts. */
function divHalfEven(num, den) {
  let q = num / den;
  const r = num % den;
  const twice = (r < 0n ? -r : r) * 2n;
  if (twice > den || (twice === den && q % 2n !== 0n)) q += num < 0n ? -1n : 1n;
  return q;
}

/**
 * Holdings from the trade history with the app's average-cost ledger
 * (lib/domain/stocks/portfolio.dart): fee-inclusive cost, sells take cost
 * out at the running average, realized gain = proceeds net of fees - cost.
 * Amounts are tracked at 12 decimals (PRICE_SCALE) and shown at centavos.
 */
export function portfolio({ raw }) {
  const unit = 10n ** BigInt(PRICE_SCALE - 2); // minor unit -> 12 decimals
  const trades = [...raw.docs.StockTransactionDoc].sort((a, b) => a.occurredAt - b.occurredAt);
  const year = new Date().getFullYear();
  const bySymbol = new Map();
  for (const t of trades) {
    const h = bySymbol.get(t.symbol) ?? {
      symbol: t.symbol, currency: t.currency, shares: 0, cost: 0n, bought: 0, sold: 0, realized: 0n, realizedYtd: 0n,
    };
    const amount = BigInt(t.totalWithFeesMinor) * unit;
    if (t.type === 'buy') {
      h.cost += amount;
      h.shares += t.shares;
      h.bought += t.totalWithFeesMinor;
    } else if (h.shares > 0) {
      const soldCost = divHalfEven(h.cost * BigInt(t.shares), BigInt(h.shares));
      h.realized += amount - soldCost;
      if (t.occurredAt.getFullYear() === year) h.realizedYtd += amount - soldCost;
      h.cost -= soldCost;
      h.shares -= t.shares;
      h.sold += t.totalWithFeesMinor;
    }
    bySymbol.set(t.symbol, h);
  }
  const dividends = new Map();
  for (const i of raw.docs.IncomeDoc) {
    if (i.stockSymbol) dividends.set(i.stockSymbol, (dividends.get(i.stockSymbol) ?? 0) + i.amountMinor);
  }
  const toMinor = (v) => Number(divHalfEven(v, unit));
  const holdings = [...bySymbol.values()].map((h) => ({
    symbol: h.symbol,
    shares: h.shares,
    average_cost: h.shares > 0 ? formatMinor(Number(divHalfEven(h.cost, BigInt(h.shares))), PRICE_SCALE) : null,
    cost_basis: fmt(h.shares > 0 ? toMinor(h.cost) : 0, h.currency),
    total_bought: fmt(h.bought, h.currency),
    total_sold: fmt(h.sold, h.currency),
    realized_gain: fmt(toMinor(h.realized), h.currency),
    realized_gain_this_year: fmt(toMinor(h.realizedYtd), h.currency),
    dividends: fmt(dividends.get(h.symbol) ?? 0, h.currency),
    currency: h.currency,
  }));
  return {
    note: 'Halia does not store live prices, so unrealized gains are not included; look up current PSE prices if needed. Average cost includes fees, as in the app.',
    holdings: holdings.filter((h) => h.shares > 0),
    closed_positions: holdings.filter((h) => h.shares <= 0),
  };
}

const IMAGE_TYPES = { jpg: 'image/jpeg', jpeg: 'image/jpeg', png: 'image/png', gif: 'image/gif', webp: 'image/webp' };
const MAX_ATTACHMENT_BYTES = 10 * 1024 * 1024;

/** Lists an expense's or income's attachments, or returns one file's content. */
export function attachment({ raw }, { id, owner_id }) {
  const docs = raw.docs.AttachmentDoc;
  if (!id) {
    const list = docs.filter((a) => !owner_id || a.ownerId === owner_id)
      .map((a) => ({ id: a.id, owner_id: a.ownerId, file_name: a.fileName, size_bytes: a.sizeBytes, added_at: a.addedAt.toISOString() }));
    return { kind: 'json', value: { attachments: list } };
  }
  const a = docs.find((d) => d.id === id);
  if (!a) throw new Error(`No attachment with id ${id}.`);
  const file = path.join(path.dirname(raw.path), 'halia-attachments', path.basename(a.storedName));
  if (!existsSync(file)) throw new Error(`The file for ${a.fileName} is missing from the halia-attachments folder.`);
  if (a.sizeBytes > MAX_ATTACHMENT_BYTES) throw new Error(`${a.fileName} is larger than 10 MB.`);
  const ext = path.extname(a.storedName).slice(1).toLowerCase();
  const bytes = readFileSync(file);
  if (IMAGE_TYPES[ext]) return { kind: 'image', mimeType: IMAGE_TYPES[ext], data: bytes.toString('base64'), name: a.fileName };
  if (ext === 'pdf') return { kind: 'pdf', data: bytes.toString('base64'), name: a.fileName, path: file };
  return { kind: 'json', value: { file_name: a.fileName, path: file, note: 'Not an image or PDF; open it from this path.' } };
}

export const schemaGuide = () => SCHEMA_GUIDE;
export { isDay };
