// The base test target discovers test/*.test.mjs. Each Lua fixture gets
// its own driver environment, just as it does in the template render matrix.
import { execFileSync } from "node:child_process";
import { readdirSync } from "node:fs";
import test from "node:test";

for (const file of readdirSync("test/extend").sort()) {
  if (!/^test_.*\.lua$/.test(file)) continue;
  test("Extend " + file, () => {
    execFileSync("luajit", ["test/extend/" + file], {
      env: { ...process.env, LUA_PATH: "test/?.lua;src/?.lua;vendor/?.lua;;" },
    });
  });
}
