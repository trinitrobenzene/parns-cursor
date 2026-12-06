# Frame: child flow, Respond as string

Checklist for `flows/<slug>.json`. Fill every slot from the provenance table.

- Trigger: `type` Request, `kind` Button (Run a Child Flow). Not `kind` Http.
- Every trigger input property has `title` (same as the key), `x-ms-dynamically-added` true, and `x-ms-context-hint` text.
- Response action: `kind` PowerApp. Every output property is `type` string and has the same three fields.
- Body value is already a string: `json(...)` for an object or array, `string(...)` for a primitive. The parent parses with `json()` or Power Fx `ParseJSON`.
- `connectionRefs`: only the connectors this child actually calls. Both fields each. Empty when the child has no connector.
