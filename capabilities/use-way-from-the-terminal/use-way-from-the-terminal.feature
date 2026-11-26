Feature: Use way from the terminal
  As a developer, or a script, that calls way
  I want the same help, options and error shape from every command
  So that I can learn the tool from the tool, and trust its exit status

  This story is about the command line itself, not about any one command:
  the usage text, the version, the options every command shares, and how a
  failure is printed. What each command does is told in its own story.
  Exit status 0 means it worked and 1 means it failed.

  Scenario: Show the usage with --help
    Given way is installed, with or without a database
    When a developer runs "way --help"
    Then it prints the usage text to stdout, starting with the line "way — waystation CLI"
    And the text lists the commands init, list, show, export, add, rename and sync
    And it lists the global options "--db", "-v, --verbose", "-V, --version" and "-h, --help"
    And it exits with status 0
    And "-h" does the same, and so does "--help" after a command, as in "way list --help", which runs nothing

  Scenario: No command shows the usage and fails
    Given way is installed, with or without a database
    When a developer runs "way" with nothing after it
    Then it prints the same usage text to stdout
    And it exits with status 1

  Scenario: Print the version
    Given way is installed, and no database has been set up
    When a developer runs "way --version"
    Then it prints "0.0.1" and nothing else
    And it exits with status 0
    And "-V" does the same

  Scenario: Use another database with --db
    Given a database set up at "/work/alt/way.db" that holds one flow, "Alt flow"
    And the database at "~/.waystation/way.db" holds other flows
    When a developer runs "way list --db /work/alt/way.db"
    Then only "Alt flow" is listed
    And "~/.waystation/way.db" is not read
    And "--db" may stand before the command too, as in "way --db /work/alt/way.db list"
    And init, show, export, add and rename take "--db" the same way

  Scenario: An error is one line
    Given no flow has the id "zzz" or has "zzz" in its name
    When a developer runs "way show zzz"
    Then stderr holds just one line: Error: No flow found matching "zzz"
    And nothing is printed to stdout
    And it exits with status 1

  Scenario: Show the stack with -v
    Given no flow has the id "zzz" or has "zzz" in its name
    When a developer runs "way show zzz -v"
    Then it prints to stderr: Error: No flow found matching "zzz"
    And the stack trace of the error follows on stderr
    And it exits with status 1

  @error
  Scenario: An unknown command
    Given way has no command named "frob"
    When a developer runs "way frob"
    Then it prints "Unknown command: frob" and an empty line to stderr
    And it prints the usage text to stdout
    And it exits with status 1

  # New with the move to Node: before it, an option that way does not know was dropped without a word.
  @error
  Scenario: An unknown option
    Given the database holds flows
    When a developer runs "way list --jsno"
    Then stderr holds just one line, which starts "Error:" and names "--jsno"
    And no flows are listed
    And it exits with status 1

  # New with the move to Node: before it, "--title" with nothing after it was read as no title at all.
  @error
  Scenario: An option without its value
    Given a file "src/a.ts"
    When a developer runs "way add src/a.ts:1 --title"
    Then stderr holds just one line, which starts "Error:" and says "--title" needs a value
    And nothing is saved
    And it exits with status 1
