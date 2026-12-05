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
- Writes (migrate, POST, PATCH, DELETE, PowerShell add) need my explicit "go".
- Never `pac auth create --deviceCode`. Never `pac auth clear`. Never delete the PPAPI flow as part of add.
- Never clone unless migrate fails **and** I approve.
- Use only IDs read in this chat.
- `AddRequiredComponents` stays `false` unless I ask.
- Keep replies short; no pasted JSON.

## Inputs (ask, do not guess)

| Input | Example |
|---|---|
| Environment name + GUID | `[Dev] Playground` |
| Target solution unique name (unmanaged) | `S001` |
| Solution GUID | from Dataverse GET |
| PPAPI flow id | from `get_flow` |
| Org URL | `https://<org>.crm<N>.dynamics.com` |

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
Show: display name, PPAPI id, env GUID, solution unique name + GUID, path (migrate vs AddSolutionComponent). Wait for "go".

### C. Outside Dataverse = migrate (UI equivalent)

Documented admin cmdlet ([Add-AdminFlowsToSolution](https://learn.microsoft.com/powershell/module/microsoft.powerapps.administration.powershell/add-adminflowstosolution)):

```powershell
Add-PowerAppsAccount
Add-AdminFlowsToSolution -EnvironmentName "<env-guid>" -SolutionId "<solution-guid>" -FlowNames "<ppapi-flow-id>"
```

Same operation via Flow API (portal/cmdlet). Token is **Flow**, not Dataverse org, not ARM:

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
