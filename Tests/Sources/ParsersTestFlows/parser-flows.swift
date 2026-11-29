import Testing

enum ParserTestSuite {
    static let suite = TestSuite(
        "parsers",
        title: "Parser tests"
    ) {
        prebuiltIPAddressRegressionSuite
        prebuiltDecimalNumberSuite
        prebuiltHostPatternSuite
        markdownStructuredContentSuite
        pklSyntaxSuite
        pklParserSuite
        pklCodingSuite
        grammarISODateSuite
        pklGrammarSuite
    }
}
