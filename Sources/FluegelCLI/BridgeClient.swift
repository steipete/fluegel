import Darwin
import FluegelCore
import Foundation

enum BridgeClientError: LocalizedError {
    case connectionFailed
    case emptyResponse
    case timeout

    var errorDescription: String? {
        switch self {
        case .connectionFailed:
            "Fluegel app is not reachable. Start Fluegel.app in the GUI session."
        case .emptyResponse:
            "Fluegel app returned an empty response"
        case .timeout:
            "Fluegel app did not respond"
        }
    }
}

final class BridgeClient {
    private let encoder = JSONEncoder.fluegelJSONLines
    private let decoder = JSONDecoder.fluegelDefault
    private let timeout: TimeInterval

    init(timeout: TimeInterval = 10) {
        self.timeout = timeout
    }

    func send(_ request: BridgeRequest) throws -> BridgeResponse {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else {
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
        defer { close(descriptor) }
        try UnixSocket.disableSIGPIPE(descriptor)
        try configureTimeout(descriptor)
        do {
            try UnixSocket.withAddress(FluegelPaths.bridgeSocketFile().path) {
                Darwin.connect(descriptor, $0, $1)
            }
        } catch let error as POSIXError where error.code == .ENOENT || error.code == .ECONNREFUSED {
            throw BridgeClientError.connectionFailed
        }

        let requestData = try encoder.encode(request) + Data([0x0a])
        do {
            try UnixSocket.writeAll(requestData, to: descriptor)
        } catch let error as POSIXError where error.code == .EAGAIN {
            throw BridgeClientError.timeout
        }
        let responseData = try readResponse(from: descriptor)
        guard !responseData.isEmpty else {
            throw BridgeClientError.emptyResponse
        }
        return try decoder.decode(BridgeResponse.self, from: responseData)
    }

    private func configureTimeout(_ descriptor: Int32) throws {
        let seconds = Int(timeout)
        var microseconds = Int((timeout - Double(seconds)) * 1_000_000)
        if microseconds < 0 {
            microseconds = 0
        }
        var value = timeval(tv_sec: seconds, tv_usec: Int32(microseconds))
        for option in [SO_RCVTIMEO, SO_SNDTIMEO] {
            guard setsockopt(descriptor, SOL_SOCKET, option, &value, socklen_t(MemoryLayout<timeval>.size)) == 0 else {
                throw POSIXError(.init(rawValue: errno) ?? .EIO)
            }
        }
    }

    private func readResponse(from descriptor: Int32) throws -> Data {
        var response = Data()
        var buffer = [UInt8](repeating: 0, count: 8_192)
        while true {
            let count = read(descriptor, &buffer, buffer.count)
            if count > 0 {
                response.append(buffer, count: count)
            } else if count == 0 {
                return response
            } else if errno == EINTR {
                continue
            } else if errno == EAGAIN || errno == EWOULDBLOCK {
                throw BridgeClientError.timeout
            } else {
                throw POSIXError(.init(rawValue: errno) ?? .EIO)
            }
        }
    }
}
