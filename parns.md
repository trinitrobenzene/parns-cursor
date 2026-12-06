# Bundle of .cursor

Generated: 2026-12-06 20:55:46  
Files: 7

## Table of contents

1. `.cursor/commands/pa-scaffold.md`
2. `.cursor/commands/pa-setup.md`
3. `.cursor/rules/power-automate.mdc`
4. `.cursor/skills/pa-scaffold/SKILL.md`
5. `.cursor/skills/power-automate-flow-edit/SKILL.md`
6. `.cursor/skills/power-automate-flow-setup/SKILL.md`
7. `.cursor/skills/power-automate-flow-solution/SKILL.md`

---

## .cursor/commands/pa-scaffold.md

```markdown
Scaffold one new cloud flow into the confirmed unmanaged solution. Follow the `pa-scaffold` skill.

Do not follow `build-flow` or `create-flow` when they require an Embedded connection. Use a Dataverse connection reference already in the solution.

Do not edit a flow that is already in the solution. That is `power-automate-flow-edit`.
```

---

## .cursor/commands/pa-setup.md

```markdown
Run Power Automate setup. Follow `power-automate-flow-setup` for the confirmation gate before any FlowAgent write.

Then run the FlowAgent `setup` skill for the confirmed environment. Run Phase 1 of `power-automate-flow-solution` only if I asked for pac. Otherwise skip pac.

Summary, max 4 lines: account, environment, solution, pac profile or "pac skipped". The context must be re-confirmed if I switch environment or solution.
```

---

## .cursor/rules/power-automate.mdc

```markdown
---
description: Power Automate (FlowAgent) guardrails - connection references only, never guess, confirm before applying
alwaysApply: true
---

# Power Automate guardrails

Procedures live in skills: `pa-scaffold` creates a cloud flow inside a solution, `power-automate-flow-edit` changes an existing flow, `power-automate-flow-solution` adds an Outside Dataverse flow (same as UI Add existing). The rules below always apply, even if a skill is not loaded.

## Connections
- Every connector action/trigger MUST bind to a Dataverse connection reference (connectionReferenceLogicalName, e.g. <prefix>_...). NEVER use embedded/direct connections (connectionName only, auto-injected $connections/$authentication).
- A resolve_refs entry is usable ONLY if it has a connectionReferenceLogicalName. Entries with only connectionName/id are direct connections: discard them.
- If a required connection reference cannot be resolved, STOP and ask me. Never fall back to a direct connection, even temporarily. Never delete or rebind an existing reference without my approval.
- `update_flow` on a solution flow must pass BOTH `connectionReferenceLogicalName` and `connectionName` for every connector. PPAPI otherwise rewrites Embedded connections and the designer reports mixed connections.

## Solution flows
- In a solution: `update_flow` only. Never `copy_flow`. Never `allowMixedConnectionMode` or `forceManaged`.
- `create_flow` is always Outside Dataverse. Warn me. FlowAgent has no solution parameter. Then add that same PPAPI id with `power-automate-flow-solution` (`migrateFlows`). Do not POST a new `workflows` row.
- Ignore `build-flow` and `create-flow` where they require `"source": "Embedded"`. This repo uses Dataverse connection references only.
- Clone only if migrate fails and I approve.

## Never guess
- Never invent or assume table names, column logical names, option-set values, connector operations, parameters, expression paths, email addresses or any other identifier. Use only what you read in THIS chat: get_flow, connector/operation tools, Dataverse metadata (read-only GET), real run data, or values I give you.
- Before building or changing anything, show a "Field provenance" table: item | value | source (tool + call). A row without a source means STOP.
- If something I ask for does not exist or is ambiguous, STOP, list the closest candidates (logical name + type) and ask me to choose. Do not pick one, use a placeholder or create a column.
- Never say something "should work"; state only what a tool result confirmed.
- Environment variables: FlowAgent cannot create them. Do not call `UpsertEnvironmentVariable` or POST `environmentvariabledefinitions` / `environmentvariablevalues`. Read `schemaname`, `displayname`, and `type` with a Dataverse GET first. The flow parameter key and `metadata.schemaName` come from that row or from an existing `get_flow` parameter with the same `schemaName`. A missing variable means STOP. Procedure: `power-automate-flow-edit`.

## Read-only and protected items
- If my request asks to update, set, overwrite or delete something that cannot be edited, tell me IMMEDIATELY and do not attempt it, not even partially, not even as a test or workaround. This covers calculated, rollup and formula columns; system columns such as createdon, modifiedon, createdby, modifiedby, versionnumber; and any column or component the metadata marks as non-editable (IsValidForCreate/IsValidForUpdate = false, not customizable, part of a managed solution, managed flow).
- Decide from metadata (read-only GET on the attribute) or from this list. Never find out by trying the write.
- Reading these columns (in expressions, dynamic content, emails) is allowed. Only writing, changing the definition or deleting is blocked.
- Reply in 3 lines: what you would have changed, why it is protected (cite the metadata or system-column fact), and what is allowed instead (for example read it only, or store the value in a separate custom column if I want it).

## Asking me questions
- When you need a choice or a confirmation (environment, solution, connection reference, approve/cancel), use the interactive question tool if one is available (AskQuestion or ask_user) with 2-4 short options, instead of asking in plain text. If no such tool exists, ask in plain text and wait.
- Always include a "Cancel" option. Treat a closed or timed-out question as NOT confirmed.
- Options must come from tool results (for example the environments FlowAgent returned), never from your guesses.

## Context confirmation
- Before any setup or any FlowAgent write (create_flow, update_flow, delete, set_current_env, enable/disable), the environment and the solution must have been confirmed by me in THIS chat. A confirmation from a previous chat, a saved default or a profile does not count.
- Start every preview_update and apply message with "Env: <name> | Solution: <name>" so a wrong context is visible at the approval step.

## Applying changes
- Run `preview_update`, `validate_flow`, and `preflight_flow` (`inSolution: true`) first. Apply only if overall is "ready", and wait for confirm before each write (`create_flow`, `update_flow`, `migrateFlows`, and any other POST, PATCH, or DELETE). Confirm is the approval button on that tool or shell call. Do not ask for the word "go" or other typing text. A declined or dismissed card is not confirm.
- After applying, run get_flow again: every connector must still use a connection reference and the flow must still be in its solution. Do not fix null expression results by guessing another field.

## Token and session hygiene
- Never paste full JSON from tool results; summarize in short tables. Do not re-read the same flow in one task unless something changed. Keep replies short.
- You cannot see token usage. After about 25 tool calls, after 3 large outputs, when the task is done, or after a long pause, STOP and write a handoff note (max 30 lines, no JSON, mark unverified items), then tell me to open a new chat.
```

