import Foundation

extension Prebuilt {
    public enum HostPatternError: Error, LocalizedError, Sendable {
        case invalidHost(String, Error)

        public var errorDescription: String? {
            switch self {
            case .invalidHost(let host, let error):
                return "Invalid host pattern '\(host)': \(error.localizedDescription)"
            }
        }
    }

    /// Hosts a pattern accepts: exact names (`exact`, `family` with
    /// subdomains and prefixes such as `www`/`test`), or every subdomain of
    /// a base (`subdomains(of:)`). Used for CORS origins and host routing.
    public struct HostPattern: Sendable, Hashable {
        public enum Kind: Sendable, Hashable {
            case exactHosts([DomainName])
            case subdomains(base: DomainName, includeApex: Bool)
        }

        public let kind: Kind

        public init(
            kind: Kind
        ) {
            self.kind = kind
        }

        public static func exact(
            _ host: String,
            includeWWW: Bool = false
        ) throws -> Self {
            var hosts: [DomainName] = [
                try parseHost(host)
            ]

            if includeWWW {
                hosts.append(
                    try parseHost(
                        "www.\(hosts[0].rawValue)"
                    )
                )
            }

            return .init(
                kind: .exactHosts(
                    unique(hosts)
                )
            )
        }

        public static func family(
            base: String,
            subdomains: [String] = [],
            includeApex: Bool = true,
            prefixes: [String] = [],
            includeWWW: Bool = false,
            combinations: Bool = true,
            permutations: Bool = true
        ) throws -> Self {
            let baseHost = try parseHost(base)

            var hosts: [DomainName] = []

            if includeApex {
                hosts.append(baseHost)
            }

            for subdomain in subdomains {
                hosts.append(
                    try parseHost(
                        "\(subdomain).\(baseHost.rawValue)"
                    )
                )
            }

            var allPrefixes = prefixes

            if includeWWW {
                allPrefixes.append("www")
            }

            let normalizedPrefixes = try unique(
                allPrefixes.map {
                    try parseHost($0).rawValue
                }
            )

            let expandedHosts = try expand(
                hosts: hosts,
                prefixes: normalizedPrefixes,
                combinations: combinations,
                permutations: permutations
            )

            return .init(
                kind: .exactHosts(
                    unique(expandedHosts)
                )
            )
        }

        public static func subdomains(
            of base: String,
            includeApex: Bool = false
        ) throws -> Self {
            .init(
                kind: .subdomains(
                    base: try parseHost(base),
                    includeApex: includeApex
                )
            )
        }

        /// Whether `host` (a `Host` header value: case, a port and a
        /// trailing dot are ignored) is one this pattern accepts.
        public func matches(
            _ host: String
        ) -> Bool {
            let name = Self.hostName(host)
            guard !name.isEmpty else { return false }

            switch kind {
            case .exactHosts(let hosts):
                return hosts.contains { $0.rawValue.lowercased() == name }

            case .subdomains(let base, let includeApex):
                let base = base.rawValue.lowercased()
                if name == base { return includeApex }
                return name.hasSuffix("." + base)
            }
        }

        /// `Example.com:8080.` → `example.com`; IPv6 literals keep their brackets.
        static func hostName(
            _ host: String
        ) -> String {
            var name = host.trimmingCharacters(in: .whitespaces).lowercased()

            if name.hasPrefix("[") {
                if let end = name.firstIndex(of: "]") {
                    name = String(name[...end])
                }
            } else if let colon = name.lastIndex(of: ":") {
                name = String(name[..<colon])
            }

            while name.hasSuffix(".") {
                name.removeLast()
            }

            return name
        }

        public func rules(
            schemes: Set<Origin.Scheme> = [.https],
            port: CORSOriginMatcher.PortRule = .any
        ) -> [CORSOriginMatcher.Rule] {
            switch kind {
            case .exactHosts(let hosts):
                return hosts.map { host in
                    CORSOriginMatcher.Rule(
                        schemes: schemes,
                        host: .exact(host),
                        port: port
                    )
                }

            case .subdomains(let base, let includeApex):
                return [
                    CORSOriginMatcher.Rule(
                        schemes: schemes,
                        host: .subdomains(
                            of: base,
                            includeApex: includeApex
                        ),
                        port: port
                    )
                ]
            }
        }

