import Foundation
import RDPKit

/// The session-opening surface the device list needs, as a seam so tests
/// can substitute a recorder instead of the full session window stack.
@MainActor
protocol RemoteSessionOpening: AnyObject {
    func openRemoteSession(_ draft: RDPConnectionDraft)
}

/// Everything a session window needs to open and drive a connection.
struct RDPConnectionDraft: Equatable, Sendable {
    var deviceID: UUID
    var name: String
    var host: String
    var port: UInt16
    var username: String
    var domain: String
    var password: String
    var hideCertificateWarnings: Bool
    var timeoutSeconds: Int
    var clipboardSharingEnabled: Bool
    var audioPlaybackEnabled: Bool
    /// The PC's own Resolution choice, or `nil` for the one in Settings.
    var qualityMode: SessionQualityMode?
    /// Whether typed text goes as this Mac's keyboard layout types it.
    var usesMacLayoutForText: Bool
    /// The folders of this Mac the session shares.
    var sharedFolders: [SharedFolder]
    /// The program the session opens in place of the desktop, when turned
    /// on.
    var remoteApp: RemoteAppSettings
    var rememberPassword: Bool

    /// The password stays empty: the session finds it, or asks for it.
    init(device: DeviceProfile) {
        deviceID = device.id
        name = device.displayName
        host = device.host
        port = device.port
        username = device.username
        domain = device.domain
        password = ""
        hideCertificateWarnings = device.hideCertificateWarnings
        timeoutSeconds = device.timeoutSeconds
        clipboardSharingEnabled = device.clipboardSharingEnabled
        audioPlaybackEnabled = device.audioPlaybackEnabled
        qualityMode = device.qualityMode
        usesMacLayoutForText = device.usesMacLayoutForText
        sharedFolders = device.sharedFolders
        remoteApp = device.remoteApp
        rememberPassword = device.rememberPassword
    }

    var identity: RDPConnectionIdentity {
        RDPConnectionIdentity(
            host: host,
            port: port,
            username: username,
            domain: domain
        )
    }

    var displayName: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? identity.displayName : trimmedName
    }

    /// The host and, when not the default, the port.
    var hostLabel: String {
        port == 3389 ? host : "\(host):\(port)"
    }

    /// The draft once its saved PC changed from `previous` to `saved`: each
    /// setting changed in the editor takes the saved value, and the rest —
    /// such as a user name typed at sign-in — stay. A password belongs to
    /// the sign-in it was entered for, so a different sign-in drops it.
    /// Remember belongs to the PC's account: a draft that now signs in as
    /// the PC's new account takes the PC's choice, not one made for
    /// another account.
    func following(_ saved: RDPConnectionDraft, previouslySaved previous: RDPConnectionDraft) -> RDPConnectionDraft {
        var next = self
        func follow<Value: Equatable>(_ setting: WritableKeyPath<RDPConnectionDraft, Value>) {
            if saved[keyPath: setting] != previous[keyPath: setting] {
                next[keyPath: setting] = saved[keyPath: setting]
            }
        }
        follow(\.name)
        follow(\.host)
        follow(\.port)
        follow(\.username)
        follow(\.domain)
        follow(\.hideCertificateWarnings)
        follow(\.timeoutSeconds)
        follow(\.clipboardSharingEnabled)
        follow(\.audioPlaybackEnabled)
        follow(\.qualityMode)
        follow(\.usesMacLayoutForText)
        follow(\.sharedFolders)
        follow(\.remoteApp)
        follow(\.rememberPassword)
        if saved.identity.hasSameConnectionIdentity(as: previous.identity) == false,
           next.identity.hasSameConnectionIdentity(as: saved.identity)
        {
            next.rememberPassword = saved.rememberPassword
        }
        if next.identity.hasSameConnectionIdentity(as: identity) == false {
            next.password = ""
        }
        return next
    }
}

struct RDPSessionEndReason: Equatable {
    enum Kind: Equatable {
        case cancelled
        case failed
        case ended
    }

