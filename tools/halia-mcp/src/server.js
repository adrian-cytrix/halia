// Halia MCP server: lets AI assistants (Claude, Codex, Gemini) read and
// analyze the transactions in a Halia database over stdio.
//
// Read-only by design. halia.cocoon is opened with SQLite's read-only mode,
// copied into memory, and every tool works on that copy. Nothing here can
// change the user's data; changes are made in the Halia app.
//
//   node src/main.js [--db <path to halia.cocoon>]   (or the built halia-mcp.exe)
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import { realpathSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

import { resolveDatabasePath } from './cocoon.js';
import { SnapshotCache, SCHEMA_GUIDE } from './snapshot.js';
import * as tools from './tools.js';

const day = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Use YYYY-MM-DD');
const readOnly = { readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false };

/** Builds the MCP server over [cache] (a SnapshotCache). */
export function createServer(cache) {
  const server = new McpServer(
    { name: 'halia', version: '1.0.0' },
    {
      instructions:
        "Read-only access to the user's Halia personal finance data (expenses, incomes, transfers, " +
        'loans, budgets, PSE stocks, personal assets). Start with get_overview. Amounts are decimal ' +
        'strings in the currency shown (PHP unless stated); dates are the user\'s local YYYY-MM-DD. ' +
        'Transfers and loan borrowing/repayments move money between accounts and are not income or ' +
        'spending. This server cannot change data: to add or edit records the user uses the Halia app.',
    },
  );

  const json = (value) => ({ content: [{ type: 'text', text: JSON.stringify(value, null, 2) }] });
  const run = (fn) => async (args) => {
    try {
      return json(fn(cache.get(), args ?? {}));
    } catch (e) {
      return { isError: true, content: [{ type: 'text', text: e.message }] };
    }
  };

  server.registerTool('get_overview', {
    title: 'Overview',
    description: 'Accounts and balances, totals (money in accounts, loans owed, assets, net worth), this month so far, and how many records exist with their date range.',
    annotations: readOnly,
  }, run((s) => tools.overview(s)));

  server.registerTool('search_transactions', {
    title: 'Search transactions',
    description: 'Find expenses, incomes, transfers and loan borrowing/repayments by date range, text in the note, category, account or amount. Returns up to 500 rows per call; page with offset.',
    inputSchema: {
      kinds: z.array(z.enum(['expense', 'income', 'transfer', 'loan_borrow', 'loan_repay'])).optional()
        .describe('Kinds to include; all when omitted.'),
      from: day.optional().describe('First date, inclusive.'),
      to: day.optional().describe('Last date, inclusive.'),
      text: z.string().optional().describe('Text found in the note, category or account.'),
      category: z.string().optional().describe('Part of a category name, e.g. "Food".'),
      account: z.string().optional().describe('Part of an account name, e.g. "GoTyme".'),
      currency: z.string().length(3).optional(),
      min_amount: z.number().optional(),
      max_amount: z.number().optional(),
      order: z.enum(['newest', 'oldest', 'largest', 'smallest']).optional(),
      limit: z.number().int().min(1).max(500).optional().describe('Default 100.'),
      offset: z.number().int().min(0).optional(),
    },
    annotations: readOnly,
  }, run((s, a) => tools.searchTransactions(s, a)));

  server.registerTool('summarize', {
    title: 'Summarize spending or income',
    description: 'Totals of expenses (or incomes) over a period grouped by category, account, month, week, day, weekday or note, with count, share, average and largest. Defaults: expenses, this month, by category, default currency.',
    inputSchema: {
      kind: z.enum(['expense', 'income']).optional(),
      from: day.optional(),
      to: day.optional(),
      group_by: z.enum(['category', 'account', 'month', 'week', 'day', 'weekday', 'note']).optional(),
      currency: z.string().length(3).optional(),
    },
    annotations: readOnly,
  }, run((s, a) => tools.summarize(s, a)));

  server.registerTool('cash_flow', {
    title: 'Monthly cash flow',
    description: 'Income, expenses, net and savings rate per month, for all months or a date range.',
    inputSchema: { from: day.optional(), to: day.optional(), currency: z.string().length(3).optional() },
    annotations: readOnly,
  }, run((s, a) => tools.cashFlow(s, a)));

  server.registerTool('get_budgets', {
    title: 'Budgets',
    description: 'Each budget with its target, what is spent and what is left.',
    annotations: readOnly,
  }, run((s) => tools.budgets(s)));

  server.registerTool('get_loans', {
    title: 'Loans',
    description: 'Money the user owes: each loan with opening balance, borrowed, repaid, remaining, monthly payment and due day.',
    annotations: readOnly,
  }, run((s) => tools.loans(s)));

  server.registerTool('get_portfolio', {
    title: 'Stock portfolio',
    description: 'PSE holdings from the trade history: shares, fee-inclusive average cost, cost basis, realized gains and dividends.',
    annotations: readOnly,
  }, run((s) => tools.portfolio(s)));

  server.registerTool('get_assets', {
    title: 'Personal assets',
    description: 'Things the user owns (laptop, phone) with cost, depreciation so far and net value.',
    annotations: readOnly,
  }, run((s) => tools.assets(s)));

  server.registerTool('query_sql', {
    title: 'Query with SQL',
    description: `Run one read-only SQLite SELECT over a snapshot of the data, for anything the other tools don't cover. At most 500 rows.\n\n${SCHEMA_GUIDE}`,
    inputSchema: {
      sql: z.string().describe('One SELECT (or WITH ... SELECT) statement.'),
      limit: z.number().int().min(1).max(500).optional(),
    },
    annotations: readOnly,
  }, run((s, a) => tools.querySql(s, a)));

  server.registerTool('get_attachment', {
    title: 'Receipts and payslips',
    description: 'Without id: list attachments (optionally for one expense or income by owner_id). With id: return the file, as an image for photos so it can be read.',
    inputSchema: {
      id: z.string().optional().describe('Attachment id to open.'),
      owner_id: z.string().optional().describe('Expense or income id to list attachments for.'),
    },
    annotations: readOnly,
  }, async (args) => {
    try {
      const r = tools.attachment(cache.get(), args ?? {});
      if (r.kind === 'image') {
        return { content: [{ type: 'text', text: r.name }, { type: 'image', data: r.data, mimeType: r.mimeType }] };
      }
      if (r.kind === 'pdf') {
        return {
          content: [
            { type: 'text', text: `${r.name} (PDF at ${r.path})` },
            { type: 'resource', resource: { uri: `file:///${r.path.replace(/\\/g, '/').replace(/^\//, '')}`, mimeType: 'application/pdf', blob: r.data } },
          ],
        };
      }
      return json(r.value);
    } catch (e) {
      return { isError: true, content: [{ type: 'text', text: e.message }] };
    }
  });

  return server;
}

export async function main() {
  const file = resolveDatabasePath();
  const cache = new SnapshotCache(file);
  const server = createServer(cache);
  await server.connect(new StdioServerTransport());
  console.error(`Halia MCP server ready (read-only): ${file}`);
}

function isMain() {
  if (!process.argv[1]) return false;
  try {
    return realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return false;
  }
}

if (isMain()) {
  main().catch((e) => {
    console.error(e);
    process.exit(1);
  });
}
