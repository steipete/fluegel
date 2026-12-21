import FluegelCore
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var config = FluegelConfig()
    @Published private(set) var auditEntries: [AuditEntry] = []
    @Published private(set) var statusMessage = "Starting"

    let permissionManager = PermissionManager()
    private let configStore: ConfigStore
    private let auditStore: AuditLogStore
    private var bridgeServer: BridgeServer?

    init() {
        do {
            configStore = try ConfigStore()
            auditStore = try AuditLogStore()
            reload()
            startBridge(tokenStore: try TokenStore())
        } catch {
            fatalError("Failed to initialize Fluegel: \(error)")
        }
    }

    func reload() {
        do {
            config = try configStore.load()
            auditEntries = try auditStore.entries(limit: 100).reversed()
            permissionManager.refresh()
            statusMessage = "Ready"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func startBridge(tokenStore: TokenStore) {
        do {
            let token = try tokenStore.token()
            let handler = BridgeRequestHandler(
                expectedToken: token,
                configStore: configStore,
                auditStore: auditStore,
                permissionManager: permissionManager,
                onChange: { [weak self] in
                    Task { @MainActor in self?.reload() }
                }
            )
            let server = BridgeServer(handler: handler)
            try server.start()
            bridgeServer = server
            statusMessage = "Bridge listening on private socket"
        } catch {
            statusMessage = "Bridge failed: \(error.localizedDescription)"
        }
    }

    func requestReminders() {
        Task {
            _ = await permissionManager.request(.reminders)
            reload()
        }
    }

    func addCommand(name: String, path: String, permissions: Set<PermissionKind>) {
        editWhitelist(reason: "Edit Fluegel command whitelist") { store in
            try store.upsert(CommandEntry(name: name, executablePath: path, permissions: permissions))
        }
    }

    func removeCommand(path: String) {
        editWhitelist(reason: "Remove a Fluegel command whitelist entry") { store in
            try store.removeCommand(at: path)
        }
    }

    private func editWhitelist(reason: String, update: @escaping (ConfigStore) throws -> FluegelConfig) {
        Task {
            guard await LocalAuthenticator.authenticate(reason: reason) else {
                statusMessage = "Authentication canceled"
                return
            }
            do {
                _ = try update(configStore)
                reload()
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }
}