    var kind: Kind
    var message: String

    init(kind: Kind, message: String) {
        self.kind = kind
        self.message = message
    }

    static let cancelled = RDPSessionEndReason(
        kind: .cancelled,
        message: String(localized: "Connection cancelled by user.")
    )

    /// Why a session RDPKit ran ended, in plain words, from the report's
    /// typed failure and the server's termination; the report keeps RDPKit's
    /// own text for Diagnostics. Once the desktop was shown the session
    /// ended rather than failed, however it ended, also when a Server
    /// Redirection's target failed after it: the report's
    /// `runPresentedFrameCount` tells, not its first frame, which came
    /// whether or not it was shown. `host` is the server typed in.
    init(report: RDPConnectionReport, host: String) {
        let showedDesktop = report.showedDesktop
        let termination = report.remoteTermination.flatMap(Self.terminationMessage)
        guard let failure = report.failure else {
            if let error = report.error {
                self = RDPSessionEndReason(kind: showedDesktop ? .ended : .failed, message: error)
            } else {
                self = RDPSessionEndReason(kind: .ended, message: termination ?? (showedDesktop
                        ? String(localized: "The remote session ended.")
                        : String(localized: "The remote session ended before showing the desktop.")))
            }
            return
        }
        if failure == .cancelled {
            self = .cancelled
        } else if showedDesktop {
            let isConnectionLoss = [.connectionLost, .connectionClosed, .timedOut].contains(failure)
            self = RDPSessionEndReason(
                kind: .ended,
                message: isConnectionLoss
                    ? String(localized: "The connection to the remote computer was lost.")
                    : Self.failureMessage(failure, report: report, host: host)
            )
        } else {
            self = RDPSessionEndReason(kind: .failed, message: Self.failureMessage(failure, report: report, host: host))
        }
    }

    /// Why the server ended the session: its Set Error Info code
    /// ([MS-RDPBCGR] 2.2.5.1.1), or nil for one with nothing plainer to say
    /// than "the session ended".
    private static func terminationMessage(_ termination: RDPRemoteTermination) -> String? {
        if let errorInfo = termination.errorInfo, let sentence = terminationSentences[errorInfo] {
            return sentence
        }
        return switch termination.category {
        case .licensing:
            licensingMessage
        case .serverError:
            String(localized: "The session ended because of an error on the remote computer.")
        case .protocolError:
            String(localized: "The remote computer rejected something RDPeek sent.")
        case .user, .admin, .timeLimit, .replaced, .accessDenied, .freshCredentialsRequired, .unspecified, .unknown:
            nil
        }
    }

    private static let terminationSentences: [UInt32: String] = [
        0x0000_0001: String(localized: "An administrator disconnected the session."),
        0x0000_0002: String(localized: "An administrator signed you out of the remote computer."),
        0x0000_0003: String(localized: "The session was disconnected after being idle too long."),
        0x0000_0004: String(localized: "The session reached its time limit."),
        0x0000_0005: String(localized: "Another connection to the remote computer took over the session."),
        0x0000_0006: String(localized: "The remote computer ran out of memory."),
        0x0000_0007: String(localized: "The remote computer refused the connection."),
        0x0000_0009: String(localized: "This account is not allowed to connect to the remote computer."),
        0x0000_000A: String(localized: "The remote computer requires you to sign in again."),
        0x0000_000B: String(localized: "The session was disconnected from the remote computer."),
        0x0000_000C: String(localized: "You signed out of the remote computer."),
        0x0000_0019: String(localized: "The remote computer is shutting down."),
        0x0000_001A: String(localized: "The remote computer is restarting."),
    ]

    private static let licensingMessage = String(localized: "The remote computer could not license this connection.")

