import { copyFile, mkdir } from 'node:fs/promises';
import { build } from 'esbuild';

const output = 'web/duckdb';
const dist = 'node_modules/@duckdb/duckdb-wasm/dist';
await mkdir(output, { recursive: true });
for (const file of ['duckdb-mvp.wasm', 'duckdb-browser-mvp.worker.js', 'duckdb-eh.wasm', 'duckdb-browser-eh.worker.js']) {
  await copyFile(`${dist}/${file}`, `${output}/${file}`);
}
await build({
  entryPoints: ['scripts/duckdb-bootstrap.js'],
  outfile: `${output}/bootstrap.js`,
  bundle: true,
  platform: 'browser',
  format: 'iife',
});
