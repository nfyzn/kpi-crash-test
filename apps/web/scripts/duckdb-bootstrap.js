import * as duckdb from '@duckdb/duckdb-wasm';
import { Table } from 'apache-arrow';

// The Dart adapter requests CDN bundles. Supply same-origin URLs for the spike.
window.duckdbduckdbWasm = {
  ...duckdb,
  getJsDelivrBundles: () => ({
    mvp: {
      mainModule: new URL('duckdb/duckdb-mvp.wasm', document.baseURI).href,
      mainWorker: new URL('duckdb/duckdb-browser-mvp.worker.js', document.baseURI).href,
    },
    eh: {
      mainModule: new URL('duckdb/duckdb-eh.wasm', document.baseURI).href,
      mainWorker: new URL('duckdb/duckdb-browser-eh.worker.js', document.baseURI).href,
    },
  }),
};
window.ArrowTable = Table;
window.duckdbWasmReady = Promise.resolve();
window.duckdbduckdbWasmReady = window.duckdbWasmReady;
