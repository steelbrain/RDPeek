import Foundation
import RDPKit
import XCTest

@MainActor
final class DeviceListModelTests: XCTestCase {
    private struct Harness {
        let model: DeviceListModel
        let credentials: CredentialStoreRecorder
        let cache: InMemoryCredentialCache
        let defaults: UserDefaults
    }

    // MARK: - init

    func testInitSurfacesUnreadableStore() throws {
        let defaults = try makeIsolatedDefaults()
        defaults.set(Data("not json".utf8), forKey: "device-profiles.v1")

        let model = DeviceListModel(
            credentialStore: CredentialStoreRecorder(),
            credentialCache: InMemoryCredentialCache(),
            defaults: defaults
        )

        XCTAssertEqual(model.devices, [])
        XCTAssertNotNil(model.errorMessage)
        XCTAssertEqual(model.unreadableDeviceCount, 0)
        XCTAssertTrue(model.loadFailed)

        // Saving a new PC would fail, so no editor opens for one.
        model.addNewDevice()
        XCTAssertNil(model.editorState)
    }

    func testInitWithNothingStoredHasNoPCsAndNoFailure() throws {
        let harness = try makeHarness()

        XCTAssertEqual(harness.model.devices, [])
        XCTAssertFalse(harness.model.loadFailed)
        XCTAssertNil(harness.model.errorMessage)
    }

    func testInitCountsSavedPCsItCannotReadUntilNoticeIsDismissed() throws {
        let defaults = try makeIsolatedDefaults()
        let readableID = UUID()
        defaults.set(Data("""
        [{"id": "\(readableID.uuidString)", "host": "desk.example"},
         {"id": "not-a-uuid", "host": "damaged.example"},
         {"host": "no-id.example"}]
        """.utf8), forKey: "device-profiles.v1")

        let model = DeviceListModel(
            credentialStore: CredentialStoreRecorder(),
            credentialCache: InMemoryCredentialCache(),
            defaults: defaults
        )

        XCTAssertEqual(model.devices.map(\.id), [readableID])
        XCTAssertEqual(model.unreadableDeviceCount, 2)
        XCTAssertNil(model.errorMessage)
        XCTAssertFalse(model.loadFailed)

        model.dismissUnreadableDeviceNotice()

        XCTAssertEqual(model.unreadableDeviceCount, 0)
        XCTAssertEqual(
            try DeviceProfileStore(defaults: defaults).load().unreadableCount,
            2,
            "Dismissing the notice must leave the unreadable PCs stored"
        )
    }

    func testInitWithReadableStoreCountsNoUnreadablePCs() throws {
        let harness = try makeHarness(devices: [makeDevice()])

        XCTAssertEqual(harness.model.unreadableDeviceCount, 0)
    }

    // MARK: - filteredDevices

    func testFilteredDevicesMatchNameHostAndUserIgnoringCase() throws {
        let build = makeDevice(name: "Build Server", host: "ci.example", username: "alice")
        let desk = makeDevice(name: "Desk", host: "desk.corp.example", username: "bob")
        let lab = makeDevice(name: "Lab", host: "lab.example", username: "carol")
        let harness = try makeHarness(devices: [build, desk, lab])

        func matches(_ query: String) -> Set<UUID> {
            harness.model.searchText = query
            return Set(harness.model.filteredDevices.map(\.id))
        }

        XCTAssertEqual(matches(""), [build.id, desk.id, lab.id])
        XCTAssertEqual(matches("build"), [build.id], "Name")
        XCTAssertEqual(matches("CORP"), [desk.id], "Host")
        XCTAssertEqual(matches("Carol"), [lab.id], "User")
        XCTAssertEqual(matches("  lab \n"), [lab.id], "Surrounding whitespace is ignored")
        XCTAssertEqual(matches(".example"), [build.id, desk.id, lab.id])
        XCTAssertEqual(matches("nobody"), [])
    }

    func testFilteredDevicesMatchThePortTheCardShows() throws {
        var first = makeDevice(name: "First", host: "10.0.1.7", username: "jordan")
        first.port = 3390
        let second = makeDevice(name: "Second", host: "10.0.1.7", username: "jordan")
        let harness = try makeHarness(devices: [first, second])

        harness.model.searchText = "10.0.1.7:3390"
        XCTAssertEqual(harness.model.filteredDevices.map(\.id), [first.id])
        harness.model.searchText = "jordan @ 10.0"
        XCTAssertEqual(harness.model.filteredDevices.map(\.id), [first.id, second.id])
    }

    func testFilteredDevicesByRecentPutNewestFirstThenTheRestByName() throws {
        var older = makeDevice(name: "Older")
        older.lastConnectedAt = Date(timeIntervalSinceReferenceDate: 100)
        var newest = makeDevice(name: "Newest")
        newest.lastConnectedAt = Date(timeIntervalSinceReferenceDate: 300)
        let zulu = makeDevice(name: "zulu")
        let alpha = makeDevice(name: "Alpha")
        let harness = try makeHarness(devices: [zulu, older, alpha, newest])

        harness.model.sortOrder = .byRecent

        XCTAssertEqual(harness.model.filteredDevices.map(\.id), [newest.id, older.id, alpha.id, zulu.id])
    }

    // MARK: - confirmDeletion

    func testConfirmDeletionKeepsCredentialSharedWithRememberingProfile() async throws {
        let device = makeDevice(name: "Work PC", rememberPassword: true)
        let twin = makeDevice(name: "Work PC via VPN", rememberPassword: true)
        let harness = try makeHarness(devices: [device, twin])
        let account = try account(for: device)
        harness.cache.setPassword("cached", for: account)

        harness.model.confirmDeletion(of: device)
        await harness.model.pendingKeychainWork?.value

        XCTAssertEqual(harness.model.devices.map(\.id), [twin.id])
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
        XCTAssertEqual(harness.credentials.movedLegacyAccounts, [account])
        XCTAssertEqual(harness.credentials.legacyPasswordKeepers, [[twin.identity]])
        XCTAssertEqual(harness.cache.password(for: account), "cached")
        XCTAssertNil(harness.model.errorMessage)
        XCTAssertNil(harness.model.devicePendingDeletion)
    }

