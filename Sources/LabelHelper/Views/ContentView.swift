import LabelCore
import SwiftUI

private enum SidebarSelection: String, CaseIterable, Identifiable {
    case printer
    case labels
    case postage

    var id: String { rawValue }

    var title: String {
        switch self {
        case .printer: "Versenden"
        case .labels: "Label-Verlauf"
        case .postage: "Briefmarken"
        }
    }

    var icon: String {
        switch self {
        case .printer: "printer.fill"
        case .labels: "clock.arrow.circlepath"
        case .postage: "rectangle.stack"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var appStore: AppStore
    @State private var journey = GuidedShippingJourney()
    @State private var selection: SidebarSelection? = .printer

    var body: some View {
        NavigationSplitView {
            List(SidebarSelection.allCases, selection: $selection) { item in
                Label(item.title, systemImage: item.icon)
                    .tag(item)
            }
            .listStyle(.sidebar)
            .navigationTitle("Label Helper")
            .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 260)
        } detail: {
            switch selection ?? .printer {
            case .printer:
                if appStore.guidedMode {
                    GuidedShippingView(appStore: appStore, postage: appStore.postage, jobs: appStore.jobs,
                                       controller: appStore.letterFlowController, journey: $journey)
                } else {
                    DashboardView(appStore: appStore, bluetooth: appStore.bluetooth, jobStore: appStore.jobs)
                }
            case .labels:
                LabelHistoryView(appStore: appStore, letters: appStore.letterFlows, labels: appStore.labelHistory)
            case .postage:
                PostageBundleView(appStore: appStore, store: appStore.postage)
            }
        }
        .fileImporter(
            isPresented: $appStore.showImporter,
            allowedContentTypes: appStore.fileImport?.contentTypes ?? [.pdf],
            allowsMultipleSelection: appStore.fileImport?.allowsMultipleSelection ?? false,
            onCompletion: { appStore.finishFileImport($0) },
            onCancellation: { appStore.finishFileImport() }
        )
        .sheet(isPresented: $appStore.showEtsyImportReview, onDismiss: appStore.importSheetDismissed) {
            EtsyImportView(appStore: appStore)
        }
        .sheet(isPresented: $appStore.showBrowserOrderReview, onDismiss: appStore.importSheetDismissed) {
            BrowserOrderReviewView(appStore: appStore)
        }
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
        .onChange(of: appStore.printInProgress || appStore.printingPostageBatch) { _, busy in
            if !busy { appStore.presentNextImport() }
        }
        .onReceive(appStore.letterFlowController.$activeFlowID.receive(on: DispatchQueue.main)) { activeFlow in
            if activeFlow == nil { appStore.presentNextImport() }
        }
        .onChange(of: appStore.showEtsyImportError) { _, presented in
            if !presented { appStore.presentNextImport() }
        }
        .onChange(of: appStore.shippingImportSequence) { _, _ in
            selection = .printer
            journey.choose(appStore.selectedShipmentKind == .letter ? .letter : .parcel)
        }
        .onChange(of: appStore.labelImportSequence) { _, _ in
            guard let id = appStore.lastImportedLabelJobID else { return }
            selection = .printer
            journey.receiveParcel(id)
        }
        .onChange(of: appStore.postageImportSequence) { _, _ in
            guard appStore.postageImportSucceeded else { return }
            if appStore.guidedMode, selection == .printer {
                journey.receivePostage()
            } else { selection = .postage }
        }
        .onChange(of: appStore.homeRequestSequence) { _, _ in
            selection = .printer
            journey.reset()
            appStore.lastMessage = nil
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                ShipmentImportMenu(appStore: appStore, includesExtensionSetup: true)
                PrinterConnectionView(appStore: appStore, bluetooth: appStore.bluetooth, handlesMenuRequests: true)
            }
        }
    }
}

struct ShipmentImportMenu: View {
    @Environment(\.openWindow) private var openWindow
    let appStore: AppStore
    var includesExtensionSetup = false

    var body: some View {
        Menu("Importieren") {
            Button("PDF oder Bild …", action: appStore.requestLabelImport)
            Button("Etsy-Adresse aus CSV …") { appStore.requestFileImport(.etsyCSV) }
            Button("Briefmarken-Bündel …") { appStore.requestFileImport(.postage) }
            if includesExtensionSetup {
                Button("Browser-Erweiterung einrichten …") { openWindow(id: "browser-extension-setup") }
            }
        }
        .help("Etikett, Briefmarken oder Etsy-Adressen importieren")
    }
}
