# Frame: bind one String environment variable

Checklist for `flows/<slug>.json`. Fill every slot from the provenance table.

- The variable already exists. Schema name, display name, and type come from the environment-variable definition GET. Type is `100000000` (String). Any other type: stop and copy a parameter from `get_flow`.
- The variable is a component of the confirmed solution. No row: stop.
- Current value from the value row, otherwise the definition default. Both empty: stop. Never write a Secret into the file.
- Parameter key is `<displayname> (<schemaname>)` with both strings unchanged, unless an existing flow parameter already has this `metadata.schemaName`. On a hit, copy that parameter block.
- Expression: `@parameters('<same key>')`.
- `connectionRefs`: the connectors the flow actually calls, both fields each.
