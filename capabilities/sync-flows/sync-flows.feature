Feature: Sync flows
  As a developer who works on more than one machine
  I want to push my flows to a server and pull them back
  So that the same routes are at hand wherever I work

  Sync is not built. Today the command only says so, and exits with
  status 2, so a script can tell "not built" from a real failure. A flow
  stored with local_only 1 is one that must never leave the machine.

  @error
  Scenario: Sync is not built yet
    Given the database holds flows
    When a developer runs "way sync"
    Then it prints one line to stderr that starts "sync is not yet implemented"
    And nothing is printed to stdout
    And it exits with status 2
    And the database is not opened or changed

  # Not built yet: way has no server address, no sign-in and no code that sends rows.
  @todo
  Scenario: Push flows to the server
    Given a flow that has changed since it was last synced
    And a flow stored with local_only 1
    When a developer runs "way sync"
    Then the changed flow is sent to the server, with its steps and their matches
    And its synced_at is set to the time of the push
    But the flow with local_only 1 is not sent

  # Not built yet: way has no server address, no sign-in and no code that fetches rows.
  @todo
  Scenario: Pull flows from the server
    Given the server holds a flow that was changed on another machine
    When a developer runs "way sync"
    Then that flow is stored here, with its steps and their matches
    And "way list" shows it
