Feature: Which links Import Config fetches a config from
  Import Config takes a link to a config on the web. A link copied from the browser is often to the page that shows the
  file, not to the file, so for GitHub and Gist pages the app fetches the raw file behind them.

  What becomes of a fetched config is in merging_configs.feature.

  Rule: A link to a file's page on GitHub, or to a Gist, leads to the raw file

    Scenario: The page of a file on GitHub
      Then Import Config fetches these links from:
        | link                                                  | address                                                         |
        | https://github.com/acme/app/blob/main/.swiftlint.yml  | https://raw.githubusercontent.com/acme/app/main/.swiftlint.yml  |
        | https://github.com/acme/app/blob/1.0/Config/lint.yml  | https://raw.githubusercontent.com/acme/app/1.0/Config/lint.yml  |
        | https://github.com/acme/blob/blob/main/.swiftlint.yml | https://raw.githubusercontent.com/acme/blob/main/.swiftlint.yml |

    Scenario: What a link says about how to show the page is left out
      Then Import Config fetches these links from:
        | link                                                         | address                                                        |
        | https://github.com/acme/app/blob/main/.swiftlint.yml#L10-L20 | https://raw.githubusercontent.com/acme/app/main/.swiftlint.yml |
        | https://github.com/acme/app/blob/main/.swiftlint.yml?plain=1 | https://raw.githubusercontent.com/acme/app/main/.swiftlint.yml |

    Scenario: The page of a Gist
      Then Import Config fetches these links from:
        | link                                  | address                                              |
        | https://gist.github.com/anna/0123abcd | https://gist.githubusercontent.com/anna/0123abcd/raw |

    Scenario: The user sees the file, not the page
      Given https://raw.githubusercontent.com/acme/app/main/.swiftlint.yml has this file:
        """yaml
        # Shared by every team
        disabled_rules: [todo]
        """
      When the user fetches https://github.com/acme/app/blob/main/.swiftlint.yml
      Then Import Config shows the fetched configuration:
        """yaml
        # Shared by every team
        disabled_rules: [todo]
        """

    # Every /blob/ in the path is taken out, not only the one GitHub puts after the repository's name.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/366
    @wip
    Scenario: A folder named blob in the file's path
      Then Import Config fetches these links from:
        | link                                                             | address                                                                    |
        | https://github.com/acme/app/blob/main/config/blob/.swiftlint.yml | https://raw.githubusercontent.com/acme/app/main/config/blob/.swiftlint.yml |

    # GitHub has the first file of the Gist here too. The address the app makes needs the owner's name, and isn't found.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/369
    @wip
    Scenario: A Gist's link without its owner's name
      Then Import Config fetches these links from:
        | link                             | address                                         |
        | https://gist.github.com/0123abcd | https://gist.githubusercontent.com/raw/0123abcd |

    # The /raw at the start of the name is taken for the end of a raw file's address, so the app fetches the page.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/369
    @wip
    Scenario: A Gist whose owner's name starts with raw
      Then Import Config fetches these links from:
        | link                                   | address                                               |
        | https://gist.github.com/rawan/0123abcd | https://gist.githubusercontent.com/rawan/0123abcd/raw |

    # A revision goes after the /raw. The app puts it before, and nothing is there.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/369
    @wip
    Scenario: An earlier revision of a Gist
      Then Import Config fetches these links from:
        | link                                           | address                                                       |
        | https://gist.github.com/anna/0123abcd/4567cdef | https://gist.githubusercontent.com/anna/0123abcd/raw/4567cdef |

    # This address has the first of the Gist's files, whichever one the link names. Should the app fetch the one it
    # names, or say that there are others?
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/373
    @undecided
    Scenario: A link to one file of a Gist
      Then Import Config fetches these links from:
        | link                                                  | address                                              |
        | https://gist.github.com/anna/0123abcd#file-strict-yml | https://gist.githubusercontent.com/anna/0123abcd/raw |

  Rule: Any other link is fetched as it is

    Scenario: A link to the raw file
      Then Import Config fetches these links from:
        | link                                                           | address                                                        |
        | https://raw.githubusercontent.com/acme/app/main/.swiftlint.yml | https://raw.githubusercontent.com/acme/app/main/.swiftlint.yml |
        | https://github.com/acme/app/raw/main/.swiftlint.yml            | https://github.com/acme/app/raw/main/.swiftlint.yml            |
        | https://gist.github.com/anna/0123abcd/raw                      | https://gist.github.com/anna/0123abcd/raw                      |
        | https://example.com/lint.yml?version=2                         | https://example.com/lint.yml?version=2                         |

    # Each of these is a web page, which the app can't read as a config. The first two show one in the browser. Should
    # the app say so, or lead those two to the raw file as well?
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/372
    @undecided
    Scenario: A link to another web page
      Then Import Config fetches these links from:
        | link                                                     | address                                                  |
        | https://www.github.com/acme/app/blob/main/.swiftlint.yml | https://www.github.com/acme/app/blob/main/.swiftlint.yml |
        | https://gitlab.com/acme/app/-/blob/main/.swiftlint.yml   | https://gitlab.com/acme/app/-/blob/main/.swiftlint.yml   |
        | https://github.com/acme/app                              | https://github.com/acme/app                              |

    # A small page can be valid YAML, as one long text. It is then a config with no rules, and the user can import it.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/372
    @undecided
    Scenario: A web page that can be read as YAML
      Given https://example.com/lint has this file:
        """html
        <!doctype html><html lang=en><head><title>Our rules</title></head></html>
        """
      When the user fetches https://example.com/lint
      Then Import Config shows the fetched configuration:
        """html
        <!doctype html><html lang=en><head><title>Our rules</title></head></html>
        """

  Rule: Only a whole https link is fetched

    # Anyone on the way can change what an http link gives.
    Scenario: Links that are refused before anything is fetched
      Then Import Config refuses these links:
        | link                                                | message                                     |
        | http://example.com/.swiftlint.yml                   | Only HTTPS URLs are supported for security. |
        | http://github.com/acme/app/blob/main/.swiftlint.yml | Only HTTPS URLs are supported for security. |
        | github.com/acme/app/blob/main/.swiftlint.yml        | The URL is not valid.                       |
        | ftp://example.com/.swiftlint.yml                    | The URL is not valid.                       |
        | file:///Users/anna/.swiftlint.yml                   | The URL is not valid.                       |
        | https:///.swiftlint.yml                             | The URL is not valid.                       |

  Rule: When there is no config to show, the app says why

    Scenario: There is no such file, or it is private
      When the user fetches https://example.com/lint.yml
      Then Import Config says "HTTP error 404."

    Scenario: The server doesn't answer
      Given https://example.com/lint.yml doesn't answer in time
      When the user fetches https://example.com/lint.yml
      Then Import Config says "Request timed out after 30 seconds."

    Scenario: The file isn't UTF-8
      Given https://example.com/lint.yml has this file, saved as Latin-1:
        """yaml
        # Agreed at the café
        disabled_rules: [todo]
        """
      When the user fetches https://example.com/lint.yml
      Then Import Config says "The fetched content is not valid YAML: Could not decode response as UTF-8 text."

    # The message is "The operation couldn't be completed", with a number, and doesn't name the line.
    # https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/370
    @wip
    Scenario: The file isn't valid YAML
      Given https://example.com/lint.yml has this file:
        """yaml
        disabled_rules:
          - todo
        	- force_cast
        """
      When the user fetches https://example.com/lint.yml
      Then Import Config says that the file isn't valid YAML at line 3