    /// Why a connection failed, or a session that showed the desktop ended.
    /// After a Server Redirection (`redirectionDepth` above 0) the server
    /// typed in took the sign-in, so a target that cannot be found, reached
    /// or secured is blamed by name, not `host`.
    private static func failureMessage(
        _ failure: RDPConnectionFailure,
        report: RDPConnectionReport,
        host: String
    ) -> String {
        if report.redirectionDepth > 0,
           let message = redirectedFailureMessage(failure, report: report, host: host)
        {
            return message
        }
        switch failure {
        case .addressResolution:
            return String(localized: "Could not find “\(host)”. Check the host name.")
        case let .connect(socketError):
            return connectMessage(socketError, host: host)
        case let .negotiation(code):
            return negotiationMessage(code)
        case .noConnectionConfirm(reason: .unexpectedReply):
            // Another service answered, such as SSH or a web server.
            return String(localized: "“\(host)” did not answer as a Remote Desktop server; check the host and port.")
        case .noConnectionConfirm:
            // A close, a reset or silence: also a server at its connection
            // limit, or a firewall that drops Remote Desktop.
            return String(localized: "“\(host)” stopped answering before the connection was set up; it may be at its connection limit, or a firewall may block Remote Desktop.")
        case .unsupportedSecurityProtocol:
            return String(localized: "The remote computer chose a security protocol RDPeek does not support, such as Standard RDP Security.")
        case .tls, .tlsKeyUsageIncorrect:
            return String(localized: "A secure connection to the remote computer could not be set up.")
        case let .legacyCredSSPVersion(version):
            // RDPKit refused it before sending any credential; the ended
            // session offers to connect anyway.
            return String(localized: "The remote computer signs in with CredSSP \(version), an outdated version of Network Level Authentication that someone intercepting the connection could misuse to learn your sign-in. No password was sent.")
        case .credentialsRequired:
            return credentialsRequiredMessage
        case let .credSSP(status):
            return logonMessage(status)
        case .credSSPClosedAfterCredentials:
            return signInNotAcceptedMessage
        case .earlyUserAuthorizationDenied:
            return String(localized: "The remote computer denied this account access.")
        case .rdSTLS:
            // The redirection named the user and password, so typing
            // others would not help.
            return String(localized: "The remote computer refused the sign-in it passed the session on with.")
        case .licensing:
            return licensingMessage
        case let .serverTermination(termination):
            return terminationMessage(termination) ?? String(localized: "The remote computer ended the session.")
        case .connectionLost:
            return String(localized: "The connection to the remote computer was lost.")
        case .connectionClosed:
            return String(localized: "The remote computer closed the connection.")
        case .timedOut:
            return String(localized: "The remote computer did not respond in time.")
        case .cancelled:
            return cancelled.message
        case .protocolViolation:
            return String(localized: "The remote computer sent something RDPeek cannot handle.")
        case .invalidConfiguration:
            return String(localized: "RDPeek cannot send these settings to the remote computer. Check that the user name, domain and password are not too long.")
        case .clientFailure:
            return String(localized: "RDPeek failed on this Mac; the remote computer was not at fault.")
        case .graphicsFrameHandler:
            return String(localized: "RDPeek could not show the remote desktop.")
        case .serverRedirectionHandler:
            // RDPeek leaves redirections to RDPKit, so nothing of its own
            // can fail here.
            return String(localized: "RDPeek failed on this Mac; the remote computer was not at fault.")
        case let .noFramePresented(framesReceived, _):
            // The session activated, but no desktop showed in time: none
            // came, or none of the frames that came decoded.
            return framesReceived == 0
                ? String(localized: "The remote computer did not show the desktop in time.")
                : String(localized: "RDPeek could not show the remote desktop.")
        case .remoteAppNotSupported:
            return String(localized: "The remote computer cannot open a program without its desktop (RemoteApp).")
        case let .remoteAppLaunch(result):
            return remoteAppLaunchMessage(result.code)
        }
    }

