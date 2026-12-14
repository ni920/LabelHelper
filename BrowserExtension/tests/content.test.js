const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const api = require("../etsy-order.js");

const directory = path.resolve(__dirname, "..");
const contentScript = fs.readFileSync(path.join(directory, "content.js"), "utf8");
const recipient = {
  name: "Mia Müller", street1: "Hauptstraße 1", street2: "",
  postalCode: "66740", city: "Saarlouis", state: "", country: "Deutschland"
};

function install({ safari = false, complete = true, note = "1 × Testartikel · Gold", selected = false, detailsFail = false } = {}) {
  let detailReads = 0;
  const roots = new Map();
  const timers = [];
  const toast = { hidden: true, dataset: {} };
  const caption = { textContent: "An Label Helper senden" };
  let click;
  let mutation;
  let extractions = 0;
  const button = {
    disabled: false,
    querySelector: () => caption,
    addEventListener(event, callback) { if (event === "click") click = callback; }
  };
  const shadow = {
    querySelector: (selector) => selector === ".label-helper-toast" ? toast : button
  };
  const document = {
    querySelector: () => null, querySelectorAll: () => [], addEventListener() {},
    body: { appendChild(host) { roots.set(host.id, host); } },
    documentElement: {},
    getElementById: (id) => roots.get(id),
    createElement: () => ({ setAttribute() {}, attachShadow: () => shadow })
  };
  const location = { href: "https://www.etsy.com/your/orders/1234567890" };
  const context = vm.createContext({
    document, location,
    navigator: { vendor: safari ? "Apple Computer, Inc." : "Google Inc." },
    chrome: { runtime: { getManifest: () => require("../manifest.json") } },
    LabelHelperEtsy: {
      ...api,
      selectedOrderRows: () => selected ? new Map([["1234567890", {}]]) : new Map(),
      selectionOrders: () => [{
        version: 1, orderID: "1234567890", recipient: complete ? recipient : null, packingNote: note,
        sourceURL: location.href
      }],
      async loadSelectedDetails(order) {
        detailReads += 1;
        if (detailsFail) throw new Error("Details fehlen");
        return { ...order, recipient, packingNote: "2 × Testartikel · Blau" };
      },
      extractOrder() {
        extractions += 1;
        return {
          version: 1, orderID: "1234567890",
          recipient: complete ? recipient : { ...recipient, street1: "" },
          packingNote: note,
          sourceURL: location.href
        };
      }
    },
    setTimeout(callback, delay) { timers.push({ callback, delay }); return timers.length; },
    clearTimeout() {},
    MutationObserver: class {
      constructor(callback) { mutation = callback; }
      observe() {}
    }
  });
  vm.runInContext(contentScript, context);
  return {
    roots, toast, caption, button, location, timers,
    click: () => click(), mutate: () => mutation(), extractions: () => extractions,
    detailReads: () => detailReads
  };
}

test("content script reads nothing before clicking and sends a complete Unicode address", () => {
  const page = install();
  assert.equal(page.roots.size, 1);
  assert.equal(page.roots.has("munbyn-labeler-extension-root"), true, "Keep compatibility with existing injected buttons");
  assert.equal(page.extractions(), 0);
  page.click();
  assert.equal(page.extractions(), 1);
  assert.equal(page.button.disabled, true);
  const link = new URL(page.location.href);
  assert.equal(link.protocol, "munbyn-labeler:");
  assert.equal(link.hostname, "etsy-order");
  assert.equal(link.searchParams.get("extension"), require("../manifest.json").version);
  assert.equal(link.searchParams.get("browser"), "chrome");
  const payload = JSON.parse(Buffer.from(link.searchParams.get("payload"), "base64url"));
  assert.deepEqual(payload.recipient, recipient);
  assert.equal(payload.orderID, "1234567890");
  assert.equal(page.toast.dataset.kind, "success");
  page.timers.find(({ delay }) => delay === 1500).callback();
  assert.equal(page.button.disabled, false);
  assert.equal(page.caption.textContent, "An Label Helper senden");
});

test("Safari reports the installed extension version for batch transfers", async () => {
  const page = install({ selected: true, safari: true });
  await page.click();
  const link = new URL(page.location.href);
  assert.equal(link.hostname, "etsy-orders");
  assert.equal(link.searchParams.get("browser"), "safari");
  assert.equal(link.searchParams.get("extension"), require("../manifest.json").version);
});

test("browser parser exposes the renamed API while retaining the compatible app link", () => {
  const context = vm.createContext({ TextEncoder, btoa });
  vm.runInContext(fs.readFileSync(path.join(directory, "etsy-order.js"), "utf8"), context);
  assert.equal(typeof context.LabelHelperEtsy.extractOrder, "function");
  const url = context.LabelHelperEtsy.buildAppURL({ version: 1, orderID: "1234567890", recipient });
  assert.equal(new URL(url).protocol, "munbyn-labeler:");
});

test("incomplete addresses display an error instead of opening the app", () => {
  const page = install({ complete: false });
  page.click();
  assert.equal(page.location.href, "https://www.etsy.com/your/orders/1234567890");
  assert.equal(page.button.disabled, false);
  assert.equal(page.toast.hidden, false);
  assert.equal(page.toast.dataset.kind, "error");
});

test("Etsy DOM changes do not duplicate the button and restore a removed button", () => {
  const page = install();
  page.mutate();
  assert.equal(page.roots.size, 1);
  page.roots.clear();
  page.mutate();
  assert.equal(page.roots.size, 1);
});

test("manifest loads the parser before the UI on each supported order route", () => {
  const manifest = JSON.parse(fs.readFileSync(path.join(directory, "manifest.json"), "utf8"));
  assert.equal(manifest.manifest_version, 3);
  assert.deepEqual(manifest.content_scripts[0].js, ["etsy-order.js", "content.js"]);
  assert.deepEqual(manifest.content_scripts[0].matches, [
    "https://www.etsy.com/your/orders/*",
    "https://www.etsy.com/your/shops/*/orders/*",
    "https://www.etsy.com/shop-manager/orders/*"
  ]);
  for (const file of [...manifest.content_scripts[0].js, ...Object.values(manifest.icons)]) {
    assert.equal(fs.existsSync(path.join(directory, file)), true, `Missing extension resource: ${file}`);
  }
});

test("loads missing packing notes even with a complete address for single and batch imports", async () => {
  for (const selected of [false, true]) {
    const page = install({ selected, note: "" });
    await page.click();
    assert.equal(page.detailReads(), 1);
    assert.equal(new URL(page.location.href).protocol, "https:");
    assert.match(page.toast.textContent, /erneut/);
    await page.click();
    const url = new URL(page.location.href);
    const payload = JSON.parse(Buffer.from(url.searchParams.get("payload"), "base64url"));
    assert.equal(url.hostname, selected ? "etsy-orders" : "etsy-order");
    assert.equal((selected ? payload.orders[0] : payload).packingNote, "2 × Testartikel · Blau");
    assert.equal(page.detailReads(), 1);
  }
});

test("reports a missing note without losing the known address, and rejects an incomplete batch address", async () => {
  const page = install({ selected: true, note: "", detailsFail: true });
  await page.click();
  assert.match(page.toast.textContent, /Packhinweis/);
  await page.click();
  assert.equal(new URL(page.location.href).protocol, "munbyn-labeler:");
  const blocked = install({ selected: true, complete: false, note: "", detailsFail: true });
  await blocked.click();
  assert.equal(new URL(blocked.location.href).protocol, "https:");
  assert.equal(blocked.toast.dataset.kind, "error");
});
