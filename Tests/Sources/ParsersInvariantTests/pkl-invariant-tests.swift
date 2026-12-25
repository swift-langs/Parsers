import Foundation
import Parsers
import Primitives
import TestFlows

private struct Link: CodableInvariant, Equatable {
    let raw: URL
    init(_ raw: URL) { self.raw = raw }
}

private struct Moment: CodableInvariant, Equatable {
    let raw: Date
    init(_ raw: Date) { self.raw = raw }
}

private struct Payload: CodableInvariant, Equatable {
    let raw: Data
    init(_ raw: Data) { self.raw = raw }
}

private struct Label: CodableInvariant, Equatable {
    let raw: String
    init(_ raw: String) { self.raw = raw }
}

private struct Config: Decodable {
    let link: Link
    let moment: Moment
    let payload: Payload
    let label: Label
}

/// An invariant is read from Pkl like its raw value.
func test_pkl_invariant_raws() throws {
    let config = try PklCoding().decode(
        Config.self,
        from: """
        link = "https://example.com/a"
        moment = "1970-01-01T00:00:00Z"
        payload = "AQID"
        label = "a b"
        """
    )

    try Expect.equal(config.link.raw.absoluteString, "https://example.com/a", "url")
    try Expect.equal(config.moment.raw, Date(timeIntervalSince1970: 0), "date")
    try Expect.equal(config.payload.raw, Data([1, 2, 3]), "data")
    try Expect.equal(config.label.raw, "a b", "string")
}