    /// Why the server did not open the PC's program ([MS-RDPERP] 2.2.2.3.2).
    private static func remoteAppLaunchMessage(_ code: RDPRemoteAppLaunchCode) -> String {
        switch code {
        case .notInAllowlist:
            String(localized: "The remote computer does not allow this program as a RemoteApp. Its administrator has to publish it.")
        case .fileNotFound:
            String(localized: "The remote computer has no such program. Check its path, or the alias it is published under.")
        case .sessionLocked, .hookNotLoaded:
            String(localized: "The remote computer could not open the program: its session was locked or still signing in.")
        default:
            String(localized: "The remote computer could not open the program.")
        }
    }

    /// Why a connection failed after a Server Redirection, blaming the
    /// target by name, or nil for a failure that is not about the target.
    private static func redirectedFailureMessage(
        _ failure: RDPConnectionFailure,
        report: RDPConnectionReport,
        host: String
    ) -> String? {
        let target = redirectionTarget(report: report, host: host)
        switch failure {
        case .addressResolution:
            if let target {
                return String(localized: "“\(host)” passed the session on to “\(target)”, which this Mac could not find.")
            }
            return String(localized: "“\(host)” passed the session on to a server that this Mac could not find.")
        case .connect:
            if let target {
                return String(localized: "“\(host)” passed the session on to “\(target)”, which this Mac could not reach.")
            }
            return String(localized: "“\(host)” passed the session on to a server that this Mac could not reach.")
        case .tls, .tlsKeyUsageIncorrect:
            if let target {
                return String(localized: "“\(host)” passed the session on to “\(target)”, which this Mac could not set up a secure connection with.")
            }
            return String(localized: "“\(host)” passed the session on to a server that this Mac could not set up a secure connection with.")
        case let .legacyCredSSPVersion(version):
            // The user did not choose that server, so nothing is offered.
            if let target {
                return String(localized: "“\(host)” passed the session on to “\(target)”, which signs in with CredSSP \(version), an outdated version of Network Level Authentication that RDPeek refuses before sending it any password.")
            }
            return String(localized: "“\(host)” passed the session on to a server that signs in with CredSSP \(version), an outdated version of Network Level Authentication that RDPeek refuses before sending it any password.")
        case .noConnectionConfirm(reason: .unexpectedReply):
            if let target {
                return String(localized: "“\(host)” passed the session on to “\(target)”, which did not answer as a Remote Desktop server.")
            }
            return String(localized: "“\(host)” passed the session on to a server that did not answer as a Remote Desktop server.")
        case .noConnectionConfirm:
            if let target {
                return String(localized: "“\(host)” passed the session on to “\(target)”, which stopped answering before the connection was set up.")
            }
            return String(localized: "“\(host)” passed the session on to a server that stopped answering before the connection was set up.")
        default:
            return nil
        }
    }

    /// Names the server a Server Redirection led to, with its port when
    /// not the default. One the redirections did not name is not: a
    /// routing token alone, as a load balancer sends, leads to the server
    /// typed in again, at its port. Nor is one that names the server typed
    /// in.
    private static func redirectionTarget(report: RDPConnectionReport, host: String) -> String? {
        let targetHost = report.targetHost
        guard report.redirectionNamedHost,
              targetHost.isEmpty == false,
              targetHost.caseInsensitiveCompare(host) != .orderedSame
        else {
            return nil
        }
        return report.targetPort == 3389 ? targetHost : "\(targetHost):\(report.targetPort)"
    }

    /// The TCP connection failed: why, by the kind of socket error.
    private static func connectMessage(_ error: RDPSocketError, host: String) -> String {
        switch error.category {
        case .refused:
            String(localized: "“\(host)” refused the connection. Check that Remote Desktop is on and the port is right.")
        case .hostUnreachable:
            // macOS fails a connection into the local network this way too
            // while RDPeek may not use the local network.
            String(localized: "Could not reach “\(host)”. Check that it is on. If it is on your local network, allow RDPeek in System Settings → Privacy & Security → Local Network.")
        case .networkUnreachable:
            String(localized: "This Mac has no route to “\(host)”. Check your network connection or VPN.")
        case .timedOut:
            String(localized: "“\(host)” did not answer. Check the host name and port, and that no firewall blocks the connection.")
        case .notPermitted:
            String(localized: "macOS did not allow the connection to “\(host)”. A firewall or network filter may block it.")
        case .other:
            String(localized: "Could not reach “\(host)”. Check that it is on and accepts Remote Desktop connections.")
        }
    }

