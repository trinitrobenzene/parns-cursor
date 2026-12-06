---
name: power-automate-flow-shapes
description: Choose a Power Automate flow frame, fill its template, and write the PP Builder handoff. Use when scaffolding a flow, picking a template, or handing a new flow to a Power Platform builder, even if they do not name this skill.
---

# Flow frames and handoff

`power-automate-scaffold` runs the order. `power-automate-flow-file` writes `flows/<slug>.json`. This skill picks the frame and the handoff. Repo skills win over user skills `build-flow` and `create-flow`.

## Pick one frame
Ask with the question tool when the request matches more than one. Include Cancel.

| Frame | Template | Use |
|---|---|---|
| Dataverse row, Try/Catch, email | `templates/dataverse-try-catch.md` | A Dataverse trigger, a Try scope, a Catch email on another connection |
| Child flow | `templates/child-respond.md` | Manual trigger, Respond as a string the parent can see |
| String environment variable | `templates/env-var-string.md` | Bind one existing String variable, no new variable |

Read the template file. Copy its checklist into the flow file. Every name in the checklist comes from provenance. The template has no table names and no connection names to reuse.

## Handoff for the PP Builder
Ask for the input before `create_flow`. Write the output only after step 9 of `power-automate-scaffold`, from `get_flow` and `get_flow_context`.

Input:

| Field | Source |
|---|---|
| Flow display name | This chat |
| Trigger | This chat, plus operation id from `get_operation_details` |
| Connector API name | This chat, confirmed with `get_connector` |
| Dataverse table logical name | Metadata read in this chat, or omitted when the frame has no table |
| Environment variable schema name | Definition GET in this chat, or omitted |

Output:

| Field | Source |
|---|---|
| PPAPI id | `create_flow` / `get_flow` |
| `workflowid` | `get_flow_context` after migrate |
| Solution unique name | Confirmed solution, matched on `get_flow_context` |
| Connection reference logical names | `get_flow` after rebind |
| Environment variable schema names | `get_flow` parameters after rebind |

Leave a blank output cell blank. Do not invent an id.
