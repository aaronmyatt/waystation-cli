Feature: Add a waypoint
  As a developer tracing a route through code
  I want to save a line or a range of a file as the next step of a flow
  So that I can replay the route later, with the code around each stop

  A waypoint is written "path:line" or "path:start:end". One line is stored
  with up to three lines of context either side. A range is stored as it is.
  Each waypoint also records the git repository, commit and branch it was
  taken at. The same line in the same file at the same commit is always the
  same stored match, however many flows use it.

  Rule: A waypoint is a line or a range in a file

    Scenario: Capture one line with three lines either side
      Given a file "src/server.ts" of 10 lines, where line 5 is "const line5 = 5;"
      When a developer runs "way add src/server.ts:5"
      Then a row is stored in matches with line "const line5 = 5;" and line_no 5
      And its file_path is the full path of the file and its file_name is "server.ts"
      And its grep_meta holds lines 2 to 8 as context_lines, with context_start_line 2
      And matched_index_in_context is 3, the place of line 5 in that context

    Scenario: Capture near the top of a file
      Given a file "src/server.ts" of 10 lines
      When a developer runs "way add src/server.ts:1"
      Then the stored context_lines are lines 1 to 4, with context_start_line 1
      And matched_index_in_context is 0, as no lines come before line 1

    Scenario: Capture near the end of a file
      Given a file "src/server.ts" of 10 lines, with no newline after line 10
      When a developer runs "way add src/server.ts:10"
      Then the stored context_lines are lines 7 to 10, with context_start_line 7
      And matched_index_in_context is 3, the last place in that context

    Scenario: Capture a range
      Given a file "src/server.ts" of 10 lines
      When a developer runs "way add src/server.ts:2:5"
      Then the stored context_lines are lines 2 to 5 and nothing more
      And context_start_line is 2 and matched_index_in_context is 0
      And line_no is 2
      And the stored line is all four lines, joined by newlines

    Scenario: The language follows the file extension
      Given a file "tools/report.py"
      When a developer runs "way add tools/report.py:2"
      Then the stored grep_meta has language "python"
      And other known extensions work the same way, such as ".ts" for "typescript" and ".md" for "markdown"
      And a file whose extension is not known, such as "data.xyz", gets language "text"

    @error
    Scenario: A spec that is not path:line
      Given a file "src/server.ts" of 10 lines
      When a developer runs "way add src/server.ts"
      Then it prints to stderr: Error: add: malformed spec "src/server.ts" (expected <path>:<line>)
      And it exits with status 1
      And nothing is stored
      And a line that is not a number of 1 or more, as in "src/server.ts:abc", prints: Error: add: invalid line number "abc"

    @error
    Scenario: A range that ends before it starts
      Given a file "src/server.ts" of 10 lines
      When a developer runs "way add src/server.ts:5:2"
      Then it prints to stderr: Error: add: invalid end line "2" (must be ≥ start line 5)
      And it exits with status 1
      And nothing is stored

    @error
    Scenario: A line past the end of the file
      Given a file "src/server.ts" of 10 lines, with no newline after line 10
      When a developer runs "way add src/server.ts:999"
      Then it prints to stderr: Error: add: line 999 out of range (file has 10 lines)
      And it exits with status 1
      And nothing is stored

    @error
    Scenario: A range past the end of the file
      Given a file "src/server.ts" of 10 lines, with no newline after line 10
      When a developer runs "way add src/server.ts:5:999"
      Then it prints to stderr: Error: add: end line 999 out of range (file has 10 lines)
      And it exits with status 1
      And nothing is stored

    @error
    Scenario: A file that cannot be read
      Given there is no file "src/missing.ts"
      When a developer runs "way add src/missing.ts:1"
      Then it prints one line to stderr that starts "Error:" and names the full path of "src/missing.ts"
      And it exits with status 1
      And nothing is stored

  Rule: A waypoint records where the code lives in git

    Scenario: Capture inside a GitHub repository
      Given "src/server.ts" is in a git checkout on branch "main"
      And the remote of the checkout is "git@github.com:acme/demo.git"
      When a developer runs "way add src/server.ts:5"
      Then the match is stored with git_repo_root "acme/demo" and git_branch "main"
      And its git_commit_sha is the full hash of the commit that is checked out
      And its repo_relative_file_path is "src/server.ts"

    Scenario: The remote is found by trying five sources in order
      Given "src/server.ts" is in a git checkout where the "gh" program cannot answer
      And "git remote get-url origin" prints "git@github.com:acme/demo.git"
      When a developer runs "way add src/server.ts:5"
      Then the remote is asked for in this order, stopping at the first answer:
        | 1 | gh repo view --json url -q .url                        |
        | 2 | gh repo view --json nameWithOwner -q .nameWithOwner    |
        | 3 | git remote get-url origin                              |
        | 4 | git config --get remote.origin.url                     |
        | 5 | git remote get-url <the first name "git remote" lists> |
      And the match is stored with git_repo_root "acme/demo", read from the third source
      But when no source gives a GitHub address, git_repo_root is the folder path of the checkout

    Scenario: Capture outside any repository
      Given a file "/work/notes/todo.md" in a folder that is not a git checkout
      When a developer runs "way add /work/notes/todo.md:2"
      Then the match is stored with git_commit_sha "unknown" and git_branch "unknown"
      And its git_repo_root is empty
      And its repo_relative_file_path is the full path "/work/notes/todo.md"

    Scenario: A file outside the repository keeps its full path
      Given git says the top folder of the checkout is "/private/work/demo"
      And the file is named by a path outside that folder, "/work/demo/src/server.ts", as happens through a symbolic link
      When a developer runs "way add /work/demo/src/server.ts:5"
      Then its repo_relative_file_path is stored as the full path "/work/demo/src/server.ts"
      And git_repo_root, git_commit_sha and git_branch are still stored from the checkout

    Scenario: Capture inside this repository
      Given a developer is in a checkout of the waystation-cli repository itself
      When they run "way add README.md:1"
      Then the stored git_commit_sha is the commit that is checked out, not "unknown"
      And the stored git_branch is the branch that is checked out, not "unknown"
      And the stored repo_relative_file_path is "README.md"

  Rule: The first waypoint starts a flow and later ones join it

    Scenario: The first waypoint starts a flow
      Given "src/server.ts" is in a git checkout
      When a developer runs "way add src/server.ts:5" with no "--flow"
      Then a row is stored in flows, named "New Flow " and the time now, such as "New Flow 2026-11-26T14:58:12.399Z"
      And its description is "Auto-created flow for match" and its local_only is 0
      And it carries the same git_repo_root, git_commit_sha and git_branch as the match
      And a row is stored in flow_matches for that flow, with order_index 0 and content_kind "match"

    Scenario: Add to a flow with --flow
      Given a flow with id "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23" that has 1 step
      When a developer runs "way add src/server.ts:9 --flow 3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23"
      Then the new step is stored in that flow with order_index 1
      And order_index is always the number of steps the flow had before, leaving out archived ones
      And no new flow is stored

    Scenario: Attach a title and a note
      Given "src/server.ts" is in a git checkout
      When a developer runs "way add src/server.ts:5 --title 'Boot' --desc 'Why the server starts here.'"
      Then a row is stored in step_contents with kind "note", title "Boot" and body "Why the server starts here."
      And the step in flow_matches has content_kind "note" and a content_id that names that row
      And its matches_id still names the stored match
      And the saved line ends with: title="Boot" desc="Why the server starts here."
      But a note longer than 60 characters is cut to 60 and "…" in the saved line, and stored whole

    Scenario: Capture the same line twice
      Given a developer has run "way add src/server.ts:5" once
      And neither the file nor the commit has changed
      When they run "way add src/server.ts:5" again
      Then the saved line shows the same match hash as the first time
      And matches still holds one row for that line, with its grep_meta, line_no and updated_at written again
      And a second step is stored that names the same match, in a new flow as no "--flow" was given

    Scenario: Keep a new flow local with --local-only
      Given "src/server.ts" is in a git checkout
      When a developer runs "way add src/server.ts:5 --local-only"
      Then the new flow is stored with local_only 1
      But with "--flow" as well no flow is made, so "--local-only" changes nothing

    Scenario: The saved line names the flow
      Given a file "/work/notes/todo.md" outside any repository, where line 2 is "- call Ada"
      When a developer runs "way add /work/notes/todo.md:2"
      Then it prints one line to stdout: Saved match <hash> → flow <uuid> (step <uuid>)
      And <hash> is the first 32 hex characters of the sha256 of "line|file_path|commit", here "- call Ada|/work/notes/todo.md|unknown"
      And each <uuid> is 36 characters, so "grep -oE 'flow [0-9a-f-]{36}'" picks out the flow id
      And it exits with status 0

    # Not built yet: today "--flow" is not checked, so the step is saved under an id that no flow has.
    @todo @error
    Scenario: Add to a flow that does not exist
      Given no flow has the id "no-such-flow"
      When a developer runs "way add src/server.ts:5 --flow no-such-flow"
      Then it prints one line to stderr that starts "Error:" and says no flow has the id "no-such-flow"
      And it exits with status 1
      And no step is stored
