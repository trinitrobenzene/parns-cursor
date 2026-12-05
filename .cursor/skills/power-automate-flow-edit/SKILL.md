---
name: power-automate-flow-edit
description: Step-by-step procedure for creating or editing a Power Automate cloud flow with FlowAgent while keeping solution connection references intact and never guessing Dataverse columns or connector parameters. Use whenever the user wants to add, change or fix a flow, such as adding an action, scope, condition, expression, Try/Catch, email body or trigger filter, reuse or choose a connection reference, build a field provenance table, debug a run, or verify a change, even if they do not name this skill.
---

# Power Automate: create or edit a flow safely

The always-on rule file (`power-automate.mdc`) holds the hard constraints. This skill is the procedure to follow.

New flow: `create_flow` (always standalone / Outside Dataverse) → immediately `power-automate-flow-solution` (`migrateFlows` on the same PPAPI id, like UI Add existing) → then bind connection references with `update_flow` / `preflight_flow` `inSolution: true`. Do not POST a new `workflows` row. Do not clone.

Existing Outside Dataverse flow: same migrate path. Already in Dataverse but another solution: `AddSolutionComponent` only. Already in the target solution: `update_flow`.

## Preconditions
- FlowAgent's current environment is set to the environment I named (non-production). Say which one you are using.
- You know the exact flow (name and ID). If not, list candidates with browse-flows and ask me to choose.
- Keep tool output short: extract the fields you need, summarize in small tables.

## Step 1: Ground truth (before any change)

Every identifier you put in a flow must come from a source you read in this chat. Allowed sources:
1. `get_flow` / flow context of the target flow.
2. Connector and operation tools (get_connector, search_operations, get_operation_details, resolve_params) for operations and parameter names.
3. Dataverse table metadata via read-only GET, for example `EntityDefinitions(LogicalName='<table>')/Attributes?$select=LogicalName,AttributeType,DisplayName`. Option-set labels come from the attribute's OptionSet.
4. Real data from `get_past_trigger_inputs` or `get_run_details`.
5. Values I give you in the chat.

Notes that prevent common mistakes:
- Lookup, Owner and Customer columns appear in outputs as `_<column>_value` (for example `body/_createdby_value`). Their display text is the `@OData.Community.Display.V1.FormattedValue` annotation of that property. Check `AttributeType` before writing an expression.
- "Who created it" is usually the standard `createdby` / `ownerid`, not a custom column. Do not invent a custom column such as `<prefix>_requester`.
- Date-time columns are UTC. Convert to the user's time zone (for Vietnam, UTC+7) before formatting.

Produce a **Field provenance** table: item | value used | source (tool + call). If any row has no source, STOP. If something I asked for does not exist or is ambiguous, list the closest candidates (logical name + type) and ask me to choose. Do not pick, use a placeholder or create a column.

## Step 2: Discover connection references (read-only)

For each connector the flow needs:
1. `get_flow` on the target flow: read its current `connectionReferences`. Also read another flow in the same solution to see which logical names that solution already uses.
2. `resolve_refs` with the connector API names (comma-separated, for example `shared_outlook`) and the environment. It has no solution filter, tries Dataverse then PPAPI, and creates nothing. Discard entries that have only `connectionName`/id: they are direct connections.
3. If nothing usable comes back, query the Dataverse `connectionreferences` table with read-only GETs (match on `connectorid`).

Report a table: connector | logical name | source | bound connectionName | status.

## Step 3: Choose what to reuse, in this order
1. A reference already used by the target flow for that connector.
2. A reference used by another flow in the same solution.
3. A reference from another solution or of unknown origin: only with my confirmation, and name its solution.

Use a reference only if its bound connection is Connected (`test_connection`). If broken, tell me before using `fix_connection`.

## Step 4: Create a new reference only as a last resort
If nothing suitable exists, tell me: the connector, why nothing could be reused, and how you would create it. Wait for my approval. Create it in the same solution as the flow, with the publisher prefix and a descriptive name, then repeat step 2 to confirm it is bound to a Connected connection. Never create it silently.

## Step 5: Design checks before applying

Look at the change you are about to make and fix these before asking for approval:
- Do not add a Condition that repeats what the trigger filter already checks (for example a status filter on the Dataverse trigger).
- Put dependent reads (such as Get a row by ID) inside the Try scope, so a failure there reaches Catch.
- The Catch branch should notify through a different channel or connection than the action it protects. If the same mail connection is down, the alert fails too.
- Do not hard-code environment URLs or environment names in email text; prefer environment variables of the solution.
- Outlook.com (personal) connections have a daily sending limit and throttle quickly (HTTP 429). For real flows prefer Office 365 Outlook with a company or shared mailbox, and test with a single recipient.
- **Inputs and respond-outputs must stay visible in the designer, not only in code view.** Applies to child flows (`kind: "Button"` / Run a Child Flow), canvas-app triggers (`kind: "PowerApp"` or `"PowerAppV2"`), and any flow that takes input or returns values to a parent / app (`Response` with `kind: "PowerApp"` — Respond to a PowerApp or flow). Designer hides a field when `title` or `"x-ms-dynamically-added": true` is missing even if the JSON still has the property.

  On **every trigger input** (`schema.properties` / `triggerOutputs` properties) **and every Response output** (`inputs.schema.properties` / body keys), set and keep:

