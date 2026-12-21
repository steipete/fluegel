import Darwin
import Foundation

package enum UnixSocket {
    // Configure each socket before the peer can disconnect. Leave SIGPIPE alone for other descriptors.
    package static func disableSIGPIPE(_ descriptor: Int32) throws {
        var enabled: Int32 = 1
        guard setsockopt(descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout.size(ofValue: enabled))) == 0 else {
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
    }

    package static func writeAll(_ data: Data, to descriptor: Int32) throws {
        try data.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress else { return }
            var sent = 0
            while sent < bytes.count {
                let count = write(descriptor, start.advanced(by: sent), bytes.count - sent)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else {
                    throw POSIXError(count == 0 ? .EIO : (.init(rawValue: errno) ?? .EIO))
                }
                sent += count
            }
        }
    }

    package static func withAddress(
        _ path: String,
        _ operation: (UnsafePointer<sockaddr>, socklen_t) -> Int32
    ) throws {
        var address = sockaddr_un()
        let bytes = Array(path.utf8) + [0]
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw POSIXError(.ENAMETOOLONG)
        }
        guard let offset = MemoryLayout.offset(of: \sockaddr_un.sun_path) else {
            throw POSIXError(.EINVAL)
        }
        let length = socklen_t(offset + bytes.count)
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(length)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                operation($0, length)
            }
        }
        guard result == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
    }
}