    func testConfirmDeletionRemovesCredentialButKeepsCacheForTwinThatDoesNotRemember() async throws {
        let device = makeDevice(name: "Work PC", rememberPassword: true)
        let twin = makeDevice(name: "Work PC via VPN")
        let harness = try makeHarness(devices: [device, twin])
        let account = try account(for: device)
        harness.cache.setPassword("cached", for: account)

        harness.model.confirmDeletion(of: device)
        await harness.model.pendingKeychainWork?.value

        XCTAssertEqual(harness.credentials.deletedAccounts, [account])
        XCTAssertEqual(harness.credentials.movedLegacyAccounts, [])
        XCTAssertEqual(harness.cache.password(for: account), "cached")
        XCTAssertNil(harness.model.errorMessage)
    }

    func testConfirmDeletionRemovesCredentialAndCacheEntryWhenUnshared() async throws {
        let device = makeDevice(name: "Work PC")
        let other = makeDevice(name: "Other PC", host: "other.example")
        let harness = try makeHarness(devices: [device, other])
        let account = try account(for: device)
        harness.credentials.passwords[account] = "secret"
        harness.cache.setPassword("cached", for: account)

        harness.model.confirmDeletion(of: device)
        await harness.model.pendingKeychainWork?.value

        XCTAssertEqual(harness.model.devices.map(\.id), [other.id])
        XCTAssertEqual(harness.credentials.deletedAccounts, [account])
        XCTAssertNil(harness.cache.password(for: account))
        XCTAssertNil(harness.model.errorMessage)
    }

    func testConfirmDeletionKeepsCredentialOfAnotherIdentityWithTheSameAccount() async throws {
        // Different identities, one keychain account, CORP\bob@host.example:3389.
        let device = makeDevice(name: "Work PC", username: "CORP\\bob", rememberPassword: true)
        let twin = makeDevice(name: "Work PC Too", username: "bob", domain: "CORP", rememberPassword: true)
        let harness = try makeHarness(devices: [device, twin])
        let account = try account(for: device)
        XCTAssertEqual(account, try self.account(for: twin))
        harness.cache.setPassword("cached", for: account)

        harness.model.confirmDeletion(of: device)
        await harness.model.pendingKeychainWork?.value

        XCTAssertEqual(harness.credentials.deletedAccounts, [])
        XCTAssertEqual(harness.cache.password(for: account), "cached")
        XCTAssertNil(harness.model.errorMessage)
    }

    func testConfirmDeletionLeavesKeychainUntouchedWhenProfileDeleteFails() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        let account = try account(for: device)
        harness.cache.setPassword("cached", for: account)
        // Corrupt the profile blob after the model loaded, so the store's
        // read-modify-write throws before anything irreversible happens.
        harness.defaults.set(Data("not json".utf8), forKey: "device-profiles.v1")

        harness.model.confirmDeletion(of: device)
        await harness.model.pendingKeychainWork?.value

