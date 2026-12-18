// Turns the decoded Halia documents into plain tables in an in-memory SQLite
// database, with names resolved and money as both exact minor units and
// decimal amounts. The AI's SQL runs here, never against halia.cocoon.
import { DatabaseSync } from 'node:sqlite';
import { statSync } from 'node:fs';

import { readDatabase } from './cocoon.js';

/** Minor-unit digits per currency (ISO 4217 exponent), as in the app. */
const CURRENCY_SCALE = { JPY: 0 };
export const scaleOf = (currency) => CURRENCY_SCALE[currency] ?? 2;

/** Stock prices and average costs are stored with 12 decimals. */
export const PRICE_SCALE = 12;

/** The app's built-in categories (lib/data/core/*categories_data.dart). */
export const BUILT_IN_EXPENSE_CATEGORIES = {
  c1: 'Food', c2: 'Transport', c3: 'Shopping', c4: 'Bills',
  c5: 'Entertainment', c6: 'Health', c7: 'Others',
};
export const BUILT_IN_INCOME_CATEGORIES = {
  inc_c1: 'Salary', inc_c2: 'Professional Fee', inc_c3: 'Freelance', inc_c4: 'Business',
  inc_c5: 'Investment', inc_c6: 'Rental', inc_c7: 'Gift', inc_c8: 'Other Income',
};

/** Exact decimal string of [minor] at [scale] (12345, 2 -> "123.45"). */
export function formatMinor(minor, scale) {
  if (scale === 0) return String(minor);
  const neg = minor < 0;
  const digits = String(Math.abs(minor)).padStart(scale + 1, '0');
  let s = `${digits.slice(0, -scale)}.${digits.slice(-scale)}`;
  if (scale > 2) s = s.replace(/0+$/, '').replace(/\.$/, '');
  return neg ? `-${s}` : s;
}

/** The decimal number of [minor] at [scale], for SQL sums and averages. */
const toAmount = (minor, scale) => Number(formatMinor(minor, scale));

const pad = (n) => String(n).padStart(2, '0');
/** Local calendar day of an instant, YYYY-MM-DD. */
export const localDay = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
/** yyyymmdd integer -> YYYY-MM-DD. */
export const ymd = (n) => (n ? `${String(n).slice(0, 4)}-${String(n).slice(4, 6)}-${String(n).slice(6, 8)}` : null);

/** Whole months used, as PersonalAsset.monthsUsed does it. */
export function monthsUsed(acquired, on, soldOn, life) {
  if (soldOn && on > soldOn) on = soldOn;
  let m = (on.getFullYear() - acquired.getFullYear()) * 12 + on.getMonth() - acquired.getMonth();
  if (on.getDate() < acquired.getDate()) m--;
  return Math.min(Math.max(m, 0), Math.max(life, 0));
}

/** Accumulated depreciation in minor units, rounded half-even to the minor unit. */
export function accumulatedMinor(costMinor, months, life) {
  if (life <= 0) return 0;
  if (months >= life) return costMinor;
  const num = BigInt(costMinor) * BigInt(months);
  const den = BigInt(life);
  let q = num / den;
  const r = num % den;
  if (r * 2n > den || (r * 2n === den && q % 2n === 1n)) q += 1n;
  return Number(q);
}

