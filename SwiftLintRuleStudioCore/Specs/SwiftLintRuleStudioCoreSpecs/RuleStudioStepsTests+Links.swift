/// The scenarios about Import Config's links that a step must fail.
extension RuleStudioStepsTests {
    nonisolated private static let address = "https://example.com/lint.yml"
    nonisolated private static let file = "\(address) has this file:"
    nonisolated private static let latin1 = "\(address) has this file, saved as Latin-1:"
    nonisolated private static let fetch = "    When the user fetches \(address)\n"
    nonisolated private static let pastesNothingAround = "the user pastes \"\(address)\" and fetches it"
    nonisolated private static let shows = "Import Config shows the fetched configuration:"
    nonisolated private static let fetchesFrom = "Import Config fetches these links from:"
    nonisolated private static let refuses = "Import Config refuses these links:"
    nonisolated private static let notFound = "Import Config says \"HTTP error 404.\""
    nonisolated private static let notYAML = "Import Config says that the file isn't valid YAML at line 2"

    nonisolated private static let served = """
            Given \(file)
              \"""
              disabled_rules: [todo]
              \"""

        """

    nonisolated static let links: [FailingCase] = checkingLinks + fetching

    nonisolated private static let checkingLinks: [FailingCase] = [
        FailingCase(
            testDescription: "a page on GitHub, said to be fetched as it is",
            steps: """
                    Then \(fetchesFrom)
                      | link                                 | address                              |
                      | https://github.com/a/b/blob/main/c.yml | https://github.com/a/b/blob/main/c.yml |

                """,
            failingStep: fetchesFrom,
            message: "https://raw.githubusercontent.com/a/b/main/c.yml"
        ),
        FailingCase(
            testDescription: "a refused link, said to be fetched",
            steps: """
                    Then \(fetchesFrom)
                      | link                 | address              |
                      | http://example.com/a | http://example.com/a |

                """,
            failingStep: fetchesFrom,
            message: "Only HTTPS URLs are supported for security."
        ),
        FailingCase(
            testDescription: "a link that is fetched, said to be refused",
            steps: """
                    Then \(refuses)
                      | link                  | message               |
                      | https://example.com/a | The URL is not valid. |

                """,
            failingStep: refuses,
            message: "+ | https://example.com/a | https://example.com/a |"
        ),
        FailingCase(
            testDescription: "a table with no links",
            steps: """
                    Then \(refuses)
                      | link | message |

                """,
            failingStep: refuses,
            message: "The table lists no links"
        ),
        FailingCase(
            testDescription: "a table of links with another column",
            steps: """
                    Then \(fetchesFrom)
                      | link                  | from                  |
                      | https://example.com/a | https://example.com/a |

                """,
            failingStep: fetchesFrom,
            message: "They have to be link, address."
        ),
    ]

    nonisolated private static let fetching: [FailingCase] = [
        FailingCase(
            testDescription: "a fetched file, said to be another",
            steps: served + fetch + """
                    Then \(shows)
                      \"""
                      disabled_rules: [force_cast]
                      \"""

                """,
            failingStep: shows,
            message: "disabled_rules: [todo]"
        ),
        FailingCase(
            testDescription: "a file that isn't there, said to be shown",
            steps: fetch + """
                    Then \(shows)
                      \"""
                      disabled_rules: [todo]
                      \"""

                """,
            failingStep: shows,
            message: "Import Config shows an error: HTTP error 404."
        ),
        FailingCase(
            testDescription: "a configuration, said to be an error",
            steps: served + fetch + "    Then \(notFound)\n",
            failingStep: notFound,
            message: "Import Config shows a configuration, and no error."
        ),
        FailingCase(
            testDescription: "a timeout, said to be a missing file",
            steps: "    Given \(address) doesn't answer in time\n" + fetch + "    Then \(notFound)\n",
            failingStep: notFound,
            message: "Request timed out after 30 seconds."
        ),
        FailingCase(
            testDescription: "a missing file, said to be invalid YAML",
            steps: fetch + "    Then \(notYAML)\n",
            failingStep: notYAML,
            message: "The message doesn't say that"
        ),
        FailingCase(
            testDescription: "a pasted link with nothing around it",
            steps: "    When \(pastesNothingAround)\n",
            failingStep: pastesNothingAround,
            message: "Nothing is around the link."
        ),
        FailingCase(
            testDescription: "a message with nothing fetched",
            steps: "    Then \(notFound)\n",
            failingStep: notFound,
            message: "Nothing is fetched yet"
        ),
        FailingCase(
            testDescription: "a file that is the same in Latin-1 and UTF-8",
            steps: """
                    Given \(latin1)
                      \"""
                      disabled_rules: [todo]
                      \"""

                """,
            failingStep: latin1,
            message: "The file has to have a letter"
        ),
    ]
}
