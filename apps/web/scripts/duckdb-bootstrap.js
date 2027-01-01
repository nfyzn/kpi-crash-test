import * as duckdb from '@duckdb/duckdb-wasm';
import { Type } from 'apache-arrow';

const bundles = {
    mvp: {
      mainModule: new URL('duckdb/duckdb-mvp.wasm', document.baseURI).href,
      mainWorker: new URL('duckdb/duckdb-browser-mvp.worker.js', document.baseURI).href,
    },
    eh: {
      mainModule: new URL('duckdb/duckdb-eh.wasm', document.baseURI).href,
      mainWorker: new URL('duckdb/duckdb-browser-eh.worker.js', document.baseURI).href,
    },
};

function decimalText(value, scale) {
  let bits = 0n;
  for (let index = value.length - 1; index >= 0; index--) {
    bits = (bits << 32n) | BigInt(value[index] >>> 0);
  }
  const signed = BigInt.asIntN(value.length * 32, bits);
  const sign = signed < 0n ? '-' : '';
  const digits = (signed < 0n ? -signed : signed).toString();
  if (scale <= 0) return sign + digits + '0'.repeat(-scale);
  const padded = digits.padStart(scale + 1, '0');
  return `${sign}${padded.slice(0, -scale)}.${padded.slice(-scale)}`;
}

function scalar(value, type) {
  if (value === null) return null;
  if (type.typeId === Type.Decimal) return decimalText(value, type.scale);
  if (typeof value === 'bigint') return value.toString();
  if (['string', 'number', 'boolean'].includes(typeof value)) return value;
  throw new Error(`Unsupported result type: ${type}`);
}

// Every call owns a fresh worker. Dart controls its lifetime and deadlines.
window.kpiCreateDuckDB = () => {
  let worker;
  let db;
  let terminated = false;
  const ready = (async () => {
    const bundle = await duckdb.selectBundle(bundles);
    if (terminated) throw new Error('Worker terminated');
    worker = new Worker(bundle.mainWorker);
    db = new duckdb.AsyncDuckDB(new duckdb.VoidLogger(), worker);
    await db.instantiate(bundle.mainModule);
    await db.open({
      path: ':memory:',
      maximumThreads: 1,
      allowUnsignedExtensions: false,
      query: { castDecimalToDouble: false, castBigIntToDouble: false },
    });
    return db.connect();
  })();

  return {
    async execute(sql) {
      await (await ready).query(sql);
    },
    async queryRows(sql) {
      const table = await (await ready).query(sql);
      if (table.numRows > 1000) throw new Error('Result exceeds spike row limit');
      return Array.from({ length: table.numRows }, (_, row) =>
        table.schema.fields.map((field, col) =>
          scalar(table.getChildAt(col).get(row), field.type)));
    },
    terminate() {
      if (terminated) return;
      terminated = true;
      // Immediate worker termination also covers an unresponsive SQL engine.
      if (worker) worker.terminate();
      if (db) db.detach();
    },
  };
};