const DDL = `
CREATE TABLE accounts (id TEXT PRIMARY KEY, name TEXT, type TEXT, currency TEXT,
  balance_minor INTEGER, balance REAL);
CREATE TABLE categories (id TEXT, kind TEXT, name TEXT, built_in INTEGER, hidden INTEGER,
  PRIMARY KEY (kind, id));
CREATE TABLE expenses (id TEXT PRIMARY KEY, date TEXT, month TEXT, occurred_at TEXT,
  amount_minor INTEGER, amount REAL, currency TEXT, category_id TEXT, category TEXT,
  account_id TEXT, account TEXT, budget_id TEXT, budget TEXT, loan_id TEXT, loan TEXT,
  paid_by_lender INTEGER, note TEXT, attachments INTEGER);
CREATE TABLE incomes (id TEXT PRIMARY KEY, date TEXT, month TEXT, occurred_at TEXT,
  amount_minor INTEGER, amount REAL, currency TEXT, category_id TEXT, category TEXT,
  account_id TEXT, account TEXT, loan_id TEXT, loan TEXT, stock_symbol TEXT, note TEXT,
  attachments INTEGER);
CREATE TABLE transfers (id TEXT PRIMARY KEY, date TEXT, month TEXT, occurred_at TEXT,
  amount_minor INTEGER, amount REAL, currency TEXT, from_account_id TEXT, from_account TEXT,
  to_account_id TEXT, to_account TEXT, note TEXT);
CREATE TABLE loans (id TEXT PRIMARY KEY, name TEXT, currency TEXT, opening_minor INTEGER,
  opening REAL, opening_date TEXT, monthly_payment_minor INTEGER, monthly_payment REAL,
  due_day INTEGER, first_due_date TEXT, borrowed_minor INTEGER, borrowed REAL,
  repaid_minor INTEGER, repaid REAL, remaining_minor INTEGER, remaining REAL, note TEXT);
CREATE TABLE loan_entries (id TEXT PRIMARY KEY, date TEXT, month TEXT, occurred_at TEXT,
  loan_id TEXT, loan TEXT, kind TEXT, account_id TEXT, account TEXT, amount_minor INTEGER,
  amount REAL, currency TEXT, note TEXT);
CREATE TABLE budgets (id TEXT PRIMARY KEY, name TEXT, currency TEXT, target_minor INTEGER,
  target REAL, start_date TEXT, end_date TEXT, spent_minor INTEGER, spent REAL,
  remaining_minor INTEGER, remaining REAL);
CREATE TABLE stock_trades (id TEXT PRIMARY KEY, date TEXT, month TEXT, occurred_at TEXT,
  symbol TEXT, type TEXT, shares INTEGER, price TEXT, average_cost TEXT,
  total_with_fees_minor INTEGER, total_with_fees REAL, currency TEXT, account_id TEXT,
  account TEXT);
CREATE TABLE assets (id TEXT PRIMARY KEY, name TEXT, currency TEXT, cost_minor INTEGER,
  cost REAL, acquired_on TEXT, useful_life_months INTEGER, months_used INTEGER,
  accumulated_minor INTEGER, accumulated REAL, net_minor INTEGER, net REAL,
  expense_id TEXT, sold_on TEXT, sale_proceeds_minor INTEGER, sale_proceeds REAL,
  sale_income_id TEXT, note TEXT);
CREATE TABLE attachments (id TEXT PRIMARY KEY, owner_id TEXT, owner_type TEXT,
  file_name TEXT, size_bytes INTEGER, added_at TEXT);
CREATE VIEW transactions AS
  SELECT 'expense' AS kind, id, date, month, -amount_minor AS signed_minor, -amount AS signed,
    amount_minor, amount, currency, account, category, note FROM expenses
  UNION ALL
  SELECT 'income', id, date, month, amount_minor, amount, amount_minor, amount, currency,
    account, category, note FROM incomes
  UNION ALL
  SELECT 'transfer', id, date, month, 0, 0, amount_minor, amount, currency,
    from_account || ' -> ' || to_account, NULL, note FROM transfers
  UNION ALL
  SELECT 'loan_' || kind, id, date, month,
    CASE kind WHEN 'borrow' THEN amount_minor ELSE -amount_minor END,
    CASE kind WHEN 'borrow' THEN amount ELSE -amount END,
    amount_minor, amount, currency, account, loan, note FROM loan_entries;
`;

