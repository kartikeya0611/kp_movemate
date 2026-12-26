// A stand-in for Cloudflare's D1 database, for the tests only. It runs the same
// SQL on the SQLite built into Node, in memory, so no account or package is needed.
import { DatabaseSync } from "node:sqlite";

export function makeD1() {
  const sqlite = new DatabaseSync(":memory:");

  const prepare = (sql, values = []) => {
    const all = () => ({ results: sqlite.prepare(sql).all(...values).map((row) => ({ ...row })) });
    const run = () => ({ results: [], meta: { changes: Number(sqlite.prepare(sql).run(...values).changes) } });
    return {
      bind: (...bound) => prepare(sql, bound),
      all: async () => all(),
      first: async () => all().results[0] ?? null,
      run: async () => run(),
      // What batch() does with each statement: rows from a SELECT, a change count from a write.
      runNow: () => (sqlite.prepare(sql).columns().length > 0 ? all() : run()),
    };
  };

  return {
    prepare: (sql) => prepare(sql),
    // Like D1: one transaction, so either every statement happens or none does.
    async batch(statements) {
      sqlite.exec("BEGIN");
      try {
        const results = statements.map((statement) => statement.runNow());
        sqlite.exec("COMMIT");
        return results;
      } catch (error) {
        sqlite.exec("ROLLBACK");
        throw error;
      }
    },
    async exec(sql) {
      sqlite.exec(sql);
    },
  };
}