    /// RDP_NEG_FAILURE codes ([MS-RDPBCGR] 2.2.1.2.2).
    private static func negotiationMessage(_ code: RDPNegotiationFailureCode) -> String {
        switch code {
        case .sslNotAllowedByServer:
            String(localized: "The remote computer only allows Standard RDP Security, which RDPeek does not support.")
        case .sslCertificateNotOnServer:
            String(localized: "The remote computer has no certificate for a secure connection.")
        case .hybridRequiredByServer:
            credentialsRequiredMessage
        case .sslWithUserAuthRequiredByServer:
            String(localized: "The remote computer requires a client certificate, which RDPeek does not support.")
        default:
            String(localized: "The remote computer refused the security RDPeek offered.")
        }
    }

    static let credentialsRequiredMessage = String(localized: "The remote computer requires a user name and password.")

    static let wrongCredentialsMessage = String(localized: "The user name or password is incorrect.")

    /// A server that closed the connection once it had the credentials,
    /// without saying why, as a CredSSP version 2 server rejects a sign-in.
    static let signInNotAcceptedMessage = String(localized: "The remote computer did not accept the sign-in. Check the user name and password.")

    /// STATUS_LOGON_FAILURE, STATUS_WRONG_PASSWORD, and STATUS_NO_SUCH_USER:
    /// signing in again can fix these.
    static func isWrongCredentials(_ status: RDPLogonStatus) -> Bool {
        [.logonFailure, .wrongPassword, .noSuchUser].contains(status)
    }

    /// The NTSTATUS a CredSSP server rejected the sign-in with ([MS-ERREF] 2.3.1).
    private static func logonMessage(_ status: RDPLogonStatus) -> String {
        if isWrongCredentials(status) {
            return wrongCredentialsMessage
        }
        return switch status {
        case .accessDenied:
            String(localized: "The remote computer denied this account access.")
        case .accountRestriction:
            String(localized: "An account restriction, such as a blank password, prevents this sign-in.")
        case .invalidLogonHours:
            String(localized: "This account is not allowed to sign in at this time.")
        case .invalidWorkstation:
            String(localized: "This account is not allowed to sign in from this Mac.")
        case .passwordExpired, .passwordMustChange:
            String(localized: "The password for this account has expired and must be changed.")
        case .accountDisabled:
            String(localized: "This account is disabled.")
        case .logonTypeNotGranted:
            String(localized: "This account is not allowed to sign in with Remote Desktop.")
        case .accountExpired:
            String(localized: "This account has expired.")
        case .accountLockedOut:
            String(localized: "This account is locked out.")
        default:
            String(localized: "The remote computer rejected the sign-in (status 0x\(String(status.rawValue, radix: 16))).")
        }
    }

    var title: String {
        switch kind {
        case .cancelled:
            return String(localized: "Disconnected")
        case .failed:
            return String(localized: "Connection Failed")
        case .ended:
            return String(localized: "Disconnected")
        }
    }

    var statusText: String {
        switch kind {
        case .cancelled:
            return String(localized: "Cancelled")
        case .failed:
            return String(localized: "Failed")
        case .ended:
            return String(localized: "Disconnected")
        }
    }

    var systemImage: String {
        switch kind {
        case .cancelled:
            return "xmark.circle"
        case .failed:
            return "exclamationmark.triangle.fill"
        case .ended:
            return "power"
        }
    }

    var diagnosticValue: String {
        "\(statusText): \(message)"
    }
}

extension RDPConnectionReport {
    /// Whether the session showed the desktop: the frame handler showed a
    /// frame on any connection of the run, as on GNOME's sign-in screen
    /// before it passes the session on to the user's desktop.
    var showedDesktop: Bool {
        (runPresentedFrameCount ?? 0) > 0
    }
}