/** Column notes, shown to the AI with the query tool. */
export const SCHEMA_GUIDE = `Tables (a read-only snapshot of the Halia database; dates are local YYYY-MM-DD, month is YYYY-MM):
- accounts(id, name, type bank|wallet|cash|broker, currency, balance_minor, balance)
- categories(id, kind expense|income, name, built_in, hidden)
- expenses(id, date, month, occurred_at, amount_minor, amount, currency, category_id, category, account_id, account, budget_id, budget, loan_id, loan, paid_by_lender, note, attachments)
  amount is positive = money spent. paid_by_lender=1 means a lender paid it directly (it adds to the loan, no account moved).
- incomes(id, date, month, occurred_at, amount_minor, amount, currency, category_id, category, account_id, account, loan_id, loan, stock_symbol, note, attachments)
  stock_symbol is set for stock dividends.
- transfers(id, date, month, occurred_at, amount_minor, amount, currency, from_account_id, from_account, to_account_id, to_account, note)  (moves between own accounts; not income or spending)
- loans(id, name, currency, opening_minor, opening, opening_date, monthly_payment_minor, monthly_payment, due_day, first_due_date, borrowed_minor, borrowed, repaid_minor, repaid, remaining_minor, remaining, note)
  remaining = opening + borrowed - repaid.
- loan_entries(id, date, month, occurred_at, loan_id, loan, kind borrow|repay, account_id, account, amount_minor, amount, currency, note)  (borrowing and repayments; not income or spending)
- budgets(id, name, currency, target_minor, target, start_date, end_date, spent_minor, spent, remaining_minor, remaining)
- stock_trades(id, date, month, occurred_at, symbol, type buy|sell, shares, price, average_cost, total_with_fees_minor, total_with_fees, currency, account_id, account)  (PSE trades; price and average_cost are exact decimal text)
- assets(id, name, currency, cost_minor, cost, acquired_on, useful_life_months, months_used, accumulated_minor, accumulated, net_minor, net, expense_id, sold_on, sale_proceeds_minor, sale_proceeds, sale_income_id, note)  (straight-line depreciation as of today)
- attachments(id, owner_id, owner_type expense|income, file_name, size_bytes, added_at)  (receipts and payslips)
- VIEW transactions(kind expense|income|transfer|loan_borrow|loan_repay, id, date, month, signed_minor, signed, amount_minor, amount, currency, account, category, note)
Money: *_minor columns are exact integers in minor units (centavos for PHP); the matching column without _minor is the decimal amount. Sum *_minor for exact totals and divide by 100. Never add amounts of different currencies.`;

function insertAll(db, table, rows) {
  if (!rows.length) return;
  const cols = Object.keys(rows[0]);
  const stmt = db.prepare(
    `INSERT INTO ${table} (${cols.join(', ')}) VALUES (${cols.map(() => '?').join(', ')})`,
  );
  for (const row of rows) stmt.run(...cols.map((c) => normalize(row[c])));
}

function normalize(v) {
  if (v === undefined) return null;
  if (typeof v === 'boolean') return v ? 1 : 0;
  return v;
}

