---
name: power-automate-scaffold
description: Scaffold a new Power Automate cloud flow into a named unmanaged solution with Dataverse connection references. Use when the user wants a new flow, a scaffold, the pa-scaffold command, or a flow created inside a solution, even if they do not name this skill. Do not use it to edit a flow that is already in the solution.
---

# Scaffold a solution cloud flow

Orchestrator only. Confirmation, field rules, environment variables, and connection references are in `power-automate-flow-setup` and `power-automate-flow-edit`. Moving the flow into the solution is `power-automate-flow-solution`.

Follow this skill, `power-automate-flow-file`, and `power-automate-flow-shapes` instead of user skills `build-flow` and `create-flow`. Write the definition with `power-automate-flow-file`. Pick the frame and the handoff from `power-automate-flow-shapes`. Do not call `copy_flow`.

## When
- New cloud flow that must end in a named unmanaged solution.
- Already in the solution: stop. Follow `power-automate-flow-edit` (`update_flow` only).

## Order
1. Confirmation gate in `power-automate-flow-setup`. No FlowAgent write before "Confirmed: env=<X>, solution=<Y>".
2. `get_current_env` must match. Prod-like name: stop until I type the environment name.
3. Ground truth and environment variables from `power-automate-flow-edit`. Provenance table before `create_flow`. Missing column, operation, or environment variable: stop. Do not create the variable.
4. Connection references from `power-automate-flow-edit` steps 2–4. Reuse one already in this solution. If none is Connected, stop before `create_flow`.
5. Write `flows/<slug>.json` with `power-automate-flow-file`, including both reference fields. `validate_flow`. Fix reported errors.
6. Warn that `create_flow` is Outside Dataverse and will drop `connectionReferenceLogicalName`. Wait for confirm, then `create_flow` from that file. A missing logical name on the following `get_flow` is expected.
7. Same PPAPI id: `power-automate-flow-solution` (`migrateFlows`). Do not POST a new `workflows` row.
8. `preview_update`, then `preflight_flow` with `inSolution: true`. Wait for confirm, then `update_flow` only when overall is "ready", with both reference fields on every connector, plus environment-variable parameters from the edit skill. Start that message with "Env: <name> | Solution: <name>".
9. `get_flow` and `get_flow_context`. Pass only if `inSolution` is true, the solution unique name matches, every connector has a logical name, and each environment variable still has `metadata.schemaName`. Leave the flow Off unless I ask.

## Report (max 8 lines)
Env, solution unique name, flow display name, PPAPI id, `workflowid`, connection references, environment-variable schema names, what is left (designer check or one run).

Fill the handoff contract in `power-automate-flow-shapes` from `get_flow` and `get_flow_context` in this chat.
