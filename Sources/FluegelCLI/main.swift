import FluegelCore
import Foundation

struct CLI {
    let arguments: [String]

    func run() throws -> Int32 {
        guard let command = arguments.first else {
            printHelp()
            return 2
        }

        let args = Array(arguments.dropFirst())
        // After the executable, even --help belongs to the child.
        let options = command == "run" ? args.prefix(1) : args[...]
        if options.contains("--help") || options.contains("-h") {
            printHelp()
            return 0
        }

        switch command {
        case "--version":
            print(FluegelVersion.current)
            return 0
        case "status":
            guard args.isEmpty else {
                fputs("usage: fluegel status\n", stderr)
                return 2
            }
            return try status()
        case "run":
            return try runCommand(args)
        case "allow":
            return try allow(args)
        case "permissions":
            return try permissions(args)
        case "audit":
            return try audit(args)
        case "help", "--help", "-h":
            printHelp()
            return 0
        default:
            fputs("unknown command: \(command)\n", stderr)
            printHelp()
            return 2
        }
    }

    private func status() throws -> Int32 {
        let response = try send(.init(token: token(), action: .status))
        print(response.message)
        if let config = response.config {
            print("commands: \(config.commands.count)")
        }
        return response.ok ? 0 : 1
    }

    private func runCommand(_ args: [String]) throws -> Int32 {
        let splitArgs = args.first == "--" ? Array(args.dropFirst()) : args
        guard let path = splitArgs.first, path.hasPrefix("/") else {
            fputs("usage: fluegel run -- /full/path [args...]\n", stderr)
            return 2
        }
        let request = RunRequest(
            executablePath: path,
            arguments: Array(splitArgs.dropFirst()),
            cwd: FileManager.default.currentDirectoryPath
        )
        let response = try send(.init(token: token(), action: .run, run: request))
        if let result = response.result {
            print(result.stdout, terminator: "")
            fputs(result.stderr, stderr)
            return result.exitCode
        }
        fputs(response.message + "\n", stderr)
        return response.ok ? 0 : 1
    }

    private func allow(_ args: [String]) throws -> Int32 {
        guard let subcommand = args.first else {
            fputs("usage: fluegel allow list|add|remove\n", stderr)
            return 2
        }

        switch subcommand {
        case "list":
            guard args.count == 1 else {
                fputs("usage: fluegel allow list\n", stderr)
                return 2
            }
            let response = try send(.init(token: token(), action: .listWhitelist))
            for command in response.config?.commands ?? [] {
                print("\(command.enabled ? "enabled" : "disabled") \(command.executablePath) \(command.permissions.map(\.rawValue).sorted().joined(separator: ","))")
            }
            return response.ok ? 0 : 1
        case "add":
            return try addAllow(Array(args.dropFirst()))
        case "remove":
            guard args.count == 3, args[1] == "--path", args[2].hasPrefix("/") else {
                fputs("usage: fluegel allow remove --path /full/path\n", stderr)
                return 2
            }
            let response = try send(.init(token: token(), action: .removeWhitelist, executablePath: args[2]))
            print(response.message)
            return response.ok ? 0 : 1
        default:
            fputs("unknown allow command: \(subcommand)\n", stderr)
            return 2
        }
    }

    private func addAllow(_ args: [String]) throws -> Int32 {
        var path: String?
        var name: String?
        var permissions = Set<PermissionKind>()
        var options = args.makeIterator()
        let usage = "usage: fluegel allow add --path /full/path --permission reminders [--name name]\n"
        while let flag = options.next() {
            guard let value = options.next(), !value.hasPrefix("--"),
                  !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                fputs("missing value for \(flag)\n", stderr)
                return 2
            }
            switch flag {
            case "--path" where path == nil:
                path = value
            case "--name" where name == nil:
                name = value
            case "--permission":
                guard let permission = PermissionKind(rawValue: value) else {
                    fputs("expected --permission reminders\n", stderr)
                    return 2
                }
                permissions.insert(permission)
            default:
                fputs(usage, stderr)
                return 2
            }
        }
        guard let path, path.hasPrefix("/"), !permissions.isEmpty else {
            fputs(usage, stderr)
            return 2
        }
        let command = CommandEntry(
            name: name ?? URL(fileURLWithPath: path).lastPathComponent,
            executablePath: path,
            permissions: permissions
        )
        let response = try send(.init(token: token(), action: .addWhitelist, command: command))
        print(response.message)
        return response.ok ? 0 : 1
    }

    private func permissions(_ args: [String]) throws -> Int32 {
        guard args.count == 2, let permission = PermissionKind(rawValue: args[1]) else {
            fputs("usage: fluegel permissions status|request reminders\n", stderr)
            return 2
        }
        let action: BridgeAction
        switch args[0] {
        case "status":
            action = .permissionStatus
        case "request":
            action = .requestPermission
        default:
            fputs("usage: fluegel permissions status|request reminders\n", stderr)
            return 2
        }
        let response = try send(.init(token: token(), action: action, permission: permission))
        print(response.permissionStatus?.rawValue ?? response.message)
        return response.ok ? 0 : 1
    }

    private func audit(_ args: [String]) throws -> Int32 {
        guard args.first == "list" || args.first == nil else {
            fputs("usage: fluegel audit list [--limit n]\n", stderr)
            return 2
        }
        var limit = 20
        if args.count > 1 {
            guard args[1] == "--limit", args.count <= 3 else {
                fputs("usage: fluegel audit list [--limit n]\n", stderr)
                return 2
            }
            guard args.count == 3, let requested = Int(args[2]), requested > 0 else {
                fputs("limit must be positive\n", stderr)
                return 2
            }
            limit = requested
        }
        let response = try send(.init(token: token(), action: .auditList, auditLimit: limit))
        for entry in response.auditEntries ?? [] {
            print("\(entry.timestamp.formatted(date: .numeric, time: .standard)) \(entry.decision.rawValue) \(entry.executablePath) \(entry.reason)")
        }
        return response.ok ? 0 : 1
    }

    private func send(_ request: BridgeRequest) throws -> BridgeResponse {
        let timeout: TimeInterval = switch request.action {
        case .addWhitelist, .removeWhitelist, .requestPermission:
            120
        case .run:
            max(10, (request.run?.timeoutSeconds ?? 0) + 5)
        case .status, .listWhitelist, .permissionStatus, .auditList:
            10
        }
        return try BridgeClient(timeout: timeout).send(request)
    }

    private func token() throws -> String {
        try TokenStore().token()
    }

    private func printHelp() {
        print("""
        fluegel --version
        fluegel status
        fluegel run -- /full/path [args...]
        fluegel allow list
        fluegel allow add --path /full/path --permission reminders [--name name]
        fluegel allow remove --path /full/path
        fluegel permissions status reminders
        fluegel permissions request reminders
        fluegel audit list [--limit n]
        """)
    }
}

do {
    exit(try CLI(arguments: Array(CommandLine.arguments.dropFirst())).run())
} catch {
    fputs(error.localizedDescription + "\n", stderr)
    exit(1)
}