/** Builds the analysis snapshot from decoded documents ([raw] from readDatabase). */
export function buildSnapshot(raw, today = new Date()) {
  const d = raw.docs;
  const db = new DatabaseSync(':memory:');
  db.exec(DDL);

  const accountName = new Map(d.AccountDoc.map((a) => [a.id, a.name]));
  const loanName = new Map(d.LoanDoc.map((l) => [l.id, l.name]));
  const budgetName = new Map(d.BudgetDoc.map((b) => [b.id, b.name]));
  const expenseCats = new Map(Object.entries(BUILT_IN_EXPENSE_CATEGORIES));
  const incomeCats = new Map(Object.entries(BUILT_IN_INCOME_CATEGORIES));
  for (const c of d.ExpenseCategoryDoc) expenseCats.set(c.id, c.name);
  for (const c of d.IncomeCategoryDoc) incomeCats.set(c.id, c.name);
  const attachmentCount = new Map();
  for (const a of d.AttachmentDoc) attachmentCount.set(a.ownerId, (attachmentCount.get(a.ownerId) ?? 0) + 1);
  const expenseIds = new Set(d.ExpenseDoc.map((e) => e.id));
  const acct = (id) => (id ? accountName.get(id) ?? `(deleted account ${id})` : null);
  const when = (doc) => {
    const date = doc.occurredOn ? ymd(doc.occurredOn) : localDay(doc.occurredAt);
    return { date, month: date.slice(0, 7), occurred_at: doc.occurredAt.toISOString() };
  };
  const money = (prefix, minor, currency) => ({
    [`${prefix}_minor`]: minor,
    [prefix]: toAmount(minor, scaleOf(currency)),
  });

  insertAll(db, 'accounts', d.AccountDoc.map((a) => ({
    id: a.id, name: a.name, type: a.type, currency: a.currency,
    ...money('balance', a.balanceMinor, a.currency),
  })));

  const categoryRows = [];
  const customExpense = new Map(d.ExpenseCategoryDoc.map((c) => [c.id, c]));
  const customIncome = new Map(d.IncomeCategoryDoc.map((c) => [c.id, c]));
  for (const [id, name] of expenseCats) {
    const c = customExpense.get(id);
    categoryRows.push({ id, kind: 'expense', name, built_in: c ? c.builtIn : id in BUILT_IN_EXPENSE_CATEGORIES, hidden: c?.hidden ?? false });
  }
  for (const [id, name] of incomeCats) {
    const c = customIncome.get(id);
    categoryRows.push({ id, kind: 'income', name, built_in: c ? c.builtIn : id in BUILT_IN_INCOME_CATEGORIES, hidden: c?.hidden ?? false });
  }
  insertAll(db, 'categories', categoryRows);

  insertAll(db, 'expenses', d.ExpenseDoc.map((e) => ({
    id: e.id, ...when(e), ...money('amount', e.amountMinor, e.currency), currency: e.currency,
    category_id: e.categoryId, category: expenseCats.get(e.categoryId) ?? e.categoryId,
    account_id: e.accountId || null, account: acct(e.accountId),
    budget_id: e.budgetId || null, budget: e.budgetId ? budgetName.get(e.budgetId) ?? null : null,
    loan_id: e.loanId || null, loan: e.loanId ? loanName.get(e.loanId) ?? null : null,
    paid_by_lender: e.paidByLender, note: e.note, attachments: attachmentCount.get(e.id) ?? 0,
  })));

  insertAll(db, 'incomes', d.IncomeDoc.map((i) => ({
    id: i.id, ...when(i), ...money('amount', i.amountMinor, i.currency), currency: i.currency,
    category_id: i.categoryId, category: incomeCats.get(i.categoryId) ?? i.categoryId,
    account_id: i.accountId || null, account: acct(i.accountId),
    loan_id: i.loanId || null, loan: i.loanId ? loanName.get(i.loanId) ?? null : null,
    stock_symbol: i.stockSymbol || null, note: i.note, attachments: attachmentCount.get(i.id) ?? 0,
  })));

  insertAll(db, 'transfers', d.TransferDoc.map((t) => ({
    id: t.id, ...when(t), ...money('amount', t.amountMinor, t.currency), currency: t.currency,
    from_account_id: t.fromAccountId, from_account: acct(t.fromAccountId),
    to_account_id: t.toAccountId, to_account: acct(t.toAccountId), note: t.note,
  })));

  insertAll(db, 'loan_entries', d.LoanEntryDoc.map((e) => ({
    id: e.id, ...when(e), loan_id: e.loanId, loan: loanName.get(e.loanId) ?? null, kind: e.kind,
    account_id: e.accountId || null, account: acct(e.accountId),
    ...money('amount', e.amountMinor, e.currency), currency: e.currency, note: e.note,
  })));

  // Loans: borrowed = borrow entries + lender-paid expenses, repaid = repay
  // entries, both in the loan's own currency (as CocoonLoanRepository).
  insertAll(db, 'loans', d.LoanDoc.map((l) => {
    const c = l.currency;
    let borrowed = 0;
    let repaid = 0;
    for (const e of d.LoanEntryDoc) {
      if (e.loanId !== l.id || e.currency !== c) continue;
      if (e.kind === 'borrow') borrowed += e.amountMinor;
      else if (e.kind === 'repay') repaid += e.amountMinor;
    }
    for (const e of d.ExpenseDoc) {
      if (e.loanId === l.id && e.currency === c && e.paidByLender) borrowed += e.amountMinor;
    }
    return {
      id: l.id, name: l.name, currency: c, ...money('opening', l.openingMinor, c),
      opening_date: localDay(l.openingDate), ...money('monthly_payment', l.monthlyPaymentMinor, c),
      due_day: l.dueDay || null, first_due_date: l.firstDueDate ? localDay(l.firstDueDate) : null,
      ...money('borrowed', borrowed, c), ...money('repaid', repaid, c),
      ...money('remaining', l.openingMinor + borrowed - repaid, c), note: l.note,
    };
  }));

  // Budgets: spent = expenses linked to the budget in its own currency.
  insertAll(db, 'budgets', d.BudgetDoc.map((b) => {
    const spent = d.ExpenseDoc
      .filter((e) => e.budgetId === b.id && e.currency === b.currency)
      .reduce((s, e) => s + e.amountMinor, 0);
    return {
      id: b.id, name: b.name, currency: b.currency, ...money('target', b.targetAmountMinor, b.currency),
      start_date: localDay(b.startDate), end_date: localDay(b.endDate),
      ...money('spent', spent, b.currency), ...money('remaining', b.targetAmountMinor - spent, b.currency),
    };
  }));

  insertAll(db, 'stock_trades', d.StockTransactionDoc.map((s) => ({
    id: s.id, ...when(s), symbol: s.symbol, type: s.type, shares: s.shares,
    price: formatMinor(s.priceMinor, PRICE_SCALE), average_cost: formatMinor(s.averageCostMinor, PRICE_SCALE),
    ...money('total_with_fees', s.totalWithFeesMinor, s.currency), currency: s.currency,
    account_id: s.accountId || null, account: acct(s.accountId),
  })));

  insertAll(db, 'assets', d.AssetDoc.map((a) => {
    const soldOn = a.soldOn ? new Date(Number(String(a.soldOn).slice(0, 4)),
      Number(String(a.soldOn).slice(4, 6)) - 1, Number(String(a.soldOn).slice(6, 8))) : null;
    const used = monthsUsed(a.acquiredAt, today, soldOn, a.usefulLifeMonths);
    const acc = accumulatedMinor(a.costMinor, used, a.usefulLifeMonths);
    return {
      id: a.id, name: a.name, currency: a.currency, ...money('cost', a.costMinor, a.currency),
      acquired_on: localDay(a.acquiredAt), useful_life_months: a.usefulLifeMonths, months_used: used,
      ...money('accumulated', acc, a.currency), ...money('net', a.costMinor - acc, a.currency),
      expense_id: a.expenseId || null, sold_on: ymd(a.soldOn),
      ...money('sale_proceeds', a.saleProceedsMinor, a.currency), sale_income_id: a.saleIncomeId || null,
      note: a.note,
    };
  }));

  insertAll(db, 'attachments', d.AttachmentDoc.map((a) => ({
    id: a.id, owner_id: a.ownerId, owner_type: expenseIds.has(a.ownerId) ? 'expense' : 'income',
    file_name: a.fileName, size_bytes: a.sizeBytes, added_at: a.addedAt.toISOString(),
  })));

  // The snapshot is for reading only, too.
  db.exec('PRAGMA query_only = ON');
  return db;
}

/**
 * Loads and caches the snapshot of the database at [file], rebuilding it
 * when the file or its write-ahead log changes (Halia may be running).
 */
export class SnapshotCache {
  constructor(file) {
    this.file = file;
    this.key = null;
    this.raw = null;
    this.db = null;
  }

  #stamp() {
    const parts = [];
    for (const suffix of ['', '-wal']) {
      try {
        const s = statSync(this.file + suffix);
        parts.push(`${s.mtimeMs}:${s.size}`);
      } catch {
        parts.push('-');
      }
    }
    return parts.join('|');
  }

  get() {
    const stamp = this.#stamp();
    const day = localDay(new Date());
    const key = `${stamp}|${day}`;
    if (this.db && key === this.key) return { raw: this.raw, db: this.db };
    const raw = readDatabase(this.file);
    const db = buildSnapshot(raw);
    this.db?.close();
    this.raw = raw;
    this.db = db;
    this.key = key;
    return { raw, db };
  }
}
