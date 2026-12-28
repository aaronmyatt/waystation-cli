-- Rows the write session cannot make through `way`, and fixed timestamps.
--
-- The golden harness (tests/support/golden.coffee) applies this file after
-- the write session and before it saves the database as session.json. It
-- makes two things true:
--
--   1. The saved database holds every stored shape `way` must still read:
--      a note with no code, steps in two older context formats, a step with
--      no context, an archived flow, an empty flow, and flows whose
--      timestamps are ISO, missing, or unreadable.
--   2. No timestamp or default name depends on when the session ran, so
--      recording twice gives the same file.
--
-- Ref: https://sqlite.org/lang_datefunc.html

-- A flow made by the first `way add` is named after the moment it was made.
UPDATE flows
SET name = 'New Flow 2026-01-01T00:00:0' || rowid || '.000Z'
WHERE name LIKE 'New Flow %';

-- ── A flow in older formats ──────────────────────────────────────────────

INSERT INTO flows (id, name, description, git_repo_root, git_commit_sha, git_branch, archived, local_only)
VALUES ('flow-old-formats', 'old formats',
        'Steps written by **older** versions, with a [link](https://example.com).',
        'acme/old', 'abc1234', 'main', 0, 0);

INSERT INTO step_contents (id, kind, title, body)
VALUES ('content-note', 'note', 'Just a note',
'A paragraph with `code`, **strong** and *emphasis*,
wrapped over two lines.

- one
- two with `code`

1. first
2. second

```sh
way list
```

An [unsafe link](javascript:alert(1)) and a [safe one](https://example.com/a).');

INSERT INTO step_contents (id, kind, title, body)
VALUES ('content-untitled', 'note', NULL, 'A note with a body and no title.');

INSERT INTO matches (id, line, file_path, repo_relative_file_path, file_name, line_no, grep_meta,
                     git_repo_root, git_commit_sha, git_branch)
VALUES
  ('match-legacy-context', 'b = 2', '/old/calc.py', 'old/calc.py', 'calc.py', 3,
   '{"file":"old/calc.py","line":3,"before":"a = 1","match":"b = 2","after":"c = 3","language":"python"}',
   'acme/old', 'abc1234', 'main'),
  ('match-legacy-raw', 'raw line', '/old/raw.txt', 'old/raw.txt', 'raw.txt', 7,
   '{"raw":"  some raw grep output  "}',
   'acme/old', 'abc1234', 'main'),
  ('match-not-json', 'odd line', '/old/odd.txt', 'old/odd.txt', 'odd.txt', 2,
   'not json at all',
   'acme/old', 'abc1234', 'main'),
  ('match-no-context', 'bare line', '/old/bare.rb', 'old/bare.rb', 'bare.rb', 9,
   NULL,
   '/not/a/github/slug', NULL, 'trunk'),
  ('match-no-start', 'second', '/old/window.go', 'old/window.go', 'window.go', 20,
   '{"context_lines":["first","second","third"],"language":"go"}',
   'acme/old', NULL, 'main');

INSERT INTO flow_matches (id, flows_id, matches_id, order_index, content_kind, content_id, archived)
VALUES
  ('step-note', 'flow-old-formats', NULL, 0, 'note', 'content-note', 0),
  ('step-legacy-context', 'flow-old-formats', 'match-legacy-context', 1, 'match', 'match-legacy-context', 0),
  ('step-legacy-raw', 'flow-old-formats', 'match-legacy-raw', 2, 'match', 'match-legacy-raw', 0),
  ('step-not-json', 'flow-old-formats', 'match-not-json', 3, 'match', 'match-not-json', 0),
  ('step-no-context', 'flow-old-formats', 'match-no-context', 4, 'note', 'content-untitled', 0),
  ('step-no-start', 'flow-old-formats', 'match-no-start', 5, 'match', 'match-no-start', 0),
  ('step-archived', 'flow-old-formats', 'match-legacy-raw', 6, 'match', 'match-legacy-raw', 1);

-- ── Flows that test listing and finding ──────────────────────────────────

INSERT INTO flows (id, name, description, archived, local_only)
VALUES
  ('flow-empty', 'empty flow', '', 0, 0),
  ('flow-archived', 'server-archived', 'Archived flows are never listed or found.', 1, 0),
  ('flow-twin-alpha', 'twin alpha', NULL, 0, 0),
  ('flow-twin-beta', 'twin beta', NULL, 0, 1),
  ('flow-iso', 'iso stamped', NULL, 0, 0),
  ('flow-no-time', 'no timestamp', NULL, 0, 0),
  ('flow-odd-time', 'odd timestamp', NULL, 0, 0);

-- ── Fixed timestamps ─────────────────────────────────────────────────────
-- Every row gets a time worked out from its place in the table, so order
-- by `updated_at` is the same on every run.

UPDATE flows SET
  created_at = datetime('2026-01-01 00:00:00', '+' || rowid || ' minutes'),
  updated_at = datetime('2026-02-01 00:00:00', '+' || rowid || ' hours');
UPDATE matches SET
  created_at = datetime('2026-01-01 00:00:00', '+' || rowid || ' minutes'),
  updated_at = datetime('2026-02-01 00:00:00', '+' || rowid || ' hours');
UPDATE flow_matches SET
  created_at = datetime('2026-01-01 00:00:00', '+' || rowid || ' minutes'),
  updated_at = datetime('2026-02-01 00:00:00', '+' || rowid || ' hours');
UPDATE step_contents SET
  created_at = datetime('2026-01-01 00:00:00', '+' || rowid || ' minutes'),
  updated_at = datetime('2026-02-01 00:00:00', '+' || rowid || ' hours');

-- "twin alpha" was touched after "twin beta", so a search for "twin" finds it.
UPDATE flows SET updated_at = '2026-03-02 09:00:00' WHERE id = 'flow-twin-alpha';
UPDATE flows SET updated_at = '2026-03-01 09:00:00' WHERE id = 'flow-twin-beta';
-- The three ways a timestamp can be stored other than SQLite's own.
UPDATE flows SET updated_at = '2026-04-07T13:33:26.423Z' WHERE id = 'flow-iso';
UPDATE flows SET updated_at = NULL WHERE id = 'flow-no-time';
UPDATE flows SET updated_at = 'not a date' WHERE id = 'flow-odd-time';
