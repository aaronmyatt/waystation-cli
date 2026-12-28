# aggregate-shape

> Auto-created flow for match

## [Id first, then name](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L143)

A word that is a flow's id picks that flow. Otherwise it is looked for inside the names, and the flow touched last wins.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L143)
```text
   143: resolveFlowId = (db, search) ->
   144:   byId = db.get 'SELECT id FROM flows WHERE id = ? AND archived = 0', [search]
   145:   return byId.id if byId
   146:   byName = db.get """
   147:     SELECT id, name FROM flows
   148:     WHERE name LIKE ? AND archived = 0
   149:     ORDER BY updated_at DESC
   150:     LIMIT 1
   151:   """, ["%#{search}%"]
   152:   return byName.id if byName
   153:   throw new Error "No flow found matching \"#{search}\""
```


## [One object for a whole flow](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L158)

`{ flow, matches }`: the flows row, and each step with its code and its note. Show and Export both start from this.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L158)
```text
   158: loadAggregate = (db, flowId) ->
   159:   runStages({ db, flowId }, {}, [loadFlowRow, loadFlowMatchesOrdered, assembleAggregate]).aggregate
```


## [One row per step](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L169)

The match and the note are each packed into one JSON column. The VS Code extension runs the same query, so the shape is shared.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L169)
```text
   169: loadFlowMatchesOrdered = (ctx) ->
   170:   rows = ctx.db.query """
   171:     SELECT
   172:       fm.id AS flow_match_id,
   173:       fm.flows_id,
   174:       fm.matches_id,
   175:       fm.order_index,
   176:       fm.content_kind,
   177:       fm.content_id,
   178:       fm.updated_at AS flow_match_updated_at,
   179:       CASE WHEN m.id IS NOT NULL THEN
   180:         json_object(
   181:           'id', m.id,
   182:           'line', m.line,
   183:           'file_path', m.file_path,
   184:           'repo_relative_file_path', m.repo_relative_file_path,
   185:           'file_name', m.file_name,
   186:           'line_no', m.line_no,
   187:           'grep_meta', m.grep_meta,
   188:           'git_repo_root', m.git_repo_root,
   189:           'git_commit_sha', m.git_commit_sha,
   190:           'git_branch', m.git_branch
   191:         )
   192:       END AS match,
   193:       CASE WHEN sc.id IS NOT NULL THEN
   194:         json_object(
   195:           'id', sc.id,
   196:           'title', sc.title,
   197:           'body', sc.body,
   198:           'file_path', sc.file_path
   199:         )
   200:       END AS step_content
   201:     FROM flow_matches fm
   202:     LEFT JOIN matches m ON m.id = fm.matches_id
   203:     LEFT JOIN step_contents sc ON sc.id = fm.content_id
   204:     WHERE fm.flows_id = ? AND fm.archived = 0
   205:     ORDER BY fm.order_index ASC
   206:   """, [ctx.flowId]
   207:   { ctx..., rows }
```


## [name leads the keys](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L211)

Key order shows in `show --json`. `name` has always come first, and the recorded output holds it there.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L211)
```text
   211: assembleAggregate = (ctx) ->
   212:   aggregate = { flow: { name: '' }, matches: [] }
   213:   jpSet aggregate, "/flow/#{key}", value for key, value of ctx.flow
   214:   jpSet aggregate, P.appendMatch, stepFromRow row for row in ctx.rows
   215:   { ctx..., aggregate }
```


## [Undefined keys vanish](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L219)

A note has no `match` and a bare capture has no `step_content`. Leaving them undefined drops the keys from the JSON.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L219)
```text
   219: stepFromRow = (row) ->
   220:   flow_match_id: row.flow_match_id
   221:   flows_id: row.flows_id
   222:   matches_id: row.matches_id ? undefined
   223:   order_index: row.order_index
   224:   content_kind: row.content_kind
   225:   content_id: row.content_id
   226:   updated_at: row.flow_match_updated_at
   227:   match: if row.match then JSON.parse row.match else undefined
   228:   step_content: if row.step_content then JSON.parse row.step_content else undefined
```


