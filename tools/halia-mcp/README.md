# Halia MCP server

Lets AI assistants (Claude Desktop, Claude Code, Codex CLI, Gemini CLI) read
your Halia data and answer questions like *"Where did my money go in
November?"*, *"How much do I still owe Sam?"* or *"Which weekday do I spend the
most on food?"*.

It is a small [Model Context Protocol](https://modelcontextprotocol.io) server
that runs on your own computer and talks to the assistant over stdio.

## What it can and can't do

- **Read-only.** It opens `halia.cocoon` with SQLite's read-only mode and
  copies what it needs into memory. It cannot add, change or delete anything;
  use the Halia app for that. It's safe to leave Halia open while you use it.
  (SQLite may create the usual empty `halia.cocoon-wal` / `-shm` files next to
  the database; Halia uses them too.)
- **Local.** Nothing is uploaded by the server itself. Keep in mind that what
  the assistant reads (amounts, notes, receipt images) is sent to that
  assistant's AI provider as part of your chat.

| Tool | What it gives the assistant |
| --- | --- |
| `get_overview` | Accounts and balances, money in accounts, loans owed, assets, net worth, this month so far, record counts |
| `search_transactions` | Expenses, incomes, transfers and loan borrowing/repayments by date, text, category, account or amount |
| `summarize` | Spending or income for a period by category, account, month, week, day, weekday or note |
| `cash_flow` | Income, expenses, net and savings rate per month |
| `get_budgets` | Each budget's target, spent and left |
| `get_loans` | Each loan's opening balance, borrowed, repaid and remaining |
| `get_portfolio` | PSE holdings with fee-inclusive average cost, realized gains and dividends |
| `get_assets` | Personal assets with depreciation and net value |
| `query_sql` | Any read-only `SELECT` over tidy tables (`expenses`, `incomes`, `transfers`, `loans`, `stock_trades`, ...) for questions the other tools don't cover |
| `get_attachment` | Lists receipts and payslips, and opens a photo so the assistant can read it |

Totals follow the app's rules: they cover the default currency (PHP) only, and
transfers and loan borrowing/repayments are not counted as income or spending.

## Setup

### 1. Get the server

**Windows (easiest):** download `halia-mcp-…-windows-x64.exe` from the
[latest release](https://github.com/adrian-cytrix/halia/releases/latest) and
save it somewhere permanent, for example `C:\Tools\halia-mcp.exe`. Nothing
else needs installing. Windows may warn the first time because the file isn't
code-signed.

**From source (any OS):** install Node.js 22.13 or newer, then

```powershell
cd C:\path\to\halia\tools\halia-mcp
npm install
```

and use `node C:\path\to\halia\tools\halia-mcp\src\main.js` wherever the steps
below say `C:\Tools\halia-mcp.exe`. (`npm run build:exe` builds the exe
yourself, into `dist\`.)

The server finds your database by itself:

| OS | Default `halia.cocoon` location |
| --- | --- |
| Windows | `%APPDATA%\com.example\Halia\halia.cocoon` |
| macOS | `~/Library/Containers/com.example.zerosum/Data/Library/Application Support/com.example.zerosum/halia.cocoon` |
| Linux | `~/.local/share/com.example.zerosum/halia.cocoon` |

If yours is elsewhere, add `--db "D:\somewhere\halia.cocoon"` after the
server in the commands below, or set the `HALIA_DB` environment variable.

### 2. Connect your assistant

**Claude Desktop.** Settings → Developer → Edit Config opens
`%APPDATA%\Claude\claude_desktop_config.json`. Add:

```json
{
  "mcpServers": {
    "halia": {
      "command": "C:\\Tools\\halia-mcp.exe"
    }
  }
}
```

Restart Claude Desktop. "halia" appears under the tools button in a chat.

**Claude Code.**

```powershell
claude mcp add --scope user halia -- C:\Tools\halia-mcp.exe
```

Check with `claude mcp list`, or `/mcp` inside a session.

**Codex CLI.**

```powershell
codex mcp add halia -- C:\Tools\halia-mcp.exe
```

or add this to `~/.codex/config.toml` (`%USERPROFILE%\.codex\config.toml`):

```toml
[mcp_servers.halia]
command = 'C:\Tools\halia-mcp.exe'
```

Check with `codex mcp list`, or `/mcp` inside a session.

**Gemini CLI.**

```powershell
gemini mcp add --scope user halia C:\Tools\halia-mcp.exe
```

or add this to `~/.gemini/settings.json` (`%USERPROFILE%\.gemini\settings.json`):

```json
{
  "mcpServers": {
    "halia": {
      "command": "C:\\Tools\\halia-mcp.exe"
    }
  }
}
```

Check with `gemini mcp list`, or `/mcp` inside a session.

Each assistant uses its own sign-in (your Claude, ChatGPT or Google account,
or an API key you give it). The server itself needs no key or account.

### 3. Ask away

- "Give me an overview of my finances in Halia."
- "Summarize my spending last month by category and tell me what stands out."
- "Compare my income and expenses month by month. What's my savings rate?"
- "List every Food expense over ₱500 in December."
- "How much do I still owe, and to whom?"
- "Read the receipt attached to my latest Bills expense."

## For developers

```bash
npm test            # decoder, tools and an MCP round trip on a fixture database
npm run build:exe   # standalone executable in dist/ (Node single executable application)
npm run gen-schema  # after any Cocoon *Doc change: regenerates src/schema.generated.js from cocoon.lock
```

Cocoon stores each collection as an SQLite table whose `data` column holds the
document as canonical protobuf, numbered by `cocoon.lock`.
`src/schema.generated.js` is generated from that lock, and a test fails when it
is out of date, so a schema change in the app is caught here too.
