# Vibrant — Admin Task Documentation

This folder is auto-maintained by the **Vibrant Admin Agent**.  
Every Salesforce admin task generates or updates a doc file here.

## Structure

```
docs/
  profiles/            # Profile changes
  permission-sets/     # Permission set creation / changes
  users-roles/         # User, role, queue changes
  objects-fields/      # Custom objects, fields, picklists
  automation/          # Flows, process builders, workflow rules
  reports-dashboards/  # Reports and dashboard changes
  email-templates/     # Email template changes
  custom-metadata/     # Custom metadata type records
  custom-settings/     # Custom settings changes
  apps-tabs/           # Custom apps, tabs, nav menus
  general/             # Any task not in the above categories
```

## How to use for live migration

1. Open `.claude/tracker/task_tracker.json`
2. Filter tasks with `"status": "pending_migration"`
3. Each task has a `doc_file` path — open it for:
   - Exact components to include in the deployment
   - Validation steps to run in the target org
   - Rollback instructions if something goes wrong
4. Hand the list to the **Vibrant Deployment Agent** to execute the migration

## Task Status Values

| Status | Meaning |
|--------|---------|
| `in_progress` | Task started, not yet complete |
| `pending_migration` | Done in dev org, ready to push to production |
| `migrated` | Successfully deployed to live environment |
| `blocked` | Cannot proceed — see task notes |
