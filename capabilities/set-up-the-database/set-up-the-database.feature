Feature: Set up the database
  As a developer new to way, or back after an update
  I want one command that makes the database ready
  So that every other command has tables to read and write

  "way init" makes the folder and the file, lays down the tables, and
  brings an older database up to date. It is safe to run at any time: a
  database that is already there is copied to a backup first, and none of
  its flows are lost. It needs the "sqlite3" program.

  Rule: The database lives in the home folder unless --db says otherwise

    Scenario: Set up in the home folder
      Given there is no folder "~/.waystation"
      When a developer runs "way init"
      Then the folder is made and the database is stored at "~/.waystation/way.db"
      And it has the tables flows, matches, flow_matches, step_contents, flow_history, tags and flow_tags
      And it is set to write-ahead logging, journal_mode "wal"
      And it prints "Initialised at " and the full path of the database
      And it exits with status 0

    Scenario: Set up at a path given with --db
      Given the folder "/work/alt" is there and holds no database
      When a developer runs "way init --db /work/alt/way.db"
      Then the database is stored at "/work/alt/way.db"
      And it prints: Initialised at /work/alt/way.db
      And no database is made or changed at "~/.waystation/way.db"
      But the folder "~/.waystation" is still made if it was not there

    @error
    Scenario: No home folder and no --db
      Given neither HOME nor USERPROFILE is set
      When a developer runs "way init"
      Then it prints to stderr: Error: Cannot resolve database path: $HOME is unset and no dbPath given.
      And it exits with status 1

  Rule: Setting up again is safe

    Scenario: Set up twice keeps a backup
      Given "way init" has been run before and the database holds 2 flows
      When a developer runs "way init" again
      Then the database file is first copied to a backup beside it, named like "way-backup-1795705062380.db"
      And the number in that name is the time of the copy, in milliseconds
      And the database still holds its 2 flows
      And it prints "Initialised at " and the full path, and exits with status 0
      But the very first "way init" makes no backup, as there is nothing to copy

    Scenario: Only the ten newest backups are kept
      Given the folder "~/.waystation" holds a database and 12 backup files
      When a developer runs "way init"
      Then a 13th backup is made
      And the 3 backups with the oldest times in their names are deleted
      And 10 backups are left

    Scenario: An older database gains the new columns
      Given a database whose flows table has no local_only and no synced_at column
      And it holds a flow named "Old flow"
      When a developer runs "way init" on it
      Then the flows table has both columns
      And "Old flow" is still there, with local_only 0 and synced_at empty

    Scenario: Steps whose code is gone are removed
      Given a row in flow_matches whose matches_id names no row in matches
      And another row in flow_matches that is a note, with no matches_id
      When a developer runs "way init"
      Then the first row is deleted
      And the note row is kept

  Rule: sqlite3 must be installed

    @error
    Scenario: sqlite3 is not installed
      Given the "sqlite3" program is not on the PATH
      When a developer runs "way init"
      Then it prints one line to stderr that starts "Error: sqlite3 CLI not found on PATH. Install it"
      And the line says how to install it on macOS, Ubuntu/Debian, Fedora, Arch and Windows
      And it exits with status 1
      And no database file is made

    Scenario: Narrate the steps with -v
      Given "way init" has been run before
      When a developer runs "way init -v"
      Then it prints these lines in order:
        | [init] Backup created: <full path of the new backup>     |
        | [sqlite] Initialised with WAL mode                       |
        | [sqlite] Applying schema from file: <path of the schema> |
        | [sqlite] Schema applied successfully                     |
        | Initialised at <full path of the database>               |
      And a deleted backup or an added column gets a line of its own, starting "[init]"
      But without "-v" only the last line is printed