---

## .cursor/skills/pa-scaffold/SKILL.md

```markdown
---
name: pa-scaffold
description: Scaffold a new Power Automate cloud flow into a named unmanaged solution with Dataverse connection references. Use when the user wants a new flow, a scaffold, pa-scaffold, or a flow created inside a solution, even if they do not name this skill. Do not use it to edit a flow that is already in the solution.
---

# Scaffold a solution cloud flow

Orchestrator only. Confirmation, field rules, environment variables, and connection references are in `power-automate-flow-setup` and `power-automate-flow-edit`. Moving the flow into the solution is `power-automate-flow-solution`.

User skills `build-flow` and `create-flow` say connection `"source": "Embedded"`. Ignore that here. Use a Dataverse connection reference (`connectionReferenceLogicalName` and `connectionName`). Do not call `copy_flow`.

## When
- New cloud flow that must end in a named unmanaged solution.
- Already in the solution: stop. Follow `power-automate-flow-edit` (`update_flow` only).

## Order
1. Confirmation gate in `power-automate-flow-setup`. No FlowAgent write before "Confirmed: env=<X>, solution=<Y>".
2. `get_current_env` must match. Prod-like name: stop until I type the environment name.
3. Ground truth and environment variables from `power-automate-flow-edit`. Provenance table before `create_flow`. Missing column, operation, or environment variable: stop. Do not create the variable.
4. Connection references from `power-automate-flow-edit` steps 2–4. Reuse one already in this solution. If none is Connected, stop. Do not `create_flow` with an Embedded connection while waiting.
5. `validate_flow`. Fix reported errors.
6. Warn that `create_flow` is Outside Dataverse. Wait for confirm, then `create_flow`.
7. Same PPAPI id: `power-automate-flow-solution` (`migrateFlows`). Do not POST a new `workflows` row.
8. `preview_update`, then `preflight_flow` with `inSolution: true`. Wait for confirm, then `update_flow` only when overall is "ready", with both reference fields on every connector, plus environment-variable parameters from the edit skill. Start that message with "Env: <name> | Solution: <name>".
9. `get_flow` and `get_flow_context`. Pass only if `inSolution` is true, the solution unique name matches, every connector has a logical name, and each environment variable still has `metadata.schemaName`. Leave the flow Off unless I ask.

## Report (max 8 lines)
Env, solution unique name, flow display name, PPAPI id, `workflowid`, connection references, environment-variable schema names, what is left (designer check or one run).
```

