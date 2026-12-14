(function installLabelHelperButton() {
  "use strict";

  // Keep the shared marker so an older installed copy cannot add a second button.
  const ROOT_ID = "munbyn-labeler-extension-root";
  let toastTimer;

  function showToast(shadow, message, kind = "info") {
    const toast = shadow.querySelector(".label-helper-toast");
    toast.textContent = message;
    toast.dataset.kind = kind;
    toast.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { toast.hidden = true; }, 5_000);
  }

  let preparedSelection;

  function selectedRows() {
    if (document.querySelector('[role="dialog"][aria-modal="true"],dialog[open]')) return new Map();
    return globalThis.LabelHelperEtsy.selectedOrderRows(document);
  }

  function selectionKey(rows) {
    return JSON.stringify([location.href, ...rows.keys()]);
  }

  function updateCaption(button) {
    if (button.disabled) return;
    const caption = button.querySelector("span");
    try {
      const rows = selectedRows();
      const count = rows.size;
      caption.textContent = count ? `${count} zum Sammeldruck` : "An Label Helper senden";
    } catch {
      caption.textContent = "Auswahl prüfen";
    }
  }

  async function sendCurrentOrder(shadow, button) {
    const api = globalThis.LabelHelperEtsy;
    const caption = button.querySelector("span");
    try {
      const rows = selectedRows();
      const key = selectionKey(rows);
      const isBatch = rows.size > 0;
      const buildLink = orders => isBatch ? api.buildBatchURL(orders) : api.buildAppURL(orders[0]);
      let link;
      let missingNote;
      if (preparedSelection?.key === key) {
        ({ link, missingNote } = preparedSelection);
        preparedSelection = null;
      } else {
        const orders = isBatch ? api.selectionOrders(document, rows, location.href) : [api.extractOrder(document, location.href)];
        if (!isBatch && !api.isCompleteAddress(orders[0].recipient)) {
          throw new Error("Empfängeradresse nicht gefunden. Bitte zuerst die Bestelldetails mit der Versandadresse öffnen.");
        }
        const needsDetails = order => !api.isCompleteAddress(order.recipient) ||
          (!order.packingNote && /^\d{4,}$/.test(order.orderID));
        if (orders.some(needsDetails)) {
          button.disabled = true;
          caption.textContent = "Lade Bestelldetails …";
          // Keep requests sequential and retain a fresh user gesture for
          // launching the app after the Etsy page has returned.
          for (let i = 0; i < orders.length; i++) {
            const order = orders[i];
            if (!needsDetails(order)) continue;
            try {
              orders[i] = await api.loadSelectedDetails(order);
            } catch (error) {
              if (!api.isCompleteAddress(order.recipient)) throw error;
            }
          }
          if (selectionKey(selectedRows()) !== key) throw new Error("Die Auswahl hat sich geändert. Bitte erneut prüfen.");
          missingNote = orders.some(order => !order.packingNote);
          preparedSelection = { key, link: buildLink(orders), missingNote };
          button.disabled = false;
          updateCaption(button);
          showToast(shadow, missingNote
            ? "Packhinweis nicht für alle Bestellungen erkannt. Klicke erneut und ergänze ihn bei Bedarf in Label Helper."
            : "Bestelldetails geladen. Klicke zum Übernehmen erneut.", missingNote ? "info" : "success");
          return;
        }
        link = buildLink(orders);
        missingNote = orders.some(order => !order.packingNote);
      }
      showToast(shadow, missingNote ? "Packhinweis bei Bedarf in Label Helper ergänzen."
        : isBatch ? "Die Auswahl wird im Sammeldruck geöffnet." : "Die Bestellung wird in Label Helper geöffnet.",
      missingNote ? "info" : "success");
      button.disabled = true;
      caption.textContent = "Wird übertragen …";
      const runtime = globalThis.browser?.runtime ?? globalThis.chrome?.runtime;
      if (runtime && !runtime.id && runtime.sendMessage) {
        throw new Error("Die Erweiterung wurde neu geladen. Bitte Etsy aktualisieren und erneut senden.");
      }
      const version = runtime?.getManifest?.().version;
      const browserName = /Apple Computer/.test(globalThis.navigator?.vendor ?? "") ? "safari" : "chrome";
      location.href = version ? link + "&extension=" + encodeURIComponent(version) + "&browser=" + browserName : link;
      setTimeout(() => { button.disabled = false; updateCaption(button); }, 1_500);
    } catch (error) {
      preparedSelection = null;
      button.disabled = false;
      updateCaption(button);
      showToast(shadow, error.message || "Die Auswahl konnte nicht übernommen werden.", "error");
    }
  }

  function render() {
    if (document.getElementById(ROOT_ID) || !document.body) return;
    const host = document.createElement("div");
    host.id = ROOT_ID;
    host.setAttribute("aria-label", "Label Helper Etsy-Erweiterung");
    const shadow = host.attachShadow({ mode: "open" });
    shadow.innerHTML = `
      <style>
        :host { all: initial; }
        .label-helper-wrap {
          position: fixed;
          right: 22px;
          bottom: 22px;
          z-index: 2147483647;
          display: grid;
          justify-items: end;
          gap: 10px;
          font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
        }
        .label-helper-button {
          appearance: none;
          border: 1px solid rgba(255,255,255,.22);
          border-radius: 10px;
          background: #202124;
          color: #fff;
          box-shadow: 0 8px 24px rgba(0,0,0,.2);
          cursor: pointer;
          display: inline-flex;
          align-items: center;
          gap: 9px;
          padding: 11px 15px;
          font: 600 14px/1.2 -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
        }
        .label-helper-button:hover { background: #101112; }
        .label-helper-button:focus-visible { outline: 3px solid rgba(38, 132, 255, .55); outline-offset: 2px; }
        .label-helper-button:disabled { cursor: wait; opacity: .72; }
        .label-helper-icon { width: 18px; height: 18px; flex: none; }
        .label-helper-toast {
          box-sizing: border-box;
          max-width: 360px;
          border: 1px solid #d8d8d8;
          border-radius: 9px;
          background: #fff;
          color: #222;
          box-shadow: 0 8px 24px rgba(0,0,0,.16);
          padding: 10px 12px;
          font: 500 13px/1.4 -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
        }
        .label-helper-toast[data-kind="error"] { border-color: #c94b44; }
        .label-helper-toast[data-kind="success"] { border-color: #3d8a53; }
      </style>
      <div class="label-helper-wrap">
        <div class="label-helper-toast" role="status" aria-live="polite" hidden></div>
        <button class="label-helper-button" type="button">
          <svg class="label-helper-icon" viewBox="0 0 24 24" aria-hidden="true">
            <path fill="currentColor" d="M6 3h12v5h1a3 3 0 0 1 3 3v6h-4v4H6v-4H2v-6a3 3 0 0 1 3-3h1V3Zm2 2v3h8V5H8Zm0 10v4h8v-4H8Zm10-4a1 1 0 1 0 0 2 1 1 0 0 0 0-2Z"/>
          </svg>
          <span>An Label Helper senden</span>
        </button>
      </div>`;
    const button = shadow.querySelector(".label-helper-button");
    button.addEventListener("click", () => sendCurrentOrder(shadow, button));
    // Refresh the extension, never the seller's page or unsaved order edits.
    const checkVersion = async () => {
      if (button.disabled || !globalThis.chrome?.runtime?.sendMessage) return;
      try {
        if (await chrome.runtime.sendMessage("check-local-version")) {
          button.disabled = true;
          button.querySelector("span").textContent = "Aktualisiert · Etsy neu laden";
        }
      } catch { /* Older and temporary installations may have no worker. */ }
    };
    void checkVersion();
    globalThis.addEventListener?.("focus", checkVersion);
    document.body.appendChild(host);
    updateCaption(button);
  }

  function refreshButton() {
    const button = document.getElementById(ROOT_ID)?.shadowRoot?.querySelector(".label-helper-button");
    if (button) updateCaption(button);
  }

  document.addEventListener("change", () => {
    preparedSelection = null;
    refreshButton();
  });
  render();
  const observer = new MutationObserver(() => {
    if (!document.getElementById(ROOT_ID)) render();
    else refreshButton();
  });
  observer.observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ["aria-checked", "checked"] });
})();
