import Foundation
import Parsing

extension Prebuilt {
    /// A list of contributors as written in a byline or a reference:
    /// `"Peter F. Cook, Mark Spivak & Gregory S. Berns"`,
    /// `"Craske, M. G., Treanor, M., & Vervliet, B."`,
    /// `"van der Borg, Joanne A. M.; Schilder, Matthijs B. H."`,
    /// `"By Jane Doe and John Roe"`, `"The Dog Aging Project Consortium"`.
    public struct Byline: Sendable, Hashable, Codable {
        public let contributors: [Contributor]
        /// The list ended in "et al.", "and others" or "e.a.".
        public let truncated: Bool
        public let original: String

        public init(
            _ value: String,
            order: NameOrder = .automatic
        ) throws {
            self = try BylineParser.parse(
                value,
                order: order
            )
        }

        init(
            contributors: [Contributor],
            truncated: Bool,
            original: String
        ) {
            self.contributors = contributors
            self.truncated = truncated
            self.original = original
        }

        public var people: [PersonName] {
            contributors.compactMap(\.person)
        }

        /// Family names with their particles (`"van der Borg"`), organizations by name.
        public var familyNames: [String] {
            contributors.map(\.sortName)
        }
    }

    /// How names are written: `"Mark E. Bouton"` (given first) or `"Bouton, M. E."` (family first).
    public enum NameOrder: String, Sendable, Hashable, Codable {
        /// Family first when items are `;`-separated with a comma, or when commas alternate with initials.
        case automatic
        case given_first
        case family_first
    }

    public struct Contributor: Sendable, Hashable, Codable {
        public enum Role: String, Sendable, Hashable, Codable {
            case author
            case editor
        }

        public enum Name: Sendable, Hashable, Codable {
            case person(PersonName)
            case organization(String)
        }

        public let name: Name
        public let role: Role
        /// The item as written, without the role marker.
        public let original: String

        public init(
            name: Name,
            role: Role = .author,
            original: String
        ) {
            self.name = name
            self.role = role
            self.original = original
        }

        public var person: PersonName? {
            if case .person(let person) = name {
                return person
            }

            return nil
        }

        public var organization: String? {
            if case .organization(let organization) = name {
                return organization
            }

            return nil
        }

        /// What a citation sorts and cites by: the family name with its particle, or the organization.
        public var sortName: String {
            switch name {
            case .person(let person):
                return person.familyName

            case .organization(let organization):
                return organization
            }
        }
    }

    /// A personal name split for citation: given names, a particle that belongs
    /// to the family name (`van der`, `de`, `Le`), the family name and a suffix.
    public struct PersonName: Sendable, Hashable, Codable {
        /// Given and middle names or initials, in written order.
        public let given: [String]
        public let particle: String?
        public let family: String
        public let suffix: String?

        public init(
            given: [String] = [],
            particle: String? = nil,
            family: String,
            suffix: String? = nil
        ) {
            self.given = given
            self.particle = particle
            self.family = family
            self.suffix = suffix
        }

        public var givenName: String? {
            given.isEmpty ? nil : given.joined(separator: " ")
        }

        /// The family name as cited: `"van der Borg"`, `"Le Doux"`.
        public var familyName: String {
            [particle, family]
                .compactMap { $0 }
                .joined(separator: " ")
        }

        public var fullName: String {
            ([givenName, familyName, suffix] as [String?])
                .compactMap { $0 }
                .joined(separator: " ")
        }

        /// As `HumanNameComponents` (first, middle, infix, last); nil without a given name.
        public var components: HumanNameComponents? {
            guard let first = given.first else {
                return nil
            }

            return try? HumanNameComponents(
                first: first,
                middle_names: given.count > 1 ? Array(given.dropFirst()) : nil,
                infix: particle,
                last: family
            )
        }
    }

    public enum BylineParserError: Error, LocalizedError, Sendable, Equatable {
        case empty

        public var errorDescription: String? {
            switch self {
            case .empty:
                return "A byline needs at least one name"
            }
        }
    }

    public struct BylineParser: Parser, Sendable {
        public typealias Output = Byline

        public let order: NameOrder

        public init(
            order: NameOrder = .automatic
        ) {
            self.order = order
        }

        /// Consumes the rest of the input as one byline.
        public func parse(_ cursor: Cursor) -> ParseResult<Byline> {
            var cur = cursor
            let start = cur.mark()
            var text = ""

            while let character = cur.peek() {
                text.append(character)
                cur.advance()
            }

            do {
                return .success(
                    try Self.parse(text, order: order),
                    cur
                )
            } catch {
                return .failure(
                    Diagnostic(
                        error.localizedDescription,
                        range: cur.range(from: start)
                    )
                )
            }
        }