## [Paths, not properties](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L112)

Stories read the aggregate through these paths, so a renamed field is a one-line change.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L112)
```text
   112: P =
   113:   flowId: '/flow/id'
   114:   flowName: '/flow/name'
   115:   flowDescription: '/flow/description'
   116:   flowUpdatedAt: '/flow/updated_at'
   117:   matches: '/matches'
   118:   appendMatch: '/matches/-'
   119:   matchKind: (i) -> "/matches/#{i}/content_kind"
   120:   matchFilePath: (i) -> "/matches/#{i}/match/file_path"
   121:   matchLineNo: (i) -> "/matches/#{i}/match/line_no"
   122:   stepTitle: (i) -> "/matches/#{i}/step_content/title"
```


## [Append with a dash](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L89)

`/matches/-` means one past the end. Paths through `__proto__` are ignored, so stored data can never reach a prototype.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big_helpers.coffee#L89)
```text
   89: jpSet = (object, pointer, value) ->
   90:   throw new Error 'Invalid input object.' unless typeof object is 'object'
   91:   parts = compilePointer pointer
   92:   part = ''
   93:   position = 1
   94:   while position < parts.length
   95:     return object if parts[position] in ['constructor', 'prototype', '__proto__']
   96:     part = untilde parts[position++]
   97:     hasNext = position < parts.length
   98:     if typeof object[part] is 'undefined'
   99:       part = object.length if Array.isArray(object) and part is '-'
   100:       if hasNext
   101:         next = parts[position]
   102:         # A number or `-` next means the missing piece is an array.
   103:         object[part] = if (next isnt '' and next < Infinity) or next is '-' then [] else {}
   104:     break unless hasNext
   105:     object = object[part]
   106:   old = object[part]
   107:   if value is undefined then delete object[part] else object[part] = value
   108:   old
```


## [show --json prints it](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L901)

As it is. `micro-workbench` reads `line_no` and `file_path` from this output.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L901)
```text
   901: showFlow = (input, deps) ->
   902:   throw new Error 'show: missing <flowId> argument' unless input.flow
   903:   db = openDb deps
   904:   aggregate = loadAggregate db, resolveFlowId db, input.flow
   905:   return { stdout: "#{JSON.stringify aggregate, null, 2}\n" } if input.json
   906:   return { stdout: rawSummary aggregate } if input.raw
   907:   showInTerminal generateFlowMarkdown(aggregate, { export: no, noInlineLinks: yes }), deps
```


## [--raw reads through the paths](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L921)

A step with a title is stored as a note, so it is listed by its title, not its file.



[View on GitHub](https://github.com/aaronmyatt/waystation-cli/blob/ef239c355b710a6129e4289ce2320e8fb294244b/src/big.coffee#L921)
```text
   921: rawSummary = (aggregate) ->
   922:   lines = ["# #{jpGet aggregate, P.flowName}", "  id: #{jpGet aggregate, P.flowId}"]
   923:   description = jpGet aggregate, P.flowDescription
   924:   lines.push "  description: #{description}" if description
   925:   lines.push "  updated_at: #{jpGet aggregate, P.flowUpdatedAt}", ''
   926:   steps = jpGet(aggregate, P.matches) ? []
   927:   lines.push "Steps (#{steps.length}):"
   928:   for step, index in steps
   929:     kind = jpGet aggregate, P.matchKind index
   930:     what = if kind is 'match'
   931:       "#{jpGet aggregate, P.matchFilePath index}:#{jpGet aggregate, P.matchLineNo index}"
   932:     else
   933:       jpGet(aggregate, P.stepTitle index) or '(untitled)'
   934:     lines.push "  #{index + 1}. [#{kind}] #{what}"
   935:   lines.join('\n') + '\n'
```

