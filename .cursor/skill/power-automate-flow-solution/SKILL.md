---
name: power-automate-solution
description: Set up Power Platform CLI (pac) authentication and move a cloud flow created by FlowAgent (a standalone, non-solution flow) into a specified Dataverse solution as a solution-aware flow that uses connection references. Use whenever the user mentions pac auth, pac org, selecting an environment or solution, adding a flow to a solution, a flow that is not in a solution, connection references, the new designer error about using a connection instead of a connection reference, or converting a FlowAgent flow into a solution flow, even if they do not name this skill.
---

# Power Automate: pac auth + move a FlowAgent flow into a solution

## What this skill does, and why

Two jobs:

1. Get `pac` signed in against the right environment and pick the target solution.
2. Turn a standalone flow created by FlowAgent into a solution-aware flow inside the solution the user names.

Why job 2 is not just "add the flow": FlowAgent's `create_flow` / `copy_flow` produce standalone flows that have no Dataverse `workflow` row, so `pac solution add-solution-component` fails with "workflow ... does not exist". Solution flows live in the Dataverse `workflow` table, and their connection references live inside the `clientdata` JSON. So the way in is to create a new `workflow` row from the existing flow's definition, bound to connection references, and put that row in the solution. The original flow is never modified.

## Safety rules (read first)

- Non-production environments only. If the environment name looks like production (prod, prd, production, live), STOP and ask for explicit confirmation.
- The user signs in. Never ask for, read, echo or store passwords, secrets or tokens. Keep access tokens in a shell variable for one command only; never print them.
- Reads may run directly. Every Dataverse write (POST, PATCH, DELETE) and every `pac` command that changes an environment needs my explicit approval first.
- Do not use `pac auth create --deviceCode`. Tenants with Security Defaults block device code (AADSTS530035).
- Never run `pac auth clear` (it deletes every profile on the machine) and never delete the original flow.
- Never use a direct (embedded) connection. Every connector must bind to a connection reference. If none fits, STOP and ask.
- Use only identifiers you read in this chat (from get_flow, Dataverse queries, `pac` output). Never guess names, IDs or logical names.
- Keep replies short. Summarize tool output in small tables; do not paste long JSON.

## Inputs to collect (ask, do not guess)

| Input | Example |
|---|---|
| Environment (name, ID or URL) | `[Dev] Playground` |
| pac profile name (max 30 chars) | `dev-playground` |
| Target solution unique name (unmanaged) | `S001` |
| Source flow name in FlowAgent | `Notification when request have completed` |

## Phase 1: pac auth

1. Run `pac help`. If `pac` is not recognized, tell me to install Power Platform CLI (aka.ms/PowerPlatformCLI) and STOP. Prefer the .NET tool or the Windows installer: a VS Code-extension-only install is not available in other terminals.
2. Run `pac auth list`. If a profile already points at the environment I named, go to step 5.
3. Ask for the environment and a profile name if you do not have them yet.
4. Run `pac auth create --name "<profile>" --environment "<environment>"`. A browser window opens: tell me to finish signing in and wait. If no browser opens or the command hangs, STOP and give me the exact command to run in my own terminal.
5. Verify with `pac auth list` (active profile is marked) and `pac org who`. Show environment name, URL and signed-in account, and ask me to confirm it is the intended non-production environment. If a different profile or environment is needed, use `pac auth select` / `pac org select` (check `--help` for parameters).
6. Run `pac solution list`. Show a short table (unique name, display name, version, managed/unmanaged) and confirm the target solution. It must be unmanaged.
7. FlowAgent uses a separate Azure CLI session. Run `az account show` (read-only). If it is not signed in, or the account/tenant differs from pac's, tell me to run in my own terminal: `az login --tenant <tenant> --allow-no-subscriptions` (browser sign-in, not device code).

Phase 1 is done when pac, az and FlowAgent all point at the same account and environment. State that explicitly.

## Phase 2: move the FlowAgent flow into the solution

### A. Preconditions
- Phase 1 is complete. Compare the environment from `pac org who` with FlowAgent's current environment (use the FlowAgent tool that reports it). If they differ, STOP.
- Read the source flow with `get_flow`. If it already belongs to a solution and uses connection references, tell me nothing needs converting and suggest `update_flow` for edits. Otherwise continue.
- Check for duplicates: query `workflows` with `category eq 5` and the flow name. If a row already exists, STOP and ask me.

### B. Connection references
For every connector (`shared_*`) in the source definition:
1. Query `connectionreferences` for entries whose `connectorid` ends with `/apis/<shared_x>`. Read `connectionreferencelogicalname`, `connectionid` (bound connection) and the display name.
2. Prefer references already used by other flows in the target solution (read one of those flows with `get_flow` to see which logical names it uses).
3. One candidate: propose it and ask me to confirm. Several: show a table and ask me to choose. None, or `connectionid` empty (not connected): STOP and tell me what to create or fix in the portal. Do not create references yourself.

### C. Build `clientdata`
Use an existing solution flow in the same solution as the shape reference (`get_flow`), and match its key names. The expected shape follows Microsoft's "work with cloud flows using code" sample:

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