        public func matcher(
            schemes: Set<Origin.Scheme> = [.https],
            port: CORSOriginMatcher.PortRule = .any
        ) -> CORSOriginMatcher {
            CORSOriginMatcher(
                rules: rules(
                    schemes: schemes,
                    port: port
                )
            )
        }

        public func exactOrigins(
            schemes: [Origin.Scheme] = [.https],
            port: Int? = nil
        ) throws -> [String] {
            switch kind {
            case .exactHosts(let hosts):
                return hosts.flatMap { host in
                    schemes.map { scheme in
                        Self.originString(
                            scheme: scheme,
                            host: host.rawValue,
                            port: port
                        )
                    }
                }

            case .subdomains:
                return []
            }
        }

        private static func parseHost(
            _ host: String
        ) throws -> DomainName {
            do {
                return try DomainNameParser.parse(host)
            } catch {
                throw HostPatternError.invalidHost(
                    host,
                    error
                )
            }
        }

        private static func expand(
            hosts: [DomainName],
            prefixes: [String],
            combinations: Bool,
            permutations: Bool
        ) throws -> [DomainName] {
            guard !prefixes.isEmpty else {
                return hosts
            }

            let prefixGroups = groups(
                prefixes,
                combine: combinations,
                permute: permutations
            )

            var expanded = hosts

            for host in hosts {
                for group in prefixGroups {
                    expanded.append(
                        try parseHost(
                            "\(group.joined(separator: ".")).\(host.rawValue)"
                        )
                    )
                }
            }

            return expanded
        }

        /// The prefix groups put before each host: each prefix alone, or
        /// every combination (`test.www`), in every order when `permute`.
        private static func groups(
            _ prefixes: [String],
            combine: Bool,
            permute: Bool
        ) -> [[String]] {
            guard !prefixes.isEmpty else {
                return []
            }

            if !combine {
                return prefixes.map {
                    [$0]
                }
            }

            if permute {
                var groups: [[String]] = []

                for length in 1...prefixes.count {
                    groups.append(
                        contentsOf: permutations(
                            prefixes,
                            length: length
                        )
                    )
                }

                return groups
            }

            return orderedSubsets(
                prefixes
            )
        }

        private static func orderedSubsets(
            _ values: [String]
        ) -> [[String]] {
            var result: [[String]] = []

            func walk(
                index: Int,
                current: [String]
            ) {
                if index == values.count {
                    if !current.isEmpty {
                        result.append(current)
                    }

                    return
                }

                walk(
                    index: index + 1,
                    current: current
                )

                walk(
                    index: index + 1,
                    current: current + [values[index]]
                )
            }

            walk(
                index: 0,
                current: []
            )

            return result
        }

        private static func permutations(
            _ values: [String],
            length: Int
        ) -> [[String]] {
            if length == 0 {
                return [
                    []
                ]
            }

            var result: [[String]] = []

            for index in values.indices {
                var remaining = values
                let value = remaining.remove(
                    at: index
                )

                for suffix in permutations(
                    remaining,
                    length: length - 1
                ) {
                    result.append(
                        [value] + suffix
                    )
                }
            }

            return result
        }

        private static func unique<T: Hashable>(
            _ values: [T]
        ) -> [T] {
            var seen = Set<T>()
            var result: [T] = []

            for value in values {
                if seen.insert(value).inserted {
                    result.append(value)
                }
            }

            return result
        }

        private static func originString(
            scheme: Origin.Scheme,
            host: String,
            port: Int?
        ) -> String {
            let schemeString: String

            switch scheme {
            case .http:
                schemeString = "http"

            case .https:
                schemeString = "https"
            }

            if let port {
                return "\(schemeString)://\(host):\(port)"
            }

            return "\(schemeString)://\(host)"
        }
    }
}
