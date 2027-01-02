import assert from 'node:assert/strict';
import { createReadStream } from 'node:fs';
import { stat } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, resolve, sep } from 'node:path';
import { chromium } from 'playwright-core';

const root = resolve('build/web');
const types = {
  '.html': 'text/html',
  '.js': 'application/javascript',
  '.wasm': 'application/wasm',
  '.json': 'application/json',
  '.otf': 'font/otf',
};

let probeRequests = 0;
const server = createServer(async (request, response) => {
  try {
    const path = new URL(request.url, 'http://localhost').pathname;
    if (path === '/spike-probe.csv') {
      probeRequests += 1;
      response.writeHead(200, { 'Content-Type': 'text/csv' }).end('amount\n150.00\n');
      return;
    }
    const filename = resolve(root, `.${path === '/' ? '/index.html' : path}`);
    if (!filename.startsWith(root + sep) || !(await stat(filename)).isFile()) {
      response.writeHead(404).end();
      return;
    }
    response.writeHead(200, { 'Content-Type': types[extname(filename)] || 'application/octet-stream' });
    createReadStream(filename).pipe(response);
  } catch {
    response.writeHead(404).end();
  }
});

await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
const origin = `http://127.0.0.1:${server.address().port}`;
let browser;
try {
  browser = await chromium.launch({ channel: 'chrome', headless: true });
  const context = await browser.newContext({ serviceWorkers: 'block' });
  const externalRequests = [];
  await context.route('**/*', (route) => {
    const url = route.request().url();
    if (new URL(url).origin !== origin) {
      externalRequests.push(url);
      return route.abort();
    }
    return route.continue();
  });

  const page = await context.newPage();
  const openedWorkers = new Set();
  const closedWorkers = new Set();
  page.on('worker', (worker) => {
    if (!worker.url().includes('duckdb-browser-')) return;
    openedWorkers.add(worker);
    worker.on('close', () => closedWorkers.add(worker));
  });
  page.on('pageerror', (error) => console.error(error));
  await page.goto(origin);
  await page.waitForFunction(() => document.documentElement.hasAttribute('data-spike-status'), null, { timeout: 60000 });
  const result = await page.locator('html').getAttribute('data-spike-result');
  console.log(result);
  const reportLine = result.split('\n').find((line) => line.startsWith('Reproduction JSON: '));
  assert.ok(reportLine, 'Expected reproducible JSON report');
  const report = JSON.parse(reportLine.slice('Reproduction JSON: '.length));
  assert.equal(report.status, 'fail');
  assert.equal(report.actual, '250.00');
  assert.equal(report.expected, '150.00');
  assert.equal(report.delta, '100.00');
  assert.equal(report.engine_version, 'v1.4.3');
  assert.equal(report.scenario.id, 'revenue_duplicate_payments');
  assert.equal(await page.locator('html').getAttribute('data-spike-status'), 'passed');
  assert.deepEqual(externalRequests, [], 'Unexpected external requests');
  assert.equal(probeRequests, 0, 'SQL contacted the controlled CSV endpoint');
  assert.ok(openedWorkers.size > 2, 'Expected a separate DuckDB worker for each execution');
  assert.equal(closedWorkers.size, openedWorkers.size, 'DuckDB workers remained active');
  console.log(`DuckDB workers closed: ${closedWorkers.size}/${openedWorkers.size}`);
  console.log('Browser smoke test passed');
} finally {
  await browser?.close();
  await new Promise((resolve) => server.close(resolve));
}