- The definition's `parameters` must include `$connections` (Object) and `$authentication` (SecureObject). Each connector action's `inputs.host.connectionName` should equal the connector key (e.g. `shared_outlook`) and use `"authentication": "@parameters('$authentication')"`, as in the reference flow. Do not change anything else in the definition.
- `clientdata` is sent as a JSON string (the object serialized to a string), not as a nested object.

### D. Dry run (approval gate)
Show me only: flow name, target solution, a table of connector -> reference logical name -> connection name, and counts of triggers/actions. Wait for my explicit "go". Do not continue on silence.

### E. Create the workflow row (after approval)

Windows PowerShell. Get `$org` from `pac org who`.

```powershell
$org = "https://<org>.crm<N>.dynamics.com"
$token = az account get-access-token --resource $org --query accessToken -o tsv
$h = @{ Authorization = "Bearer $token"; "OData-MaxVersion" = "4.0"; "OData-Version" = "4.0"; Accept = "application/json"; "Content-Type" = "application/json; charset=utf-8" }

$body = @{
  category      = 5
  type          = 1
  primaryentity = "none"
  name          = $flowName
  description   = $description
  clientdata    = ($clientdata | ConvertTo-Json -Depth 100 -Compress)
} | ConvertTo-Json -Depth 5

$h2 = $h + @{ "MSCRM.SolutionUniqueName" = $solution; Prefer = "return=representation" }
$r = Invoke-WebRequest -Method Post -Headers $h2 -Uri "$org/api/data/v9.2/workflows" -Body $body
$workflowId = ($r.Content | ConvertFrom-Json).workflowid
```

Never echo `$token`. Report only the new `workflowid`.

### F. Confirm solution membership
Query `solutions?$filter=uniquename eq '<solution>'` for its `solutionid`, then `solutioncomponents?$filter=objectid eq <workflowid> and componenttype eq 29`. If the row is not a member of the target solution, use the fallback (this works now because the row exists):

```powershell
pac solution add-solution-component --solutionUniqueName <solution> --component <workflowId> --componentType 29
```

Check `pac solution add-solution-component --help` for exact parameter names first. Always use the `workflowid` returned by the POST, never the flow ID from FlowAgent or from a URL (they are different values).

### G. Turn on (separate approval)
The new flow is created Off. Both flows sharing a Dataverse trigger would fire twice (duplicate emails). So:
1. Ask me to approve disabling the original standalone flow (FlowAgent disable tool). Do that only after approval.
2. Then, with approval, turn the new flow on: `PATCH $org/api/data/v9.2/workflows(<workflowId>)` with `{ "statecode": 1 }`.

### H. Verify
- `get_flow` on the new flow: every connector uses a connection reference (logical names like `<prefix>_...`) and the flow belongs to the target solution.
- `validate_flow`, then `preflight_flow` with `inSolution: true` and both `connectionReferenceLogicalName` and `connectionName` for each reference. Expect `ready`.
- Ask me to open the flow in the new designer: the "connection instead of a connection reference" warning must be gone. Ask me to trigger one test run and report the result; do not trigger it yourself.

### I. Report (max 8 lines)
Environment, solution, new `workflowid`, connection references used, state (On/Off), original flow state, and any manual step left (for example deleting the old flow, which I do myself).

## Rollback
If anything looks wrong, the original flow is untouched. With my approval, delete only the new row: `DELETE $org/api/data/v9.2/workflows(<workflowId>)`. Never delete anything else.

## After the move
Edit the new flow only with `update_flow` (never `copy_flow`), passing `connectionRefs` with both `connectionReferenceLogicalName` and `connectionName`. Run `preview_update` first and wait for my confirmation.

## Troubleshooting

| Symptom | Likely cause | Action |
|---|---|---|
| "workflow with id ... does not exist" from pac | The flow is standalone (no Dataverse row), or a wrong ID/environment was used | Do Phase 2, not add-solution-component on the old flow; use the Dataverse `workflowid`; check `pac org who` |
| `az login` hangs in the agent terminal | Windows account picker (WAM) cannot show there | Ask me to run `az login` in my own terminal; if needed `az config set core.enable_broker_on_windows=false` |
| AADSTS530035 | Security Defaults block device code | Use browser sign-in; never device code |
| 401/403 on Dataverse calls | Token for the wrong resource, or missing security role | Token must be for the environment URL; ask me to check my role |
| Preflight returns block | `connectionName` missing | Pass both logical name and `connectionName` |

## Not verified (treat with care, tell me if it fails)
- That the `MSCRM.SolutionUniqueName` header adds the new row to the solution on this environment (step F checks and falls back).
- The exact `clientdata` shape for flows with Dataverse triggers or complex actions: compare with the reference flow before approving.
- Exact `pac solution add-solution-component` parameter names and `pac org select` syntax: confirm with `--help`.
- That FlowAgent's `get_flow` returns a definition complete enough to rebuild the flow. Compare the two definitions before turning the new flow on.