        public static func parse(
            _ input: String,
            order: NameOrder = .automatic
        ) throws -> Byline {
            var text = collapse(input)
            let original = text

            text = strip(prefix: ["by ", "door "], from: text)

            var truncated = false
            for marker in ["et al.", "et al", "and others", "e.a.", "e.a", "en anderen"] {
                if text.lowercased().hasSuffix(marker) {
                    text = String(text.dropLast(marker.count))
                    truncated = true
                    break
                }
            }
            text = text.trimmingCharacters(in: CharacterSet(charactersIn: " ,;&"))

            guard !text.isEmpty else {
                throw BylineParserError.empty
            }

            let contributors = items(in: text, order: order)
                .compactMap(contributor)

            guard !contributors.isEmpty else {
                throw BylineParserError.empty
            }

            return Byline(
                contributors: contributors,
                truncated: truncated,
                original: original
            )
        }

        // MARK: - Items

        private enum Item {
            case given_first(String)
            case family_first(family: String, given: String, suffix: String?)
        }

        private static func items(
            in text: String,
            order: NameOrder
        ) -> [Item] {
            if text.contains(";") {
                return split(text, on: ";")
                    .flatMap(conjunctions)
                    .map { item in
                        let parts = split(item, on: ",")

                        guard order != .given_first, parts.count >= 2 else {
                            return .given_first(item)
                        }

                        return .family_first(
                            family: parts[0],
                            given: parts[1],
                            suffix: parts.count > 2 ? parts[2] : nil
                        )
                    }
            }

            let segments = split(text, on: ",").flatMap(conjunctions)

            let familyFirst: Bool
            switch order {
            case .given_first:
                familyFirst = false

            case .family_first:
                familyFirst = segments.count >= 2

            case .automatic:
                familyFirst = segments.count >= 2
                    && segments.count % 2 == 0
                    && stride(from: 1, to: segments.count, by: 2).allSatisfy { isInitials(segments[$0]) }
                    && stride(from: 0, to: segments.count, by: 2).allSatisfy { !isInitials(segments[$0]) }
            }

            guard familyFirst else {
                return segments.map { .given_first($0) }
            }

            if order == .family_first, segments.count % 2 != 0 {
                return [.family_first(family: segments[0], given: segments.dropFirst().joined(separator: " "), suffix: nil)]
            }

            return stride(from: 0, to: segments.count, by: 2).map {
                .family_first(family: segments[$0], given: segments[$0 + 1], suffix: nil)
            }
        }

        /// Splits `"A and B"`, `"A & B"`, `"A en B"`, and strips a leading `"and "` (Oxford comma).
        private static func conjunctions(
            _ item: String
        ) -> [String] {
            if isOrganization(item) {
                return [item]
            }

            var parts = [item]

            for conjunction in [" & ", " and ", " en ", " und ", " et "] {
                parts = parts.flatMap { part in
                    part.components(separatedBy: conjunction)
                }
            }

            return parts
                .map { strip(prefix: ["and ", "& ", "en ", "und "], from: $0) }
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }

        // MARK: - Contributors

        private static func contributor(
            _ item: Item
        ) -> Contributor? {
            switch item {
            case .given_first(let raw):
                let (text, role) = splitRole(of: raw)

                guard !text.isEmpty else {
                    return nil
                }

                if isOrganization(text) {
                    return Contributor(name: .organization(text), role: role, original: text)
                }

                return person(givenFirst: text).map {
                    Contributor(name: .person($0), role: role, original: text)
                }

            case .family_first(let rawFamily, let rawGiven, let rawSuffix):
                let (given, role) = splitRole(of: rawGiven)
                let (family, familyRole) = splitRole(of: rawFamily)
                let original = [family, given].filter { !$0.isEmpty }.joined(separator: ", ")

                guard !family.isEmpty else {
                    return nil
                }

                return Contributor(
                    name: .person(person(family: family, given: given, suffix: rawSuffix)),
                    role: role == .editor || familyRole == .editor ? .editor : .author,
                    original: original
                )
            }
        }

        private static func person(
            givenFirst text: String
        ) -> PersonName? {
            var tokens = text.split(separator: " ").map(String.init)

            var suffix: String?
            if tokens.count > 1, let last = tokens.last, suffixes.contains(last) {
                suffix = last
                tokens.removeLast()
            }

            guard let family = tokens.popLast() else {
                return nil
            }

            var particles: [String] = []
            while let token = tokens.last, isParticle(token, givenRemaining: tokens.count - 1) {
                particles.insert(token, at: 0)
                tokens.removeLast()
            }

            return PersonName(
                given: tokens,
                particle: particles.isEmpty ? nil : particles.joined(separator: " "),
                family: family,
                suffix: suffix
            )
        }

