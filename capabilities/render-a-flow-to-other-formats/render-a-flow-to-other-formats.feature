Feature: Render a flow to other formats
  As a developer who wants to hand a route to someone else
  I want a flow as a web page, a slide deck, a PDF, a diagram or an editor tour
  So that people can read the route without way or its database

  These are separate scripts, not way commands, and this story only points
  at them. Each one asks way for the flow with "way export <flow> --json"
  and lays that view out; none of them reads the database. They run as
  "html.coffee <flow>", "marp.coffee <flow>" and "typst.coffee <flow>", and
  there are Mermaid and CodeTour outputs too. Flow text is never run as markup.

  Rule: Every renderer reads the exported view

    Scenario: Render a flow named by id or name
      Given a flow named "Server boot path" in the database at "/work/alt/way.db"
      When a developer runs "html.coffee 'Server boot' --db /work/alt/way.db"
      Then the script runs "way export 'Server boot' --json --db /work/alt/way.db" and reads the view it prints
      And it prints the page to stdout and exits with status 0
      And the id of the flow works in place of the name, as way takes either
      And when WAY_BIN is set, the program it names is run in place of "way"

    Scenario: Render a flow piped in
      Given a flow named "Server boot path"
      When a developer runs "way export 'Server boot' --json | html.coffee -"
      Then the script reads the view from stdin and does not run "way" itself
      And it prints the same page as "html.coffee 'Server boot'"
      And "marp.coffee -" and "typst.coffee -" read stdin the same way

    Scenario: Write to a file with -o
      Given a flow named "Server boot path"
      When a developer runs "marp.coffee 'Server boot' -o deck.md"
      Then the file "deck.md" holds the deck
      And nothing is printed to stdout
      And it exits with status 0

    @error
    Scenario: The flow cannot be found
      Given no flow matches "x", so way prints "Error: No flow found matching "x"" and exits with status 1
      When a developer runs "typst.coffee x"
      Then it prints to stderr: typst.coffee: Error: No flow found matching "x"
      And nothing is printed to stdout
      And it exits with status 1

    @error
    Scenario: way is not installed
      Given no program named "way" is on the PATH and WAY_BIN is not set
      When a developer runs "html.coffee x"
      Then it prints to stderr: html.coffee: cannot find `way` (install waystation, or set WAY_BIN)
      And it exits with status 1

    @error
    Scenario: Arguments that cannot be read
      Given a flow named "Server boot path"
      When a developer runs "marp.coffee" with no flow named
      Then it prints "marp.coffee: expected exactly one <flowId>" to stderr, and the usage text after it
      And nothing is printed to stdout
      And it exits with status 1
      And a value that is not allowed, as in "html.coffee - --paper B5", prints: html.coffee: --paper must be A4 or Letter, not B5
      But "--help" is not a failure: it prints the usage text to stdout and exits with status 0

    @error
    Scenario: Input that is not the exported view
      Given a flow named "Server boot path"
      When a developer runs "way show 'Server boot' --json | html.coffee -"
      Then it prints to stderr: html.coffee: expected render-ready JSON: use `way export <flow> --json`
      And nothing is printed to stdout
      And it exits with status 1
      And input that is not JSON at all prints, for example: marp.coffee: the flow is not valid JSON

  Rule: HTML is one self-contained page

    Scenario: One section and one rail link per step
      Given the flow "Server boot path" has three steps: "Boot" at "src/server.ts:5", "Query" at "src/q.sql:1-2" and the note-only step "Wrap up"
      When a developer runs "html.coffee 'Server boot'"
      Then the page has a section with the id "step-1", "step-2" and "step-3"
      And its side rail has a link to each: "#step-1", "#step-2" and "#step-3"
      And it has two code blocks, as "Wrap up" has no code
      And one code row is marked as the focal line, line 5 of "Boot"; the range "Query" has none
      And the page holds no "<script", "<link" or "<img" tag, so it loads nothing from anywhere

    Scenario: Hostile text is escaped
      Given a flow whose name is: <script>alert(1)</script> "q"
      And its one step is titled: say "hi" <b> # & `x`
      And the note of that step is: [bad](javascript:alert(1)) <img src=x>
      And the code line of that step is: const a = "</code><script>";
      When a developer renders the flow with "html.coffee"
      Then the name is written as "&lt;script&gt;alert(1)&lt;/script&gt;"
      And the page holds no "<script", "<img" or "<b>" tag
      And no link on the page has an address that starts "javascript:"

    Scenario: Code is coloured by language
      Given a step in a TypeScript file whose code line is: const a = "b"; // c
      When a developer renders the flow with "html.coffee"
      Then the line is written as: <span class="k">const</span> a = <span class="s">&quot;b&quot;</span>; <span class="c">// c</span>
      And code in a language the page does not know is only escaped, so "a < b" is written "a &lt; b"
      And with "--no-highlight" no code is coloured

    Scenario: The page prints to paper
      Given the flow "Server boot path" has three steps, two of them with a few lines of code
      When a developer runs "html.coffee 'Server boot'"
      Then the style of the page asks for colours to print as shown, with "print-color-adjust:exact"
      And the dark colours are for screens only, under "@media screen and (prefers-color-scheme:dark)"
      And the paper is A4, "@page{size:A4;", with a footer that counts pages: counter(page) " / " counter(pages)
      And with "--paper Letter" the paper is "@page{size:Letter;"
      And a code block of up to 30 lines is kept whole on one sheet, while a longer one may split

    Scenario: A flow name cannot break the print footer
      Given a flow whose name is: a "q" \ </style>
      When a developer renders the flow with "html.coffee"
      Then the name in the footer of the printed page reads: a \"q\" \\ \3c /style>
      And a line break in a name is written there as one space
      And the page holds just one "</style>", the one that ends its own style

  Rule: Marp is one slide per step

    Scenario: Title, route, then steps
      Given the flow "Server boot path" has three steps: "Boot" at "src/server.ts:5", "Query" at "src/q.sql:1-2" and the note-only step "Wrap up"
      When a developer runs "marp.coffee 'Server boot'"
      Then the output starts with the lines "---" and "marp: true"
      And the deck has 5 slides, split by "---" lines: a title slide, a route slide, then one slide per step
      And the title and route slides carry "<!-- _paginate: skip -->", so the page number on a step's slide is the number of the step
      And code that holds three backticks in a row is fenced with four

    Scenario: The route links to every slide
      Given the flow "Server boot path" has three steps: "Boot" at "src/server.ts:5", "Query" at "src/q.sql:1-2" and the note-only step "Wrap up"
      When a developer runs "marp.coffee 'Server boot'"
      Then the route slide, headed "## Route", lists:
        """
        1. [Boot](#3) `src/server.ts:5`
        2. [Query](#4) `src/q.sql:1-2`
        3. [Wrap up](#5)
        """
      And "#3" is the third slide of the deck, as the title is slide 1 and the route is slide 2
      But a flow of one step has no route slide: its deck is a title slide and one step slide

    Scenario: A code panel shows line numbers and the focal row
      Given the flow "Server boot path" has three steps: "Boot" at "src/server.ts:5", "Query" at "src/q.sql:1-2" and the note-only step "Wrap up"
      And the code stored for "Boot" is lines 2 to 8
      When a developer runs "marp.coffee 'Server boot'"
      Then the slide for "Boot" carries this style, above its code:
        """
        <style scoped>section > pre:last-of-type { --gutter: 4.8em; --ln: "2\A 3\A 4\A 5\A 6\A 7\A 8"; --hit: 3; }</style>
        """
      And "--ln" holds one line number for each code row, and "--hit" 3 is the row of line 5
      And the slide for the range "Query" has "--ln" set to "1\A 2" and "--hit" set to -1, as a range has no focal row
      And the slide for "Wrap up" has no such style, as it has no code

    Scenario: A long listing is trimmed around the focal line
      Given a step whose stored code is 40 lines, from line 100 on, with line 130 as its focal line
      When a developer renders the flow with "marp.coffee"
      Then the slide of that step shows 14 code rows
      And line 130 is one of them, and it is the marked row
      And the header of the slide says "showing 14 of 40 lines"
      And with "--max-lines 6" the slide shows 6 code rows

    Scenario: A long note moves its code to a second slide
      Given a flow of two steps, "First" and "Second", both with code
      And the note of "First" is 16 long paragraphs, which leaves no room for four code rows
      When a developer renders the flow with "marp.coffee"
      Then "First" gets two slides, both headed "## First": its note, then its code
      And the code slide carries "<!-- _paginate: hold -->", so both slides show the same step number
      And the deck has 5 slides: title, route, two for "First" and one for "Second"
      And the route lists "[First](#3)" and "[Second](#5)"

    Scenario: Flow text cannot become markup
      Given a step titled: say "hi" <b> # & `x`
      When a developer renders the flow with "marp.coffee"
      Then the slide of that step is headed: ## say "hi" &lt;b> # & `x`
      And every "<" in a name, a title or a note is written "&lt;", unless it is in a code span or a fenced block
      And so no tag, no "<!--" comment and no "<style>" from a flow reaches Marp

    Scenario: Every slide fits in a real browser
      Given Marp CLI and a Chromium browser are installed
      And a deck of 30 steps made to be hard to fit: very wide code, a long note, a long title, a range, text with markup, and notes that hold code
      When the deck is built with Marp CLI and every slide is measured in the browser, with no window shown
      Then no slide has content past its content area, which ends 1216 px across and 668 px down on a slide of 1280 by 720
      And the slide of each step shows the step number in its badge, and "N / 30" as its page count
      And each code panel has one line number per row, level with that row, and its band lies on the focal row
      And no text from the flow has become an element of the page

  Rule: Typst sets a PDF

    Scenario: Every step has every key
      Given the flow "Server boot path" has three steps: "Boot" at "src/server.ts:5", "Query" at "src/q.sql:1-2" and the note-only step "Wrap up"
      When a developer runs "typst.coffee 'Server boot'"
      Then the flow is handed to Typst as data, never as Typst source text
      And every step in that data has the same keys
      And a value that is not known is null, never left out: the "ref" of "Wrap up" is null

    Scenario: Every template compiles
      Given the exported view of a flow of 9 steps, saved as "flow.json" in a folder with the Typst templates
      When the document, the step cards and the route map are each compiled there with "typst compile --input flow=flow.json"
      Then every compile exits with status 0: the document to a PDF, the cards to one SVG per step, the map to one SVG
      And none of them prints a warning
      And the SVG of the route map is not empty

    Scenario: The map is tidy at every size
      Given the exported view of a flow of 9 steps in 6 files, where the last step is a note
      When the route map is compiled with "--input cols=3"
      Then the map has one card per step and one arrow per hop from step to step
      And no two cards overlap, and every card lies inside the picture
      And every arrow is made of straight pieces, up and down or across, and runs through no card
      And steps that follow each other in one file share a box, so the 9 cards sit in 7 boxes
      And all of this holds for "cols=1", "cols=2", "cols=5" and "detail=titles" too, and for "detail=notes" with "cols=2"

    Scenario: The map reads top to bottom
      Given the exported view of a flow of 9 steps
      When the route map is compiled with no "cols" input
      Then the cards stand in one column: all share a left edge, and each starts below the end of the one before
      And every arrow is one straight line that points down
      And the picture is taller than it is wide
      But "--input detail=titles" wraps the cards into 4 columns and "--input detail=notes" into 3, unless "cols" says otherwise

    Scenario: A revisited file gets a second box
      Given a flow of 7 steps that visit "a.ts", "b.ts", "a.ts", "b.ts", "a.ts", "b.ts" and "a.ts", in that order
      When the route map is compiled with "--input cols=3"
      Then the map has 7 boxes, named in that same order
      And no arrow runs back to an earlier box
      And no two cards overlap and no arrow runs through a card

    Scenario: Empty and one-step flows compile
      Given a flow named "Empty" that has no steps
      When the route map is compiled for it
      Then the compile exits with status 0
      And for a flow of one step, the map has one card and no arrow

    Scenario: Write a PDF
      Given "typst" is installed
      And a flow named "Server boot path"
      When a developer runs "typst.coffee 'Server boot' -o boot.pdf"
      Then the file "boot.pdf" is a PDF: its first bytes are "%PDF-"
      And the only line on stdout is the full path of "boot.pdf"
      And nothing is printed to stderr, and it exits with status 0
      And with no "-o", the PDF is named after the flow and put in the folder the script is run from: "server-boot-path.pdf"

  Rule: Mermaid and CodeTour are plain text

    Scenario: A node per step and a box per file
      Given the flow "Server boot path" has three steps: "Boot" at "src/server.ts:5", "Query" at "src/q.sql:1-2" and the note-only step "Wrap up"
      When a developer renders the flow as Mermaid
      Then the diagram starts:
        """
        %% Waystation flow: Server boot path
        flowchart TD
          subgraph f1["src/server.ts"]
            s1["1 · Boot<br/>L5"]
          end
          subgraph f2["src/q.sql"]
            s2["2 · Query<br/>L1-2"]
          end
          s3(["3 · Wrap up"])
          s1 --> s2
          s2 --> s3
        """
      And so there is one node per step, one arrow per hop, and one "subgraph" box per file
      And the note-only step stands outside the boxes, as a rounded node
      And it ends with a "click" line for each step that has a GitHub address, so none for "Wrap up"

    Scenario: Quotes cannot close a label
      Given a step titled: say "hi" <b> # & `x`
      When a developer renders the flow as Mermaid
      Then the line of that step's node holds just two double quotes, the pair round its label
      And inside the label the title reads: say #quot;hi#quot; #lt;b#gt; #35; #amp; `x`

    Scenario: A tour step per waypoint
      Given the flow "Server boot path" has three steps: "Boot" at "src/server.ts:5", "Query" at "src/q.sql:1-2" and the note-only step "Wrap up"
      And the flow was captured at commit "548903b08ca7a7e7cdb9fbbc1b8f957c622e4dc2"
      When a developer renders the flow as a CodeTour
      Then it prints a tour as JSON, titled "Server boot path", with 3 steps
      And its "ref" is "548903b08ca7a7e7cdb9fbbc1b8f957c622e4dc2", which pins the tour to that commit
      And the step "Boot" has "file" "src/server.ts" and "line" 5
      And the range "Query" has "line" 2, its last line, and a "selection" that starts at line 1, character 1
      And the step "Wrap up" has only a "title" and a "description"
