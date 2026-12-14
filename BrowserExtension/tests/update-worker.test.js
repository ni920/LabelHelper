const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const manifest = require("../manifest.json");
const script = fs.readFileSync(require.resolve("../update-worker.js"), "utf8");

test("only reload a newer local extension after a message from our own content script", async () => {
  let listener, reloads = 0;
  let next = { ...manifest };
  const runtime = {
    id: "our-id",
    getManifest: () => ({ ...manifest, version: "0.9.9" }),
    getURL: path => "chrome-extension://our-id/" + path,
    onMessage: { addListener: fn => { listener = fn; } },
    reload: () => { reloads++; }
  };
  vm.runInNewContext(script, {
    chrome: { runtime }, setTimeout: fn => fn(),
    fetch: async url => {
      assert.equal(url, "chrome-extension://our-id/manifest.json");
      return { json: async () => next };
    }
  });
  const check = () => new Promise(resolve => listener("check-local-version", { id: runtime.id }, resolve));
  assert.equal(listener("check-local-version", { id: "other" }, () => {}), false);
  for (const version of ["0.9.9", "0.9.8", "invalid"]) {
    next.version = version;
    assert.equal(await check(), false);
  }
  next.version = "0.10.0";
  assert.equal(await check(), true);
  assert.equal(reloads, 1);
});