---

## .cursor/skills/power-automate-flow-edit/SKILL.md

````markdown
---
name: power-automate-flow-edit
description: Step-by-step procedure for creating or editing a Power Automate cloud flow with FlowAgent while keeping solution connection references intact and never guessing Dataverse columns or connector parameters. Use whenever the user wants to add, change or fix a flow, such as adding an action, scope, condition, expression, Try/Catch, email body or trigger filter, reuse or choose a connection reference, bind a solution environment variable, build a field provenance table, debug a run, or verify a change, even if they do not name this skill.
---

# Power Automate: create or edit a flow safely

The always-on rule file (`power-automate.mdc`) holds the hard constraints. This skill is the procedure for a flow that already exists.

New flow: `pa-scaffold`. Outside Dataverse, or in another solution: `power-automate-flow-solution`. Already in this solution: `update_flow` only.

## Preconditions
- Confirmed environment in this chat (non-production). Say which one you are using.
- Exact flow name and ID. If not, list candidates and ask me to choose.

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

Do not create a variable (`UpsertEnvironmentVariable`, POST/PATCH `environmentvariabledefinitions` or `environmentvariablevalues`, `AddSolutionComponent`). If it is missing, STOP and tell me to create it in the solution. `$authentication` and `$connections` stay as flow parameters. Microsoft blocks save when an environment variable uses those names.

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
- New flow: stop and follow `pa-scaffold`.
- This skill: `update_flow` only. Never `copy_flow`.
- Pass `connectionRefs` with BOTH `connectionReferenceLogicalName` and `connectionName` for every entry. `preflight_flow` returns "block" when `connectionName` is missing. Omitting the logical name leaves Embedded connections.
- Run `preview_update` first. Report only: actions added/removed/changed, trigger changed or not, and connectionReferences added/removed/changed (these should be empty unless I asked for a new connector).
- Run `validate_flow`, then `preflight_flow` with `inSolution: true` and the same `connectionReferences`. Wait for confirm. Apply only if `overall` is "ready".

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
````

---

## .cursor/skills/power-automate-flow-setup/SKILL.md

```markdown
---
name: power-automate-flow-setup
description: Confirmation gate before any Power Automate setup or FlowAgent write. Use at the start of a session, when switching environment or solution, or when the user runs pa-setup.
---

# Power Automate: confirmation gate

## MANDATORY confirmation gate (before anything else)
1. Report the active context: signed-in account (`az account show`), FlowAgent current environment (name + ID), pac profile and environment (`pac org who`) if pac is set up, and the solution if known.
2. Ask me to confirm explicitly: "Environment = <X>, Solution = <Y>. Correct? Reply 'yes' or give the right values." Do NOT continue on silence, on a vague reply, or because a default exists.
3. You never choose or change the environment or the solution yourself. A default from an earlier session or earlier chat does not count: ask again.
4. If the environment looks like production (prod, prd, production, live), require me to type the environment name before continuing.
5. After I confirm, write one line "Confirmed: env=<X>, solution=<Y>" and repeat that line at the top of every preview_update and apply message in this chat.
6. If I later switch environment or solution, run this gate again.

pac is optional. After this gate, follow `/pa-setup` or Phase 1 of `power-automate-flow-solution` only if I asked to sign in pac. Adding a flow to a solution does not require pac.
```

---

