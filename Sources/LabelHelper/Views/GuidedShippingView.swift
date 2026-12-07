import LabelCore
import SwiftUI

struct GuidedShippingView: View {
    @ObservedObject var appStore: AppStore
    @ObservedObject var postage: PostageStampStore
    @ObservedObject var jobs: PrintJobStore
    @ObservedObject var controller: LetterFlowController
    @Binding var journey: GuidedShippingJourney
    @AppStorage("postageLabelFormatID") private var postageFormatID = LabelFormat.shipping100x150.id
    @AppStorage("postageCutGuides") private var cutGuides = true

    private var postageFormat: LabelFormat { appStore.postageFormat(for: postageFormatID) }
    private var available: [PostageStamp] { postage.entries.filter { $0.status == .available }.map(\.stamp) }
    private var selected: [PostageStamp] { available.filter { appStore.selectedPostageIDs.contains($0.id) } }
    private var letterStamp: PostageStamp? { available.first { $0.id == appStore.selectedLetterPostageID } }
    private var parcel: PrintJob? { jobs.jobs.first { $0.id == journey.parcelJobID } }
    private var busy: Bool { appStore.printInProgress || appStore.printingPostageBatch || controller.activeFlowID != nil }
    private var layout: PostageSheetLayout {
        PostageSheetLayout(stampSizes: selected.map { $0.sourceRect.size }, format: postageFormat,
                           fitHeightToContent: appStore.labelStockMode == .continuous100)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let task = journey.task, let step = journey.step {
                    if task == .postage { Text(step.title).font(.title2.weight(.semibold)) }
                    stepContent(step)
                    if let validation {
                        Label(validation, systemImage: "info.circle")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        if task == .postage && step == .review {
                            Button("Auswahl ändern") { journey.goBack(to: .postageSelection) }
                                .disabled(busy)
                        }
                    }
                    if busy {
                        Label("Druck läuft …", systemImage: "printer").font(.callout)
                    }
                    if step != .parcelFile {
                        Button(journey.nextStep == nil ? "Druckvorschau …" : "Weiter", action: advance)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .disabled(validation != nil || busy)
                    }
                } else {
                    ShippingTaskPicker(disabled: busy) { task in
                        journey.choose(task)
                        if task == .letter { appStore.letterWithPostage = true }
                        appStore.selectedShipmentKind = task == .parcel ? .parcel : .letter
                        appStore.lastMessage = nil
                        if task == .parcel { appStore.chooseDHLLabelImport() }
                    }
                }
                if let message = appStore.lastMessage {
                    Label(message, systemImage: "info.circle")
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            .padding(32)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .navigationTitle(journey.task?.title ?? "Versenden")
        .toolbar {
            if journey.task != nil {
                ToolbarItem(placement: .navigation) {
                    Button { journey.back() } label: { Label("Zurück", systemImage: "chevron.left") }
                        .help("Zum vorherigen Schritt").disabled(busy)
                }
            }
        }
        .focusedSceneValue(\.shippingNavigation, journey.task == nil ? nil : ShippingNavigationActions(
            back: { journey.back() }, advance: advance, canGoBack: !busy, canAdvance: validation == nil && !busy
        ))
    }

    private func advance() {
        guard validation == nil, !busy else { return }
        if journey.step == .parcelFile { appStore.chooseDHLLabelImport() }
        else if journey.nextStep != nil { journey.advance() }
        else { openPreview() }
    }

    @ViewBuilder private func stepContent(_ step: GuidedShippingJourney.Step) -> some View {
        switch step {
        case .recipient:
            LetterPreparationView(appStore: appStore, stamps: available, stamp: letterStamp)
                .id(appStore.shippingImportSequence)
                .disabled(busy)
        case .parcelFile:
            VStack(alignment: .leading, spacing: 18) {
                Button(parcel == nil ? "Paketlabel öffnen …" : "Andere Datei öffnen …", action: appStore.chooseDHLLabelImport)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(busy)
            }
        case .postageSource:
            VStack(alignment: .leading, spacing: 18) {
                Text("Importiere ein gekauftes PDF-Bündel mit Internetmarken ohne Motiv und Adresse. Bereits importierte Marken bleiben im Bestand erhalten.")
                Button("Briefmarken-PDF importieren …") { appStore.requestFileImport(.postage) }
                Text("\(available.count) Marken im Bestand verfügbar. Über Weiter kannst du vorhandene Marken auswählen.")
            }
        case .postageSelection:
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("\(selected.count) von \(available.count) ausgewählt").font(.headline)
                    Spacer()
                    Button("Alle") { appStore.selectedPostageIDs = Set(available.map(\.id)) }
                    Button("Keine") { appStore.selectedPostageIDs = [] }
                }
                ForEach(available) { stamp in
                    Toggle("\(stamp.amount) € · Marke \(stamp.number) · …\(stamp.id.suffix(8))", isOn: Binding(
                        get: { appStore.selectedPostageIDs.contains(stamp.id) },
                        set: { if $0 { appStore.selectedPostageIDs.insert(stamp.id) } else { appStore.selectedPostageIDs.remove(stamp.id) } }
                    )).padding(.vertical, 5)
                }
                Button("Weiteres Briefmarken-PDF importieren …") { appStore.requestFileImport(.postage) }
            }
        case .review:
            review
        }
    }

    @ViewBuilder private var review: some View {
        switch journey.task {
        case .parcel:
            if let parcel {
                VStack(alignment: .leading, spacing: 16) {
                    Label(parcel.title, systemImage: "doc")
                    Text("\(parcel.resolvedLabelFormat.sizeDescription) · \(parcel.status.label)")
                        .foregroundStyle(.secondary)
                }
            }
        case .postage:
            VStack(alignment: .leading, spacing: 16) {
                Text("\(selected.count) Briefmarken auf \(layout.sheets.count) Etikett\(layout.sheets.count == 1 ? "" : "en")").font(.headline)
                if layout.capacity == 0 {
                    SettingsLink { Text("Größeres Briefmarkenformat einstellen …") }
                }
            }
        case .letter, nil: EmptyView()
        }
    }

    private var validation: String? {
        switch journey.task {
        case .letter:
            if !appStore.recipientAddress.isComplete { return "Die Empfängeradresse ist noch unvollständig." }
            if !appStore.senderAddress.isComplete { return "Der Absender ist noch unvollständig." }
            if appStore.letterWithPostage {
                guard let letterStamp else { return "Keine verfügbare Briefmarke im Bestand." }
                if !appStore.combinedLabel.isEnabled,
                   PostageSheetLayout(stampSizes: [letterStamp.sourceRect.size], format: appStore.selectedLetterPostageFormat).capacity == 0 {
                    return "Die Briefmarke passt nicht auf das eingestellte Etikett."
                }
            }
        case .parcel:
            if journey.step == .parcelFile { return nil }
            if parcel == nil { return "Bitte ein Paketlabel öffnen." }
            if parcel?.status == .printing { return "Dieses Etikett wird gerade gedruckt." }
        case .postage:
            if journey.step == .postageSource { return available.isEmpty ? "Bitte zuerst ein Briefmarken-PDF importieren." : nil }
            if selected.isEmpty { return "Bitte mindestens eine verfügbare Briefmarke auswählen." }
            if journey.step == .review {
                if layout.capacity == 0 { return "Bitte ein größeres Etikettenformat wählen." }
            }
        case nil: break
        }
        return nil
    }

    private func openPreview() {
        switch journey.task {
        case .letter:
            appStore.selectedShipmentKind = .letter
            appStore.createManualAddressLabel()
        case .parcel:
            if let parcel { appStore.presentPrintPreview(parcel) }
        case .postage:
            appStore.preparePostageSheets(format: postageFormat, cutGuides: cutGuides)
        case nil: break
        }
    }
}

