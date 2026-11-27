import {test} from "node:test";
import assert from "node:assert/strict";
import {readFileSync, existsSync} from "node:fs";
import {fileURLToPath} from "node:url";

const path = name => fileURLToPath(new URL("../" + name, import.meta.url));
const read = name => readFileSync(path(name), "utf8");

test("versão, manifesto, scripts, estilos e ícones estão sincronizados", () => {
  const version = JSON.parse(read("version.json")).version;
  const html = read("index.html"), app = read("app.js");
  assert.ok(app.includes('const VERSION = "' + version + '"'));
  const assets = [...html.matchAll(/(?:href|src)="(\.\/[^"]+)"/g), ...app.matchAll(/from "(\.\/[^"]+)"/g)];
  for (const [, asset] of assets) {
    const [file, query] = asset.split("?");
    assert.equal(query, "v=" + version, asset);
    assert.ok(existsSync(path(file)), file);
  }
  const m = JSON.parse(read("site.webmanifest"));
  assert.equal(m.scope, "./");
  assert.equal(m.start_url, "./");
  assert.equal(m.id, "./");
  assert.equal(m.display, "standalone");
  for (const icon of m.icons) {
    const [file, query] = icon.src.split("?");
    assert.equal(query, "v=" + version);
    assert.ok(existsSync(path(file)));
  }
});

test("viewport único, safe areas nos quatro lados e sem bloqueio de zoom", () => {
  const html = read("index.html"), css = read("styles.css");
  assert.equal((html.match(/name="viewport"/g)||[]).length, 1);
  assert.ok(html.includes("viewport-fit=cover"));
  assert.ok(!html.includes("user-scalable=no"));
  assert.ok(!html.includes("black-translucent"));
  for (const side of ["top","right","bottom","left"]) assert.ok(css.includes("safe-area-inset-" + side));
  assert.ok(css.includes("100dvh"));
});

test("atualização só na inicialização e clique; armazenamento isolado", () => {
  const app = read("app.js"), updates = read("updates.js");
  assert.equal((app.match(/updater\.checkUpdates\(true\)/g)||[]).length, 1);
  assert.equal((app.match(/updater\.checkUpdates\(false\)/g)||[]).length, 1);
  assert.ok(!/setInterval|visibilitychange|pageshow/.test(app + updates));
  assert.ok(!/localStorage\.clear|localStorage\.removeItem|deleteDatabase/.test(app + updates));
  assert.ok(app.includes("stopword.rebuild.timer.v1"));
});