        XCTAssertNotNil(harness.model.errorMessage)
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
        XCTAssertEqual(harness.cache.password(for: account), "cached")
        XCTAssertNil(harness.model.devicePendingDeletion)
    }

    func testConfirmDeletionSurfacesKeychainDeleteFailure() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        harness.credentials.deleteError = KeychainError.unexpectedStatus(-1)

        harness.model.confirmDeletion(of: device)
        await harness.model.pendingKeychainWork?.value

        XCTAssertEqual(harness.model.devices, [])
        XCTAssertEqual(harness.credentials.deletedAccounts, [try account(for: device)])
        XCTAssertNotNil(harness.model.errorMessage)
    }

    func testKeychainCallsRunOffTheMainThread() async throws {
        let device = makeDevice(host: "old.example", rememberPassword: true)
        let twin = makeDevice(name: "Twin", rememberPassword: true)
        let harness = try makeHarness(devices: [device, twin])
        var edited = device
        edited.host = "new.example"

        _ = try await harness.model.savedPassword(for: device).get()
        _ = try await harness.model.save(
            editor: DeviceEditorState(device: device, isNew: false),
            editedDevice: edited,
            password: "new",
            loadedPassword: "old",
            hadRememberedPassword: true
        )
        harness.model.confirmDeletion(of: try XCTUnwrap(harness.model.devices.first { $0.id == device.id }))
        await harness.model.pendingKeychainWork?.value
        harness.model.confirmDeletion(of: twin)
        await harness.model.pendingKeychainWork?.value

        XCTAssertEqual(harness.credentials.readAccounts.count, 1)
        XCTAssertEqual(harness.credentials.savedAccounts.count, 1)
        XCTAssertEqual(harness.credentials.deletedAccounts.count, 3, "The old account's, then each PC's")
        XCTAssertEqual(harness.credentials.mainThreadCalls, 0)
    }

    // MARK: - save(editor:editedDevice:password:loadedPassword:hadRememberedPassword:)

    func testSaveDeletesStaleCredentialWhenIdentityChanges() async throws {
        let device = makeDevice(host: "old.example", rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.host = "new.example"

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "pw",
            loadedPassword: "pw",
            hadRememberedPassword: true
        )

        XCTAssertEqual(harness.credentials.deletedAccounts, [try account(for: device)])
        XCTAssertEqual(harness.credentials.savedAccounts, [try account(for: edited)])
    }

    func testSaveKeepsOldCredentialWhenSavingTheNewOneFails() async throws {
        let device = makeDevice(host: "old.example", rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let oldAccount = try account(for: device)
        harness.credentials.passwords[oldAccount] = "pw"
        harness.credentials.saveError = KeychainError.unexpectedStatus(-1)
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.host = "new.example"

        await assertSaveThrows(
            try await harness.model.save(
                editor: editor,
                editedDevice: edited,
                password: "pw",
                loadedPassword: "pw",
                hadRememberedPassword: true
            )
        )

        XCTAssertEqual(harness.credentials.deletedAccounts, [])
        XCTAssertEqual(harness.credentials.passwords[oldAccount], "pw")
        XCTAssertEqual(try DeviceProfileStore(defaults: harness.defaults).devices().first?.host, "old.example")
    }

    func testSaveKeepsStaleCredentialSharedWithRememberingDevice() async throws {
        let device = makeDevice(host: "shared.example", rememberPassword: true)
        let twin = makeDevice(name: "Twin", host: "shared.example", rememberPassword: true)
        let harness = try makeHarness(devices: [device, twin])
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.host = "new.example"

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "pw",
            loadedPassword: "pw",
            hadRememberedPassword: true
        )

        XCTAssertEqual(harness.credentials.deletedAccounts, [])
        XCTAssertEqual(harness.credentials.savedAccounts, [try account(for: edited)])
    }

    func testSaveDeletesStaleCredentialWhenTwinDoesNotRemember() async throws {
        let device = makeDevice(host: "shared.example", rememberPassword: true)
        let twin = makeDevice(name: "Twin", host: "shared.example")
        let harness = try makeHarness(devices: [device, twin])
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.host = "new.example"

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "pw",
            loadedPassword: "pw",
            hadRememberedPassword: true
        )

        XCTAssertEqual(harness.credentials.deletedAccounts, [try account(for: device)])
    }

    func testSaveWithUnchangedIdentitySavesATypedPasswordAndDeletesNothing() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.name = "Renamed"

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "pw",
            loadedPassword: "old",
            hadRememberedPassword: true
        )

        let account = try account(for: device)
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
        XCTAssertEqual(harness.credentials.savedAccounts, [account])
        XCTAssertEqual(harness.credentials.passwords[account], "pw")
        XCTAssertEqual(harness.cache.password(for: account), "pw")
    }

    func testSaveDeletesCredentialWhenRememberTurnedOff() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.rememberPassword = false

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "",
            loadedPassword: "pw",
            hadRememberedPassword: true
        )

        XCTAssertEqual(harness.credentials.deletedAccounts, [try account(for: device)])
        XCTAssertEqual(harness.credentials.savedAccounts, [])
    }

    func testSaveWithAnotherAccountAndRememberOffDeletesOnlyTheOldAccountsCredential() async throws {
        let device = makeDevice(username: "alice", rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        var edited = device
        edited.username = "bob"
        edited.rememberPassword = false
        let bobsAccount = try account(for: edited)
        harness.credentials.passwords[bobsAccount] = "bobs"

        _ = try await harness.model.save(
            editor: DeviceEditorState(device: device, isNew: false),
            editedDevice: edited,
            password: "",
            loadedPassword: "alices",
            hadRememberedPassword: true
        )

        XCTAssertEqual(harness.credentials.deletedAccounts, [try account(for: device)])
        XCTAssertEqual(harness.credentials.passwords[bobsAccount], "bobs")
    }

    func testSaveDeletesCredentialWhenRememberTurnedOffAfterAFailedRead() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.rememberPassword = false

        // The editor could not read the item, so it loaded no password but
        // counts the item as there.
        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "",
            loadedPassword: nil,
            hadRememberedPassword: true
        )

        XCTAssertEqual(harness.credentials.deletedAccounts, [try account(for: device)])
    }

    func testSaveKeepsCredentialWhenRememberTurnedOffButTwinRemembers() async throws {
        let device = makeDevice(rememberPassword: true)
        let twin = makeDevice(name: "Twin", rememberPassword: true)
        let harness = try makeHarness(devices: [device, twin])
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.rememberPassword = false

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "",
            loadedPassword: "pw",
            hadRememberedPassword: true
        )

        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    func testSaveKeepsCredentialWhenRememberTurnedOffButSameAccountRemembers() async throws {
        let device = makeDevice(username: "CORP\\bob", rememberPassword: true)
        let twin = makeDevice(name: "Twin", username: "bob", domain: "CORP", rememberPassword: true)
        let harness = try makeHarness(devices: [device, twin])
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.rememberPassword = false

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "",
            loadedPassword: "pw",
            hadRememberedPassword: true
        )

        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    func testSaveKeepsCredentialWhenIdentityChangesButAccountDoesNot() async throws {
        let device = makeDevice(username: "CORP\\bob", rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let account = try account(for: device)
        harness.credentials.passwords[account] = "pw"
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.username = "bob"
        edited.domain = "CORP"

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "pw",
            loadedPassword: "pw",
            hadRememberedPassword: true
        )

        XCTAssertEqual(harness.credentials.deletedAccounts, [])
        XCTAssertEqual(harness.credentials.savedAccounts, [], "The account keeps the password it has")
        XCTAssertEqual(harness.credentials.passwords[account], "pw")
    }

    func testSaveKeepsANewerPasswordOverTheOneTheEditorLoaded() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        // After the sheet loaded "loaded", a session's sign-in saved a
        // newer password for the same account.
        let account = try account(for: device)
        harness.credentials.passwords[account] = "from-session"
        harness.cache.setPassword("from-session", for: account)
        var edited = device
        edited.name = "Renamed"

        let saved = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "loaded",
            loadedPassword: "loaded",
            hadRememberedPassword: true
        )

        XCTAssertTrue(saved.rememberPassword)
        XCTAssertEqual(saved.name, "Renamed")
        XCTAssertEqual(harness.credentials.savedAccounts, [])
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
        XCTAssertEqual(harness.credentials.passwords[account], "from-session")
        XCTAssertEqual(harness.cache.password(for: account), "from-session")
    }

    func testSaveCachesTypedPasswordWhenNotRemembered() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: device,
            password: "typed",
            loadedPassword: nil,
            hadRememberedPassword: false
        )

        XCTAssertEqual(harness.cache.password(for: try account(for: device)), "typed")
        XCTAssertEqual(harness.credentials.savedAccounts, [])
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    func testSaveWithRememberReplacesCachedPassword() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        let account = try account(for: device)
        harness.cache.setPassword("stale", for: account)
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.rememberPassword = true

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "new",
            loadedPassword: nil,
            hadRememberedPassword: false
        )

        XCTAssertEqual(harness.credentials.passwords[account], "new")
        XCTAssertEqual(harness.cache.password(for: account), "new")
    }

    func testSaveReportsATypedPasswordAfterSavingThePC() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        var reported: [(identity: RDPConnectionIdentity, isSaved: Bool)] = []
        harness.model.onPasswordSaved = { [defaults = harness.defaults] identity in
            let saved = try? DeviceProfileStore(defaults: defaults).devices().first
            reported.append((identity, saved?.name == "Renamed"))
        }
        var edited = device
        edited.name = "Renamed"
        edited.username = "bob"

        _ = try await harness.model.save(
            editor: DeviceEditorState(device: device, isNew: false),
            editedDevice: edited,
            password: "typed",
            loadedPassword: "loaded",
            hadRememberedPassword: true
        )

        XCTAssertEqual(reported.map(\.identity), [edited.identity])
        XCTAssertEqual(reported.map(\.isSaved), [true])
    }

    func testSaveReportsNoPasswordForOneLeftAsLoaded() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        var reported: [RDPConnectionIdentity] = []
        harness.model.onPasswordSaved = { reported.append($0) }
        var edited = device
        edited.name = "Renamed"

        _ = try await harness.model.save(
            editor: DeviceEditorState(device: device, isNew: false),
            editedDevice: edited,
            password: "loaded",
            loadedPassword: "loaded",
            hadRememberedPassword: true
        )

        XCTAssertEqual(reported, [])
    }

    func testSaveKeepsStoreLastConnectedAtOverEditorSnapshot() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        // A session connected after the editor sheet opened on its snapshot.
        let connectedAt = Date(timeIntervalSinceReferenceDate: 1_000_000)
        try DeviceProfileStore(defaults: harness.defaults).touchLastConnected(id: device.id, at: connectedAt)
        let editor = DeviceEditorState(device: device, isNew: false)
        var edited = device
        edited.name = "Renamed"

        let saved = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "",
            loadedPassword: nil,
            hadRememberedPassword: false
        )

        XCTAssertEqual(saved.lastConnectedAt, connectedAt)
        XCTAssertEqual(harness.model.devices.first?.lastConnectedAt, connectedAt)
    }

    func testSaveOfARemoteAppWithoutAProgramChangesNothing() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        var edited = device
        edited.name = "Renamed"
        edited.remoteApp.isEnabled = true

        await assertSaveThrows(
            try await harness.model.save(
                editor: DeviceEditorState(device: device, isNew: false),
                editedDevice: edited,
                password: "pw",
                loadedPassword: nil,
                hadRememberedPassword: false
            )
        )
        XCTAssertEqual(harness.model.devices, [device])
        XCTAssertEqual(harness.credentials.savedAccounts, [])
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    func testSaveRequiresUsernameAndPasswordToRemember() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        var missingUsername = device
        missingUsername.username = ""
        var notRemembering = device
        notRemembering.rememberPassword = false
        var otherAccount = device
        otherAccount.username = "bob"

        await assertSaveThrows(
            try await harness.model.save(
                editor: editor,
                editedDevice: missingUsername,
                password: "pw",
                loadedPassword: nil,
                hadRememberedPassword: false
            )
        )
        // Remember turned on, or kept on for another account.
        await assertSaveThrows(
            try await harness.model.save(
                editor: DeviceEditorState(device: notRemembering, isNew: false),
                editedDevice: device,
                password: "",
                loadedPassword: nil,
                hadRememberedPassword: false
            )
        )
        await assertSaveThrows(
            try await harness.model.save(
                editor: editor,
                editedDevice: otherAccount,
                password: "",
                loadedPassword: nil,
                hadRememberedPassword: true
            )
        )
        XCTAssertEqual(harness.credentials.savedAccounts, [])
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    func testSaveAfterAFailedReadKeepsTheSavedPassword() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let account = try account(for: device)
        harness.credentials.passwords[account] = "secret"
        var edited = device
        edited.name = "Renamed"

        // The editor could not read the item, so it loaded no password but
        // counts the item as there.
        let saved = try await harness.model.save(
            editor: DeviceEditorState(device: device, isNew: false),
            editedDevice: edited,
            password: "",
            loadedPassword: nil,
            hadRememberedPassword: true
        )

        XCTAssertEqual(saved.name, "Renamed")
        XCTAssertTrue(saved.rememberPassword)
        XCTAssertEqual(harness.credentials.passwords[account], "secret")
        XCTAssertEqual(harness.credentials.savedAccounts, [])
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    func testSaveKeepsRememberThatASessionTurnedOnWhileEditing() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        // After the sheet opened, a session's sign-in saved the password.
        let account = try account(for: device)
        harness.credentials.passwords[account] = "from-session"
        harness.model.recordCredentialPersistence(deviceID: device.id, identity: device.identity, remembered: true)
        var edited = device
        edited.name = "Renamed"

        let saved = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "",
            loadedPassword: nil,
            hadRememberedPassword: false
        )

        XCTAssertTrue(saved.rememberPassword)
        XCTAssertEqual(saved.name, "Renamed")
        XCTAssertEqual(try DeviceProfileStore(defaults: harness.defaults).devices().first?.rememberPassword, true)
        XCTAssertEqual(harness.credentials.savedAccounts, [])
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
        XCTAssertEqual(harness.credentials.passwords[account], "from-session")
    }

    func testSaveKeepsAPasswordTypedAfterASessionTurnedRememberOn() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        // After the sheet opened, a session's sign-in saved the password.
        let account = try account(for: device)
        harness.credentials.passwords[account] = "from-session"
        harness.model.recordCredentialPersistence(deviceID: device.id, identity: device.identity, remembered: true)

        let saved = try await harness.model.save(
            editor: editor,
            editedDevice: device,
            password: "typed",
            loadedPassword: nil,
            hadRememberedPassword: false
        )

        XCTAssertTrue(saved.rememberPassword)
        XCTAssertEqual(harness.credentials.passwords[account], "typed")
        XCTAssertEqual(harness.cache.password(for: account), "typed")
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    func testSaveKeepsRememberThatASessionTurnedOffWhileEditing() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        // After the sheet loaded the saved password, a session's sign-in
        // deleted it.
        harness.model.recordCredentialPersistence(deviceID: device.id, identity: device.identity, remembered: false)
        let account = try account(for: device)
        harness.cache.setPassword("new", for: account)
        var edited = device
        edited.name = "Renamed"

        let saved = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "old",
            loadedPassword: "old",
            hadRememberedPassword: true
        )

        XCTAssertFalse(saved.rememberPassword)
        XCTAssertEqual(harness.cache.password(for: account), "new", "The session's password is newer than the sheet's")
        XCTAssertEqual(try DeviceProfileStore(defaults: harness.defaults).devices().first?.rememberPassword, false)
        XCTAssertEqual(harness.credentials.savedAccounts, [])
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    func testSaveKeepsAPasswordTypedAfterASessionTurnedRememberOffForThisRun() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        var reported: [RDPConnectionIdentity] = []
        harness.model.onPasswordSaved = { reported.append($0) }
        // After the sheet loaded the saved password, a session's sign-in
        // deleted it.
        harness.model.recordCredentialPersistence(deviceID: device.id, identity: device.identity, remembered: false)
        let account = try account(for: device)
        harness.cache.setPassword("from-session", for: account)

        let saved = try await harness.model.save(
            editor: editor,
            editedDevice: device,
            password: "typed",
            loadedPassword: "old",
            hadRememberedPassword: true
        )

        XCTAssertFalse(saved.rememberPassword)
        XCTAssertEqual(harness.cache.password(for: account), "typed")
        XCTAssertEqual(reported, [device.identity])
        XCTAssertEqual(harness.credentials.savedAccounts, [], "The PC no longer remembers its password")
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    func testSaveKeepsEditorRememberWhenIdentityChangedToo() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        harness.model.recordCredentialPersistence(deviceID: device.id, identity: device.identity, remembered: true)
        var edited = device
        edited.host = "new.example"

        let saved = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "",
            loadedPassword: nil,
            hadRememberedPassword: false
        )

        XCTAssertFalse(saved.rememberPassword)
        XCTAssertEqual(try DeviceProfileStore(defaults: harness.defaults).devices().first?.rememberPassword, false)
    }

    func testSaveKeepsRememberToggledInEditorOverSessionChange() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        let account = try account(for: device)
        harness.credentials.passwords[account] = "from-session"
        harness.model.recordCredentialPersistence(deviceID: device.id, identity: device.identity, remembered: true)
        var edited = device
        edited.rememberPassword = true

        _ = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "typed",
            loadedPassword: nil,
            hadRememberedPassword: false
        )

        XCTAssertEqual(harness.credentials.savedAccounts, [account])
        XCTAssertEqual(harness.credentials.passwords[account], "typed")
    }

    // MARK: - recordCredentialPersistence

    func testRecordCredentialPersistenceFlipsAndPersistsFlagOnIdentityMatch() throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])

        harness.model.recordCredentialPersistence(
            deviceID: device.id,
            identity: device.identity,
            remembered: true
        )

        XCTAssertEqual(harness.model.devices.first?.rememberPassword, true)
        let persisted = try DeviceProfileStore(defaults: harness.defaults).devices()
        XCTAssertEqual(persisted.first?.rememberPassword, true)
    }

    func testRecordCredentialPersistenceMatchesTheKeychainAccount() throws {
        let device = makeDevice(username: "bob", domain: "CORP")
        let harness = try makeHarness(devices: [device])

        harness.model.recordCredentialPersistence(
            deviceID: device.id,
            identity: RDPConnectionIdentity(host: device.host, port: device.port, username: "CORP\\bob"),
            remembered: true
        )

        XCTAssertEqual(harness.model.devices.first?.rememberPassword, true)
    }

    func testRecordCredentialPersistenceGivesAPCWithNoUserNameTheAccount() throws {
        let device = makeDevice(username: "", rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let signIn = RDPConnectionIdentity(host: device.host, username: "bob")

        harness.model.recordCredentialPersistence(deviceID: device.id, identity: signIn, remembered: false)

        let saved = try XCTUnwrap(DeviceProfileStore(defaults: harness.defaults).devices().first)
        XCTAssertEqual(saved.username, "bob")
        XCTAssertEqual(saved.domain, "")
        XCTAssertFalse(saved.rememberPassword)
    }

    func testRecordCredentialPersistenceIgnoresIdentityMismatch() throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        let otherIdentity = RDPConnectionIdentity(
            host: device.host,
            port: device.port,
            username: "someone-else",
            domain: device.domain
        )

        harness.model.recordCredentialPersistence(
            deviceID: device.id,
            identity: otherIdentity,
            remembered: true
        )

        XCTAssertEqual(harness.model.devices.first?.rememberPassword, false)
        let persisted = try DeviceProfileStore(defaults: harness.defaults).devices()
        XCTAssertEqual(persisted.first?.rememberPassword, false)
    }

    func testRecordCredentialPersistenceIgnoresUnknownDeviceAndEqualFlag() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        let persistedBefore = try DeviceProfileStore(defaults: harness.defaults).devices()

        harness.model.recordCredentialPersistence(
            deviceID: UUID(),
            identity: device.identity,
            remembered: false
        )
        // Same value as the profile already has: must not rewrite the store.
        harness.model.recordCredentialPersistence(
            deviceID: device.id,
            identity: device.identity,
            remembered: false
        )
        await harness.model.pendingKeychainWork?.value

        XCTAssertNil(harness.model.errorMessage)
        XCTAssertEqual(try DeviceProfileStore(defaults: harness.defaults).devices(), persistedBefore)
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    /// A session's keychain save that lands after its PC was deleted
    /// brings the password back; it goes again, unless another PC
    /// remembers it.
    func testPasswordSavedForADeletedPCIsDeletedAgain() async throws {
        let device = makeDevice(rememberPassword: true)
        let other = makeDevice(name: "Other PC", host: "other.example", rememberPassword: true)
        let harness = try makeHarness(devices: [device, other])
        let account = try account(for: device)
        harness.model.confirmDeletion(of: device)
        await harness.model.pendingKeychainWork?.value
        harness.credentials.passwords[account] = "from-session"

        harness.model.recordCredentialPersistence(deviceID: device.id, identity: device.identity, remembered: true)
        await harness.model.pendingKeychainWork?.value

        XCTAssertNil(harness.credentials.passwords[account])
        XCTAssertEqual(harness.credentials.deletedAccounts, [account, account])
        XCTAssertEqual(try DeviceProfileStore(defaults: harness.defaults).devices().map(\.id), [other.id])
        XCTAssertNil(harness.model.errorMessage)
    }

    func testPasswordSavedForADeletedPCStaysWhileAnotherPCRemembersIt() async throws {
        let device = makeDevice(rememberPassword: true)
        let twin = makeDevice(name: "Twin", rememberPassword: true)
        let harness = try makeHarness(devices: [device, twin])
        let account = try account(for: device)
        harness.model.confirmDeletion(of: device)
        await harness.model.pendingKeychainWork?.value
        harness.credentials.passwords[account] = "from-session"

        harness.model.recordCredentialPersistence(deviceID: device.id, identity: device.identity, remembered: true)
        await harness.model.pendingKeychainWork?.value

        XCTAssertEqual(harness.credentials.passwords[account], "from-session")
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    /// A session's save lands for a deleted PC while the editor saves a new
    /// PC that remembers the same sign-in: the new PC's password stays.
    func testPasswordSavedForADeletedPCStaysWhenAPCBeingSavedRemembersIt() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let account = try account(for: device)
        harness.model.confirmDeletion(of: device)
        await harness.model.pendingKeychainWork?.value
        let newPC = makeDevice(name: "New PC", rememberPassword: true)
        var blank = newPC
        blank.username = ""
        blank.rememberPassword = false
        // The new PC's password is in the Keychain; its save has not
        // returned yet.
        let saveLanded = expectation(description: "The new PC's password is saved")
        let finishSave = DispatchSemaphore(value: 0)
        harness.credentials.afterSave = {
            saveLanded.fulfill()
            finishSave.wait()
        }
        let saving = Task {
            try await harness.model.save(
                editor: DeviceEditorState(device: blank, isNew: true),
                editedDevice: newPC,
                password: "typed",
                loadedPassword: nil,
                hadRememberedPassword: false
            )
        }
        await fulfillment(of: [saveLanded], timeout: 5)

        harness.model.recordCredentialPersistence(deviceID: device.id, identity: device.identity, remembered: true)
        finishSave.signal()
        _ = try await saving.value
        await harness.model.pendingKeychainWork?.value

        XCTAssertEqual(harness.credentials.passwords[account], "typed")
        XCTAssertEqual(harness.credentials.deletedAccounts, [account], "Only the deleted PC's own deletion")
        XCTAssertEqual(try DeviceProfileStore(defaults: harness.defaults).devices().map(\.id), [newPC.id])
        XCTAssertNil(harness.model.errorMessage)
    }

    // MARK: - recordAcceptedSignIn

    func testAcceptedSignInGivesAPCWithNoUserNameItsAccount() throws {
        let device = makeDevice(username: "")
        let harness = try makeHarness(devices: [device])
        let signIn = RDPConnectionIdentity(host: "HOST.example", port: device.port, username: "bob", domain: "CORP")

        harness.model.recordAcceptedSignIn(deviceID: device.id, identity: signIn)

        let saved = try XCTUnwrap(DeviceProfileStore(defaults: harness.defaults).devices().first)
        XCTAssertEqual(saved.username, "bob")
        XCTAssertEqual(saved.domain, "CORP")
        XCTAssertEqual(saved.host, "host.example")
        XCTAssertFalse(saved.rememberPassword)
        XCTAssertEqual(harness.model.devices, [saved])
    }

    func testAcceptedSignInLeavesOtherPCsAlone() throws {
        let named = makeDevice(name: "Named", username: "alice")
        let hostOnly = makeDevice(name: "Host Only", username: "")
        let harness = try makeHarness(devices: [named, hostOnly])
        let persistedBefore = try DeviceProfileStore(defaults: harness.defaults).devices()

        let signIns = [
            (named.id, RDPConnectionIdentity(host: named.host, username: "bob")),
            (hostOnly.id, RDPConnectionIdentity(host: "other.example", username: "bob")),
            (hostOnly.id, RDPConnectionIdentity(host: hostOnly.host, port: 3390, username: "bob")),
            (hostOnly.id, RDPConnectionIdentity(host: hostOnly.host, domain: "CORP")),
            (UUID(), RDPConnectionIdentity(host: hostOnly.host, username: "bob")),
        ]
        for (deviceID, identity) in signIns {
            harness.model.recordAcceptedSignIn(deviceID: deviceID, identity: identity)
        }

        XCTAssertEqual(try DeviceProfileStore(defaults: harness.defaults).devices(), persistedBefore)
        XCTAssertNil(harness.model.errorMessage)
    }

    /// The session reports the sign-in and the keychain save separately,
    /// in either order.
    func testRememberedSignInOnAPCWithNoUserNameKeepsTheAccountAndRemember() throws {
        let signIn = RDPConnectionIdentity(host: "host.example", username: "bob", domain: "CORP")
        for signInFirst in [true, false] {
            let device = makeDevice(username: "")
            let harness = try makeHarness(devices: [device])

            if signInFirst {
                harness.model.recordAcceptedSignIn(deviceID: device.id, identity: signIn)
            }
            harness.model.recordCredentialPersistence(deviceID: device.id, identity: signIn, remembered: true)
            if signInFirst == false {
                harness.model.recordAcceptedSignIn(deviceID: device.id, identity: signIn)
            }

            let saved = try XCTUnwrap(DeviceProfileStore(defaults: harness.defaults).devices().first)
            XCTAssertTrue(saved.identity.hasSameConnectionIdentity(as: signIn), "Sign-in first: \(signInFirst)")
            XCTAssertEqual(saved.domain, "CORP", "Sign-in first: \(signInFirst)")
            XCTAssertTrue(saved.rememberPassword, "Sign-in first: \(signInFirst)")
        }
    }

    func testSaveKeepsAnAccountASessionGaveThePCWhileEditing() async throws {
        let device = makeDevice(username: "")
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        // After the sheet opened, a session signed in as bob and saved the
        // password.
        let signIn = RDPConnectionIdentity(host: device.host, username: "bob", domain: "CORP")
        harness.model.recordCredentialPersistence(deviceID: device.id, identity: signIn, remembered: true)
        var edited = device
        edited.name = "Renamed"

        let saved = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "",
            loadedPassword: nil,
            hadRememberedPassword: false
        )

        XCTAssertEqual(saved.name, "Renamed")
        XCTAssertEqual(saved.username, "bob")
        XCTAssertEqual(saved.domain, "CORP")
        XCTAssertTrue(saved.rememberPassword)
        XCTAssertEqual(try DeviceProfileStore(defaults: harness.defaults).devices(), [saved])
        XCTAssertEqual(harness.credentials.savedAccounts, [])
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    func testSaveKeepsRememberASessionGaveThePCWhenItsAccountIsTyped() async throws {
        let device = makeDevice(username: "")
        let harness = try makeHarness(devices: [device])
        let editor = DeviceEditorState(device: device, isNew: false)
        // After the sheet opened, a session signed in as bob and saved the
        // password.
        let signIn = RDPConnectionIdentity(host: device.host, username: "bob")
        let account = try XCTUnwrap(signIn.credentialAccountName)
        harness.credentials.passwords[account] = "from-session"
        harness.model.recordCredentialPersistence(deviceID: device.id, identity: signIn, remembered: true)
        var edited = device
        edited.username = "bob"

        let saved = try await harness.model.save(
            editor: editor,
            editedDevice: edited,
            password: "",
            loadedPassword: nil,
            hadRememberedPassword: false
        )

        XCTAssertEqual(saved.username, "bob")
        XCTAssertTrue(saved.rememberPassword)
        XCTAssertEqual(try DeviceProfileStore(defaults: harness.defaults).devices(), [saved])
        XCTAssertEqual(harness.credentials.passwords[account], "from-session")
        XCTAssertEqual(harness.credentials.savedAccounts, [])
        XCTAssertEqual(harness.credentials.deletedAccounts, [])
    }

    // MARK: - addNewDevice

    func testAddNewDeviceKeepsAnEditorThatIsAlreadyOpen() throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        harness.model.edit(device)

        harness.model.addNewDevice()

        XCTAssertEqual(harness.model.editorState?.id, device.id)
        XCTAssertEqual(harness.model.editorState?.isNew, false)
    }

    // MARK: - edit

    func testEditOpensEditorWithoutReadingCredentialStore() throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])

        harness.model.edit(device)

        XCTAssertEqual(harness.model.editorState?.device, device)
        XCTAssertEqual(harness.credentials.readAccounts, [])
    }

    func testSavedPasswordReadsCredentialStoreWhenPasswordIsRemembered() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let account = try account(for: device)
        harness.credentials.passwords[account] = "secret"

        let password = try await harness.model.savedPassword(for: device).get()

        XCTAssertEqual(password, "secret")
        XCTAssertEqual(harness.credentials.readAccounts, [account])
    }

    func testSavedPasswordSkipsCredentialStoreWhenPasswordIsNotRemembered() async throws {
        let device = makeDevice()
        let harness = try makeHarness(devices: [device])
        harness.credentials.passwords[try account(for: device)] = "secret"

        let password = try await harness.model.savedPassword(for: device).get()

        XCTAssertNil(password)
        XCTAssertEqual(harness.credentials.readAccounts, [])
    }

    func testSavedPasswordReportsReadFailure() async throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        harness.credentials.readError = KeychainError.unexpectedStatus(-1)

        let result = await harness.model.savedPassword(for: device)

        XCTAssertThrowsError(try result.get())
    }

    // MARK: - connect

    func testConnectLeavesPasswordResolutionToTheSession() throws {
        let device = makeDevice(rememberPassword: true)
        let harness = try makeHarness(devices: [device])
        let opener = RemoteSessionOpenerRecorder()
        // A cached password must not override the keychain one the session
        // reads for a profile that remembers its password.
        harness.cache.setPassword("cached", for: try account(for: device))

        harness.model.connect(device, using: opener)

        XCTAssertEqual(opener.drafts.map(\.password), [""])
        XCTAssertEqual(opener.drafts.map(\.rememberPassword), [true])
        XCTAssertEqual(harness.credentials.readAccounts, [])
    }

    // MARK: - duplicate

    func testDuplicateKeepsRememberPassword() throws {
        var device = makeDevice(rememberPassword: true)
        device.lastConnectedAt = Date(timeIntervalSinceReferenceDate: 1_000_000)
        let harness = try makeHarness(devices: [device])

        harness.model.duplicate(device)

        let copy = try XCTUnwrap(harness.model.devices.first { $0.id != device.id })
        XCTAssertEqual(copy.name, "Test PC Copy")
        XCTAssertTrue(copy.rememberPassword)
        XCTAssertTrue(copy.identity.hasSameConnectionIdentity(as: device.identity))
        XCTAssertNil(copy.lastConnectedAt)
    }

    // MARK: - Helpers

    /// Fails unless `save` throws.
    private func assertSaveThrows(
        _ save: @autoclosure () async throws -> DeviceProfile,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        do {
            _ = try await save()
            XCTFail("Saving did not throw", file: file, line: line)
        } catch {}
    }

    private func makeHarness(devices: [DeviceProfile] = []) throws -> Harness {
        let defaults = try makeIsolatedDefaults()
        let profileStore = DeviceProfileStore(defaults: defaults)
        for device in devices {
            try profileStore.save(device)
        }
        let credentials = CredentialStoreRecorder()
        let cache = InMemoryCredentialCache()
        let model = DeviceListModel(credentialStore: credentials, credentialCache: cache, defaults: defaults)
        return Harness(model: model, credentials: credentials, cache: cache, defaults: defaults)
    }

    private func makeDevice(
        name: String = "Test PC",
        host: String = "host.example",
        port: UInt16 = 3389,
        username: String = "user",
        domain: String = "",
        rememberPassword: Bool = false
    ) -> DeviceProfile {
        DeviceProfile(
            id: UUID(),
            name: name,
            host: host,
            port: port,
            username: username,
            domain: domain,
            hideCertificateWarnings: false,
            timeoutSeconds: 10,
            clipboardSharingEnabled: true,
            audioPlaybackEnabled: false,
            rememberPassword: rememberPassword,
            accentHue: 0.5,
            createdAt: Date(timeIntervalSinceReferenceDate: 0),
            updatedAt: Date(timeIntervalSinceReferenceDate: 0),
            lastConnectedAt: nil
        )
    }

    private func account(for device: DeviceProfile) throws -> String {
        try XCTUnwrap(KeychainCredentialKey(identity: device.identity)).account
    }
}