```json
"title": "<same name as the property key>",
"x-ms-dynamically-added": true,
"x-ms-context-hint": "text"
```

  Never hide those fields: do not set `x-ms-visibility` to `internal` or `advanced`, do not set `x-ms-hidden`, and do not drop `title` / `x-ms-dynamically-added` on save. After apply, `get_flow` must still have these on each input and output; if code view has a field the designer does not, restore the three properties and save again.
- **Respond body: stringify types the parent/app cannot take.** Respond to a PowerApp or flow only surfaces scalar text (and similar simple types) in the designer. Do not put `array`, `object`, or other unsupported types in the Response schema. Before the Response action, convert with `json(...)` (or `string(...)` if it is already a primitive) so the output property is `"type": "string"` with the same `title` / `x-ms-dynamically-added` / `x-ms-context-hint` as above. Tell the parent or canvas app to parse with `json()` (Power Fx `ParseJSON` for apps). Do not leave a nested object/array in `body` while declaring `type: string` — the value sent must already be the string.

## Step 6: Apply
- Brand new flow: warn that `create_flow` is standalone, create it, then `migrateFlows` via `power-automate-flow-solution` before further edits.
- Existing solution flow: `update_flow` only. Never `copy_flow`.
- Pass `connectionRefs` with BOTH `connectionReferenceLogicalName` and `connectionName` for every entry. `preflight_flow` returns "block" when `connectionName` is missing. Omitting the logical name leaves Embedded connections.
- Run `preview_update` first. Report only: actions added/removed/changed, trigger changed or not, and connectionReferences added/removed/changed (these should be empty unless I asked for a new connector). Wait for my confirmation.
- Run `validate_flow`, then `preflight_flow` with `inSolution: true` and the same `connectionReferences`. Apply only if `overall` is "ready".

## Step 7: Verify
- `get_flow` again: every connector still uses a connection reference (logical names like `<prefix>_...`), no embedded connections, and the flow is still in its solution. Report any difference from the preview.
- Ask me to open the flow in the new designer: the warning about using a connection instead of a connection reference must not appear. For child / canvas-app flows, every trigger input and every Respond output must appear as named fields in the UI, not only in code view.
- Ask me to trigger one run, then read it with `get_run_details` / `get_run_actions`: status of each action, retries, errors. Confirm every dynamic expression resolved to a real, non-null value. Report null or empty values as failures and go back to Step 1 instead of guessing another field.
- Note the flow state (On/Off). Do not turn it on or off unless I ask.

## Report format (max 8 lines)
Environment, flow, what changed, connection references used, preflight result, run result, flow state, anything left for me to do.

## Troubleshooting

| Symptom | Likely cause | Action |
|---|---|---|
| Designer warns mixed / "uses a connection instead of a connection reference" | Still Outside Dataverse, or `update_flow` rewrote Embedded connections | Do not copy. `migrateFlows` if not in a solution. Then `update_flow` with both logical name and `connectionName` |
| Run stuck on a mail action, retry history shows 429 | Throttling by the mail connector (Outlook.com daily limit) | Wait, test with one recipient, switch connector for real flows |
| `preflight_flow` returns "block" | `connectionName` missing for a reference | Pass both logical name and `connectionName` |
| Expression returns null | Wrong column or lookup path | Back to Step 1; use metadata and a real run's data |
| Catch alert never arrives | Catch uses the same failing connection | Use another channel or connection |
| Child-flow / canvas-app field in code view but missing in the designer | Input or Response schema missing `title` and/or `"x-ms-dynamically-added": true` | Restore `title`, `"x-ms-dynamically-added": true`, `"x-ms-context-hint": "text"` on that property; remove hide flags |
| Parent / app cannot bind Respond output, or schema type array/object | Respond to a PowerApp or flow does not surface those types | Stringify with `json(...)` (schema `"type": "string"`); parent/app parses with `json()` / `ParseJSON` |

## Not verified (tell me if it fails)
- Whether `validate_flow` / `preflight_flow` check that Dataverse columns exist. Do not rely on them for that: use the provenance table and the test run.
- Whether FlowAgent has a dedicated metadata tool. If not, use read-only Dataverse GET requests with `az rest --resource <org url>` and never print the token.
