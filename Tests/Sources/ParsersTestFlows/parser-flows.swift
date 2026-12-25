import TestFlows

enum ParserTestSuite {
    static let suite = TestSuite(
        "parsers",
        title: "Parser tests"
    ) {
        prebuiltIPAddressRegressionSuite
        prebuiltDecimalNumberSuite
        prebuiltSecurityScanSuite
        prebuiltHostPatternSuite
        prebuiltBylineSuite
        markdownStructuredContentSuite
        pklSyntaxSuite
        pklParserSuite
        pklCodingSuite
        grammarISODateSuite
        pklGrammarSuite
    }
}
