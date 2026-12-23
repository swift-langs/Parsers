import enum Grammar.Grammar
import GrammarParsing

public extension Prebuilt.DateSpecificationParser {
    /// Syntax of the ISO calendar-date literals accepted by DateSpecificationParser.
    /// Calendar validity, time zones, and date inference remain semantic concerns.
    static func isoLanguage() throws -> Grammar.Language {
        let digits = Grammar.Terminal("digits", .regex("[+]?[0-9]+"), role: "number")
        return try Grammar.Language(
            name: "iso_date",
            start: Grammar.Rule("date") {
                digits.field("year")
                "-"
                digits.field("month")
                "-"
                digits.field("day")
            }
        )
    }
}

extension Prebuilt.DateSpecificationParser {
    internal static func parseISOSyntax(_ source: String) throws -> GrammarParser.Node {
        try isoCompiler.get().parse(source)
    }

    private static let isoCompiler: Result<GrammarParser, any Swift.Error> = Result {
        try GrammarParser(language: isoLanguage())
    }
}
