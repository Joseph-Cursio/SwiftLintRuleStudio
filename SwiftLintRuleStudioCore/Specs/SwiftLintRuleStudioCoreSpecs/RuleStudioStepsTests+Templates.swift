/// The scenarios about the Template Library that a step must fail.
extension RuleStudioStepsTests {
    nonisolated static let templates: [FailingCase] = [
        FailingCase(
            testDescription: "a template the library doesn't have",
            steps: config + "    When the user applies the \"tvOS App - Strict\" template\n",
            failingStep: "the user applies the \"tvOS App - Strict\" template",
            message: "The Template Library has no \"tvOS App - Strict\". It has iOS App - Strict,"
        ),
    ]
}