/// RDPKit tries the TCP connect again, a moment apart, while it fails
/// before the server answers: the host or its network cannot be reached,
/// or it does not answer in time. The first connection to a host on the
/// local network often fails while macOS asks to allow local network
/// access. A refused connection, one macOS does not permit, or a host name
/// that does not resolve fails at once.
enum SessionConnectRetry {
    static let attempts = 3
    static let delay: TimeInterval = 1.3

    /// What the connecting overlay says while RDPKit tries the connect
    /// again, from the live report: the try under way, `connectAttempt`,
    /// or the next one once RDPKit waits for it (`nextConnectAttemptDate`),
    /// rather than the one that failed; nothing on the first try, nor once
    /// `serverAnswered`, as `connectAttempt` then stays at the try that
    /// connected.
    static func statusDetail(connectAttempt: Int?, nextConnectAttemptDate: Date?, serverAnswered: Bool) -> String? {
        guard let connectAttempt, serverAnswered == false else {
            return nil
        }
        let attempt = nextConnectAttemptDate == nil ? connectAttempt : connectAttempt + 1
        guard attempt > 1 else {
            return nil
        }
        return String(localized: "Network hiccup — retrying (\(attempt) of \(attempts))…")
    }
}

extension RDPConnectionConfiguration {
    /// What one connection attempt asks of RDPKit; the window adds the
    /// handlers it runs the session with, for the certificate, the client
    /// license, the clipboard and audio. `legacyCredSSP` accepts an
    /// outdated CredSSP, for the attempt the user agreed to only.
    /// `computerName` is the Mac's, or nil when it has none. `scaleFactors`
    /// are the desktop's: 100% but for a `remoteApp`, whose windows are laid
    /// out at the screen's scale from the start.
    static func sessionAttempt(
        target: RDPConnectionTarget,
        credentials: RDPCredentials?,
        timeoutSeconds: Int,
        hideCertificateWarnings: Bool,
        desktopSize: RDPDesktopSize,
        scaleFactors: RDPDisplayScaleFactors = RDPDisplayScaleFactors(backingScaleFactor: 1),
        keyboard: RDPKeyboard,
        audioPlaybackEnabled: Bool,
        legacyCredSSP: Bool,
        sharedDrives: [RDPSharedDrive],
        remoteApp: RDPRemoteApp?,
        computerName: String?
    ) -> RDPConnectionConfiguration {
        var configuration = RDPConnectionConfiguration(
            target: target,
            credentials: credentials,
            timeoutSeconds: timeoutSeconds,
            hideCertificateWarnings: hideCertificateWarnings,
            graphicsFrameCaptureLimit: nil,
            desktopSize: desktopSize,
            // Always join the clipboard channel: RDPKit's pasteboard bridge
            // keeps both directions shut while sharing is off, so turning it
            // on (or a temporary share) works without reconnecting. The
            // cost: joining sends the mandatory empty Format List, and
            // Windows empties its clipboard for it (checked on Windows 11;
            // gnome-remote-desktop keeps its own).
            clipboardEnabled: true,
            // The server's first copy can come before the bridge attaches
            // on the main thread, so nothing is fetched until it applies
            // the sharing choice; on, fetching then gets a copy that came
            // in between. A restart of the server's clipboard turns
            // fetching off again until the bridge attaches again.
            clipboardFetchesRemoteCopies: false,
            audioPlaybackEnabled: audioPlaybackEnabled,
            // RDPeek never exposes a graphics-profile picker: automatic lets
            // RDPKit negotiate the best path per host (Windows included).
            graphicsCapabilityProfile: .automatic,
            // A certificate that refuses ECDHE gets a second connection
            // within the run offering only RSA key exchange, before any
            // credential is sent; never a redirection's target.
            legacyRSAKeyExchange: .fallback,
            // Off but for the attempt Connect Anyway leads to: RDPKit
            // refuses a server answering with CredSSP below 5 before
            // sending any credential, and the ended session asks the user.
            // A redirection's target is refused either way.
            legacyCredSSP: legacyCredSSP,
            sharedDrives: sharedDrives,
            // Servers list the session, and count per-device licenses, under
            // the Mac's name; RDPKit cuts it to 15 characters.
            clientName: computerName ?? "RDPeek",
            remoteApp: remoteApp
        )
        configuration.keyboard = keyboard
        configuration.scaleFactors = scaleFactors
        // While macOS asks to allow local network access, the first
        // connection into the local network fails as unreachable.
        configuration.connectAttempts = SessionConnectRetry.attempts
        configuration.connectRetryDelay = SessionConnectRetry.delay
        return configuration
    }
}

