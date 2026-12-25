import TestFlows

@main
enum ParsersInvariantTestMain {
    static func main() async {
        await TestFlowCLI.run(ParsersInvariantTestsSuite.suite)
    }
}
