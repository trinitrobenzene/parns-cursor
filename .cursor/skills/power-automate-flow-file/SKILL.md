---
name: power-automate-flow-file
description: Write a Power Automate cloud flow as flows/<slug>.json and send that file to create_flow and update_flow. Use when scaffolding a flow, saving a flow definition as a file, or the user mentions a flow JSON file, even if they do not name this skill.
---

# Flow definition file

The always-on rule owns connection references. `power-automate-scaffold` owns the order. `power-automate-flow-shapes` owns which frame to copy. This skill only writes and reloads the file.

## File
- Path: `flows/<slug>.json`. `<slug>` is the flow display name, lowercase, spaces as hyphens. One file per flow.
- The file keeps `connectionReferenceLogicalName` on every connector. `create_flow` drops it. The file is the copy used again at rebind.
- Identifiers come from the provenance table in this chat. No invented table, column, operation, email, or connection reference.

## Shape

```json
{
  "name": "<display name>",
  "definition": {},
  "connectionRefs": {}
}
```

`definition` is the Logic Apps definition (`parameters`, `triggers`, `actions`). `connectionRefs` is the object passed to `create_flow` and `update_flow`. Each entry has `connectionName` and `connectionReferenceLogicalName`. JSON property rules for inputs, Respond outputs, and String environment variables are in the rule `power-automate-flow-json`.

## Order
1. Provenance table is already in the chat. A row with no source: stop.
2. Copy the matching frame from `power-automate-flow-shapes` templates. Replace every placeholder from provenance.
3. Write `flows/<slug>.json`.
4. `validate_flow` on that `definition` and `connectionRefs`. Fix reported errors. Write the file again.
5. `create_flow` uses `name`, `definition`, and `connectionRefs` from the file, state Stopped. Then `get_flow`. A missing logical name here matches the always-on rule.
6. After `migrateFlows`, `update_flow` uses the same file, still containing both reference fields. `get_flow` must show each logical name from the file.
7. If `get_flow` after rebind disagrees with the file, stop and report the difference. Do not edit the file to match a guessed field.

## Edit an existing solution flow
Change `flows/<slug>.json` first, then `preview_update` and `update_flow` from that file. Follow `power-automate-flow-edit`. Do not call `create_flow` again.
