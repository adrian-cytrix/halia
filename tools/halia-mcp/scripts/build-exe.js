#!/usr/bin/env node
// Builds a standalone halia-mcp executable (Node.js single executable
// application): the server bundled into one script and injected into a copy
// of the running node binary. Users need nothing else installed.
//
//   npm run build:exe   ->  dist/halia-mcp.exe (Windows) or dist/halia-mcp
import { execFileSync } from 'node:child_process';
import { copyFileSync, mkdirSync, rmSync, writeFileSync, chmodSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dist = path.join(root, 'dist');
const win = process.platform === 'win32';
const exe = path.join(dist, win ? 'halia-mcp.exe' : 'halia-mcp');

rmSync(dist, { recursive: true, force: true });
mkdirSync(dist);

// 1. One CommonJS file with every dependency inlined (SEA runs CommonJS).
const bundle = path.join(dist, 'halia-mcp.cjs');
await build({
  entryPoints: [path.join(root, 'src', 'main.js')],
  outfile: bundle,
  bundle: true,
  platform: 'node',
  format: 'cjs',
  target: 'node22',
  legalComments: 'none',
  logLevel: 'warning',
});

// 2. The SEA blob.
const blob = path.join(dist, 'sea-prep.blob');
const config = path.join(dist, 'sea-config.json');
writeFileSync(config, JSON.stringify({ main: bundle, output: blob, disableExperimentalSEAWarning: true }));
execFileSync(process.execPath, ['--experimental-sea-config', config], { stdio: 'inherit' });

// 3. A copy of node with the blob injected.
copyFileSync(process.execPath, exe);
chmodSync(exe, 0o755);
if (process.platform === 'darwin') execFileSync('codesign', ['--remove-signature', exe]);
const postject = path.join(root, 'node_modules', 'postject', 'dist', 'cli.js');
execFileSync(process.execPath, [
  postject, exe, 'NODE_SEA_BLOB', blob,
  '--sentinel-fuse', 'NODE_SEA_FUSE_fce680ab2cc467b6e072b8b5df1996b2',
  ...(process.platform === 'darwin' ? ['--macho-segment-name', 'NODE_SEA'] : []),
], { stdio: 'inherit' });
if (process.platform === 'darwin') execFileSync('codesign', ['--sign', '-', exe]);

for (const f of [bundle, blob, config]) rmSync(f);
console.log(`Built ${path.relative(process.cwd(), exe)}`);
