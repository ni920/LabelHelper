// Only inspect this extension's own packaged manifest. No remote code, tab
// permissions or transfers of order data are needed to detect a local update.
if (globalThis.chrome?.runtime?.reload && !/Apple Computer/.test(globalThis.navigator?.vendor ?? "")) {
  const runtime = chrome.runtime;
  let reloading = false;
  runtime.onMessage.addListener((message, sender, respond) => {
    if (sender.id !== runtime.id || message !== "check-local-version") return false;
    const current = runtime.getManifest();
    if (current.update_url || reloading) return false;
    fetch(runtime.getURL("manifest.json"), { cache: "no-store" })
      .then(response => response.json())
      .then(next => {
        if (next.name !== current.name || next.manifest_version !== 3 ||
            !/^\d{1,5}(\.\d{1,5}){0,3}$/.test(next.version)) return false;
        const old = current.version.split(".").map(Number);
        const parts = next.version.split(".").map(Number);
        for (let i = 0; i < 4; i++) {
          const delta = (parts[i] || 0) - (old[i] || 0);
          if (delta) return delta > 0;
        }
        return false;
      })
      .then(newer => {
        if (!newer || reloading) return respond(false);
        reloading = true;
        respond(true);
        setTimeout(() => runtime.reload(), 150);
      })
      .catch(() => respond(false));
    return true;
  });
}