/// Recording fake for the keychain seam: tests must never touch the real
/// Keychain, so credential traffic lands in plain dictionaries instead.
/// Unchecked Sendable: a test awaits each call, so no two tasks touch it
/// at once.
private final class CredentialStoreRecorder: CredentialStoring, @unchecked Sendable {
    var passwords: [String: String] = [:]
    var readError: Error?
    var saveError: Error?
    var deleteError: Error?
    /// Runs on the keychain thread once a save has written, before it
    /// returns.
    var afterSave: (@Sendable () -> Void)?

    private(set) var readAccounts: [String] = []
    private(set) var savedAccounts: [String] = []
    private(set) var deletedAccounts: [String] = []
    private(set) var movedLegacyAccounts: [String] = []
    private(set) var legacyPasswordKeepers: [[RDPConnectionIdentity]] = []
    /// How many calls ran on the main thread, which a keychain prompt would
    /// block.
    private(set) var mainThreadCalls = 0

    func password(for key: KeychainCredentialKey) throws -> String? {
        countMainThreadCall()
        readAccounts.append(key.account)
        if let readError {
            throw readError
        }
        return passwords[key.account]
    }

    func savePassword(_ password: String, for key: KeychainCredentialKey) throws {
        countMainThreadCall()
        savedAccounts.append(key.account)
        if let saveError {
            throw saveError
        }
        passwords[key.account] = password
        afterSave?()
    }

    func deletePassword(for key: KeychainCredentialKey) throws {
        countMainThreadCall()
        deletedAccounts.append(key.account)
        if let deleteError {
            throw deleteError
        }
        passwords.removeValue(forKey: key.account)
    }

    func moveLegacyPasswords(for key: KeychainCredentialKey, keptBy others: [RDPConnectionIdentity]) {
        countMainThreadCall()
        movedLegacyAccounts.append(key.account)
        legacyPasswordKeepers.append(others)
    }

    private func countMainThreadCall() {
        if Thread.isMainThread {
            mainThreadCalls += 1
        }
    }
}

@MainActor
private final class RemoteSessionOpenerRecorder: RemoteSessionOpening {
    private(set) var drafts: [RDPConnectionDraft] = []

    func openRemoteSession(_ draft: RDPConnectionDraft) {
        drafts.append(draft)
    }
}
