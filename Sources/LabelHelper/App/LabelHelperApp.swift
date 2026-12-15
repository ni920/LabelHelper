import AppKit
import Sparkle
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let updates = UpdateCenter()
    weak var store: AppStore?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard store?.shippingBusy == true else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Druck läuft noch"
        alert.informativeText = "Bitte warte, bis der Druck abgeschlossen ist, und beende Label Helper dann erneut."
        alert.runModal()
        return .terminateCancel
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        updates.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            sender.windows.first(where: { $0.identifier?.rawValue == "main" })?.makeKeyAndOrderFront(nil)
        }
        return true
    }
}

@main
struct LabelHelperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var companies = Companies()
    private var appStore: AppStore { companies.store }

    var body: some Scene {
        Window("Label Helper", id: "main") {
            ContentView()
                .defaultAppStorage(appStore.defaults)
                .environmentObject(companies)
                .environmentObject(appDelegate.updates)
                .onAppear { appDelegate.store = appStore }
                .environmentObject(appStore)
                .id(appStore.companyID)
                .frame(minWidth: 920, minHeight: 620)
                .onOpenURL { url in
                    if url.scheme == "munbyn-labeler", url.host == "etsy-auth" {
                        appStore.finishEtsyLogin(url)
                    } else if companies.receive(url) { appDelegate.updates.observeTransfer(url) }
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.windows.first(where: { $0.identifier?.rawValue == "main" })?.makeKeyAndOrderFront(nil)
                }
        }
        .defaultSize(width: 1_160, height: 750)
        .commands {
            CommandGroup(after: .appInfo) {
                UpdateButton(center: appDelegate.updates, store: appStore)
            }

            BrowserExtensionSetupCommands(appStore: appStore)
            ShippingCommands(appStore: appStore)
            CommandGroup(after: .newItem) {
                Button("Etikett importieren …") {
                    appStore.requestLabelImport()
                }
                .keyboardShortcut("o")

                Button("Briefmarken-Bündel importieren …") { appStore.requestFileImport(.postage) }

                Button("Drucker verbinden …") {
                    appStore.showPrinterConnection = true
                }
                .keyboardShortcut("r")

                Button("Etsy-Adresse aus CSV übernehmen …") {
                    appStore.requestFileImport(.etsyCSV)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            }
        }
    }
}
