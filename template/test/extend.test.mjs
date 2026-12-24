// The base test target discovers test/*.test.mjs. Each Lua fixture gets
// its own driver environment, just as it does in the template render matrix.
import { execFileSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import test from "node:test";
import { Script } from "node:vm";

// Check the installed base after either template changes. Copier renders
// the extension alone in temporary directories during an update.
if (!existsSync("src/lib/ui/page.lua")) {
  throw new Error("Enable ui in the Finite Labs base template and update the project with Copier.");
}
if (existsSync("src/extend/lighting.lua") && !existsSync("src/lib/light/range.lua")) {
  throw new Error("Enable light in the Finite Labs base template for Extend buttons and lighting.");
}

for (const file of readdirSync("test/extend").sort()) {
  if (!/^test_.*\.lua$/.test(file)) continue;
  test("Extend " + file, () => {
    execFileSync("luajit", ["test/extend/" + file], {
      env: { ...process.env, LUA_PATH: "test/?.lua;src/?.lua;vendor/?.lua;;" },
    });
  });
}

// Parsing finds what a page would refuse to load.
for (const file of readdirSync("src/extend").sort()) {
  if (!file.endsWith(".js")) continue;
  test("Extend " + file, () => {
    new Script(readFileSync("src/extend/" + file, "utf8"), { filename: file });
  });
}