extension RDPConnectionReport {
    /// Whether the session ended for its program's last window having
    /// closed, rather than for a reason of its own that the user should
    /// read, such as an administrator ending it.
    var endedWithItsProgram: Bool {
        guard failure == nil else {
            return false
        }
        return switch remoteTermination?.category {
        case .admin, .timeLimit, .replaced: false
        default: true
        }
    }
}

/// What the user is told of folders the remote computer did not get, once
/// per connection for each kind.
enum SessionSharedFolderNotice: String, CaseIterable {
    /// The folder is gone from this Mac, its disk is not connected, or
    /// the app has no access to it.
    case missing = "shared-drive-unavailable"
    /// The server refused the drive.
    case refused = "shared-drive-rejected"

    /// The notices RDPKit's warnings so far call for, and a folder that
    /// was not offered to the server, when the session `lacksFolder`.
    static func notices(in warnings: [RDPConnectionWarning], lacksFolder: Bool) -> [SessionSharedFolderNotice] {
        allCases.filter { notice in
            (notice == .missing && lacksFolder) || warnings.contains { $0.code == notice.rawValue }
        }
    }

    var text: String {
        switch self {
        case .missing:
            String(localized: "A shared folder was not found on this Mac")
        case .refused:
            String(localized: "The remote computer refused a shared folder")
        }
    }
}

/// Why a session connects again on its own.
enum SessionAutoRetryReason: Equatable {
    /// The server activated the session but showed no desktop in time.
    case firstFrameTimeout

    var statusDetail: String {
        switch self {
        case .firstFrameTimeout:
            String(localized: "The desktop is taking too long — reconnecting…")
        }
    }
}

/// What a session does next when a connection attempt ends without the
/// user ending it.
enum SessionAttemptOutcome: Equatable {
    /// Connect again after a short pause.
    case retry(SessionAutoRetryReason)
    /// Ask for the user name and password again, saying why.
    case promptForCredentials(message: String)
    /// Show why the session ended.
    case end(RDPSessionEndReason)

