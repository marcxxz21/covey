import SwiftUI

@MainActor
enum SettingsWindow {
    private static let window = AppWindow(title: "Covey Settings")
    private static var form: (() -> SettingsForm)?

    /// `apply` runs after every change.
    static func setUp(shelf: FileShelf, apply: @escaping () -> Void) {
        form = { SettingsForm(shelf: shelf, apply: apply) }
    }

    static func show() {
        guard let form else { return }
        window.show(form)
    }
}

struct SettingsForm: View {
    @ObservedObject var shelf: FileShelf
    var apply: () -> Void

    @AppStorage(Look.key) private var look = Look.black
    @AppStorage(HoldTime.key) private var holdTime = HoldTime.day
    @AppStorage(Setting.browserAudio.rawValue) private var browserAudio = true
    @AppStorage(Setting.batteryAlerts.rawValue) private var batteryAlerts = true
    @AppStorage(Setting.headphoneAlerts.rawValue) private var headphoneAlerts = true
    @AppStorage(Setting.updateCheck.rawValue) private var updateCheck = true
    @AppStorage(Setting.holidayLooks.rawValue) private var holidayLooks = true
    @State private var screen = ScreenChoice.id ?? ""
    @State private var screens = ScreenChoice.options
    @State private var login = LoginItem.state

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { login == .on }, set: { LoginItem.set($0); login = LoginItem.state })) {
                    Text("Open at login")
                    if !LoginItem.canChange {
                        Text("Move Covey to Applications first")
                    } else if login == .blocked {
                        Text("Turned off in System Settings > Login Items")
                    }
                }
                .disabled(!LoginItem.canChange)
                Toggle(isOn: $updateCheck) {
                    Text("Check for updates")
                    Text("Asks GitHub once a day")
                }
            }
            Section("Appearance") {
                Picker("Look", selection: $look) {
                    ForEach(Look.allCases, id: \.self) { Text($0.title) }
                }
                Picker("Show on", selection: $screen) {
                    ForEach(screens, id: \.id) { Text($0.name).tag($0.id) }
                }
                Toggle(isOn: $holidayLooks) {
                    Text("Holiday looks")
                    Text("The bird dresses up and says hi on special days")
                }
            }
            Section("Show in the notch") {
                Toggle(isOn: $browserAudio) {
                    Text("Browser audio")
                    Text("YouTube and anything else your browser plays")
                }
                Toggle(isOn: $batteryAlerts) {
                    Text("Battery alerts")
                    Text("Charger, low battery and Low Power Mode")
                }
                Toggle(isOn: $headphoneAlerts) {
                    Text("Headphone alerts")
                    Text("When AirPods or other headphones connect")
                }
            }
            Section("Files") {
                Picker("Hold files for", selection: $holdTime) {
                    ForEach(HoldTime.allCases, id: \.self) { Text($0.title) }
                }
                LabeledContent("Held now") {
                    HStack(spacing: 10) {
                        Text(shelf.files.isEmpty ? "None" : "\(shelf.files.count)")
                        if !shelf.files.isEmpty { Button("Remove All", action: shelf.removeAll) }
                    }
                }
            }
            Section {
                LabeledContent {
                    Button("System Settings…", action: openAutomationSettings)
                } label: {
                    Text("Spotify and Apple Music")
                    Text("Allow Covey to control them")
                }
            } footer: {
                if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                    Text("Covey \(version)").font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.top, 4)
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 440)
        .fixedSize()
        .onChange(of: look) { apply() }
        .onChange(of: browserAudio) { apply() }
        .onChange(of: batteryAlerts) { apply() }
        .onChange(of: updateCheck) { apply() }
        .onChange(of: holidayLooks) { apply() }
        .onChange(of: holdTime) { shelf.refresh() }
        .onChange(of: screen) {
            ScreenChoice.pick(screen)
            apply()
            screens = ScreenChoice.options   // an unplugged screen leaves the list once it is no longer picked
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            screens = ScreenChoice.options
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login = LoginItem.state   // it may have changed in System Settings
        }
    }
}
