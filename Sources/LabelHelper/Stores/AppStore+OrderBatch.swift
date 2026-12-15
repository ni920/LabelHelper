import Foundation
import LabelCore

extension AppStore {
    private func collect(_ entries: [BatchOrder]) -> Bool {
        guard let first = entries.first, orderBatch.add(entries) else { return false }
        selectedBatchID = orderBatch.orders.first { $0.matches(first) }?.id
        return true
    }

    func collectBrowserBatch(_ orders: [BrowserOrderPayload]) {
        let entries = orders.map { BatchOrder(orderID: $0.orderID, recipient: $0.recipient, packingNote: $0.packingNote ?? "") }
        guard collect(entries) else { return }
        showShippingHome()
    }

    func collectBrowserOrder() {
        guard !shippingBusy, let order = incomingBrowserOrder,
              collect([BatchOrder(orderID: order.orderID, recipient: order.recipient, packingNote: order.packingNote ?? "")]) else { return }
        dismissIncomingBrowserOrder()
        lastMessage = orderBatch.message
        showShippingHome()
    }

    func collectCSVOrders(_ orders: [EtsyOrder]) {
        guard !shippingBusy, !orders.isEmpty,
              collect(orders.map { BatchOrder(orderID: $0.id, recipient: $0.recipientAddress, packingNote: $0.packingNote ?? "") }) else { return }
        showEtsyImportReview = false
        lastMessage = orderBatch.message
        showShippingHome()
    }

    func availableBatchStamps(amount: String) -> [PostageStamp] {
        postage.entries.filter { $0.status == .available && $0.stamp.amount == amount }.map(\.stamp)
    }

    var printedOrderIDs: Set<String> {
        let letters = letterFlows.flows.compactMap { $0.stage == .completed ? $0.orderID : nil }
        let labels = labelHistory.records.compactMap { $0.status == .printed ? $0.orderID : nil }
        return Set((letters + labels).filter { !$0.isEmpty && $0 != "Unbekannt" && !$0.hasPrefix("Zeile-") })
    }

    func selectedBatchOrders(excluding printed: Set<String>) -> [BatchOrder] {
        return orderBatch.orders.filter {
            !$0.submitted && $0.shippingKind == .letter && $0.excluded != true && $0.addressReady && !printed.contains($0.orderID)
        }
    }

    func batchPrintIssue(withPostage: Bool, amount: String, pending: [BatchOrder]) -> String? {
        if etsyBusy { return "Bitte den Etsy-Abruf vor dem Sammeldruck abwarten." }
        guard !pending.isEmpty else { return "Keine druckbaren Bestellungen ausgewählt." }
        if let error = orderBatch.storageError ?? labelHistory.storageError ?? letterFlows.storageError { return error }
        if !senderAddress.isComplete { return "Bitte zuerst den Absender in den Einstellungen ergänzen." }
        if withPostage {
            if let error = postage.storageError { return error }
            if availableBatchStamps(amount: amount).count < pending.count {
                return "Für diese Auswahl werden \(pending.count) verfügbare Marken derselben Portostufe benötigt."
            }
        }
        guard bluetooth.connectionState.isReady && canPrintSelectedMaterialOverBluetooth else {
            return "Für den Sammeldruck den RW403B über Bluetooth verbinden und das Etikettenmaterial prüfen."
        }
        return nil
    }

    func startOrderBatch(withPostage: Bool, amount: String) {
        let pending = selectedBatchOrders(excluding: printedOrderIDs)
        guard !shippingBusy, batchPrintIssue(withPostage: withPostage, amount: amount, pending: pending) == nil else { return }
        let stock = labelStockMode
        let stamps = withPostage ? availableBatchStamps(amount: amount) : []
        var settings: [UUID: LetterReviewSettings] = [:]
        for (index, order) in pending.enumerated() {
            settings[order.id] = letterSettings(recipient: order.recipient, note: order.packingNote,
                needsStamp: withPostage, stamp: withPostage ? stamps[index] : nil)
        }
        orderBatch.start(selection: Set(pending.map(\.id))) { [unowned self] order in
            guard let input = settings[order.id], stock == labelStockMode, bluetooth.connectionState.isReady,
                  canPrintSelectedMaterialOverBluetooth else { throw BluetoothPrinterError.notConnected }
            if let stamp = input.stamp, !postage.canPrint([stamp.id]) {
                throw batchError("Die vorgesehene Briefmarke ist nicht mehr verfügbar.")
            }
            guard letterFlows.flow(order.id) == nil,
                  !jobs.jobs.contains(where: { $0.sourceFingerprint.hasPrefix("manual-address:\(order.id)|") }) else {
                throw batchError("Dieser Brief wurde bereits vorbereitet. Bitte im Label-Verlauf öffnen.")
            }
            let plan = try LetterPrintPlan.make(for: input)
            let prepared = try prepareLetter(plan, id: order.id, orderID: order.orderID)
            return { [unowned self] done in
                switch prepared {
                case .stamped(let flow):
                    batchJobID = flow.id
                    letterFlowController.start(flow.id) { [unowned self] in
                        batchJobID = nil
                        let saved = letterFlows.flow(flow.id)
                        if saved?.stage == .completed { done(.success(())) }
                        else { done(.failure(batchError(saved?.errorMessage ?? letterFlowController.message ?? "Druckbestätigung fehlt."))) }
                    }
                case .address(let job):
                    batchJobID = job.id
                    printJob(job) { [unowned self] result in
                        batchJobID = nil
                        done(result)
                    }
                }
            }
        }
    }

    private func batchError(_ message: String) -> NSError {
        NSError(domain: "Sammeldruck", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
