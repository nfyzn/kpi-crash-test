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
  if (!process.argv.includes('--interactive-only')) {
    await page.goto(origin + '/?spike=1');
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
  }

  await page.goto(origin);
  await page.waitForFunction(() => document.documentElement.getAttribute('data-playground-scenario') === 'revenue_duplicate_payments');
  const run = page.getByRole('button', { name: 'Run test', exact: true });
  await page.getByRole('button', {name: 'Schema', exact: true}).click();
  assert.match(await page.locator('body').ariaSnapshot(), /DECIMAL\(12,2\)/);
  await page.getByRole('button', {name: 'Description', exact: true}).click();
  const resize = await page.getByLabel(/Resize scenario panel/).boundingBox();
  assert.ok(resize, 'Scenario divider is accessible');
  const before = await page.getByRole('textbox', {name: 'SQL editor'}).boundingBox();
  await page.mouse.move(resize.x + resize.width / 2, resize.y + resize.height / 2);
  await page.mouse.down();
  await page.mouse.move(resize.x + resize.width / 2 + 5, resize.y + resize.height / 2);
  const firstMove = await page.getByRole('textbox', {name: 'SQL editor'}).boundingBox();
  assert.ok(firstMove.x > before.x + 2, 'Divider responds before drag threshold or release');
  await page.mouse.move(resize.x + resize.width / 2 + 70, resize.y + resize.height / 2, {steps: 7});
  const moving = await page.getByRole('textbox', {name: 'SQL editor'}).boundingBox();
  assert.ok(Math.abs((moving.x - before.x) - 70) < 8, 'Pane follows the pointer while held');
  await page.mouse.up();
  const after = await page.getByRole('textbox', {name: 'SQL editor'}).boundingBox();
  assert.ok(Math.abs(after.x - moving.x) < 2, 'Pane keeps its size after release');
  await page.keyboard.press('ArrowRight');
  const keyed = await page.getByRole('textbox', {name: 'SQL editor'}).boundingBox();
  assert.ok(keyed.x > after.x + 18, 'Focused divider accepts arrow keys');
  const reset = await page.getByLabel(/Resize scenario panel/).boundingBox();
  await page.mouse.dblclick(reset.x + reset.width / 2, reset.y + reset.height / 2, {delay: 65});
  await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
  const resetEditor = await page.getByRole('textbox', {name: 'SQL editor'}).boundingBox();
  assert.ok(Math.abs(resetEditor.x - before.x) < 8, 'Double click restores default pane size');
  const again = await page.getByLabel(/Resize scenario panel/).boundingBox();
  await page.mouse.move(again.x + again.width / 2, again.y + again.height / 2);
  await page.mouse.down();
  await page.mouse.move(again.x + again.width / 2 + 70, again.y + again.height / 2, {steps: 7});
  await page.mouse.up();
  const vertical = await page.getByLabel(/Resize editor panel/).boundingBox();
  await page.mouse.move(vertical.x + vertical.width / 2, vertical.y + vertical.height / 2);
  await page.mouse.down();
  await page.mouse.move(vertical.x + vertical.width / 2, vertical.y + vertical.height / 2 + 45, {steps: 5});
  await page.mouse.up();
  const resized = await page.getByRole('textbox', {name: 'SQL editor'}).boundingBox();
  assert.ok(resized.height > after.height + 30, 'Vertical resize grows editor');
  await run.click();
  await page.waitForFunction(() => document.documentElement.hasAttribute('data-playground-report'));
  const readReport = async () => JSON.parse(await page.locator('html').getAttribute('data-playground-report'));
  let interactive = await readReport();
  assert.equal(interactive.status, 'fail');
  assert.equal(interactive.actual, '250.00');
  assert.equal(interactive.engine_version, 'v1.4.3');
  await page.getByRole('button', {name: 'JSON', exact: true}).click();
  await page.getByRole('button', {name: 'Result', exact: true}).click();
  await page.getByRole('button', {name: 'Reference query', exact: true}).click();
  await page.getByRole('textbox', {name: 'SQL editor'}).click();
  await page.keyboard.press('Control+Enter');
  await page.waitForFunction(() => document.documentElement.hasAttribute('data-playground-report'));
  interactive = await readReport();
  assert.equal(interactive.status, 'pass');
  assert.equal(interactive.actual, '150.00');
  console.log('Interactive playground: FAIL and PASS, schema, JSON tabs and editor shortcut verified');
  const downloadPromise = page.waitForEvent('download');
  await page.getByRole('button', {name: 'Download JSON', exact: true}).click();
  const download = await downloadPromise;
  assert.equal(download.suggestedFilename(), 'revenue_duplicate_payments-report.json');
  const stream = await download.createReadStream();
  const chunks = [];
  for await (const chunk of stream) chunks.push(chunk);
  assert.equal(JSON.parse(Buffer.concat(chunks).toString('utf8')).status, 'pass');
  console.log('Report download verified');
  const scenarioButton = page.getByRole('button', {name: 'Scenario Duplicate payments'});
  const trigger = await scenarioButton.boundingBox();
  await scenarioButton.click();
  const missing = page.getByRole('menuitem', {name: 'Missing payment', exact: true}).or(page.getByText('Missing payment', {exact: true})).or(page.getByLabel('Missing payment', {exact: true}));
  const option = await missing.first().boundingBox();
  assert.ok(option.y >= trigger.y + trigger.height, 'Menu opens below its button');
  await page.screenshot({path: 'build/scenario-menu.png'});
  await page.keyboard.press('Escape');
  await missing.first().waitFor({state: 'hidden'});
  await scenarioButton.click();
  await missing.first().click();
  await page.waitForFunction(() => document.documentElement.getAttribute('data-playground-scenario') === 'revenue_missing_payment');
  const afterSwitch = await page.getByRole('textbox', {name: 'SQL editor'}).boundingBox();
  assert.ok(Math.abs(afterSwitch.x - resized.x) < 2 && Math.abs(afterSwitch.height - resized.height) < 2, 'Scenario switch preserves pane dimensions');
  await page.getByRole('button', {name: 'Buggy example', exact: true}).click();
  await run.click();
  await page.waitForFunction(() => document.documentElement.hasAttribute('data-playground-report'));
  interactive = await readReport();
  assert.equal(interactive.status, 'fail');
  assert.equal(interactive.expected, '175.00');
  assert.equal(interactive.actual, '150.00');
  assert.equal(interactive.delta, '-25.00');
  await page.screenshot({path: 'build/playground-preview.png'});
  const editor = page.getByRole('textbox', {name: 'SQL editor'});
  const typeSql = async (sql) => {
    await editor.click();
    await page.keyboard.press('Control+A');
    await page.keyboard.insertText(sql);
  };
  const editSql = async (sql) => {
    await typeSql(sql);
    await run.click();
    await page.waitForFunction(() => document.documentElement.hasAttribute('data-playground-report'));
    return readReport();
  };
  interactive = await editSql('SELECT SUM(amount) AS gross_revenue FROM orders WHERE order_id <= 3');
  assert.equal(interactive.status, 'pass');
  assert.equal(interactive.actual, '175.00');
  interactive = await editSql('SELECT 175; SELECT 1');
  assert.equal(interactive.status, 'unsupported');
  await typeSql('SELECT sum(sin(i * j + 1)) FROM range(100000) a(i) CROSS JOIN range(100000) b(j)');
  await run.click();
  await page.getByRole('button', {name: 'Cancel', exact: true}).click();
  await page.waitForFunction(() => document.documentElement.hasAttribute('data-playground-report'));
  interactive = await readReport();
  assert.equal(interactive.status, 'error');
  assert.equal(interactive.message, 'Query cancelled.');
  assert.deepEqual(externalRequests, [], 'Unexpected external requests in Playground');
  assert.equal(closedWorkers.size, openedWorkers.size, 'Playground workers remained active');
  console.log('Scenario switching, custom SQL, unsupported statement and cancellation verified');
  await page.setViewportSize({width: 390, height: 844});
  await page.goto(origin);
  await page.waitForFunction(() => document.documentElement.getAttribute('data-playground-scenario') === 'revenue_duplicate_payments');
  await run.click();
  await page.waitForFunction(() => document.documentElement.hasAttribute('data-playground-report'));
  assert.equal((await readReport()).status, 'fail');
  await page.screenshot({path: 'build/playground-mobile.png'});
  await page.getByRole('button', {name: 'Test case', exact: true}).click();
  await page.getByRole('button', {name: 'Next scenario', exact: true}).click();
  await page.waitForFunction(() => document.documentElement.getAttribute('data-playground-scenario') === 'revenue_missing_payment');
  await page.getByRole('button', {name: 'Editor', exact: true}).click();
  await run.click();
  await page.waitForFunction(() => document.documentElement.hasAttribute('data-playground-report'));
  assert.equal((await readReport()).expected, '175.00');
  console.log('Narrow-screen tabs, next scenario and execution verified');
} finally {
  await browser?.close();
  await new Promise((resolve) => server.close(resolve));
}