    /// After a session RDPKit ran ended, with its report, which says
    /// whether it showed the desktop. No attempt that may have been refused
    /// for its credentials is repeated: a rejected sign-in asks again. A
    /// session that activated but showed no desktop in time, which RDPKit
    /// ends with `noFramePresented`, gets one more attempt, with the same
    /// credentials, unless it `acceptedLegacyCredSSP`: the user agreed to
    /// the outdated CredSSP for that one attempt, so another would be
    /// refused.
    ///
    /// RDPKit already made the other attempts within the run, and a
    /// failure any of them ends the run with stays:
    /// - the TCP connect, tried up to `SessionConnectRetry.attempts` times
    ///   while it fails before the server answers. A redirection's
    ///   target is tried the same way, as nothing has gone to it then; the
    ///   session does not start over for a target it cannot reach, which
    ///   would sign in to the server typed in again.
    /// - one offering only RSA key exchange to a certificate that refused
    ///   ECDHE;
    /// - one without a stored client license the server's licensing
    ///   refused.
    ///
    /// Nor is a server that took the connection but sent no Connection
    /// Confirm (`noConnectionConfirm`) tried again: another service, a
    /// server at its connection limit or a firewall, which a moment does
    /// not change.
    static func after(
        _ report: RDPConnectionReport,
        host: String,
        retriedFirstFrameTimeout: Bool = false,
        acceptedLegacyCredSSP: Bool = false
    ) -> Self {
        let endReason = RDPSessionEndReason(report: report, host: host)
        guard report.showedDesktop == false, let failure = report.failure else {
            return .end(endReason)
        }
        switch failure {
        case let .credSSP(status) where RDPSessionEndReason.isWrongCredentials(status):
            return .promptForCredentials(message: RDPSessionEndReason.wrongCredentialsMessage)
        case .credentialsRequired, .negotiation(code: .hybridRequiredByServer):
            // Connecting with every sign-in field empty sends nothing, so
            // asking again is safe.
            return .promptForCredentials(message: RDPSessionEndReason.credentialsRequiredMessage)
        case .credSSPClosedAfterCredentials:
            // Some servers close the connection on a rejected sign-in
            // instead of naming the reason. A close before the credentials
            // went out, a timeout or a CredSSP protocol error is not a
            // sign-in problem.
            return .promptForCredentials(message: RDPSessionEndReason.signInNotAcceptedMessage)
        case .noFramePresented:
            return retriedFirstFrameTimeout || acceptedLegacyCredSSP ? .end(endReason) : .retry(.firstFrameTimeout)
        default:
            break
        }
        return .end(endReason)
    }
}

/// The automatic attempts a connection the user started may still make,
/// and whether its sign-in was dealt with. Each automatic retry is
/// bounded, so a session never connects again on its own forever, and
/// the password is kept at most once however often the session activates.
struct SessionAttemptBudget {
    /// The session connected again for a desktop that did not show in
    /// time, since the user started the connection. Nothing resets it
    /// sooner: a session that showed the desktop is not retried, and the
    /// next one is one the user starts.
    private(set) var retriedFirstFrameTimeout = false
    /// The attempt under way sent credentials, which its first activation
    /// decides on.
    private var isAwaitingSignIn = false
    /// The attempt under way accepts an outdated CredSSP, which the user
    /// agreed to for it alone, so it is not retried.
    private var attemptAcceptsLegacyCredSSP = false
    /// The sign-in was decided on for the connection the user started.
    private var hasDecidedSignIn = false

    /// The user started a connection: every retry is there again.
    mutating func userStarted() {
        self = SessionAttemptBudget()
    }

    /// An attempt starts, with credentials or without, and accepting an
    /// outdated CredSSP or not.
    mutating func attemptStarted(sendsCredentials: Bool, acceptsLegacyCredSSP: Bool) {
        isAwaitingSignIn = sendsCredentials
        attemptAcceptsLegacyCredSSP = acceptsLegacyCredSSP
    }

    /// What follows an attempt that ended without the user ending it, with
    /// the retries spent so far. Pass the outcome to `record` before acting
    /// on it.
    func outcome(
        after report: RDPConnectionReport,
        host: String
    ) -> SessionAttemptOutcome {
        SessionAttemptOutcome.after(
            report,
            host: host,
            retriedFirstFrameTimeout: retriedFirstFrameTimeout,
            acceptedLegacyCredSSP: attemptAcceptsLegacyCredSSP
        )
    }

    /// Spends the retry `outcome` makes, if any.
    mutating func record(_ outcome: SessionAttemptOutcome) {
        switch outcome {
        case .retry(.firstFrameTimeout):
            retriedFirstFrameTimeout = true
        case .promptForCredentials, .end:
            break
        }
    }

    /// The server activated the session. Returns true when this activation
    /// decides on the sign-in: the first of an attempt that sent
    /// credentials, once for the connection the user started. A
    /// reactivation or a server redirection activates again, and an
    /// automatic retry signs in again with the same password.
    mutating func sessionActivated() -> Bool {
        guard isAwaitingSignIn else {
            return false
        }
        isAwaitingSignIn = false
        guard hasDecidedSignIn == false else {
            return false
        }
        hasDecidedSignIn = true
        return true
    }
}
