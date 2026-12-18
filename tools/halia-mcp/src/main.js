#!/usr/bin/env node
// Entry point: `node src/main.js`, and of the standalone executable
// (scripts/build-exe.js).

// node:sqlite prints an "experimental" warning on load; keep stderr clean
// for MCP clients, which show it as server logs.
process.removeAllListeners('warning');
process.on('warning', (w) => {
  if (w.name !== 'ExperimentalWarning') console.error(w);
});

import('./server.js').then(({ main }) => main()).catch((e) => {
  console.error(e);
  process.exit(1);
});
