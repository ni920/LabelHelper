import AppKit
import LabelCore
import PDFKit

private enum TestFailure: Error {
    case assertion(String)
}

private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else { throw TestFailure.assertion(message) }
}

@main
struct PrintLayoutTests {
    static func main() async {
        do {
            try runTests()
            try await checkEtsyAPI()
            try await checkOrderBatch()
            try await checkProductLabelBatch()
        } catch {
            fputs("Print layout tests failed: \(error)\n", stderr)
            exit(1)
        }
    }

    @MainActor
    private static func checkOrderBatch() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let recipient = RecipientAddress(name: "Test", street1: "Weg 1", postalCode: "12345", city: "Stadt", country: "DE")
        let orders = ["1", "2", "3"].map { BatchOrder(orderID: $0, recipient: recipient, packingNote: "Capy") }
        let subsetRoot = directory.appendingPathComponent("subset")
        try FileManager.default.createDirectory(at: subsetRoot, withIntermediateDirectories: true)
        let subset = OrderBatchStore(directory: subsetRoot)
        _ = subset.add(orders)
        subset.select([orders[0].id], included: false)
        subset.edit(orders[1].id) { $0.recipient = RecipientAddress(name: "Neu", street1: "A 2", postalCode: "12345", city: "B", country: "DE") }
        let restored = OrderBatchStore(directory: subsetRoot)
        try require(restored.orders[1].recipient.name == "Neu", "Edited address not persisted")
        var selected: [String] = []
        restored.start(selection: [orders[0].id, orders[1].id]) { order in
            { reply in selected.append(order.orderID); reply(.success(())) }
        }
        while restored.running { await Task.yield() }
        try require(selected == ["2"] && restored.orders.map(\.orderID) == ["1", "3"], "Selection leaked into print run")
        let batch = OrderBatchStore(directory: directory)
        var withoutNote = orders[0]
        withoutNote.packingNote = ""
        try require(batch.add([withoutNote] + orders) && batch.orders.count == 3, "Batch duplicated an order")
        try require(batch.orders.first?.packingNote == "Capy", "Reimport lost the missing packing note")
        batch.updatePackingNote("2 × Musterfigur · Gold", for: orders[0].id)
        try require(batch.add([orders[0]]), "Reimport failed")
        let packingNote = OrderBatchStore(directory: directory).orders[0].packingNote
        try require(packingNote == "2 × Musterfigur · Gold", "Edited packing note was overwritten or not saved")
        try checkPackingNoteJob(recipient: recipient, note: packingNote, directory: directory)
        var sent: [String] = []
        var acknowledge: ((Result<Void, Error>) -> Void)?
        let prepare: OrderBatchStore.Prepare = { order in
            { reply in
                sent.append(order.orderID)
                acknowledge = reply
            }
        }
        batch.start(prepare: prepare)
        batch.start(prepare: prepare)
        try require(sent == ["1"], "Batch sent overlapping print jobs")
        batch.updatePackingNote("Geändert", for: orders[0].id)
        try require(batch.orders.first?.packingNote == packingNote, "A sent order's packing note was edited")
        let interrupted = OrderBatchStore(directory: directory)
        try require(interrupted.orders.map(\.submitted) == [true, false, false] && !interrupted.running,
                    "Restart lost the handoff or restarted the printer")
        batch.stopAfterCurrent()
        acknowledge?(.success(()))
        while batch.running { await Task.yield() }
        try require(sent == ["1"] && batch.orders.map(\.orderID) == ["2", "3"], "Stop lost remaining orders")
        batch.start(prepare: prepare)
        acknowledge?(.failure(TestFailure.assertion("Paper out")))
        try require(!batch.running && batch.orders.first?.submitted == true, "Ambiguous print was released for retry")
        let reopened = OrderBatchStore(directory: directory)
        reopened.start(prepare: prepare)
        try require(sent == ["1", "2", "3"], "Restart retried an ambiguous print")
        acknowledge?(.success(()))
        while reopened.running { await Task.yield() }
        try require(reopened.orders.map(\.orderID) == ["2"], "Review entry lost after finishing remaining batch")
    }

    private static func checkPackingNoteJob(recipient: RecipientAddress, note: String, directory: URL) throws {
        let sender = SenderAddress(name: "Test Shop", street: "Musterweg 1", postalCode: "12345", city: "Teststadt", country: "DE")
        let addressFormat = EtsyAddressLabelWriter.continuousFormat(recipient: recipient, sender: sender)
        let settings = LetterReviewSettings(recipient: recipient, sender: sender, stamp: nil, needsStamp: false,
            combined: .standard, stampPlacement: .standard, design: .standard, addressFormat: addressFormat,
            stampFormat: .shipping100x150, continuous: true, additionalFeedMM: 0, packingNote: note)
        let plan = try LetterPrintPlan.make(for: settings)
        let label = plan.pages[0]
        try require(plan.pages.count == 1 && label.format.includesCutGuide, "Packing strip must share the address job and its cut line")
        let pdf = directory.appendingPathComponent("packing-note.pdf")
        try label.pdf.write(to: pdf, options: .atomic)
        let text = PDFDocument(url: pdf)?.page(at: 0)?.string ?? ""
        try require(text.contains(note), "Packing note was lost between batch and print PDF")
        let raster = try LabelRenderer.render(url: pdf, format: label.format)
        try require(label.image.size.height == CGFloat(raster.height), "Preview truncated the print job")
        let contentEnd = addressFormat.heightDots + Int(ContinuousLabelCutGuide.extraLengthMM * LabelFormat.dotsPerMillimeter)
        try require(raster.bitmap.dropFirst(contentEnd * raster.bytesPerRow).contains { $0 != 0 }, "No printed packing note below the cut line")
        let sections = MunbynRW403BProtocol.printSections(raster: raster)
        try require(sections.reduce(0) { $0 + $1.uncompressedLength } == raster.bitmap.count, "Printer data truncated the strip")
    }

    private static let catalogProfile = ProductProfile(name: "Test", prefix: "ART",
        products: [.init(name: "Tasse", code: "TAS", aliases: nil), .init(name: "Teller", code: "TEL", aliases: nil),
                   .init(name: "Dose", code: "DOSE", aliases: nil)],
        variants: [.init(name: "Rot", code: "R", aliases: ["Rubin"]), .init(name: "Blau", code: "B", aliases: nil)],
        exclusions: ["Set", "Mini", "STL"])

    @MainActor
    private static func checkEtsyAPI() async throws {
        let login = try EtsyLogin(key: "client", secret: "private")
        let callback = "https://nico-saia.com/labelhelper/etsy/callback"
        let query = URLComponents(url: login.authorizationURL, resolvingAgainstBaseURL: false)?.queryItems
        try require(query?.first { $0.name == "redirect_uri" }?.value == callback, "Incorrect central Etsy callback")
        let custom = try EtsyLogin(key: "client", secret: "private", redirect: "https://example.org/callback")
        try require(custom.redirect == "https://example.org/callback", "Lost self-hosted callback")
        let url = login.authorizationURL.absoluteString
        try require(url.contains("scope=transactions_r") && url.contains("code_challenge_method=S256")
                    && !url.contains(login.verifier) && !url.contains(login.secret), "Incorrect OAuth scope or leaked secret")
        let code = try login.code(URL(string: "munbyn-labeler://etsy-auth?state=\(login.state)&code=A%2BB")!)
        try require(code == "A+B", "Invalid callback decoding")
        for bad in [callback + "?state=wrong&code=A",
                    "https://example.net/callback?state=\(login.state)&code=A",
                    "munbyn-labeler://etsy-auth?state=\(login.state)&code=A&code=B"] {
            do {
                _ = try login.code(URL(string: bad)!)
                throw TestFailure.assertion("Accepted wrong OAuth state or URL")
            } catch EtsyFailure.callback {}
        }
        let api = EtsyAPI(key: login.key, secret: login.secret) { request in
            try require(request.url?.host == "api.etsy.com" && request.value(forHTTPHeaderField: "x-api-key") == "client:private", "Invalid Etsy request")
            switch request.url?.path {
            case "/v3/public/oauth/token":
                let form = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
                let refresh = form.contains("grant_type=refresh_token")
                try require(refresh ? form.contains("refresh_token=rotate") :
                                form.contains("code_verifier=" + login.verifier) && form.contains("code=A%2BB") && form.contains("redirect_uri=" + callback), "Invalid OAuth body")
                let token = refresh ? "new" : "old"
                return (Data(#"{"access_token":"123.\#(token)","refresh_token":"rotate","expires_in":3600}"#.utf8), 200)
            case "/v3/application/users/123/shops":
                return (Data(#"{"shop_id":456,"user_id":123,"shop_name":"Sample"}"#.utf8), 200)
            case "/v3/application/shops/456/receipts":
                try require(request.value(forHTTPHeaderField: "Authorization") == "Bearer 123.new" &&
                            request.url!.query!.contains("was_shipped=false"), "Invalid receipt request")
                let first = request.url!.query!.contains("offset=0")
                let address = first ? #""name":"Test","first_line":"Weg 1","zip":"12345","city":"Berlin","country_iso":"DE","# : ""
                let receipt = #"""
                {"count":2,"results":[{"receipt_id":\#(first ? 12345 : 67890),"seller_user_id":123,
                \#(address)"is_paid":true,"is_shipped":false,"status":"Paid","transactions":[
                {"title":"Keramik\nTasse","quantity":2,"is_digital":false,"variations":[{"formatted_value":"Blau"}]},
                {"title":"Datei","quantity":1,"is_digital":true}]}]}
                """#
                return (Data(receipt.utf8), 200)
            default: throw TestFailure.assertion("Unexpected Etsy endpoint")
            }
        }
        let session = try await api.connect(login, code: code)
        let refreshed = try await api.refresh(session)
        let orders = try await api.orders(refreshed)
        try require(orders.map(\.orderID) == ["12345","67890"] && orders[0].packingNote == "2 × Keramik Tasse · Blau"
                    && orders[0].recipient.isComplete && orders[1].excluded == true, "Incorrect Etsy order conversion")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let batch = OrderBatchStore(directory: directory)
        try require(batch.add(orders) && batch.add(orders) && batch.orders.count == 2, "Duplicate Etsy import")
        let fallback = BatchOrder(orderID: "67890", recipient: orders[0].recipient, packingNote: "")
        try require(batch.add([fallback]) && batch.orders[1].addressReady && batch.orders[1].excluded == true,
                    "Address fallback lost or selected without review")
        try require(ShippingKind.classify(["DHL Paket"]) == .parcel &&
                    ShippingKind.classify(["Großbrief", "Letter"]) == .letter &&
                    ShippingKind.classify(["DHL"]) == .undecided &&
                    ShippingKind.classify(["Brief", "Paket"]) == .undecided &&
                    ShippingKind.classify(["Paket", ""]) == .undecided,
                    "Shipping method classification needs explicit, consistent evidence")
        let order = batch.orders[0]
        try require(order.shippingKind == .undecided, "Missing Etsy shipping method must require a choice")
        batch.edit(order.id) { $0.shippingOverride = .parcel }
        var update = order
        update.etsyShippingKind = .letter
        update.etsyShippingMethod = "Brief"
        try require(batch.add([update]) && batch.orders[0].shippingKind == .parcel,
                    "Etsy sync must preserve the user's shipping choice")
        let statusAPI = EtsyAPI(key: login.key, secret: login.secret) { request in
            guard request.httpMethod == "GET", let url = request.url,
                  url.path.hasPrefix("/v3/application/shops/456/receipts/"),
                  request.value(forHTTPHeaderField: "Authorization") == "Bearer 123.new" else {
                throw TestFailure.assertion("Status check must be a shop-scoped read")
            }
            let id = url.lastPathComponent
            switch id {
            case "12345", "67890", "71", "72", "73", "74": break
            case "75": return (Data(), 404)
            case "76": return (Data(), 429)
            default: throw TestFailure.assertion("Unexpected status check")
            }
            let status = ["67890":"Canceled", "71":"Completed", "72":"Completed", "73":"Paid", "74":"Completed"][id] ?? "Paid"
            let data = #"{"receipt_id":\#(id == "74" ? "999" : id),"seller_user_id":\#(id == "72" ? 789 : 123),"is_shipped":\#(id == "12345"),"status":"\#(status)"}"#
            return (Data(data.utf8), 200)
        }
        let firstCheck = try await statusAPI.checkMissing(batch.orders, open: [orders[0]], session: refreshed)
        try require(firstCheck.closed.count == 1 && firstCheck.unresolved == 0 &&
                    firstCheck.closed[orders[1].id] != nil, "Check only missing receipts")
        let emptyCheck = try await statusAPI.checkMissing(batch.orders, open: [], session: refreshed)
        try require(batch.add([], removing: emptyCheck.closed) && OrderBatchStore(directory: directory).orders.isEmpty,
                    "Last shipped or canceled order remained after restart")
        let manual = ["71", "72", "73", "74", "75", "76", "Zeile-1"].map {
            BatchOrder(orderID: $0, recipient: order.recipient, packingNote: "")
        }
        var otherShop = order
        otherShop.etsyAPIShop = 888
        try require(batch.add(manual + [otherShop]), "Mixed import failed")
        let mixed = try await statusAPI.checkMissing(batch.orders, open: [], session: refreshed)
        try require(mixed.closed.count == 1 && mixed.closed[manual[0].id] != nil && mixed.unresolved == 5,
                    "Ambiguous, missing, rate-limited or foreign receipt removed")
        batch.edit(manual[0].id) { $0.packingNote = "edited during sync" }
        try require(batch.add([], removing: mixed.closed) && batch.orders.count == 8,
                    "Concurrent edit lost")
        let retry = try await statusAPI.checkMissing(batch.orders, open: [], session: refreshed)
        try require(batch.add([orders[1]], removing: retry.closed) &&
                    OrderBatchStore(directory: directory).orders == Array(manual.dropFirst()) + [otherShop, orders[1]],
                    "Simultaneous import and removal lost local data")
        var wrong = refreshed
        wrong.token = .init(access_token: "999.bad", refresh_token: "other", expires_in: 1)
        do {
            _ = try await api.orders(wrong)
            throw TestFailure.assertion("Accepted wrong shop account")
        } catch EtsyFailure.account {}
        print("Etsy fixtures passed: PKCE, callback, shop identity, refresh, pagination, variants, missing address and receipt reconciliation")
    }

    private static func checkProductLabels() throws {
        let local = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: local) }
        try JSONEncoder().encode(catalogProfile).write(to: local)
        let loaded = try ProductProfile.load(from: local)
        try require(ProductLabelDraft(name: "Tasse", kind: "Rot").suggestedCode() == "TASSE-ROT", "Neutral code")
        try require(ProductLabelOrder(orderID: "12345", packingNote: "2 × Tasse Rot").lines.first?.product == nil, "Unexpected catalog")
        try require(loaded.resolve(title: "Tasse Rubin", options: [])?.code == "ART-TAS-R", "Alias failed")
        try require(loaded.resolve(title: "Tasse Blau", options: ["Rot"]) == nil, "Conflicting variants")
        try require(loaded.resolve(title: "Tasse Blau Set", options: []) == nil, "Excluded item")
        try require(loaded.resolve(title: "Tasse Teller Blau", options: []) == nil, "Ambiguous items")
        try require(loaded.resolve(title: "Tasse", options: []) == nil, "Missing variant")
        try require(ContinuousLabelCutGuide.suggestedFeed(measuredMM: 54, currentMM: 0) == 3 &&
                    ContinuousLabelCutGuide.suggestedFeed(measuredMM: 57, currentMM: 3) == 3 &&
                    ContinuousLabelCutGuide.suggestedFeed(measuredMM: 60, currentMM: 2) == 0 &&
                    ContinuousLabelCutGuide.suggestedFeed(measuredMM: 12, currentMM: 1) == nil,
                    "Feed adjustment must be stable and bounded")
        let auto = ProductTextRules(pattern: #"Keramik (\w+)"#, template: "ART-{NAME:3}-{VARIANTE:2}")
        let note = "3 × Keramik Tasse · Blau\n1 × Unbekannt · Rot\nKeramik Becher · Rot"
        let autoOrder = ProductLabelOrder(orderID: "12345", packingNote: note, automaticRules: auto)
        try require(autoOrder.lines.map { $0.product?.code } == ["ART-TAS-BL", nil, nil], "Automatic rule ignored eligibility")
        let conflict = ProductLabelOrder(orderID: "12345", packingNote: "1 × Keramik Tasse · Blau\n2 × Keramik Tasche · Blau", automaticRules: auto)
        try require(conflict.lines.allSatisfy { $0.product == nil }, "Ambiguous generated codes must be checked")
        let protected = ProductLabelOrder(orderID: "12345", packingNote: "1 × Keramik Tasse Set · Rot", profile: loaded, automaticRules: auto)
        try require(protected.lines.first?.product == nil, "Automatic rule bypassed catalog exclusion")
        let small = LabelFormat.custom(widthMM: 50, heightMM: 30)
        var draft = ProductLabelDraft(name: "Tasse", typeCode: "ART-TAS-R", manufacturer: "Beispiel GmbH")
        for (kind, expected) in [("Rot", "ART-TAS-R"), ("Blau", "ART-TAS-B")] {
            draft.kind = kind
            try require(draft.suggestedCode(using: loaded) == expected, "Variant needs a distinct stable ID")
            draft.typeCode = expected
            let pdf = try ProductLabelWriter.makePDF(draft, format: small)
            let page = PDFDocument(data: pdf)?.page(at: 0)
            let printed = page?.string ?? ""
            for field in [draft.name, kind, expected, draft.manufacturer] {
                try require(printed.contains(field), "Missing product label field: \(field)")
            }
            let raster = try LabelRenderer.render(pdfData: pdf, format: small)
            try require(raster.width == 400 && raster.height == 240 && raster.bitmap.contains { $0 != 0 },
                        "Product bitmap is blank or has the wrong size")
        }
        let original = try ProductLabelWriter.drawing(draft, format: small)
        draft.layout[.name].x = 6
        draft.layout[.name].size = 14
        let edited = try ProductLabelWriter.drawing(draft, format: small)
        let before = try LabelRenderer.render(pdfData: original.pdf, format: small)
        let after = try LabelRenderer.render(pdfData: edited.pdf, format: small)
        try require(edited.boxes[.name]?.minX == 6 && before.bitmap != after.bitmap, "Moving text must affect print output")
        let data = try draft.layout.saving(in: Data(), for: .continuous(heightMM: 36))
        try require(ProductLayout.read(data, for: .continuous(heightMM: 36)) == draft.layout &&
                    ProductLayout.read(data, for: .continuous(heightMM: 50)) == ProductLayout(), "Layouts mixed between roll heights")
        draft.layout[.kind].y = 2.5
        do {
            _ = try ProductLabelWriter.makePDF(draft, format: small)
            throw TestFailure.assertion("Overlapping fields accepted")
        } catch ProductLabelWriter.InputError.collision {}
        draft.layout[.kind].y = 29
        do {
            _ = try ProductLabelWriter.makePDF(draft, format: small)
            throw TestFailure.assertion("Clipped field accepted")
        } catch ProductLabelWriter.InputError.doesNotFit {}
        draft.layout = ProductLayout()
        draft.includeContact = true
        draft.address = "Musterstraße 1, 12345 Musterstadt"
        draft.email = "kontakt@example.com"
        let wide = LabelFormat.product100x50
        let full = try ProductLabelWriter.makePDF(draft, format: wide)
        let printed = PDFDocument(data: full)?.page(at: 0)?.string ?? ""
        try require(printed.contains(draft.address) && printed.contains(draft.email), "Contact data missing")
        draft.email = ""
        do {
            _ = try ProductLabelWriter.makePDF(draft, format: wide)
            throw TestFailure.assertion("Accepted incomplete contact data")
        } catch ProductLabelWriter.InputError.missingContact {}
        draft.includeContact = false
        draft.typeCode = "ART TAS"
        do {
            _ = try ProductLabelWriter.makePDF(draft, format: wide)
            throw TestFailure.assertion("Accepted invalid product code")
        } catch ProductLabelWriter.InputError.invalidCode {}
        draft.typeCode = "ART-TAS-B"
        draft.name = String(repeating: "Muster ", count: 15)
        do {
            _ = try ProductLabelWriter.makePDF(draft, format: .custom(widthMM: 20, heightMM: 15))
            throw TestFailure.assertion("Accepted a label that cannot fit")
        } catch ProductLabelWriter.InputError.doesNotFit {}
    }

    @MainActor
    private static func checkProductLabelBatch() async throws {
        let order = ProductLabelOrder(orderID: "12345", packingNote: "2 × Tasse Blau\n1 × Teller Rot", profile: catalogProfile)
        let format = LabelFormat.custom(widthMM: 50, heightMM: 30)
        let profile = ProductLabelDraft(manufacturer: "Beispiel GmbH")
        func raster(_ draft: ProductLabelDraft) throws -> LabelRaster {
            let pdf = try ProductLabelWriter.makePDF(draft, format: format)
            return try LabelRenderer.render(pdfData: pdf, format: format)
        }

        let jobs = try ProductLabelBatch.make(order: order, corrections: [:], profile: profile, render: raster)
        try require(jobs.map(\.quantity) == [2, 1], "Did not take exact ordered quantities")
        try require(jobs[0].raster != jobs[1].raster, "Separate products used the same raster")
        let usbJobs = jobs.map { ProductLabelBatch.Job(raster: ContinuousLabelCutGuide.applying(to: $0.raster, additionalFeedMM: 3), quantity: $0.quantity) }
        let usbFormat = ContinuousLabelCutGuide.printFormat(for: format, additionalFeedMM: 3)
        let document = try SystemPrinterService.batchDocument(usbJobs, format: usbFormat)
        try require(document.pageCount == 3, "Incorrect number of system print pages")
        for (pageIndex, itemIndex) in [0, 0, 1].enumerated() {
            guard let page = document.page(at: pageIndex), let data = page.dataRepresentation else {
                throw TestFailure.assertion("Missing system print page")
            }
            let size = page.bounds(for: .mediaBox).size
            try require(abs(size.width - 50 * 72 / 25.4) < 0.01 && abs(size.height - 35 * 72 / 25.4) < 0.01, "Incorrect PDF dimensions")
            let roundTrip = try LabelRenderer.render(pdfData: data, format: usbFormat)
            try require(roundTrip.bitmap == usbJobs[itemIndex].raster.bitmap, "System PDF changed raster, orientation or page order")
        }
        print("USB PDF passed: 3 pages, correct sequence, dimensions, cut strips and identical pixels")
        var sent: [LabelRaster] = []
        var progress: [Int] = []
        try await ProductLabelBatch.send(jobs, using: { sent.append($0) }, onConfirmed: { progress.append($0) })
        try require(sent == [jobs[0].raster, jobs[0].raster, jobs[1].raster] && progress == [1, 2, 3],
                    "Wrong order, number or acknowledgements")

        enum SimulatedFailure: Error { case paper, storage }
        sent = []; progress = []
        do {
            try await ProductLabelBatch.send(jobs, using: {
                sent.append($0)
                if sent.count == 2 { throw SimulatedFailure.paper }
            }, onConfirmed: { progress.append($0) })
            throw TestFailure.assertion("Printer failure did not stop the job")
        } catch SimulatedFailure.paper {}
        try require(sent.count == 2 && progress == [1], "Sent more labels after an ambiguous failure")

        sent = []
        do {
            try await ProductLabelBatch.send(jobs, using: { sent.append($0) },
                                              onConfirmed: { _ in throw SimulatedFailure.storage })
            throw TestFailure.assertion("Lost print record did not stop the job")
        } catch SimulatedFailure.storage {}
        try require(sent.count == 1, "Continued printing without saving progress")

        let mixed = ProductLabelOrder(orderID: "12346", packingNote: "2 × Tasse Blau\n1 × Unbekannt", profile: catalogProfile)
        var renders = 0
        do {
            _ = try ProductLabelBatch.make(order: mixed, corrections: [:], profile: profile, render: {
                renders += 1
                return try raster($0)
            })
            throw TestFailure.assertion("Silently dropped an unresolved Wobbl")
        } catch ProductLabelBatch.PlanError.unresolved {}
        try require(renders == 0, "Rendered before checking all matching positions")
        let fix = ProductLabelBatch.Correction(name: "Dose", kind: "Rot", code: "ART-DOSE-R", quantity: 1)
        let corrected = try ProductLabelBatch.make(order: mixed, corrections: [1: fix], profile: profile, render: raster)
        try require(corrected.map(\.quantity) == [2, 1], "Correction did not restore the full order")

        do {
            let oversized = ProductLabelOrder(orderID: "12347", packingNote: "101 × Tasse Blau", profile: catalogProfile)
            _ = try ProductLabelBatch.make(order: oversized, corrections: [:], profile: profile, render: raster)
            throw TestFailure.assertion("Allowed unsafe print count")
        } catch ProductLabelBatch.PlanError.tooMany {}
        print("Product batch tests passed: quantities, order, preflight, manual correction, printer and progress-save failure")
    }

    private static func checkProductLabelAutofill() throws {
        let recipient = RecipientAddress(name: "Test", street1: "Weg 1", postalCode: "12345", city: "Stadt", country: "DE")
        let browser = BrowserOrderPayload(orderID: "12345", recipient: recipient, packingNote: """
        2 × Tasse · Blau
        3x Teller Rot
        1 x Dose Rubin
        2 × Tasse Blau · Rot
        Menge unbekannt
        """)
        let decoded = try BrowserOrderLink.decode(BrowserOrderLink.makeURL(for: browser))
        let lines = ProductLabelOrder(orderID: decoded.orderID, packingNote: decoded.packingNote ?? "", profile: catalogProfile).lines
        try require(lines.map { $0.product?.code } == ["ART-TAS-B", "ART-TEL-R", "ART-DOSE-R", nil, nil], "Recognition failed")
        try require(lines.map(\.quantity) == [2, 3, 1, 2, nil], "Incorrect quantity prefix")
        let long = ProductLabelOrder(orderID: "44446", packingNote: String(repeating: "1 × Tasse Figur\n", count: 101))
        try require(long.lines.count == 101, "Oversized order was silently truncated")

        let suite = "LabelHelperTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let rules = ProductLabelRules(defaults: defaults)
        let special = ProductLabelOrder(orderID: "50111", packingNote: "2 × Beispiel · Braun")
        let later = ProductLabelOrder(orderID: "50222", packingNote: "5 × Beispiel · Braun\n1 × Beispiel · Blau\nBeispiel · Braun")
        rules.save(.init(name: "Beispiel", kind: "Rot", code: "B-1"), for: special.lines[0])
        let saved = ProductLabelRules(defaults: defaults).corrections(for: later)
        try require(saved.count == 1 && saved[0]?.quantity == 5 && saved[0]?.code == "B-1",
                    "Rule leaked to other variants or used an old quantity")
        rules.save(nil, for: special.lines[0])
        try require(rules.corrections(for: later).isEmpty, "Forgotten rule was still applied")

        let csv = """
        Order ID,Full Name,Street 1,Ship City,Ship Zipcode,Item Name,Quantity,Variations
        22222,Test,Weg 1,Stadt,12345,Dose,3,Rot
        33333,Test,Weg 1,Stadt,12345,Teller,1,Blau
        """
        let orders = try EtsyOrderCSVParser.parse(text: csv)
        let incomplete = try EtsyOrderCSVParser.parse(text: csv + "\n22222,Test,Weg 1,Stadt,12345,Tasse Figur,,")
        let partial = ProductLabelOrder(orderID: incomplete[0].id, packingNote: incomplete[0].packingNote ?? "")
        try require(partial.lines.count == 2 && partial.lines[1].quantity == nil,
                    "CSV with missing quantity silently dropped a position")
        let first = ProductLabelOrder(orderID: orders[0].id, packingNote: orders[0].packingNote ?? "", profile: catalogProfile)
        let second = ProductLabelOrder(orderID: orders[1].id, packingNote: orders[1].packingNote ?? "", profile: catalogProfile)
        try require(first.lines.map { $0.product?.code } == ["ART-DOSE-R"], "CSV figure not filled")
        try require(second.lines.map { $0.product?.code } == ["ART-TEL-B"], "CSV orders were mixed or variant not filled")
        try require(ProductLabelOrder(orderID: "44444", packingNote: "").lines.isEmpty, "A missing line was fabricated")
    }

    private static func checkProfilesAndDHL() throws {
        let suite = "LabelTest." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        prefs.set("Muster", forKey: "senderName")
        prefs.set(6, forKey: "printSpeed")
        prefs.set(true, forKey: "dhlLive")
        prefs.set("secret", forKey: "dhlKey")
        prefs.set("customer", forKey: "recipientName")
        let layoutData = try ProductLayout().saving(in: Data(), for: .address70x36)
        prefs.set(layoutData, forKey: "productLayouts")
        let data = try CompanyArchive.encode(name: "Firma", defaults: prefs, catalog: URL(fileURLWithPath: "/missing-test-catalog"))
        let archive = try CompanyArchive(data: data)
        try require(archive.settings["senderName"] as? String == "Muster" && archive.settings["printSpeed"] as? Int == 6 &&
                    archive.settings["productLayouts"] as? Data == layoutData && archive.settings.count == 3, "Company export included private state or lost configuration")
        let rules = ProductTextRules(pattern: #"Keramik (\w+)"#, template: "ART-{NAME:3}-{VARIANTE:2}")
        try require(rules.extract("Keramik Tasse in Blau") == "Tasse" && rules.extract("Glas") == nil, "Regex failed")
        try require(rules.code(name: "Tasse", kind: "Blau", profile: nil) == "ART-TAS-BL", "Code template failed")
        let address = try DHLAddress(name: "Test", line: "Beispielstraße 1-5", postalCode: "01234", city: "Bonn", country: "Deutschland")
        try require(address.streetNumber == "1-5" && address.street == "Beispielstraße", "Street number was lost")
        try require((try? DHLAddress(name: "Test", line: "Packstation 123", postalCode: "12345", city: "Ort", country: "DE")) == nil, "Unsupported address accepted")
        let cart = DHLParcel(order: "LOCAL-ONLY", sender: address, receiver: address, email: "test@example.com", product: "TEST")
        let client = DHLClient(live: false, key: "dummy")
        let request = try client.request("shopping-carts/pre-paid", body: cart.body())
        let body = String(decoding: request.httpBody!, as: UTF8.self)
        try require(request.url?.host == "api-sandbox.dhl.com" && request.httpMethod == "POST" &&
                    body.contains("ShipmentItem") && body.contains("01234") && !body.contains("LOCAL-ONLY") &&
                    !body.contains("acceptAgb") && !body.contains("dummy"), "Unsafe DHL payload")
        let list = try DHLClient.products(Data(#"{"products":{"T":{"attributes":{"displayName":{"text":"Test"}}}}}"#.utf8))
        try require(list["T"] == "Test", "Catalog")
        let entry = try DHLClient.checkout(Data(#"{"shoppingcart":{"download":{"entryUrl":"https://www.dhl.de/send-parcel"}}}"#.utf8))
        try require(entry.host == "www.dhl.de", "DHL checkout")
        try require((try? DHLClient.checkout(Data(#"{"shoppingcart":{"download":{"entryUrl":"https://dhl.de.invalid/cart"}}}"#.utf8))) == nil, "Non-DHL link")
        print("Profile, designer and DHL fixture tests passed")
    }

    private static func runTests() throws {
        try checkProfilesAndDHL()
        let bitmap = LabelRaster(width: 9, height: 2, bytesPerRow: 2, bitmap: Data([0x81, 0x80, 0x40, 0]))
        let preview = LabelPreviewRenderer.image(from: bitmap)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        guard let preview, let data = preview.dataProvider?.data else { throw TestFailure.assertion("No raster preview") }
        let bytes = data as Data
        try require(preview.width == 9 && [0, 7, 8, preview.bytesPerRow + 1].allSatisfy { bytes[$0] == 0 } &&
                    bytes[1] == 255 && bytes[preview.bytesPerRow] == 255, "Bit order or row padding changed")
        try require(LabelPreviewRenderer.image(from: .init(width: 9, height: 1, bytesPerRow: 1, bitmap: Data([0]))) == nil,
                    "Short row was accepted")
        try checkProductLabelAutofill()
        try checkProductLabels()
        let sender = SenderAddress(name: "Test Shop", street: "Musterweg 1", postalCode: "12345", city: "Teststadt", country: "Deutschland")
        let short = RecipientAddress(name: "Alex Muster", street1: "Teststrasse 42", postalCode: "54321", city: "Musterstadt", country: "Deutschland")
        let international = RecipientAddress(name: "Robin Example", street1: "123 Example Street", street2: "Apartment 456",
                                             postalCode: "90210", city: "Example City", state: "California", country: "United States")
        let long = RecipientAddress(name: String(repeating: "Example ", count: 16) + "LASTNAME",
                                    street1: String(repeating: "Longstreet ", count: 16) + "987",
                                    street2: "Additional address line", postalCode: "12345", city: "Lastcity", state: "Laststate", country: "Lastcountry")
        let shortFormat = EtsyAddressLabelWriter.continuousFormat(recipient: short, sender: sender)
        try require(shortFormat.heightMM < 36, "A normal address must be shorter than 36 mm, not 55 mm")
        for recipient in [short, international, long] {
            let format = EtsyAddressLabelWriter.continuousFormat(recipient: recipient, sender: sender)
            let data = try EtsyAddressLabelWriter.makePDFData(recipient: recipient, sender: sender, format: format)
            guard let page = PDFDocument(data: data)?.page(at: 0), let text = page.string else {
                throw TestFailure.assertion("Address PDF is unreadable")
            }
            let normalized = text.filter { !$0.isWhitespace }.uppercased()
            for field in [recipient.name, recipient.street1, recipient.street2, recipient.postalCode,
                          recipient.city, recipient.state, sender.name, sender.street, sender.postalCode, sender.city] where !field.isEmpty {
                try require(normalized.contains(field.filter { !$0.isWhitespace }.uppercased()), "Address field missing: \(field)")
            }
            if recipient.country != "Deutschland" {
                try require(normalized.contains(recipient.country.filter { !$0.isWhitespace }.uppercased()), "Country missing")
            }
            let bounds = page.bounds(for: .mediaBox)
            try require(abs(bounds.height - format.heightMM * 72 / 25.4) < 0.01, "Address PDF uses a stale fixed height")
            let raster = try LabelRenderer.render(pdfData: data, format: format)
            try checkPrintGeometry(raster, format: format)
            let blackRows = (0..<raster.height).filter { y in
                raster.bitmap[(y * raster.bytesPerRow)..<((y + 1) * raster.bytesPerRow)].contains { $0 != 0 }
            }
            try require(!blackRows.isEmpty, "Address raster is empty")
            if let first = blackRows.first, let last = blackRows.last {
                try require(first >= 16 && raster.height - last >= 16, "Address ink touches a cut edge")
                try require(first < 48 && raster.height - last < 48,
                            "Excessive blank space above or below address: top \(first), bottom \(raster.height - last), height \(raster.height) dots")
            }
            print("Address output: \(format.sizeDescription), \(raster.height) rows")
        }
        let address = try EtsyAddressLabelWriter.makePDFData(recipient: short, sender: sender, format: shortFormat)
        try checkPackingSlip(pdf: address, format: shortFormat)
        let longFormat = EtsyAddressLabelWriter.continuousFormat(recipient: long, sender: sender)
        try require(longFormat.heightMM > shortFormat.heightMM, "Long address must grow instead of clipping")
        for format in [LabelFormat.address89x36, .product100x50, .continuousLetter100x55] {
            let data = try EtsyAddressLabelWriter.makePDFData(recipient: short, sender: sender, format: format)
            let bounds = PDFDocument(data: data)!.page(at: 0)!.bounds(for: .mediaBox)
            try require(abs(bounds.height - format.heightMM * 72 / 25.4) < 0.01, "Existing fixed address format changed")
        }
        try checkPostage(addressFormat: shortFormat)
        try checkDesign(recipient: short, long: long, sender: sender)
        try checkCombined(recipients: [short, international, long], sender: sender)
        print("Print layout tests passed: complete addresses, compact PDFs, unchanged postage pixels, shorter printer payloads and label designs")
    }

    private static func inkBounds(_ raster: LabelRaster) -> (minX: Int, maxX: Int, minY: Int, maxY: Int)? {
        var result: (minX: Int, maxX: Int, minY: Int, maxY: Int)?
        for y in 0..<raster.height {
            for x in 0..<raster.width where raster.bitmap[y * raster.bytesPerRow + x / 8] & (0x80 >> UInt8(x % 8)) != 0 {
                result = (min(result?.minX ?? x, x), max(result?.maxX ?? x, x), min(result?.minY ?? y, y), max(result?.maxY ?? y, y))
            }
        }
        return result
    }

    private static func ink(_ recipient: RecipientAddress, _ sender: SenderAddress, _ format: LabelFormat,
                            _ design: AddressLabelDesign) throws -> (minX: Int, maxX: Int, minY: Int, maxY: Int) {
        let data = try EtsyAddressLabelWriter.makePDFData(recipient: recipient, sender: sender, format: format, design: design)
        guard let bounds = inkBounds(try LabelRenderer.render(pdfData: data, format: format)) else {
            throw TestFailure.assertion("Designed label is empty")
        }
        return bounds
    }

    private static func checkCombined(recipients: [RecipientAddress], sender: SenderAddress) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("combined-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("stamp.pdf")
        var box = CGRect(x: 0, y: 0, width: 116, height: 68)
        guard let context = CGContext(source as CFURL, mediaBox: &box, nil) else { throw TestFailure.assertion("Cannot write stamp") }
        context.beginPDFPage(nil)
        context.fill(CGRect(x: 2, y: 2, width: 112, height: 64))
        context.endPDFPage()
        context.closePDF()
        let stamp = PostageStamp(id: "TEST", sourceURL: source, pageNumber: 1, number: 1, amount: "TEST", sourceRect: box)
        var settings = CombinedLabelSettings.standard
        settings.isEnabled = true
        for arrangement in CombinedLabelSettings.Arrangement.allCases {
            settings.arrangement = arrangement
            for recipient in recipients {
                let label = try EtsyAddressLabelWriter.makeCombinedPDF(
                    recipient: recipient, sender: sender, stamp: stamp, stampSize: box.size, format: .shipping100x150, continuous: true,
                    settings: settings, placement: .standard, design: .standard
                )
                let text = (PDFDocument(data: label.data)?.page(at: 0)?.string ?? "").filter { !$0.isWhitespace }.uppercased()
                for field in [recipient.name, recipient.street1, recipient.postalCode, recipient.city] {
                    try require(text.contains(field.filter { !$0.isWhitespace }.uppercased()), "Combined label lost \(field)")
                }
                let raster = try LabelRenderer.render(pdfData: label.data, format: label.format)
                if recipient == recipients.first {
                    try checkPackingSlip(pdf: label.data, format: label.format)
                }
                try checkPrintGeometry(raster, format: label.format)
                let ink = raster.bitmap.reduce(0) { $0 + $1.nonzeroBitCount }
                let dotsPerPoint: Double = LabelFormat.dotsPerMillimeter * 25.4 / 72
                let stampInk = Int((112 * dotsPerPoint) * (64 * dotsPerPoint))
                try require(ink > stampInk * 9 / 10, "Combined label lost the stamp: \(ink) of \(stampInk) dots")
            }
        }
        settings.arrangement = .stampRight
        let fixed = try EtsyAddressLabelWriter.makeCombinedPDF(
            recipient: recipients[0], sender: sender, stamp: stamp, stampSize: box.size, format: .product100x50, continuous: false,
            settings: settings, placement: .standard, design: .standard
        )
        let raster = try LabelRenderer.render(pdfData: fixed.data, format: fixed.format)
        guard let bounds = inkBounds(raster) else { throw TestFailure.assertion("Combined fixed label is empty") }
        try require(fixed.format == .product100x50 && bounds.maxX > 760 && bounds.minY < 40, "Stamp is not in the top right corner")
        do {
            _ = try EtsyAddressLabelWriter.makeCombinedPDF(
                recipient: recipients[0], sender: sender, stamp: stamp, stampSize: box.size, format: .custom(widthMM: 50, heightMM: 30), continuous: false,
                settings: settings, placement: .standard, design: .standard
            )
            throw TestFailure.assertion("A label too small for address and stamp must be refused")
        } catch EtsyAddressLabelWriterError.stampDoesNotFit {}
    }

    private static func checkDesign(recipient: RecipientAddress, long: RecipientAddress, sender: SenderAddress) throws {
        let large = LabelFormat.shipping100x150
        var hidden = AddressLabelDesign.standard
        hidden.senderPlacement = .hidden

        let data = try EtsyAddressLabelWriter.makePDFData(recipient: recipient, sender: sender, format: large, design: hidden)
        let text = PDFDocument(data: data)?.page(at: 0)?.string ?? ""
        try require(!text.contains(sender.name) && text.contains(recipient.name), "Hidden sender is still printed")
        try require(EtsyAddressLabelWriter.continuousFormat(recipient: recipient, sender: sender, design: hidden).heightMM
                    < EtsyAddressLabelWriter.continuousFormat(recipient: recipient, sender: sender).heightMM,
                    "Hiding the sender must shorten a continuous label")

        var design = hidden
        design.recipientAlignment = .trailing
        let right = try ink(recipient, sender, large, design)
        design.recipientAlignment = .center
        let center = try ink(recipient, sender, large, design)
        let left = try ink(recipient, sender, large, hidden)
        try require(left.minX < center.minX && center.minX < right.minX, "Recipient alignment has no effect")
        try require(abs((center.minX + center.maxX) - large.widthDots) < 16, "Centered address is off-center")

        design = hidden
        design.recipientVerticalPlacement = .top
        let top = try ink(recipient, sender, large, design)
        design.recipientVerticalPlacement = .bottom
        let bottom = try ink(recipient, sender, large, design)
        try require(top.minY < 120 && large.heightDots - bottom.maxY < 120, "Vertical placement has no effect")

        var senderBelow = AddressLabelDesign.standard
        senderBelow.senderPlacement = .bottom
        let continuous = EtsyAddressLabelWriter.continuousFormat(recipient: recipient, sender: sender, design: senderBelow)
        let continuousPDF = try EtsyAddressLabelWriter.makePDFData(recipient: recipient, sender: sender, format: continuous, design: senderBelow)
        let topInk = try ink(recipient, sender, continuous, senderBelow)
        let standardTop = try ink(recipient, sender, EtsyAddressLabelWriter.continuousFormat(recipient: recipient, sender: sender), .standard)
        try require(!continuousPDF.isEmpty && topInk.minY != standardTop.minY, "Sender placement has no effect on continuous labels")

        var margin = AddressLabelDesign.standard
        margin.extraMarginMM = 5
        let marginInk = try ink(recipient, sender, large, margin)
        let standardInk = try ink(recipient, sender, large, .standard)
        try require(marginInk.minX - standardInk.minX >= 36, "Extra margin has no effect")

        // Every extreme either renders a complete address or refuses; it must never cut lines off.
        for format in [LabelFormat.address89x36, .address70x36, .square50, .product100x50, .shipping100x150] {
            for scale in [AddressLabelDesign.scaleRange.lowerBound, AddressLabelDesign.scaleRange.upperBound] {
                for typeface in AddressLabelDesign.Typeface.allCases {
                    var extreme = AddressLabelDesign.standard
                    extreme.recipientScale = scale
                    extreme.senderScale = scale
                    extreme.typeface = typeface
                    extreme.extraMarginMM = scale > 1 ? 8 : 0
                    extreme.showsSeparator = true
                    do {
                        let data = try EtsyAddressLabelWriter.makePDFData(recipient: recipient, sender: sender, format: format, design: extreme)
                        let text = (PDFDocument(data: data)?.page(at: 0)?.string ?? "").filter { !$0.isWhitespace }
                        for field in [recipient.name, recipient.street1, recipient.postalCode, recipient.city] {
                            try require(text.contains(field.filter { !$0.isWhitespace }), "Lost \(field) on \(format.name)")
                        }
                    } catch EtsyAddressLabelWriterError.addressDoesNotFit {
                        continue
                    }
                }
            }
        }
        do {
            _ = try EtsyAddressLabelWriter.makePDFData(recipient: long, sender: sender, format: .address70x36)
            throw TestFailure.assertion("An address that cannot fit must be refused, not cut off")
        } catch EtsyAddressLabelWriterError.addressDoesNotFit {}
        for scale in [0.7, 1.5] {
            var extreme = AddressLabelDesign.standard
            extreme.recipientScale = scale
            extreme.senderScale = scale
            extreme.extraMarginMM = 8
            extreme.showsSeparator = true
            let format = EtsyAddressLabelWriter.continuousFormat(recipient: long, sender: sender, design: extreme)
            _ = try EtsyAddressLabelWriter.makePDFData(recipient: long, sender: sender, format: format, design: extreme)
        }
    }

    private static func checkPackingSlip(pdf: Data, format: LabelFormat) throws {
        let original = try LabelRenderer.render(pdfData: pdf, format: format)
        let (data, paper) = try PackingSlipWriter.append("1 × Capy Gold\n2 × Capy Blau", to: pdf,
                                                       format: format, additionalFeedMM: 20)
        let expected = ContinuousLabelCutGuide.printFormat(for: format, additionalFeedMM: 20)
        try require(paper.heightDots == expected.heightDots, "A short note should use the existing feed")
        let raster = try LabelRenderer.render(pdfData: data, format: paper)
        let changedPixels = zip(raster.bitmap, original.bitmap).reduce(0) { $0 + ($1.0 ^ $1.1).nonzeroBitCount }
        // Re-embedding vector text in PDF can move an antialiased edge across
        // the one-bit threshold. Shifting or resizing the label affects many more dots.
        try require(changedPixels <= original.width * original.height / 10_000, "Slip changed \(changedPixels) pixels of the shipping label")
        let rows = original.height + 16
        try require(raster.bitmap.dropFirst(rows * raster.bytesPerRow).contains { $0 != 0 }, "Packing strip is blank")
        let text = PDFDocument(data: data)?.page(at: 0)?.string ?? ""
        try require(text.contains("1 × Capy Gold") && text.contains("2 × Capy Blau"), "Missing packing lines")
        let long = Array(repeating: "2 × Capy Blau", count: 12).joined(separator: "\n")
        let (_, larger) = try PackingSlipWriter.append(long, to: pdf, format: format, additionalFeedMM: 0)
        try require(larger.heightDots > paper.heightDots, "A multiline order must grow to fit")
    }

    private static func checkPrintGeometry(_ raster: LabelRaster, format: LabelFormat) throws {
        let printed = ContinuousLabelCutGuide.applying(to: raster)
        let paper = ContinuousLabelCutGuide.printFormat(for: format)
        try require(printed.width == 800 && printed.height == paper.heightDots, "Physical print size differs from preview")
        try require(printed.bitmap.prefix(raster.bitmap.count) == raster.bitmap, "Cut strip changed content pixels")
        let sections = MunbynRW403BProtocol.printSections(raster: printed)
        try require(!sections.isEmpty && sections.reduce(0) { $0 + $1.uncompressedLength } == 100 * paper.heightDots,
                    "Bluetooth payload contains extra feed rows or loses rows")
    }

    private static func checkPostage(addressFormat: LabelFormat) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("print-layout-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("synthetic-stamp.pdf")
        var box = CGRect(x: 0, y: 0, width: 116, height: 68)
        guard let context = CGContext(source as CFURL, mediaBox: &box, nil) else {
            throw TestFailure.assertion("Cannot write synthetic stamp")
        }
        context.beginPDFPage(nil)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 4, y: 4, width: 30, height: 30))
        context.fill(CGRect(x: 43, y: 45, width: 68, height: 4))
        context.fill(CGRect(x: 43, y: 12, width: 50, height: 3))
        context.endPDFPage()
        context.closePDF()
        let stamp = PostageStamp(id: "TEST", sourceURL: source, pageNumber: 1, number: 1, amount: "TEST", sourceRect: box)
        let fixed = try PostagePDFService.writeSheets(stamps: [stamp], format: .shipping100x150, cutGuides: false, directory: directory)[0]
        let compact = try PostagePDFService.writeSheets(stamps: [stamp], format: .shipping100x150, cutGuides: false,
                                                       directory: directory, fitHeightToContent: true)[0]
        let originalRaster = try LabelRenderer.render(url: fixed.url, format: fixed.format)
        let compactRaster = try LabelRenderer.render(url: compact.url, format: compact.format)
        try require(compact.format.heightMM < 30, "Single postage stamp uses more than 30 mm")
        try require(originalRaster.bitmap.prefix(compactRaster.bitmap.count) == compactRaster.bitmap,
                    "Shortening changed original postage pixels or position")
        try require(originalRaster.bitmap.dropFirst(compactRaster.bitmap.count).allSatisfy { $0 == 0 },
                    "Shortening discarded printed content")
        try checkPrintGeometry(compactRaster, format: compact.format)
        let combinedLength = addressFormat.heightMM + compact.format.heightMM + 2 * ContinuousLabelCutGuide.extraLengthMM
        try require(combinedLength < 70, "Normal address + stamp must use less than 70 mm instead of 114 mm")
        let saved = try JSONEncoder().encode(compact.format)
        let restored = try JSONDecoder().decode(LabelFormat.self, from: saved)
        try require(restored == compact.format, "Saved print format lost its automatic dimensions")
        print("Synthetic postage: \(compact.format.sizeDescription); address + postage with cut strips: \(combinedLength) mm (previously 114 mm)")
    }
}
