Run the Power Automate setup. Follow these steps in order. Do not skip any.

## Step 0: Confirmation gate (mandatory)
Before calling any FlowAgent tool that changes state (set_current_env, create_flow, update_flow, delete, enable/disable):
1. Report the active context: signed-in account (`az account show`), FlowAgent current environment (name + ID), and pac profile + environment (`pac org who`) if pac is set up.
2. If I did not give an environment and a solution in my message, ask me for them. Never choose or default them yourself, and ignore any value from earlier sessions.
3. Ask me to confirm: "Environment = <X>, Solution = <Y>. Correct? Reply 'yes' or give the right values." Wait for my explicit answer. Do not continue on silence or a vague reply.
4. If the environment looks like production (prod, prd, production, live), require me to type the environment name.
5. After I confirm, write one line "Confirmed: env=<X>, solution=<Y>" and start every preview_update and apply message in this chat with it.

## Step 1: Setup
Run the FlowAgent `setup` skill with the confirmed environment.

## Step 2: pac auth (optional)
If I asked for pac, or pac is already used in this repo: follow Phase 1 of `power-automate-flow-solution`, same environment and solution. Otherwise skip. Adding a flow to a solution uses Dataverse `az rest`, not pac.

## Step 3: Summary (max 4 lines)
Account, environment, solution, pac profile (or "pac skipped"). Remind me that the context must be re-confirmed if I switch environment or solution.
