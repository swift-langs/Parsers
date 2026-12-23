import enum Grammar.Grammar
import GrammarParsing
import GrammarPrimitives

public extension Pkl {
    /// The supported Pkl configuration subset, independent of model decoding.
    /// Right-recursive value productions avoid left recursion and precedence.
    static func language() throws -> Grammar.Language {
        try Grammar.Language(
            name: "pkl_subset",
            start: Syntax.document,
            terminals: [.quoted, Syntax.identifier, Syntax.number],
            extras: [
                Grammar.whitespace,
                Grammar.pattern(#"//[^\r\n]*"#),
                Grammar.pattern(#"#[^\r\n]*"#),
                Grammar.pattern(#"/\*([^*]|\*+[^*/])*\*+/"#)
            ]
        )
    }
}

private extension Pkl {
    /// The rules. Those that refer to each other have their type written out.
    enum Syntax {
        typealias Rule = Grammar.Rule
        typealias Either = Grammar.Either

        static let identifier = Grammar.Terminal(
            "identifier",
            .regex(#"[\p{L}_][\p{L}\p{Nd}_.-]*"#),
            role: "variable"
        )
        /// Without a sign (`negative`), and also `1.`.
        static let number = Grammar.Terminal("number", .regex(#"[0-9]+(?:\.[0-9]*)?"#), role: "number")

        static let document = Rule("document") { entry.many() }

        /// `name = value` or `name { … }`
        static let entry: Rule = .init("entry") {
            identifier.field("name")
            Either {
                Grammar.Group { "="; value.field("value") }
                brace.field("value")
            }
        }

        static let value: Rule = .init("value") {
            Either { Grammar.Terminal.quoted; number; negative; boolean; brace; array }
        }

        static let negative = Rule("negative") {
            "-"
            number
        }

        static let boolean = Rule("boolean") {
            Either { "true"; "false" }
        }

        static let brace: Rule = .init("brace") {
            Grammar.braces { Either { objectEntries; elements; Grammar.Expression.blank } }
        }

        static let objectEntries: Rule = .init("object_entries") { entry.some() }
        static let elements: Rule = .init("elements") { element.some() }

        static let array: Rule = .init("array") {
            Grammar.brackets { element.many() }
        }

        static let element: Rule = .init("element") {
            value
            Grammar.literal(",").optional()
        }
    }
}

extension Pkl {
    static func parseGrammarTree(_ source: String, filePath: String? = nil) throws -> GrammarParser.Node {
        try grammarCompiler.get().parse(source, filePath: filePath)
    }

    private static let grammarCompiler: Result<GrammarParser, any Swift.Error> = Result {
        try GrammarParser(language: language())
    }
}
