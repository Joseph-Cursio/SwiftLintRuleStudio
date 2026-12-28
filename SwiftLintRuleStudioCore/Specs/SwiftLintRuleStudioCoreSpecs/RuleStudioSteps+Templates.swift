import Gherkin

/// The steps about the Template Library.
extension RuleStudioSteps {
    static func defineTemplates(in registry: inout StepRegistry<RuleStudioWorld>) throws {
        try registry.define("the user applies the {string} template") { @MainActor world, context in
            try world.applyTemplate(named: context.arguments[0].text)
        }
    }
}
