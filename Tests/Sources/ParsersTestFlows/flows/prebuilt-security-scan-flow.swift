import Foundation
import Parsers
import Parsing
import TestFlows

// Security scan 2026-12-12: F20 (validators checked only a character's first scalar),
// F29 (decimal overflow became NaN and passed `maximum`), F32 (long dotted email domains
// were quadratic). plans/code/depaix/libraries/issues/security/
// 2026-12-12-prebuilt-validator-gaps.md, 2026-12-12-parsing-quadratic-inputs.md

private let hiddenScalars: [String] = [
    "\u{200D}",  // zero-width joiner
    "\u{0307}",  // combining dot above
    "\u{FE0F}",  // variation selector
]

private func refused(
    _ label: String,
    _ body: () throws -> Void
) throws {
    do {
        try body()
    } catch {
        return
    }
    try Expect.true(false, "\(label) must be refused")
}

extension ParserTestSuite {
    static let prebuiltSecurityScanSuite = TestSuite(
        "prebuilt.security-scan",
        title: "Validators check every scalar; numbers never become NaN; email length is capped",
        tags: [
            "parsers",
            "prebuilt",
            "security",
            "stress",
        ]
    ) {
        Test("a scalar hidden inside an ASCII character is refused by every validator") {
            for hidden in hiddenScalars {
                let tag = hidden.unicodeScalars.first!.value

                try refused("email local \(tag)") { _ = try Prebuilt.EmailAddress("admin\(hidden)@example.com") }
                try refused("email domain \(tag)") { _ = try Prebuilt.EmailAddress("admin@exa\(hidden)mple.com") }
                try refused("domain \(tag)") { _ = try Prebuilt.DomainName("exa\(hidden)mple.com") }
                try refused("origin \(tag)") { _ = try Prebuilt.Origin("https://exa\(hidden)mple.com") }
                try refused("phone \(tag)") { _ = try Prebuilt.PhoneParser.parse("+316123\(hidden)45678") }
                try refused("house number \(tag)") { _ = try Prebuilt.HouseNumber("12\(hidden)") }
            }

            _ = try Prebuilt.EmailAddress("admin@example.com")
            _ = try Prebuilt.DomainName("example.com")
            _ = try Prebuilt.Origin("https://example.com")
            _ = try Prebuilt.PhoneParser.parse("+31612345678")
            _ = try Prebuilt.HouseNumber("12")
        }

        Test("overflowing decimals throw instead of returning NaN") {
            let huge = "1" + String(repeating: "0", count: 160) + "bn"

            for config in [
                Prebuilt.DecimalNumberParser.Configuration.amount,
                .init(maximum: 10_000),
                .init(),
            ] {
                do {
                    let value = try Prebuilt.DecimalNumberParser.parse(huge, config: config)
                    try Expect.true(false, "parsed \(value.value) instead of refusing")
                } catch let error as Prebuilt.DecimalNumberParserError {
                    guard case .tooManyDigits = error else {
                        try Expect.true(false, "expected tooManyDigits, got \(error)")
                        return
                    }
                }
            }

            let largest = String(repeating: "9", count: 38)
            let parsed = try Prebuilt.DecimalNumberParser.parse(largest + "bn")
            try Expect.true(parsed.value.isFinite && !parsed.value.isNaN, "38 digits times a billion is finite")
            try Expect.true(
                try Prebuilt.DecimalNumberParser.parse("0.000000000000000000000000000000000000000001").value > 0,
                "leading zeros are not significant"
            )
        }

        Test("email length is capped and long dotted domains are refused quickly") {
            let longest = String(repeating: "a", count: 64) + "@" + String(repeating: "b", count: 185) + ".com"
            try Expect.equal(longest.utf8.count, 254, "boundary")
            _ = try Prebuilt.EmailAddress(longest)

            let clock = ContinuousClock()
            let started = clock.now
            let dotted = "a@" + Array(repeating: "b", count: 50_000).joined(separator: ".")
            do {
                _ = try Prebuilt.EmailAddress(dotted)
                try Expect.true(false, "a 100 KB address must be refused")
            } catch let error as Prebuilt.EmailParserError {
                try Expect.equal(error, .tooLong(maximumBytes: 254), "refused for length")
            }
            let elapsed = started.duration(to: clock.now)
            try Expect.true(elapsed < .milliseconds(200), "refused in \(elapsed)")
        }
    }
}