private struct LetterPreparationView: View {
    @ObservedObject var appStore: AppStore
    let stamps: [PostageStamp]
    let stamp: PostageStamp?
    @State private var editingAddress = false
    @State private var showPostageOptions = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GroupBox("Empfänger") {
                VStack(alignment: .leading, spacing: 10) {
                    if editingAddress {
                        RecipientEditorView(appStore: appStore)
                        HStack {
                            Button("Aus Etsy-CSV übernehmen …") { appStore.requestFileImport(.etsyCSV) }
                            Spacer()
                            Button("Adresse übernehmen") { editingAddress = false }
                                .disabled(!appStore.recipientAddress.isComplete)
                        }
                    } else {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(appStore.recipientAddress.lines.joined(separator: "\n")).textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let order = appStore.activeBrowserOrder?.orderID ?? appStore.activeCSVOrderID {
                                    Text("Etsy #\(order)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button("Bearbeiten …") { editingAddress = true }
                        }
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 10) {
                if appStore.letterWithPostage {
                    if let stamp {
                        LabeledContent("Porto", value: "\(stamp.amount) €")
                    } else {
                        Button("Briefmarken importieren …") { appStore.requestFileImport(.postage) }
                    }
                } else {
                    Label("Nur Adressetikett", systemImage: "envelope")
                }

                DisclosureGroup("Frankierung ändern", isExpanded: $showPostageOptions) {
                    Form {
                        Toggle("Mit Briefmarke", isOn: $appStore.letterWithPostage)
                        if appStore.letterWithPostage && !stamps.isEmpty {
                            Picker("Briefmarke", selection: $appStore.selectedLetterPostageID) {
                                ForEach(stamps) { stamp in
                                    Text("\(stamp.amount) € · …\(stamp.id.suffix(8))").tag(stamp.id)
                                }
                            }
                        }
                    }
                    .padding(.top, 8)
                }
                .font(.callout)
            }
            Group {
                if !appStore.senderAddress.isComplete {
                    SettingsLink { Text("Absender einrichten …") }
                } else if let stamp, appStore.letterWithPostage && !appStore.combinedLabel.isEnabled,
                          PostageSheetLayout(stampSizes: [stamp.sourceRect.size], format: appStore.selectedLetterPostageFormat).capacity == 0 {
                    SettingsLink { Text("Etikettenformat ändern …") }
                }
            }
        }
        .onAppear { editingAddress = !appStore.recipientAddress.isComplete }
    }
}
