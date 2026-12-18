// Runs the MCP round trip against a built executable when HALIA_MCP_EXE
// points at one (CI sets it after `npm run build:exe`).
import { test } from 'node:test';
import assert from 'node:assert/strict';

import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js';

import { makeFixture } from './fixture.js';

const exe = process.env.HALIA_MCP_EXE;

test('standalone executable answers over MCP', { skip: !exe && 'HALIA_MCP_EXE not set' }, async () => {
  const transport = new StdioClientTransport({ command: exe, args: ['--db', makeFixture()], stderr: 'ignore' });
  const client = new Client({ name: 'test', version: '1' });
  await client.connect(transport);
  try {
    const r = await client.callTool({ name: 'get_overview', arguments: {} });
    assert.equal(JSON.parse(r.content[0].text).totals.in_accounts, '11500.50');
    const q = await client.callTool({ name: 'query_sql', arguments: { sql: 'SELECT COUNT(*) n FROM expenses' } });
    assert.equal(JSON.parse(q.content[0].text).rows[0].n, 5);
  } finally {
    await client.close();
  }
});
