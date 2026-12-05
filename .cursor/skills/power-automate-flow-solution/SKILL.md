---
name: power-automate-flow-solution
description: Wrap a standalone FlowAgent (PPAPI) cloud flow into a named unmanaged Dataverse solution via workflow.resourceid and AddSolutionComponent type 29, using az rest with an org token. Also optional pac auth. Use when the user mentions adding a flow to a solution, a flow that is not in a solution, pac auth, pac org, connection references, mixed connections, or converting a FlowAgent flow into a solution flow, even if they do not name this skill.
---

# Power Automate: wrap a FlowAgent flow into a solution

## What this skill does

FlowAgent `create_flow` / `update_flow` talk only to PPAPI. The flow is always standalone. Solutions live in Dataverse.

1. Optional: sign `pac` in and pick the unmanaged solution (Phase 1). Not required to add a flow.
2. Wrap **the same** PPAPI flow: create a `workflow` row (`category` 5) with `resourceid` = PPAPI flow ID, bind connection references in `clientdata`, then `AddSolutionComponent` type 29. Use `az rest` with `--resource https://<org>.crm*.dynamics.com`. Not Azure ARM. Not pac for the add.

IDs (do not mix):

| ID | Source | Use |
|---|---|---|
| PPAPI flow id | `create_flow` / `get_flow` | `resourceid` on the workflow row |
| `workflowid` | POST/GET `workflows` | `AddSolutionComponent` `ComponentId` |
| ComponentType 29 | cloud flow | `AddSolutionComponent` |

Never pass the PPAPI id to `AddSolutionComponent` or to `pac solution add-solution-component`.

## Safety rules (read first)

- Non-production environments only. If the environment name looks like production (prod, prd, production, live), STOP and ask for explicit confirmation.
- The user signs in. Never ask for, read, echo or store passwords, secrets or tokens. Prefer `az rest --resource $org` so the token stays in Azure CLI. If a token variable is unavoidable, never print it.
- Reads may run directly. Every Dataverse write (POST, PATCH, DELETE) needs my explicit approval first.
- Do not use `pac auth create --deviceCode`. Tenants with Security Defaults block device code (AADSTS530035).
- Never run `pac auth clear`. Never delete the PPAPI flow. Never disable it as part of wrap (it is the same flow).
- Never use a direct (embedded) connection. Every connector must bind to a connection reference. If none fits, STOP and ask.
- Use only identifiers you read in this chat. Never guess names, IDs or logical names.
- Keep replies short. Summarize tool output in small tables; do not paste long JSON.
- `AddRequiredComponents` stays `false` unless I ask otherwise.

## Inputs to collect (ask, do not guess)

| Input | Example |
|---|---|
| Environment (name, ID or URL) | `[Dev] Playground` |
| Org URL | `https://<org>.crm<N>.dynamics.com` |
| Target solution unique name (unmanaged) | `S001` |
| Source flow name / PPAPI id | from `get_flow` |
| pac profile name (optional) | `dev-playground` |

## Phase 1: pac auth (optional)

Skip this phase if I only asked to add a flow and `az` is already signed in against the same tenant. Get `$org` from FlowAgent environment URL or from me.

1. Run `pac help`. If `pac` is missing, say so and continue with `az` + Dataverse. Do not STOP.
2. If pac exists: `pac auth list`. Matching profile → step 5.
3. Ask for environment and profile name if needed.
4. `pac auth create --name "<profile>" --environment "<environment>"`. Browser sign-in. If it hangs, give me the command for my terminal.
5. `pac auth list` and `pac org who`. Confirm non-production. `pac auth select` / `pac org select` if wrong (`--help` for flags).
6. `pac solution list` or GET Dataverse `solutions`. Confirm unmanaged unique name.
7. `az account show`. If unsigned or different tenant: I run `az login --tenant <tenant> --allow-no-subscriptions` in my terminal (not device code).

State whether pac, az and FlowAgent match. az + FlowAgent on the same env is enough for Phase 2.

## Phase 2: wrap the PPAPI flow (required path)

### A. Preconditions
- `$org` known. FlowAgent current environment matches it. If not, STOP.
- `get_flow` on the source. If it already belongs to the target solution and uses connection references, stop and use `update_flow`.
- GET `workflows?$select=workflowid,name,resourceid,statecode&$filter=category eq 5 and (resourceid eq <ppapiId> or name eq '<name>')`.
  - Row exists with that `resourceid`: skip POST, go to E (`AddSolutionComponent`) if it is not already a member.
  - Row exists with same name but **different** `resourceid`: STOP and ask (do not clone).

### B. Connection references
For every connector (`shared_*`) in the source definition:
1. Query `connectionreferences` whose `connectorid` ends with `/apis/<shared_x>`. Read `connectionreferencelogicalname`, `connectionid`, display name.
2. Prefer references already used by other flows in the target solution (`get_flow` on one of those).
3. One candidate: propose it. Several: table and ask. None, or empty `connectionid`: STOP. Do not create references yourself.

### C. Build `clientdata`
Shape from an existing solution flow in the same solution (`get_flow`). Connection refs belong in `clientdata`, not as Embedded PPAPI connections.