## .cursor/skills/power-automate-flow-solution/SKILL.md

````markdown
---
name: power-automate-flow-solution
description: Add an existing Outside-Dataverse (standalone PPAPI) cloud flow into a named unmanaged solution in place, the same way the maker UI Add existing > Cloud flow does, via migrateFlows / Add-AdminFlowsToSolution. Also optional pac auth and AddSolutionComponent for flows already in Dataverse. Use when the user mentions adding a flow to a solution, Outside Dataverse, From Dataverse, mixed connections, or converting a FlowAgent flow into a solution flow, even if they do not name this skill.
---

# Power Automate: add an existing flow to a solution (like the UI)

## What the UI does (do this, not a clone)

Maker: Solutions → solution → **Add existing → Automation → Cloud flow**.

| Tab | Meaning | Code equivalent |
|---|---|---|
| **Outside Dataverse** | No `workflows` row (`workflowEntityId` missing). My Flows / FlowAgent `create_flow`. | `migrateFlows` / `Add-AdminFlowsToSolution` |
| **From Dataverse** | Already a `workflow` row; maybe another solution. | `AddSolutionComponent` type 29 with Dataverse `workflowid` |

`migrateFlows` **moves the same flow**: same PPAPI id, run history, connections. It creates the Dataverse row. It does **not** convert connections to connection references (same as the UI).

**Do not** POST a new `workflows` row with copied `clientdata`. That is a **second** flow (duplicate name, two On toggles). Screenshots with two "Notification v2" are that failure.

## IDs (do not mix)

| ID | Source | Use |
|---|---|---|
| Environment GUID | FlowAgent `get_current_env` / URL | `migrateFlows` path |
| PPAPI flow id | `create_flow` / `get_flow` / flow URL | `flowsToMigrate` / `-FlowNames` |
| Solution **GUID** (`solutionid`) | GET `solutions?$filter=uniquename eq '...'` | `migrateFlows` path / `-SolutionId` |
| Solution unique name | confirmed solution | `AddSolutionComponent` `SolutionUniqueName` |
| `workflowid` | GET `workflows` after migrate (`resourceid eq <ppapiId>`) | `AddSolutionComponent` `ComponentId` only |

`get_flow_context` on the PPAPI id: `inSolution` / `workflowId` after migrate.

## Safety rules (read first)

- Non-production only. Name looks like prod/prd/production/live → STOP, ask.
- Never print tokens. `az rest --resource` keeps the token in Azure CLI.
- Writes (migrate, POST, PATCH, DELETE, PowerShell add): wait for confirm.
- Never `pac auth create --deviceCode`. Never `pac auth clear`. Never delete the PPAPI flow as part of add.
- Never clone unless migrate fails **and** I approve.
- Use only IDs read in this chat.
- `AddRequiredComponents` stays `false` unless I ask.
- Keep replies short; no pasted JSON.

## Inputs (ask, do not guess)
Environment name and GUID, unmanaged solution unique name, solution GUID, PPAPI flow id, org URL. Each value comes from a tool result or from me in this chat.

## Phase 1: pac auth (optional)

Skip if I only asked to add a flow and `az` is signed in. List solutions with Dataverse GET if pac is missing.

1. `pac help` — missing → continue with az. Do not STOP.
2. Auth/select as needed (`--help` for flags). No device code.
3. Confirm unmanaged unique name.
4. `az account show`. Wrong tenant → I run `az login --tenant <tenant> --allow-no-subscriptions` in my terminal.

## Phase 2: classify, then add

### A. Classify
- FlowAgent env matches the confirmed environment. Else STOP.
- `get_flow` + `get_flow_context` on the PPAPI id.
- GET `$org/api/data/v9.2/workflows?$select=workflowid,name,resourceid,statecode&$filter=category eq 5 and resourceid eq <ppapiId>` with `--resource $org`.
- GET solution `solutionid` / `uniquename` / `ismanaged`. Must be unmanaged.

| Observation | Path |
|---|---|
| Already in **this** solution with connection refs | Stop; `update_flow` |
| `workflowid` exists, not in this solution | **From Dataverse** → D |
| No `workflows` row for this `resourceid` | **Outside Dataverse** → B then C |
| Same **name**, different `resourceid` | STOP (duplicate). Do not migrate onto the clone. |

