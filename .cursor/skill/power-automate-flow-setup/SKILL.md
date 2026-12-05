## MANDATORY confirmation gate (before anything else)
1. Report the active context: signed-in account (`az account show`), FlowAgent current environment (name + ID), pac profile and environment (`pac org who`) if pac is set up, and the solution if known.
2. Ask me to confirm explicitly: "Environment = <X>, Solution = <Y>. Correct? Reply 'yes' or give the right values." Do NOT continue on silence, on a vague reply, or because a default exists.
3. You never choose or change the environment or the solution yourself. A default from an earlier session or earlier chat does not count: ask again.
4. If the environment looks like production (prod, prd, production, live), require me to type the environment name before continuing.
5. After I confirm, write one line "Confirmed: env=<X>, solution=<Y>" and repeat that line at the top of every preview_update and apply message in this chat.
6. If I later switch environment or solution, run this gate again.