        /// `"van der Borg"` + `"Joanne A. M."`, or `"Borg"` + `"J. A. M. van der"`.
        private static func person(
            family: String,
            given: String,
            suffix: String?
        ) -> PersonName {
            var familyTokens = family.split(separator: " ").map(String.init)
            var givenTokens = given.split(separator: " ").map(String.init)
            var particles: [String] = []

            while familyTokens.count > 1, let token = familyTokens.first, particleWords.contains(token.lowercased()) {
                particles.append(token)
                familyTokens.removeFirst()
            }

            var trailing: [String] = []
            while let token = givenTokens.last, particleWords.contains(token), givenTokens.count > 1 || !trailing.isEmpty {
                trailing.insert(token, at: 0)
                givenTokens.removeLast()
            }

            return PersonName(
                given: givenTokens,
                particle: (particles + trailing).isEmpty ? nil : (particles + trailing).joined(separator: " "),
                family: familyTokens.joined(separator: " "),
                suffix: suffix.flatMap { $0.isEmpty ? nil : $0 }
            )
        }

        // MARK: - Classification

        private static let particleWords: Set<String> = [
            "van", "von", "der", "den", "de", "del", "della", "di", "da", "du", "des",
            "la", "le", "ten", "ter", "te", "op", "'t", "dos", "das", "do", "al", "el",
            "bin", "ibn", "zu",
        ]

        private static let suffixes: Set<String> = [
            "Jr.", "Jr", "Sr.", "Sr", "II", "III", "IV",
        ]

        private static let organizationWords: Set<String> = [
            "consortium", "association", "society", "committee", "council", "organization",
            "organisation", "institute", "foundation", "university", "group", "team", "project",
            "agency", "department", "ministry", "federation", "club", "press", "inc.", "ltd.",
            "b.v.", "staff", "editors", "college", "academy", "board", "network", "centre", "center",
        ]

        /// A particle before the family name. Lowercase ones always count; capitalised ones
        /// (`Le`, `De`, `Van`) only when a given name stays in front of them.
        private static func isParticle(
            _ token: String,
            givenRemaining: Int
        ) -> Bool {
            guard particleWords.contains(token.lowercased()) else {
                return false
            }

            if token.first?.isLowercase == true {
                return true
            }

            return givenRemaining >= 1 && !isInitials(token)
        }

        private static func isOrganization(
            _ text: String
        ) -> Bool {
            let words = text.split(separator: " ").map { $0.lowercased() }

            if words.first == "the" {
                return true
            }

            if words.contains(where: organizationWords.contains) {
                return true
            }

            // A lone acronym: "AVMA", "BSAVA".
            return words.count == 1
                && text.count >= 2
                && text.allSatisfy { $0.isUppercase || $0 == "-" || $0 == "&" }
        }

        /// `"M. G."`, `"M.G."`, `"J.-P."`, `"M"`: initials only.
        static func isInitials(
            _ text: String
        ) -> Bool {
            let tokens = text.split(separator: " ")

            return !tokens.isEmpty && tokens.allSatisfy { token in
                let letters = token.filter { $0 != "." && $0 != "-" }
                return !letters.isEmpty
                    && letters.allSatisfy(\.isUppercase)
                    && (token.contains(".") || letters.count == 1)
            }
        }

        // MARK: - Text

        private static func splitRole(
            of text: String
        ) -> (String, Contributor.Role) {
            var value = text.trimmingCharacters(in: .whitespaces)

            for marker in ["(eds.)", "(ed.)", "(eds)", "(ed)", "(red.)", "(hrsg.)", ", ed.", ", eds."] {
                if value.lowercased().hasSuffix(marker) {
                    value = String(value.dropLast(marker.count)).trimmingCharacters(in: .whitespaces)
                    return (value, .editor)
                }
            }

            return (value, .author)
        }

        private static func split(
            _ text: String,
            on separator: Character
        ) -> [String] {
            text.split(separator: separator)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }

        private static func strip(
            prefix prefixes: [String],
            from text: String
        ) -> String {
            for prefix in prefixes where text.lowercased().hasPrefix(prefix) {
                return String(text.dropFirst(prefix.count))
            }

            return text
        }

        private static func collapse(
            _ text: String
        ) -> String {
            text.split(whereSeparator: \.isWhitespace)
                .joined(separator: " ")
        }
    }
}