### B. Dry run
Show: display name, PPAPI id, env GUID, solution unique name + GUID, path (migrate vs AddSolutionComponent). Wait for confirm.

### C. Outside Dataverse = migrate (UI equivalent)

Same operation as [Add-AdminFlowsToSolution](https://learn.microsoft.com/powershell/module/microsoft.powerapps.administration.powershell/add-adminflowstosolution). Token is **Flow**, not Dataverse org, not ARM:

```powershell
$bodyPath = Join-Path $env:TEMP "migrate-flows.json"
'{"flowsToMigrate":["<ppapi-flow-id>"]}' | Set-Content $bodyPath -Encoding utf8
az rest --method post --uri "https://api.flow.microsoft.com/providers/Microsoft.Flow/environments/<env-guid>/solutions/<solution-guid>/migrateFlows?api-version=2018-10-01" --resource "https://service.flow.microsoft.com" --headers "Content-Type=application/json" --body "@$bodyPath"
```

If `Microsoft.Flow` 404s, retry `Microsoft.ProcessSimple` and `api-version=2016-11-01` (cmdlet default). Report which URI worked.

Microsoft marks `api.flow.microsoft.com` as unsupported for general flow CRUD; this action is still what the UI and the documented cmdlet use. Tell me if it fails.

After success: GET `workflows` by `resourceid`, `get_flow_context` (`inSolution` true, `solutionUniqueName` matches). Same PPAPI id.

Note: the caller of migrate can become owner (admin migrate). Report owner if it changes. Do not migrate SYSTEM-owned flows.

### D. From Dataverse = AddSolutionComponent only

```powershell
az rest --method post --uri "$org/api/data/v9.2/AddSolutionComponent" --resource $org --headers "Content-Type=application/json" --body "@$addPath"
```

Body: `ComponentId` = **`workflowid`**, `ComponentType` = 29, `SolutionUniqueName` = unique name, `AddRequiredComponents` = false. Never the PPAPI id. Then GET `solutioncomponents?$filter=objectid eq <workflowid> and componenttype eq 29`.

### E. Connection references (after membership)

Migrate does not rewrite connections. Bind refs with `update_flow` (`connectionReferenceLogicalName` **and** `connectionName`) per `power-automate-flow-edit`. Prefer refs already in the solution. Designer mixed-connection warning is expected until this step.

### F. Report (max 8 lines)
Env, solution unique name + GUID, PPAPI id, `workflowid`, path used (migrate vs AddSolutionComponent), owner if changed, connection-ref status, anything left.

## Rollback
Migrate succeeded but wrong solution: I remove the component in the portal, or approve `RemoveSolutionComponent`. Do not DELETE the `workflows` row (that can destroy the flow). Clone leftovers (second flow with the same name): I decide which to keep.

## Forbidden unless I approve a clone
POST `$org/api/data/v9.2/workflows` with a copied definition / without migrating the existing PPAPI id.

## Troubleshooting

| Symptom | Likely cause | Action |
|---|---|---|
| Two flows, same display name | Clone via POST `workflows` | Stop cloning; migrate the Outside Dataverse one; I delete or turn off the extra |
| pac add-solution-component "does not exist" | PPAPI id, no Dataverse row | `migrateFlows` first |
| 401/403 on migrate | Org or ARM token | `--resource https://service.flow.microsoft.com` |
| 401/403 on Dataverse | Flow token used on `$org` | `--resource $org` |
| Flow still on Outside Dataverse tab | migrate failed or wrong env/solution GUID | Re-read `get_flow_context` and `workflows` |
| `FlowNotSupported` | Desktop / ineligible flow | Recreate inside the solution; see known UI limits |
| Mixed connection after migrate | Expected | E: `update_flow` with both ref fields |
| `az login` hangs | WAM | I login locally |

## Not verified (tell me if it fails)
- Exact provider path (`Microsoft.Flow` vs `Microsoft.ProcessSimple`) on this tenant.
- Whether FlowAgent `create_flow` flows are always eligible for migrate (UI: some non-solution flows cannot be added).
- Owner change after migrate in this environment.
````
