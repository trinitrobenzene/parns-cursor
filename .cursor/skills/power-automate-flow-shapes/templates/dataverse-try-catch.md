# Frame: Dataverse trigger, Try/Catch, email

Checklist for `flows/<slug>.json`. Fill every slot from the provenance table.

- Trigger: Dataverse operation id from `get_operation_details`. Table logical name from metadata in this chat. No second Condition that repeats the trigger filter.
- Scope Try: dependent reads (Get a row by ID and anything that uses that row) live inside Try.
- Scope Catch: email on a connection other than the one Try uses. One recipient for the test. Office 365 Outlook when the provenance row says so.
- `connectionRefs`: one entry for the Dataverse connector, one for the mail connector. Both fields, from a Connected reference already in the solution.
- No hard-coded environment URL. A String environment variable, when the flow needs one, follows `templates/env-var-string.md`.
