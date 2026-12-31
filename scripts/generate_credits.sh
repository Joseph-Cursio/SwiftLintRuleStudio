#!/usr/bin/env bash
set -euo pipefail

# Regenerates the third-party license notices that each edition shows in its standard
# About panel: App/Credits.rtf for Studio, ExplorerApp/Credits.rtf for the sandboxed
# Explorer. AppKit picks up a Credits.rtf in the main bundle on its own; no code reads it.
#
# MIT and Apache-2.0 both require the license text to ship with the binary. Re-run
# this after adding, removing, or bumping a dependency. Studio runs the user's own
# swiftlint, so it links only Yams. The Explorer statically links SwiftLint and its
# whole dependency graph: its list is what SwiftLintFramework links on macOS, where
# CryptoSwift is Linux/Windows-only, and ArgumentParser belongs to the swiftlint
# executable, not the framework. LintStudioUI, in both, is this project's own.

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

CHECKOUTS="${CHECKOUTS:-$(ls -dt "$HOME"/Library/Developer/Xcode/DerivedData/SwiftLintRuleStudio-*/SourcePackages/checkouts 2>/dev/null | head -1 || true)}"
if [[ -z "$CHECKOUTS" || ! -d "$CHECKOUTS" ]]; then
    echo "No resolved package checkouts found. Build the project in Xcode first, or set CHECKOUTS." >&2
    exit 1
fi

HTML="$(mktemp -t credits).html"
trap 'rm -f "$HTML"' EXIT

html_escape() {
    sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

# write_credits <app name> <output> <package>...   Each package is its checkout directory's name.
write_credits() {
    local app="$1" output="$2" name license
    shift 2
    {
        cat <<EOF
<html><head><meta charset="utf-8"><style>
body { font-family: Helvetica; font-size: 10px; }
h3 { font-size: 11px; margin: 12px 0 2px 0; }
pre { font-family: Helvetica; font-size: 9px; white-space: pre-wrap; }
</style></head><body>
<p>$app is not affiliated with or endorsed by the SwiftLint project.
It includes the following open-source software.</p>
EOF
        for name in "$@"; do
            license="$(ls "$CHECKOUTS/$name" | grep -iE '^licen[cs]e' | head -1 || true)"
            if [[ -z "$license" ]]; then
                echo "No LICENSE file in $CHECKOUTS/$name" >&2
                exit 1
            fi
            echo "<h3>$name</h3><pre>"
            html_escape < "$CHECKOUTS/$name/$license"
            echo "</pre>"
        done
        echo "</body></html>"
    } > "$HTML"
    textutil -convert rtf -inputencoding UTF-8 -output "$output" "$HTML"
    echo "Wrote $output"
}

write_credits "SwiftLint Rule Studio" "$PROJECT_ROOT/App/Credits.rtf" Yams
write_credits "Rule Explorer for SwiftLint" "$PROJECT_ROOT/ExplorerApp/Credits.rtf" \
    SwiftLint SourceKitten SWXMLHash Yams swift-syntax swift-filename-matcher SwiftyTextTable CollectionConcurrencyKit
