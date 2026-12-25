import Parsers
import TestFlows

extension ParserTestSuite {
    static let prebuiltHostPatternSuite = TestSuite(
        "prebuilt.host-pattern",
        title: "Host patterns expand families and match Host headers",
        tags: [
            "parsers",
            "prebuilt",
            "host-pattern",
        ]
    ) {
        Test("a family expands its subdomains and prefixes") {
            let family = try Prebuilt.HostPattern.family(
                base: "example.com",
                subdomains: ["docs"],
                prefixes: ["test", "www"]
            )

            for host in [
                "example.com", "docs.example.com",
                "www.example.com", "test.example.com", "test.www.example.com", "www.test.example.com",
                "test.docs.example.com", "www.docs.example.com",
            ] {
                try Expect.true(family.matches(host), "host-pattern.family \(host)")
            }

            try Expect.true(!family.matches("other.example.com"), "host-pattern.family-other")
            try Expect.true(!family.matches("example.org"), "host-pattern.family-domain")
        }

        Test("without combinations each prefix stands alone") {
            let family = try Prebuilt.HostPattern.family(
                base: "example.com",
                prefixes: ["test", "www"],
                combinations: false
            )
            try Expect.true(family.matches("test.example.com"), "host-pattern.single")
            try Expect.true(!family.matches("test.www.example.com"), "host-pattern.no-combination")
        }

        Test("matching ignores case, a port and a trailing dot") {
            let exact = try Prebuilt.HostPattern.exact("Example.com", includeWWW: true)
            try Expect.true(exact.matches("EXAMPLE.com:8080"), "host-pattern.port")
            try Expect.true(exact.matches("www.example.com."), "host-pattern.trailing-dot")
            try Expect.true(!exact.matches(""), "host-pattern.empty")

            let wildcard = try Prebuilt.HostPattern.subdomains(of: "example.com")
            try Expect.true(wildcard.matches("a.b.example.com"), "host-pattern.subdomain")
            try Expect.true(!wildcard.matches("example.com"), "host-pattern.no-apex")
            try Expect.true(!wildcard.matches("badexample.com"), "host-pattern.suffix-boundary")
        }
    }
}
