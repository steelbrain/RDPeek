import SwiftUI
import UniformTypeIdentifiers

/// Add/edit sheet for a saved PC.
struct DeviceEditorSheet: View {
    var editorState: DeviceEditorState
    var onConnect: (DeviceProfile) -> Void

    @EnvironmentObject private var deviceList: DeviceListModel
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var host: String
    @State private var portText: String
    @State private var username: String
    @State private var domain: String
    @State private var password = ""
    @State private var rememberPassword: Bool
    @State private var clipboardSharingEnabled: Bool
    @State private var audioPlaybackEnabled: Bool
    @State private var usesMacLayoutForText: Bool
    @State private var qualityMode: SessionQualityMode?
    @State private var sharedFolders: [SharedFolder]
    @State private var isChoosingFolders = false
    @State private var remoteApp: RemoteAppSettings
    @State private var hideCertificateWarnings: Bool
    @State private var timeoutSeconds: Int
    @State private var validationMessage: String?
    @State private var isLoadingPassword: Bool
    @State private var loadedPassword: String?
    @State private var hadRememberedPassword = false
    /// Whether a save is waiting for the Keychain, which can block on the
    /// access-approval dialog.
    @State private var isSaving = false

    init(editorState: DeviceEditorState, onConnect: @escaping (DeviceProfile) -> Void) {
        self.editorState = editorState
        self.onConnect = onConnect
        let device = editorState.device
        _name = State(initialValue: device.name)
        _host = State(initialValue: device.host)
        _portText = State(initialValue: String(device.port))
        _username = State(initialValue: device.username)
        _domain = State(initialValue: device.domain)
        _rememberPassword = State(initialValue: device.rememberPassword)
        _clipboardSharingEnabled = State(initialValue: device.clipboardSharingEnabled)
        _audioPlaybackEnabled = State(initialValue: device.audioPlaybackEnabled)
        _usesMacLayoutForText = State(initialValue: device.usesMacLayoutForText)
        _qualityMode = State(initialValue: device.qualityMode)
        _sharedFolders = State(initialValue: device.sharedFolders)
        _remoteApp = State(initialValue: device.remoteApp)
        _hideCertificateWarnings = State(initialValue: device.hideCertificateWarnings)
        _timeoutSeconds = State(initialValue: device.timeoutSeconds)
        _isLoadingPassword = State(initialValue: device.rememberPassword)
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            Form {
                Section("PC") {
                    TextField("Name", text: $name, prompt: Text("Optional, e.g. Build Server"))
                    TextField("Host", text: $host, prompt: Text("hostname or IP address"))
                    TextField("Port", text: $portText)
                }

                Section("Credentials") {
                    TextField("Username", text: $username)
                    TextField("Domain", text: $domain, prompt: Text("Optional"))
                    SecureField(
                        "Password",
                        text: $password,
                        prompt: isLoadingPassword ? Text("Reading Keychain…") : nil
                    )
                    .disabled(isLoadingPassword)
                    Toggle("Remember password in Keychain", isOn: $rememberPassword)
                }

                Section("Options") {
                    Toggle("Share clipboard", isOn: $clipboardSharingEnabled)
                    Toggle("Play remote audio", isOn: $audioPlaybackEnabled)
                    Toggle("Type with this Mac's keyboard layout", isOn: $usesMacLayoutForText)
                        .help("""
                        Sends the text you type as this Mac's keyboard layout types it, instead of \
                        as keys the remote computer's own layout turns into text. Turn it on when \
                        typing gives other characters on the remote desktop, as in a Windows \
                        session that kept the layout it started with. Leave it off for an input \
                        method on the remote computer, which needs the keys. Shortcuts go as keys \
                        either way, and a change applies to this PC's open window at once.
                        """)
                    Picker("Resolution", selection: $qualityMode) {
                        Text("Default").tag(SessionQualityMode?.none)
                        ForEach(SessionQualityMode.allCases) { mode in
                            Text(verbatim: mode.title).tag(SessionQualityMode?.some(mode))
                        }
                    }
                    .pickerStyle(.menu)
                    .help("""
                    Default follows Resolution in Settings. Fast, Balanced or Quality is this PC's \
                    own, and applies to its open window at once.
                    """)
                    Toggle(UntrustedCertificatesOption.title, isOn: $hideCertificateWarnings)
                        .help(UntrustedCertificatesOption.help)
                    Stepper(
                        "Connection timeout: \(timeoutSeconds)s",
                        value: $timeoutSeconds,
                        in: DeviceProfile.timeoutSecondsRange,
                        step: 1
                    )
                }

                sharedFoldersSection
                remoteAppSection
            }
            .formStyle(.grouped)
            .fileImporter(
                isPresented: $isChoosingFolders,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: true
            ) { result in
                addSharedFolders(result)
            }

            footer
        }
        .frame(width: 460, height: 540)
        .task {
            await loadSavedPassword()
        }
    }

    private var sharedFoldersSection: some View {
        Section {
            let drives = SharedFolder.drives(for: sharedFolders)
            ForEach(Array(zip(sharedFolders, drives)), id: \.0.id) { folder, drive in
                SharedFolderRow(folder: folder, driveName: drive.name) {
                    sharedFolders.removeAll { $0.id == folder.id }
                }
            }
            Button("Share a Folder…") {
                isChoosingFolders = true
            }
        } header: {
            Text("Shared Folders")
        } footer: {
            Text("""
            While connected, the remote computer can read, change and delete everything in these \
            folders. Windows lists them in File Explorer under This PC. A change applies from the \
            next connection.
            """)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var remoteAppSection: some View {
        Section {
            Toggle("Open a program instead of the desktop", isOn: $remoteApp.isEnabled)
            if remoteApp.isEnabled {
                TextField("Program", text: $remoteApp.program, prompt: Text(verbatim: "||WordPad"))
                TextField("Arguments", text: $remoteApp.arguments, prompt: Text("Optional"))
                TextField("Working Directory", text: $remoteApp.workingDirectory, prompt: Text("Optional"))
            }
        } header: {
            Text(verbatim: "RemoteApp")
        } footer: {
            Text("""
            Shows the program's windows among this Mac's own. Enter its path on the PC, or || and \
            the alias it is published under. Windows opens only programs its administrator has \
            allowed. If the windows are half their size, as with xrdp, set Resolution to Fast.
            """)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func addSharedFolders(_ result: Result<[URL], any Error>) {
        switch result {
        case let .success(urls):
            do {
                for folder in try urls.map(SharedFolder.init(chosen:)) {
                    // Choosing one again renews the access to it.
                    if let index = sharedFolders.firstIndex(where: { $0.id == folder.id }) {
                        sharedFolders[index] = folder
                    } else {
                        sharedFolders.append(folder)
                    }
                }
            } catch {
                validationMessage = error.localizedDescription
            }
        case let .failure(error):
            validationMessage = error.localizedDescription
        }
    }

    /// Fills in the remembered password. Save waits for it: whether one was
    /// found decides which keychain entries saving may delete.
    private func loadSavedPassword() async {
        guard isLoadingPassword else {
            return
        }
        switch await deviceList.savedPassword(for: editorState.device) {
        case let .success(savedPassword?):
            password = savedPassword
            loadedPassword = savedPassword
            hadRememberedPassword = true
        case .success(nil):
            break
        case let .failure(error):
            // The item may exist all the same: count it, so turning
            // Remember off still deletes it.
            hadRememberedPassword = true
            validationMessage = String(localized: "Password not read from Keychain: \(String(describing: error))")
        }
        isLoadingPassword = false
    }

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTheme.deviceGradient(hue: editorState.device.accentHue))
                    .frame(width: 56, height: 56)
                Text(verbatim: AppTheme.monogram(for: previewName))
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .animation(.easeInOut(duration: 0.2), value: previewName)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: previewName)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                Group {
                    if editorState.isNew {
                        Text("New PC")
                    } else {
                        Text("Edit PC")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 12)
    }

    private var previewName: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty == false {
            return trimmedName
        }
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedHost.isEmpty ? String(localized: "New PC") : trimmedHost
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            // In the footer, not the form: the form scrolls, and a message
            // at its end would be out of view.
            if let validationMessage {
                Label {
                    Text(verbatim: validationMessage)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                }
                .font(.callout)
            }

            HStack {
                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                // A save under way goes on, and Save & Connect would connect.
                .disabled(isSaving)

                Spacer()

                Button("Save") {
                    Task {
                        if await saveChanges() != nil {
                            dismiss()
                        }
                    }
                }
                .disabled(canSave == false)

                Button("Save & Connect") {
                    Task {
                        if let device = await saveChanges() {
                            dismiss()
                            onConnect(device)
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(canSave == false)
            }
        }
        .padding(16)
        .background(.bar)
    }

    private var canSave: Bool {
        isLoadingPassword == false
            && isSaving == false
            && host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    private func saveChanges() async -> DeviceProfile? {
        guard isSaving == false else {
            return nil
        }
        isSaving = true
        defer {
            isSaving = false
        }
        do {
            var device = editorState.device
            device.name = name
            device.host = host.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let port = UInt16(portText.trimmingCharacters(in: .whitespaces)), port > 0 else {
                validationMessage = String(localized: "Port must be a number between 1 and 65535.")
                return nil
            }
            device.port = port
            device.username = username
            device.domain = domain
            device.rememberPassword = rememberPassword
            device.clipboardSharingEnabled = clipboardSharingEnabled
            device.audioPlaybackEnabled = audioPlaybackEnabled
            device.usesMacLayoutForText = usesMacLayoutForText
            device.qualityMode = qualityMode
            device.sharedFolders = sharedFolders
            device.remoteApp = remoteApp
            device.hideCertificateWarnings = hideCertificateWarnings
            device.timeoutSeconds = timeoutSeconds

            return try await deviceList.save(
                editor: editorState,
                editedDevice: device,
                password: password,
                loadedPassword: loadedPassword,
                hadRememberedPassword: hadRememberedPassword
            )
        } catch {
            validationMessage = String(describing: error)
            return nil
        }
    }
}

/// One shared folder in the editor: where it is on this Mac, and the name
/// the remote computer finds it under.
private struct SharedFolderRow: View {
    var folder: SharedFolder
    var driveName: String
    var onRemove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: folder.displayPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(Text(verbatim: folder.path))
                Text(verbatim: "\\\\tsclient\\\(driveName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Button {
                onRemove()
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Stop sharing this folder")
            .accessibilityLabel(Text("Stop sharing this folder"))
        }
    }
}
