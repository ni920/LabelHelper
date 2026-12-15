import LabelCore
import SwiftUI

enum SidebarSelection: String, CaseIterable, Identifiable {
    case printer, queue, designer, settings
    case labels
    case postage
    case products, dhl

    var id: String { rawValue }

    var title: String {
        switch self {
        case .printer: "Versand"
        case .queue: "Druckaufträge"
        case .designer: "Designer"
        case .settings: "Einstellungen"
        case .labels: "Label-Verlauf"
        case .postage: "Briefmarken"
        case .products: "Produktetiketten"
        case .dhl: "DHL-Paket"
        }
    }

    var icon: String {
        switch self {
        case .printer: "tray"
        case .queue: "printer"
        case .designer: "pencil.and.ruler"
        case .settings: "gearshape"
        case .labels: "clock.arrow.circlepath"
        case .postage: "rectangle.stack"
        case .products: "tag"
        case .dhl: "shippingbox"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var appStore: AppStore
    @EnvironmentObject private var companies: Companies
    @State private var columns: NavigationSplitViewVisibility = .automatic
    @State private var journey = ShippingRoute()
    @State private var presentsDraft = false
    @State private var hasLoadedDraft = false
    @State private var replacementTask: ShippingRoute.Task?

    var body: some View {
        navigationEvents
            .alert("Profil", isPresented: Binding(get: { companies.error != nil }, set: { if !$0 { companies.error = nil } })) {
                Button("OK") { companies.error = nil }
            } message: { Text(companies.error ?? "") }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if appStore.selection == .printer || appStore.selection == .postage || appStore.selection == .queue {
                        ShipmentImportMenu(appStore: appStore)
                    }
                    if appStore.selection != .settings {
                        PrinterConnectionView(appStore: appStore, bluetooth: appStore.bluetooth)
                            .labelStyle(.titleAndIcon)
                    }
                }
            }
    }

    private var navigation: some View {
        NavigationSplitView(columnVisibility: $columns) {
            if appStore.selection == .settings {
                SettingsSidebar()
            } else {
                sidebar
            }
        } detail: {
            detail.disclosureGroupStyle(FullRowDisclosureStyle())
        }
        .onChange(of: appStore.selection) { _, selection in
            if selection == .settings { columns = .all }
        }
    }

    private var sidebar: some View {
        List {
            CompanyChooser()
                .disabled(!appStore.canSwitchCompany)
            Section("Bestellungen") {
                destination(.printer)
                destination(.dhl).disabled(appStore.shippingBusy)
                destination(.queue)
                destination(.labels)
            }
            Section("Etiketten") {
                destination(.postage)
                destination(.products)
                destination(.designer)
            }
            Section("System") {
                destination(.settings)
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Label Helper")
        .navigationSplitViewColumnWidth(min: 205, ideal: 235, max: 285)
    }

    @ViewBuilder private var detail: some View {
        switch appStore.selection {
        case .printer:
            if presentsDraft, journey.task != nil {
                ShipmentWorkspace(appStore: appStore, jobs: appStore.jobs, route: journey)
                    .id(journey.task)
            } else {
                shippingHome
            }
        case .queue:
            QueueView(appStore: appStore, jobStore: appStore.jobs)
                .padding().navigationTitle("Druckaufträge")
        case .designer:
            LabelDesignerView(appStore: appStore).padding().navigationTitle("Designer")
        case .settings:
            SettingsView()
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        Button {
                            appStore.selection = appStore.settingsOrigin
                        } label: {
                            Label("Zurück", systemImage: "chevron.backward")
                                .labelStyle(.titleAndIcon)
                        }
                        .help("Zurück zu \(appStore.settingsOrigin.title)")
                        .keyboardShortcut("[", modifiers: .command)
                    }
                }
        case .dhl: DHLView(store: appStore)
        case .products:
            ProductLabelsView(appStore: appStore, bluetooth: appStore.bluetooth)
        case .labels:
            LabelHistoryView(appStore: appStore, letters: appStore.letterFlows, labels: appStore.labelHistory, jobs: appStore.jobs)
        case .postage:
            PostageBundleView(appStore: appStore, store: appStore.postage)
        }
    }

