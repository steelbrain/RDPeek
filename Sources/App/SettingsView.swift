import AppKit
import SwiftUI

struct SettingsView: View {
    @AppStorage(NewDeviceDefaults.clipboardSharingKey)
    private var clipboardSharingEnabled = NewDeviceDefaults.clipboardSharingEnabled
    @AppStorage(NewDeviceDefaults.audioPlaybackKey)
    private var audioPlaybackEnabled = NewDeviceDefaults.audioPlaybackEnabled
    @AppStorage(NewDeviceDefaults.hideCertificateWarningsKey)
    private var hideCertificateWarnings = NewDeviceDefaults.hideCertificateWarnings
    @AppStorage(NewDeviceDefaults.timeoutSecondsKey)
    private var timeoutSeconds = NewDeviceDefaults.timeoutSeconds
    @AppStorage(SessionQualityMode.defaultsKey)
    private var qualityMode = SessionQualityMode.standard
    @State private var language = AppLanguage.current()
    @State private var isOfferingRelaunch = false
    @State private var relaunchFailed = false

    var body: some View {
        Form {
            Section {
                Picker("Language", selection: $language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(verbatim: language.title).tag(language)
                    }
                }
            } footer: {
                Text("RDPeek shows a new language once it is opened again.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Resolution", selection: $qualityMode) {
                    ForEach(SessionQualityMode.allCases) { mode in
                        Text(verbatim: mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Remote Desktop")
            } footer: {
                Text("""
                Quality asks for every pixel of the window. Balanced asks for up to 1.5 times \
                its size in points, and Fast for its size in points; both are scaled up to \
                fit. On a Retina display, Fast is a quarter of the pixels for the server to \
                encode and send. This applies to every PC left at Default in its own \
                settings, while its desktop follows the window on a Retina (HiDPI) display.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Share clipboard", isOn: $clipboardSharingEnabled)
                Toggle("Play remote audio", isOn: $audioPlaybackEnabled)
                Toggle(UntrustedCertificatesOption.title, isOn: $hideCertificateWarnings)
                    .help(UntrustedCertificatesOption.help)
                Stepper(
                    "Connection timeout: \(timeoutSeconds)s",
                    value: $timeoutSeconds,
                    in: DeviceProfile.timeoutSecondsRange,
                    step: 1
                )
            } header: {
                Text("Defaults for New PCs")
            } footer: {
                Text("These apply to PCs you add from now on. Existing PCs keep their own settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: language) { _, language in
            language.store()
            // Only a language other than the one RDPeek runs in needs it
            // opened again, such as after Later and a change back.
            isOfferingRelaunch = AppLanguage.launchLocalization() != Bundle.main.preferredLocalizations.first
        }
        .alert("Reopen RDPeek to Change Its Language?", isPresented: $isOfferingRelaunch) {
            Button("Reopen Now") {
                reopenApp()
            }
            Button("Later", role: .cancel) {}
        } message: {
            Text("Reopening RDPeek disconnects any open sessions and closes any PC being edited without saving it.")
        }
        .alert("RDPeek Could Not Reopen", isPresented: $relaunchFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Quit RDPeek and open it again to see its new language.")
        }
    }

    /// Opens the app again and quits this one once the new one is up, so a
    /// launch that fails leaves this one running, and says so.
    private func reopenApp() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        Task {
            do {
                _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
                // From the run loop, not this task: with a session open,
                // terminate(_:) waits inside for the app delegate's reply,
                // which comes on the main queue this task still occupies.
                RunLoop.main.perform {
                    MainActor.assumeIsolated {
                        NSApp.terminate(nil)
                    }
                }
            } catch {
                relaunchFailed = true
            }
        }
    }
}
