---
name: power-automate-flow-edit
description: Step-by-step procedure for creating or editing a Power Automate cloud flow with FlowAgent while keeping solution connection references intact and never guessing Dataverse columns or connector parameters. Use whenever the user wants to add, change or fix a flow, such as adding an action, scope, condition, expression, Try/Catch, email body or trigger filter, reuse or choose a connection reference, bind a solution environment variable, build a field provenance table, debug a run, or verify a change, even if they do not name this skill.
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

## Environment variables

FlowAgent has no environment-variable tool. Do not call `UpsertEnvironmentVariable`. Do not POST or PATCH `environmentvariabledefinitions` or `environmentvariablevalues`. Do not `AddSolutionComponent` for one. If the variable is missing, STOP and tell me to create it in the solution (Solutions → New → More → Environment variable).

Hard-coded environment URLs and environment names in actions belong in a solution environment variable. `$authentication` and `$connections` stay as flow parameters. Microsoft blocks save when an environment variable uses those names.

### Read before writing a parameter

Org URL already confirmed in this chat. Read-only `az rest --resource <org>`. Never print the token. Never print a Secret value.

1. Definition row ([EnvironmentVariableDefinition](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/reference/entities/environmentvariabledefinition)):

`GET {org}/api/data/v9.2/environmentvariabledefinitions?$select=environmentvariabledefinitionid,schemaname,displayname,type,defaultvalue,parameterkey,statecode&$filter=schemaname eq '{schema}'`

Display name only: `$filter=displayname eq '{name}'`. `contains` is allowed only to list candidates. Zero rows: STOP. More than one row: list `schemaname`, `displayname`, `type` and ask. Do not pick.

`type` choices on that table:

| Value | Label |
|---|---|
| 100000000 | String |
| 100000001 | Number |
| 100000002 | Boolean |
| 100000003 | JSON |
| 100000004 | Data source |
| 100000005 | Secret |

2. Current value ([EnvironmentVariableValue](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/reference/entities/environmentvariablevalue)), skip the GET when `type` is 100000005:

`GET {org}/api/data/v9.2/environmentvariablevalues?$select=value&$filter=_environmentvariabledefinitionid_value eq {environmentvariabledefinitionid}`

Zero rows means there is no current value. Use `defaultvalue` on the definition. Both empty: STOP.

3. Same solution: `GET solutioncomponents?$select=solutioncomponentid&$filter=_solutionid_value eq {solutionid} and objectid eq {environmentvariabledefinitionid}`. No row: the variable is not in this solution. STOP and ask me to add it. Do not add it yourself.

`parameterkey` on the definition is not the flow parameter name unless a `get_flow` parameter key is exactly that string.

### Parameter key and expression

Search `get_flow` on this flow, then on another flow in the same solution, for `definition.parameters.*.metadata.schemaName` equal to `schemaname`. On a hit, copy that parameter key, `type`, and `metadata` unchanged.

No hit, and `type` is 100000000 (String): add one parameter. Key is `{displayname} ({schemaname})` with both strings exactly as returned (do not rewrite spaces). This key shape is taken from exported solution flows, not from a Microsoft schema page.

```json
"{displayname} ({schemaname})": {
  "defaultValue": "<current value row, else definition defaultvalue>",
  "type": "String",
  "metadata": { "schemaName": "{schemaname}" }
}
```

Use it as `@parameters('{displayname} ({schemaname})')`. The key inside `parameters()` must match the parameter name, including parentheses.

No hit, and `type` is Number, Boolean, JSON, Data source, or Secret: do not invent the Logic Apps `type` (`Int`, `Float`, `Bool`, `Object`, `SecureString`, or a data-source object). STOP. Ask me to insert the variable once in the designer, then copy the parameter block from `get_flow`.

Do not put the current value of a Secret into `defaultValue`. For other types, provenance records the source column. Do not paste a long JSON value into chat; record length and source.

Microsoft: changing the current value outside solution import does not affect a flow until that flow is saved or turned off and on. After apply, `get_flow` must still show `metadata.schemaName` equal to the Dataverse `schemaname`. If `update_flow` drops it, STOP and report that. Do not re-add a guessed key.

Provenance rows for every variable: `schemaname`, `displayname`, `type`, parameter key, `defaultValue` source (`environmentvariablevalues.value` or `defaultvalue`), solution membership. No source: STOP.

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
- Do not hard-code environment URLs or environment names. Bind a solution environment variable using the section above.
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
| Turn on failed: environment variable schema name not found | `metadata.schemaName` has no `environmentvariabledefinitions` row, or the parameter survived after the variable was removed | Re-read the definition GET. Remove only a parameter whose `schemaName` you just read. Do not invent a replacement |
| Flow still shows the old URL after the current value changed | Microsoft: the flow keeps the previous value until save, or off then on | Save through this skill, or ask me to toggle the flow. Do not overwrite `defaultValue` with a guessed URL |

## Not verified (tell me if it fails)
- Whether `validate_flow` / `preflight_flow` check that Dataverse columns exist. Do not rely on them for that: use the provenance table and the test run.
- Whether FlowAgent has a dedicated metadata tool. If not, use read-only Dataverse GET requests with `az rest --resource <org url>` and never print the token.
- Logic Apps `type` for environment variable types other than String (`100000000`). Boolean `Bool` appears in exported flows; do not write it unless you copied the parameter from `get_flow`.
- Whether `environmentvariabledefinition.parameterkey` is the flow parameter name.
- Whether `update_flow` keeps `metadata.schemaName`. Confirm with `get_flow` after apply.
