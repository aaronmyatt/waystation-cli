Feature: Export a flow
  As a developer who wants to share a route
  I want to print a flow as Markdown, or as JSON that is ready to render
  So that people can read it, or a script can turn it into a page, slides or a PDF

  The flow is named by its id or by any part of its name. Markdown is the
  default. It goes to stdout unless "--out" names a file. "--json" prints a
  different thing: the flow made flat for a renderer, with the code lines, the
  focal line, the link and the parsed note of every step already worked out.

  Rule: A flow is named by its id or part of its name

    Scenario: Export by id
      Given a flow named "Server boot path" with id "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23"
      When a developer runs "way export 3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23"
      Then it prints the flow as Markdown, starting with the line "# Server boot path"
      And it exits with status 0
      And a word that is the id of one flow picks that flow, even if other names hold the word

    Scenario: Export by part of the name
      Given a flow named "Server boot path"
      When a developer runs "way export boot"
      Then it prints the flow "Server boot path"
      And big and small letters count as the same, so "BOOT" finds it too

    Scenario: The most recently updated match wins
      Given a flow named "Checkout retry A" with updated_at "2026-04-07 13:33:26"
      And a flow named "Checkout retry B" with updated_at "2026-01-01 00:00:00"
      When a developer runs "way export 'Checkout retry'"
      Then it prints the flow "Checkout retry A"

    @error
    Scenario: No flow matches
      Given no flow has the id "zzz" or has "zzz" in its name
      When a developer runs "way export zzz"
      Then it prints to stderr: Error: No flow found matching "zzz"
      And it exits with status 1
      And an archived flow is not found either, by id or by name

    @error
    Scenario: No flow named
      Given a flow named "Server boot path"
      When a developer runs "way export" with nothing after it
      Then it prints to stderr: Error: export: missing <flowId> argument
      And it exits with status 1

  Rule: Markdown is the default output

    Scenario: Export Markdown with GitHub links
      Given a flow named "Server boot path" with the description "Auto-created flow for match"
      And its one step is "src/server.ts" line 5, titled "Boot", captured in the GitHub repository "acme/demo" on branch "main"
      When a developer runs "way export 'Server boot'"
      Then it prints "# Server boot path" and then the description as "> Auto-created flow for match"
      And the step is headed "## [Boot](https://github.com/acme/demo/blob/main/src/server.ts#L5)"
      And its note, if it has one, follows, then the line "[View on GitHub](https://github.com/acme/demo/blob/main/src/server.ts#L5)"
      And the code follows in a fenced block marked "typescript", each row written like "   5: const line5 = 5;"
      But a step with no title is headed by its place in the flow, such as "Step 1"
      And a step with no git_repo_root gets a plain heading and no "View on GitHub" line

    Scenario: A flow with no steps
      Given a flow named "Empty" that has no steps
      When a developer runs "way export Empty"
      Then it prints "# Empty" and then the line "_No matches found for this flow._"
      And it exits with status 0

    Scenario: Leave links out with --no-export-links
      Given a flow named "Server boot path" whose one step is titled "Boot"
      And the step is stored with file_path "/work/demo/src/server.ts", repo_relative_file_path "src/server.ts" and line_no 5
      When a developer runs "way export 'Server boot' --no-export-links"
      Then no line holds a "github.com" link
      And the step is headed "## [Boot](//work/demo/src/server.ts#L5)", a link to the stored file path
      And the line "src/server.ts +5" stands above the code block

    Scenario: Add frontmatter with --frontmatter
      Given a flow named "Server boot path" with id "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23"
      When a developer runs "way export 'Server boot' --frontmatter"
      Then the output starts with a block between two "---" lines, which holds these lines first:
        | id: "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23" |
        | name: "Server boot path"                   |
        | local_only: 0                              |
        | created_at: "2026-11-26 14:58:12"          |
        | updated_at: "2026-11-26 14:58:21"          |
      And the last line of the block is "flow: " and the whole flow with its steps as JSON on one line
      And that JSON is the same data "way show --json" prints
      And the Markdown follows right after the closing "---"

    Scenario: Write to a file with --out
      Given a flow named "Server boot path"
      When a developer runs "way export 'Server boot' --out boot.md"
      Then the file "boot.md" holds the Markdown
      And the only line on stdout is "Wrote boot.md"
      And it exits with status 0

    Scenario: Render in the terminal with --pretty
      Given a flow named "Server boot path" whose one step is titled "Boot"
      And the step was captured in the GitHub repository "acme/demo"
      And "glow" is installed
      When a developer runs "way export 'Server boot' --pretty"
      Then the Markdown is drawn by "glow", with the same fallbacks as "way show": "bat", the built-in renderer, plain Markdown
      And the step is headed "## Boot", with no link in the heading
      But the "[View on GitHub](…)" line above the code is kept

    Scenario: A step stored in the old context format
      Given a step whose grep_meta has no context_lines but the old keys:
        """
        {"file":"old.go","line":20,"before":"a\nb\n","match":"x := 1","after":"c","language":"go"}
        """
      When a developer exports the flow of that step with "way export"
      Then it prints "> File: old.go" and "> Line: 20" under the step heading
      And then a fenced block marked "go" with the rows "a", "b", "x := 1" and "c", in that order
      And those rows carry no line numbers

    @error
    Scenario: --pretty with --out
      Given a flow named "Server boot path"
      When a developer runs "way export 'Server boot' --pretty --out boot.md"
      Then it prints to stderr: Error: export: --pretty cannot be combined with --out (ANSI escapes are not portable).
      And it exits with status 1
      And no file is written

  Rule: --json prints a render-ready view

    Scenario: Export the view as JSON
      Given a flow named "Server boot path" whose one step was saved with "way add src/server.ts:5" and no title
      And the step was captured in the GitHub repository "acme/demo" at commit "548903b08ca7a7e7cdb9fbbc1b8f957c622e4dc2"
      When a developer runs "way export 'Server boot' --json"
      Then it prints one JSON object, indented by two spaces, with these keys:
        | name | description | descriptionSpans | repo | branch | commit | updatedAt | files | steps |
      And every step has every one of these keys, with null where a value is not known:
        | n | body | blocks | title | file | line | endLine | ref | url | lang | lines | startLine | hitIndex |
      And the step has file "src/server.ts", line 5, ref "src/server.ts:5" and title "server.ts:5"
      And its lines are the 7 stored context lines, with startLine 2 and hitIndex 3
      And its url pins the commit: "https://github.com/acme/demo/blob/548903b08ca7a7e7cdb9fbbc1b8f957c622e4dc2/src/server.ts#L5"
      And files lists each file once, in the order the flow first visits it

    Scenario: Write the view with --out
      Given a flow named "Server boot path"
      When a developer runs "way export 'Server boot' --json --out flow.json"
      Then the file "flow.json" holds the same JSON, ended by a newline
      And the only line on stdout is "Wrote flow.json"

    Scenario: A range has an end line and no focal line
      Given a flow whose step was saved with "way add src/server.ts:2:4"
      When a developer exports the flow with "--json"
      Then the step has line 2, endLine 4 and ref "src/server.ts:2-4"
      And its lines are just lines 2 to 4, with startLine 2
      And its hitIndex is -1, as no one line is the focal line
      And its url ends with "#L2-L4"

    Scenario: A note-only step has no code
      Given a flow with a step that is only a note, titled "Just a note" with the body "No code here."
      When a developer exports the flow with "--json"
      Then the step has title "Just a note" and body "No code here."
      And its file, line, endLine, ref and url are all null
      And its lines are an empty list, its lang is "text" and its hitIndex is -1

    Scenario: A note is parsed into blocks
      Given a step whose note is:
        """
        Why **this** line.

        - first
        - second
        """
      When a developer exports the flow with "--json"
      Then the step's body is the note as written
      And its blocks are a "p" block, then a "ul" block with two items
      And the "p" block has three spans: text "Why ", strong "this" and text " line."
      And numbered lists become "ol" blocks, fenced code becomes "code" blocks
      And spans are text, code, strong, em or link; a name like "order_index" stays plain text

    Scenario: An unsafe link becomes plain text
      Given a step whose note is "See [docs](https://example.com) and [click](javascript:evil)."
      When a developer exports the flow with "--json"
      Then "docs" is a link span with href "https://example.com"
      And "[click](javascript:evil)" is a text span, kept as it was typed
      And only "http:", "https:", "mailto:" and links with no scheme stay links

    @error
    Scenario: --json with a Markdown-only flag
      Given a flow named "Server boot path"
      When a developer runs "way export 'Server boot' --json --frontmatter"
      Then it prints to stderr: Error: export: --json cannot be combined with --pretty, --frontmatter or --no-export-links (those shape the Markdown output).
      And it exits with status 1
      And "--json" with "--pretty" or with "--no-export-links" is refused the same way
      And the refusal comes before the database is opened
