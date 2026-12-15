import LabelCore
import SwiftUI

struct PrinterSettingsView: View {
    @ObservedObject var appStore: AppStore
    @AppStorage("postageLabelFormatID") private var postageFormatID = LabelFormat.shipping100x150.id
    @AppStorage("postageCutGuides") private var postageCutGuides = true
    @AppStorage("letterFlowAutoCopyTracking") private var autoCopyTracking = false

    @State private var measured = ""

    var body: some View {
        Form {
            if appStore.settingsSection == .paper {
                Section("Etikettenmaterial") {
                    LabelFormatControls(appStore: appStore, showHeading: false)
                    Text("Paketlabel verwenden 100 × 150 mm.").font(.callout)
                    if appStore.labelStockMode == .continuous100 {
                        Stepper("Papierzugabe nach der Schnittlinie: \(Int(appStore.continuousExtraFeedMM)) mm",
                                value: $appStore.continuousExtraFeedMM,
                                in: ContinuousLabelCutGuide.additionalFeedRangeMM, step: 1)
                            .disabled(appStore.shippingBusy)
                        Text("Verlängert den Rand bei zu starkem Einzug der Endlosrolle.").font(.callout)
                        DisclosureGroup("Papiervorschub prüfen") {
                            let base = ContinuousLabelCutGuide.printFormat(for: .continuousLetter100x55).heightMM
                            let feed = appStore.continuousExtraFeedMM
                            LabeledContent("Testlänge inklusive Zugabe", value: "\((base + feed).formatted()) mm")
                            Text("Zwei Testetiketten mit derselben Einstellung nacheinander drucken. Den Abstand zwischen den gestrichelten Schnittlinien messen. Ziel sind \(base.formatted()) mm.")
                                .font(.callout)
                            Button("Ein Testetikett drucken", action: appStore.printTestLabel)
                                .disabled(appStore.shippingBusy)
                            TextField("Gemessener Abstand in mm", text: $measured, prompt: Text("z. B. 54,5"))
                                .onChange(of: feed) { measured = "" }
                            if !measured.isEmpty {
                                if let actual = Double(measured.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")),
                                   let next = ContinuousLabelCutGuide.suggestedFeed(measuredMM: actual, currentMM: feed) {
                                    if next != feed {
                                        Button("\(next.formatted()) mm Papierzugabe übernehmen") {
                                            appStore.continuousExtraFeedMM = next
                                        }.disabled(appStore.shippingBusy)
                                    } else if actual > base + 0.5 {
                                        Text("Keine Zugabe mehr abziehbar. Material und Druckereinstellungen prüfen.")
                                    } else {
                                        Label("Der Vorschub passt.", systemImage: "checkmark.circle")
                                    }
                                } else {
                                    Text("Messung prüfen. Die maximale Papierzugabe beträgt 20 mm.").foregroundStyle(.orange)
                                }
                            }
                        }
                    }
                }
            }
            if appStore.settingsSection == .stamps {
                Section("Briefmarken") {
                    Toggle("Sendungsnummer nach dem Briefdruck kopieren", isOn: $autoCopyTracking)
                }
                Section("Layout für Briefmarken-Bündel") {
                    PostageFormatControls(appStore: appStore, formatID: $postageFormatID)
                    Toggle("Schnittlinien drucken", isOn: $postageCutGuides)
                }
            }
            if appStore.settingsSection == .printer {
                Section("Druckqualität") {
                    Stepper("Geschwindigkeit: \(appStore.speed)", value: $appStore.speed, in: 1...8)
                    Stepper("Druckdichte: \(appStore.density)", value: $appStore.density, in: 1...15)
                }

                Section("Verbindung") {
                    PrinterConnectionView(appStore: appStore, bluetooth: appStore.bluetooth, showsDiagnosticsLink: false)
                    DisclosureGroup("Bluetooth-Diagnose") {
                        BluetoothDiagnosticsView(bluetooth: appStore.bluetooth)
                            .frame(minHeight: 365)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
