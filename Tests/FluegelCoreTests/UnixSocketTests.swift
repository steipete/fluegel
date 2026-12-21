import Darwin
import Foundation
import Testing
@testable import FluegelCore

@Test func closedPeerReturnsBrokenPipe() throws {
    var pair = [Int32](repeating: -1, count: 2)
    try #require(socketpair(AF_UNIX, SOCK_STREAM, 0, &pair) == 0)
    let writer = pair[0]
    defer { close(writer) }
    do {
        defer { close(pair[1]) }
        try UnixSocket.disableSIGPIPE(writer)
        // Never issue a potentially fatal write in the test host without checking the option first.
        var enabled: Int32 = 0
        var length = socklen_t(MemoryLayout.size(ofValue: enabled))
        try #require(getsockopt(writer, SOL_SOCKET, SO_NOSIGPIPE, &enabled, &length) == 0)
        try #require(enabled == 1)
    }
    #expect(throws: POSIXError(.EPIPE)) {
        try UnixSocket.writeAll(Data([0x78]), to: writer)
    }
}

@Test func socketPathLimitCountsUTF8BytesAndTerminator() {
    let path = String(repeating: "é", count: MemoryLayout.size(ofValue: sockaddr_un().sun_path) / 2)
    #expect(throws: POSIXError(.ENAMETOOLONG)) {
        try UnixSocket.withAddress(path) { _, _ in 0 }
    }
}