    private var shippingHome: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if let task = journey.task, task != .postage {
                    Button {
                        appStore.selectedBatchID = nil
                        presentsDraft = true
                    } label: {
                        Label(appStore.recipientName.isEmpty ? "Entwurf öffnen" : appStore.recipientName, systemImage: task.icon)
                            .lineLimit(1)
                    }
                } else if !appStore.orderBatch.orders.isEmpty {
                    Text("Sammeldruck").font(.headline)
                }
                Spacer()
                ShippingTaskPicker(appStore: appStore, choose: selectNewTask)
            }
            .disabled(appStore.shippingBusy)
            .padding(.horizontal, 18).padding(.vertical, 12)
            Divider()
            EtsySyncBar(store: appStore)
            OrderBatchView(appStore: appStore, batch: appStore.orderBatch,
                           postage: appStore.postage, bluetooth: appStore.bluetooth,
                           openHistory: { appStore.selection = .labels })
        }
        .navigationTitle("Versand")
    }

    private var importSheets: some View {
        navigation
            .fileImporter(
                isPresented: $appStore.showImporter,
                allowedContentTypes: appStore.fileImport?.contentTypes ?? [.pdf],
                allowsMultipleSelection: appStore.fileImport == .label,
                onCompletion: { appStore.finishFileImport($0) },
                onCancellation: { appStore.finishFileImport() }
            )
            .onChange(of: appStore.orderBatch.running) { _, running in
                if !running { appStore.presentNextImport() }
            }
            .sheet(isPresented: $appStore.showPrinterConnection) {
                VStack(alignment: .trailing, spacing: 0) {
                    PrinterConnectionControls(appStore: appStore, bluetooth: appStore.bluetooth)
                    Button("Fertig") { appStore.showPrinterConnection = false }
                        .keyboardShortcut(.defaultAction)
                        .padding([.trailing, .bottom], 20)
                }
            }
            .sheet(isPresented: $appStore.showEtsyImportReview, onDismiss: appStore.importSheetDismissed) {
                EtsyImportView(appStore: appStore)
            }
            .sheet(isPresented: $appStore.showBrowserOrderReview, onDismiss: appStore.importSheetDismissed) {
                BrowserOrderReviewView(appStore: appStore)
            }
    }

    private var previewSheets: some View {
        importSheets
            .sheet(item: $appStore.previewJob, onDismiss: appStore.importSheetDismissed) { job in
                PrintPreviewView(appStore: appStore, job: job)
            }
            .sheet(item: $appStore.postagePreview, onDismiss: appStore.importSheetDismissed) { batch in
                PostagePrintPreviewView(appStore: appStore, bluetooth: appStore.bluetooth, batch: batch)
            }
            .sheet(item: $appStore.letterFlowPreview, onDismiss: appStore.importSheetDismissed) { flow in
                LetterFlowView(appStore: appStore, store: appStore.letterFlows, controller: appStore.letterFlowController,
                               bluetooth: appStore.bluetooth, initialFlow: flow)
            }
    }

    private var alerts: some View {
        previewSheets
            .alert("Export fehlgeschlagen", isPresented: Binding(
                get: { appStore.historyExportError != nil },
                set: { if !$0 { appStore.historyExportError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(appStore.historyExportError ?? "")
            }
            .alert("Etsy-Import fehlgeschlagen", isPresented: $appStore.showEtsyImportError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(appStore.lastMessage ?? "Die CSV-Datei konnte nicht importiert werden.")
            }
            .confirmationDialog("Aktuellen Entwurf ersetzen?", isPresented: Binding(
                get: { replacementTask != nil },
                set: { if !$0 { replacementTask = nil } }
            ), titleVisibility: .visible, presenting: replacementTask) { task in
                Button("Neuen Versand beginnen", role: .destructive) { beginNewTask(task) }
                Button("Entwurf behalten", role: .cancel) {}
            } message: { _ in
                Text("Die Eingaben dieses Entwurfs werden geleert. Bereits vorbereitete Druckaufträge findest du im Label-Verlauf.")
            }
    }

    private var draftLifecycle: some View {
        alerts
            .onAppear {
                guard !hasLoadedDraft else { return }
                appStore.backupIfEnabled()
                if let saved = appStore.loadShippingDraft() {
                    journey = saved
                    if saved.task == .postage && appStore.selection == .printer { appStore.selection = .postage }
                }
                hasLoadedDraft = true
            }
            .onChange(of: appStore.shippingDraft(for: journey)) { _, draft in
                if hasLoadedDraft { appStore.saveShippingDraft(draft) }
            }
            .onChange(of: appStore.printInProgress || appStore.printingPostageBatch) { _, busy in
                if !busy { appStore.presentNextImport() }
            }
            .onReceive(appStore.letterFlowController.$activeFlowID.receive(on: DispatchQueue.main)) { activeFlow in
                if activeFlow == nil { appStore.presentNextImport() }
            }
            .onChange(of: appStore.showEtsyImportError) { _, presented in
                if !presented { appStore.presentNextImport() }
            }
            .onChange(of: appStore.parcelImportError) { _, error in
                if let error, !(appStore.selection == .printer && presentsDraft && journey.task == .parcel) {
                    appStore.lastMessage = error
                }
            }
    }

    private var navigationEvents: some View {
        draftLifecycle
            .onChange(of: appStore.shippingImportSequence) { _, _ in
                appStore.selection = .printer
                journey.choose(appStore.selectedShipmentKind == .letter ? .letter : .parcel)
                presentsDraft = true
            }
            .onChange(of: appStore.labelImportSequence) { _, _ in
                guard let id = appStore.lastImportedLabelJobID else { return }
                appStore.selection = .printer
                journey.receiveParcel(id)
                presentsDraft = true
            }
            .onChange(of: appStore.postageImportSequence) { _, _ in
                guard appStore.postageImportSucceeded else { return }
                if appStore.selection == .printer, presentsDraft, journey.task == .letter { return }
                appStore.selection = .postage
            }
            .onChange(of: appStore.draftHomeSequence) { _, _ in
                appStore.selection = .printer
                presentsDraft = false
            }
            .onChange(of: appStore.homeRequestSequence) { _, _ in
                appStore.selection = .printer
                presentsDraft = false
                journey.reset()
            }
            .onChange(of: appStore.historyRequestSequence) { _, _ in
                appStore.selection = .labels
                presentsDraft = false
                journey.reset()
            }
    }

    private func destination(_ item: SidebarSelection) -> some View {
        let selected = appStore.selection == item
        return Button {
            if item == .printer { presentsDraft = false }
            if item == .settings && appStore.settingsSection == .setup { appStore.settingsSection = .extensions }
            appStore.selection = item
        } label: {
            HStack {
                Label(item.title, systemImage: item.icon)
                Spacer()
                if item == .printer && !appStore.orderBatch.orders.isEmpty {
                    Text(appStore.orderBatch.orders.count, format: .number).monospacedDigit()
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(selected ? Color.accentColor.opacity(0.17) : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func selectNewTask(_ task: ShippingRoute.Task) {
        if journey.task != nil && journey.task != .postage { replacementTask = task }
        else { beginNewTask(task) }
    }

    private func beginNewTask(_ task: ShippingRoute.Task) {
        guard !appStore.shippingBusy else { return }
        replacementTask = nil
        appStore.resetShippingDraft()
        appStore.selectedShipmentKind = task == .parcel ? .parcel : .letter
        journey.choose(task)
        presentsDraft = true
        if task == .parcel { appStore.chooseDHLLabelImport() }
    }
}

struct ShipmentImportMenu: View {
    let appStore: AppStore

    var body: some View {
        Menu("Importieren") {
            Button("DHL-PDF öffnen …", action: appStore.chooseDHLLabelImport)
            Button("PDF oder Bild öffnen …", action: appStore.requestLabelImport)
            Button("Etsy-CSV öffnen …") { appStore.requestFileImport(.etsyCSV) }
            Button("Briefmarken-PDF öffnen …") { appStore.requestFileImport(.postage) }
        }
        .help("Etiketten, Etsy-Adressen und Briefmarken importieren")
    }
}
