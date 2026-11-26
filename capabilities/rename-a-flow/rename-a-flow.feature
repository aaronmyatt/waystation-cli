Feature: Rename a flow
  As a developer whose new flow was named "New Flow" and a time
  I want to give it a name that says what the route is about
  So that I can find it in the list, and call it up by part of its name

  The flow is named by its whole id. Part of a name is not enough here,
  unlike "way show" and "way export". Every word after the id is taken as
  the new name.

  Scenario: Rename a flow
    Given a flow with id "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23", named "New Flow 2026-11-26T14:58:12.399Z"
    When a developer runs "way rename 3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23 'Server boot path'"
    Then it prints: Renamed flow 3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23 → "Server boot path"
    And the flow's name is stored as "Server boot path"
    And its updated_at is set to the time now, so it moves to the top of "way list"
    And it exits with status 0

  Scenario: A name of several words needs no quotes
    Given a flow with id "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23"
    When a developer runs "way rename 3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23 Server boot path"
    Then the flow's name is stored as "Server boot path", the words joined by single spaces
    And it prints: Renamed flow 3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23 → "Server boot path"

  @error
  Scenario: No flow has that id
    Given a flow named "Server boot path", and no flow with the id "boot"
    When a developer runs "way rename boot Startup"
    Then it prints to stderr: Error: Flow not found: boot
    And it exits with status 1
    And no flow's name changes
    And an archived flow is not found either

  @error
  Scenario: No id given
    Given a flow named "Server boot path"
    When a developer runs "way rename" with nothing after it
    Then it prints to stderr: Error: rename: missing <flowId> argument
    And it exits with status 1
    And the flow keeps its name

  @error
  Scenario: No new name given
    Given a flow with id "3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23"
    When a developer runs "way rename 3f2a9c1e-5b7d-4e2a-9c61-0d8e4f7a1b23"
    Then it prints to stderr: Error: rename: missing <newTitle> argument
    And it exits with status 1
    And the flow keeps its name
