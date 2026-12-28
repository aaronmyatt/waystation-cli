Feature: List flows
  As a developer with saved flows
  I want to see every flow with its id, name, step count and last change
  So that I can pick the one to show, export or add to

  The plain list is a table for people. "--plain" and "--json" are for
  scripts, and never print a header or a sentence. Archived flows are left
  out and archived steps are not counted. Times are printed in one form,
  ISO 8601 in UTC, however they were stored.

  Rule: The default list is a table

    Scenario: List flows newest first
      Given these flows are stored:
        | id                                   | name             | steps | updated_at          |
        | b24533b8-f487-400e-8aa6-c3037d835c8a | Checkout retry   | 1     | 2026-11-25 09:30:00 |
        | 3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23 | Server boot path | 4     | 2026-11-26 14:58:21 |
      When a developer runs "way list"
      Then it prints a header, a line of dashes as long as the header, and one row per flow:
        """
        ID                                    NAME              STEPS  UPDATED
        ----------------------------------------------------------------------
        3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23  Server boot path  4      2026-11-26T14:58:21.000Z
        b24533b8-f487-400e-8aa6-c3037d835c8a  Checkout retry    1      2026-11-25T09:30:00.000Z
        """
      And the rows are ordered by updated_at, the latest first
      And the ID and NAME columns are as wide as their longest value

    Scenario: No flows yet
      Given the database is set up and holds no flows
      When a developer runs "way list"
      Then it prints: No flows yet. Try `way add <path>:<line>` to create one.
      And it exits with status 0

    Scenario: Archived flows are left out
      Given a flow named "Old idea" that is stored with archived 1
      And a flow named "Server boot path" with 4 steps, one of them stored with archived 1
      When a developer runs "way list"
      Then no row is printed for "Old idea"
      And the row for "Server boot path" shows 3 under STEPS

    @error
    Scenario: The database is not set up
      Given "way init" has never been run, so there is no folder "~/.waystation"
      When a developer runs "way list"
      Then it prints one line to stderr that starts "Error: sqlite3 error (exit 1):"
      And the line says sqlite3 was "unable to open database" and names the path of "~/.waystation/way.db"
      And it exits with status 1

  Rule: --plain and --json are for scripts

    Scenario: List as tab-separated lines
      Given a flow with id "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23", named "Server boot path", with 4 steps
      And its updated_at is stored as "2026-11-26 14:58:21"
      When a developer runs "way list --plain"
      Then it prints one line per flow, the latest first: id<TAB>name<TAB>step count<TAB>updated
      And the line for this flow is "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23<TAB>Server boot path<TAB>4<TAB>2026-11-26T14:58:21.000Z"
      And there is no header line and no line of dashes

    Scenario: No flows prints nothing with --plain
      Given the database is set up and holds no flows
      When a developer runs "way list --plain"
      Then it prints nothing at all, so "way list --plain | wc -l" reads 0
      And it exits with status 0

    Scenario: List as JSON
      Given a flow named "Server boot path" with 4 steps
      When a developer runs "way list --json"
      Then it prints a JSON array, indented by two spaces, with one object per flow, the latest first
      And each object has every column of the flows table, such as "id", "name", "description", "git_branch", "archived" and "local_only"
      And each object has "matchCount", the number of steps, here 4
      And "created_at" and "updated_at" are in ISO form, such as "2026-11-26T14:58:21.000Z"

    Scenario: No flows is an empty array
      Given the database is set up and holds no flows
      When a developer runs "way list --json"
      Then it prints "[]"
      And it exits with status 0

    Scenario: --json wins over --plain
      Given a flow named "Server boot path"
      When a developer runs "way list --json --plain"
      Then it prints the JSON array, not tab-separated lines

  Rule: Timestamps read the same however they were stored

    Scenario: A SQLite timestamp is read as UTC
      Given a flow whose updated_at is stored as "2026-06-30 11:56:25", the form SQLite writes
      When a developer runs "way list --plain"
      Then the last field of its line is "2026-06-30T11:56:25.000Z"
      And the hour stays 11 whatever the time zone of the machine

    Scenario: An ISO timestamp is unchanged
      Given a flow whose updated_at is stored as "2026-04-07T13:33:26.423Z"
      When a developer runs "way list --plain"
      Then the last field of its line is "2026-04-07T13:33:26.423Z"

    Scenario: A missing timestamp is blank
      Given a flow whose updated_at is not set
      When a developer runs "way list --plain"
      Then its line ends right after the third tab
      And "way list" leaves its UPDATED column empty
      And "way list --json" prints its "updated_at" as ""

    Scenario: A timestamp that cannot be read is shown as stored
      Given a flow whose updated_at is stored as "not a date"
      When a developer runs "way list --plain"
      Then the last field of its line is "not a date"
      And the words "Invalid Date" are never printed
