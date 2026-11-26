Feature: Show a flow
  As a developer about to walk a saved route again
  I want to read one flow in the terminal, with the code at each step
  So that I can follow the route without opening an editor

  The flow is named by its id or by any part of its name. With no flags it
  is written as Markdown and drawn by the best renderer found: "glow", then
  "bat", then a built-in one, then plain text. "--json" and "--raw" print
  the stored data for scripts, and use no renderer.

  Rule: A flow is named by its id or part of its name

    Scenario: Show by id
      Given a flow named "Server boot path" with id "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23"
      When a developer runs "way show 3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23"
      Then the flow "Server boot path" is shown
      And it exits with status 0
      And a word that is the id of one flow picks that flow, even if other names hold the word

    Scenario: Show by part of the name
      Given a flow named "Server boot path"
      When a developer runs "way show boot"
      Then the flow "Server boot path" is shown
      And big and small letters count as the same, so "BOOT" finds it too
      And when several names hold the word, the flow with the latest updated_at is shown

    @error
    Scenario: No flow matches
      Given no flow has the id "zzz" or has "zzz" in its name
      When a developer runs "way show zzz"
      Then it prints to stderr: Error: No flow found matching "zzz"
      And it exits with status 1
      And an archived flow is not found either, by id or by name

    @error
    Scenario: No flow named
      Given a flow named "Server boot path"
      When a developer runs "way show" with nothing after it
      Then it prints to stderr: Error: show: missing <flowId> argument
      And it exits with status 1

  Rule: The default view is Markdown through the best renderer installed

    Scenario: Render with glow
      Given a flow named "Server boot path" whose one step is "src/server.ts" line 5, titled "Boot"
      And "glow" is installed
      When a developer runs "way show 'Server boot'"
      Then the flow's Markdown is piped to "glow -", which draws it in the terminal
      And the step is headed "## Boot", with no link in the heading
      And the line "src/server.ts +5" stands above the code, in place of a GitHub link
      And "bat" is not run

    Scenario: Fall back to bat
      Given a flow named "Server boot path"
      And "glow" is not installed, or it fails, and "bat" is installed
      When a developer runs "way show 'Server boot'"
      Then the same Markdown is piped to "bat -l md --style=plain --paging=never --wrap=never"
      And it exits with status 0

    Scenario: Fall back to the built-in renderer
      Given a flow named "Server boot path"
      And neither "glow" nor "bat" can draw it
      When a developer runs "way show 'Server boot'"
      Then way draws the Markdown itself, styled for the terminal, with long lines left unwrapped
      And nothing is printed to stderr
      And it exits with status 0

    Scenario: Fall back to plain Markdown
      Given a flow named "Server boot path"
      And neither "glow" nor "bat" can draw it, and the built-in renderer fails too
      When a developer runs "way show 'Server boot'"
      Then it prints one line to stderr that starts "[render] in-process renderer failed" and ends "falling back to raw output."
      And it prints the Markdown to stdout as it is
      And it exits with status 0

  Rule: --json and --raw are for scripts

    Scenario: Print the stored rows with --json
      Given a flow named "Server boot path" whose one step was saved with "way add src/server.ts:5"
      When a developer runs "way show 'Server boot' --json"
      Then it prints one JSON object with the keys "flow" and "matches", indented by two spaces
      And "flow" is the row from the flows table, with times as stored, such as "2026-11-26 14:58:21"
      And "matches" lists the steps by order_index, each with these keys:
        | flow_match_id | flows_id | matches_id | order_index | content_kind | content_id | updated_at |
      And a step with code has a "match" object, in which "line_no" is the whole number 5 and "file_path" is a full path
      And "grep_meta" in that object is text that holds JSON, not an object
      And a step with a title or a note has a "step_content" object with "title" and "body"

    Scenario: Print a field summary with --raw
      Given a flow named "Server boot path" with id "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23"
      And its first step was saved with "way add src/server.ts:5" from the folder "/work/demo"
      And its second step was saved with "--title Boot"
      When a developer runs "way show 'Server boot' --raw"
      Then it prints:
        """
        # Server boot path
          id: 3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23
          description: Auto-created flow for match
          updated_at: 2026-11-26 14:58:21

        Steps (2):
          1. [match] /work/demo/src/server.ts:5
          2. [note] Boot
        """
      And a step with a title or a note is listed as "[note]" and its title, or "(untitled)", not as its file
      And the description line is left out when the flow has none

    Scenario: --json wins over --raw
      Given a flow named "Server boot path"
      When a developer runs "way show 'Server boot' --json --raw"
      Then it prints the JSON object, not the field summary