```json
{
  "properties": {
    "connectionReferences": {
      "shared_outlook": {
        "runtimeSource": "embedded",
        "connection": {
          "name": "<bound connection name>",
          "connectionReferenceLogicalName": "<prefix>_sharedoutlook_xxxxx"
        },
        "api": { "name": "shared_outlook" }
      }
    },
    "definition": { "...": "source definition from get_flow" }
  },
  "schemaVersion": "1.0.0.0"
}
```

- Definition `parameters` must include `$connections` (Object) and `$authentication` (SecureObject).
- Each connector action `inputs.host.connectionName` equals the connector key (e.g. `shared_outlook`). Match the reference flow. Do not change anything else in the definition.
- Send `clientdata` as a JSON **string**, not a nested object.

### D. Dry run (approval gate)
Show: flow name, PPAPI id, target solution, table connector → reference logical name → connection name, trigger/action counts. Wait for explicit "go".

### E. Create or reuse the workflow row (after approval)

Write the POST body to a temp file. Never echo tokens.

```powershell
$org = "https://<org>.crm<N>.dynamics.com"
$ppapiId = "<ppapi-flow-id>"
$bodyPath = Join-Path $env:TEMP "wf-wrap.json"
@{
  category      = 5
  type          = 1
  primaryentity = "none"
  name          = $flowName
  description   = $description
  resourceid    = $ppapiId
  clientdata    = ($clientdata | ConvertTo-Json -Depth 100 -Compress)
} | ConvertTo-Json -Depth 5 | Set-Content -Path $bodyPath -Encoding utf8

az rest --method post --uri "$org/api/data/v9.2/workflows" --resource $org --headers "Content-Type=application/json;charset=utf-8" "Prefer=return=representation" --body "@$bodyPath"
```

Report `workflowid` and `resourceid`. If POST fails because the row already exists, GET by `resourceid` and continue.

### F. AddSolutionComponent

```powershell
$addPath = Join-Path $env:TEMP "wf-add.json"
@{
  ComponentId                = $workflowId
  ComponentType              = 29
  SolutionUniqueName         = $solution
  AddRequiredComponents      = $false
  DoNotIncludeSubcomponents  = $false
} | ConvertTo-Json | Set-Content -Path $addPath -Encoding utf8

az rest --method post --uri "$org/api/data/v9.2/AddSolutionComponent" --resource $org --headers "Content-Type=application/json;charset=utf-8" --body "@$addPath"
```

Then GET `solutions?$filter=uniquename eq '<solution>'` and `solutioncomponents?$filter=objectid eq <workflowid> and componenttype eq 29`. If missing, retry F once; do not switch to pac unless I ask.

### G. Do not treat wrap as a clone
Same flow: do not disable the PPAPI flow and do not create a second definition. Leave On/Off as it was unless I ask to change `statecode`.

### H. Verify
- `get_flow` on the **same** PPAPI id: connection references (`<prefix>_...`), no Embedded-only connections, flow in the target solution.
- `validate_flow`, then `preflight_flow` with `inSolution: true` and both `connectionReferenceLogicalName` and `connectionName`. Expect `ready`.
- Ask me to open the new designer: mixed-connection / "connection instead of a connection reference" must be gone. I trigger the test run.

### I. Report (max 8 lines)
Environment, solution, PPAPI id, `workflowid`, `resourceid`, connection references, state, anything left for me.

## After the wrap
Edit only with `update_flow` (never `copy_flow`), passing both `connectionReferenceLogicalName` and `connectionName`. `preview_update` first. If `update_flow` leaves Embedded connections, PATCH `clientdata` on the `workflowid` (approval) and verify again.

## Rollback
Wrap failed after POST: with my approval, `az rest --method delete --uri "$org/api/data/v9.2/workflows(<workflowId>)" --resource $org`. Never delete the PPAPI flow. Never delete other rows.

## Clone fallback (only if wrap fails)

If POST with `resourceid` is rejected and I approve a clone: POST `workflows` **without** `resourceid`, `clientdata` from C, then F with the new `workflowid`. That is a **second** flow. Ask before turning it on, and ask before disabling the original (shared Dataverse triggers would double-fire). Default path is wrap, not clone.

## Troubleshooting

| Symptom | Likely cause | Action |
|---|---|---|
| pac / AddSolutionComponent "workflow ... does not exist" | Used PPAPI id as ComponentId, or no Dataverse row yet | Wrap first; ComponentId = `workflowid` |
| 401/403 on `az rest` | Token for ARM or Flow API, not org | `--resource` must be `$org` (`https://<org>.crm*.dynamics.com`) |
| Designer mixed connection | `clientdata` / `update_flow` left Embedded | PATCH `clientdata` with logical names; `update_flow` with both fields |
| Duplicate name on GET | Another workflow with same `name` | STOP; compare `resourceid` |
| `az login` hangs | WAM in agent terminal | I run `az login` locally; maybe `az config set core.enable_broker_on_windows=false` |
| AADSTS530035 | Security Defaults | Browser sign-in; never device code |
| Preflight block | `connectionName` missing | Pass both logical name and `connectionName` |

## Not verified (tell me if it fails)
- That this environment accepts `resourceid` = PPAPI id on POST `workflows` (wrap vs clone).
- Exact `clientdata` for Dataverse triggers or complex actions: compare with a reference solution flow.
- That FlowAgent `get_flow` after wrap still uses the same PPAPI id.
