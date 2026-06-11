"""
Orchestrator
------------
The central controller. You talk to the orchestrator.
It decides which agents to call, in what order,
and passes results from one agent to the next.

HOW PROMPTS ARE PASSED:
  1. You give the orchestrator a task (user_task)
  2. Orchestrator builds a specific prompt for each agent:
       - System Prompt = permanent role (defined inside each agent file)
       - User Message  = task + context from previous agent result
  3. Each agent returns a result dict
  4. That result is embedded in the next agent's user message

FLOW:
  User Input
     → Dev Agent    ("Validate all metadata files")
     → Deploy Agent ("Deploy. Dev Agent confirmed: READY | 17 files, 0 issues")
     → Tracker Agent("Log this: { status: Succeeded, job_id: ..., components: 17 }")
     → Final Report back to user
"""

import json
import dev_agent
import deploy_agent
import tracker_agent
from config import SF_ORG_ALIAS, SF_MANIFEST_PATH


def run_pipeline(user_task: str):
    print("\n" + "="*60)
    print(f"  ORCHESTRATOR — Task received: {user_task}")
    print("="*60)

    # ──────────────────────────────────────────────────────────────
    # STEP 1 — Development Agent
    # Prompt = validate all metadata files
    # ──────────────────────────────────────────────────────────────
    dev_prompt = (
        f"User requested: '{user_task}'\n\n"
        "Please validate all metadata files in the Vibrant project "
        "(layouts, flexipages, applications). "
        "Check for XML issues, missing required fields, or structural problems. "
        "Use the list_metadata_files and read_file tools to inspect files, "
        "then call report_validation_result with your findings."
    )

    dev_result = dev_agent.run(dev_prompt)
    print(f"\n[Orchestrator] Dev Agent result: {json.dumps(dev_result, indent=2)}")

    # If Dev Agent found blocking issues — stop here
    if dev_result.get("status") == "BLOCKED":
        issues = dev_result.get("issues", [])
        print("\n[Orchestrator] BLOCKED by Dev Agent. Issues found:")
        for issue in issues:
            print(f"  ✗ {issue}")

        # Still log the blocked attempt in tracker
        tracker_prompt = (
            f"Log a BLOCKED deployment attempt.\n"
            f"Dev Agent blocked deployment with these issues: {issues}\n"
            f"Deployment was NOT executed. "
            f"Log status as 'Blocked', job_id as 'N/A', org as '{SF_ORG_ALIAS}', "
            f"components_deployed as 0, components_total as 0, "
            f"errors as the issues list above."
        )
        tracker_agent.run(tracker_prompt)
        return {"outcome": "BLOCKED", "reason": issues}

    # ──────────────────────────────────────────────────────────────
    # STEP 2 — Deployment Agent
    # Prompt = deploy + include dev agent context
    # ──────────────────────────────────────────────────────────────
    files_checked = dev_result.get("files_checked", "unknown")
    dev_summary   = dev_result.get("summary", "All files validated")

    deploy_prompt = (
        f"User requested: '{user_task}'\n\n"
        f"Development Agent confirmed: READY_TO_DEPLOY\n"
        f"  - Files checked: {files_checked}\n"
        f"  - Summary: {dev_summary}\n\n"
        f"Please deploy to org '{SF_ORG_ALIAS}' using manifest '{SF_MANIFEST_PATH}'.\n"
        f"Use run_sf_deploy tool, then get_deploy_report to check the result, "
        f"then call report_deployment_result with the outcome."
    )

    deploy_result = deploy_agent.run(deploy_prompt)
    print(f"\n[Orchestrator] Deploy Agent result: {json.dumps(deploy_result, indent=2)}")

    # ──────────────────────────────────────────────────────────────
    # STEP 3 — Tracker Agent  (ALWAYS runs, even on failure)
    # Prompt = log the deploy result with full context
    # ──────────────────────────────────────────────────────────────
    status     = deploy_result.get("status", "Unknown")
    job_id     = deploy_result.get("job_id", "N/A")
    org        = deploy_result.get("org", SF_ORG_ALIAS)
    deployed   = deploy_result.get("components_deployed", 0)
    total      = deploy_result.get("components_total", 0)
    errors     = deploy_result.get("errors", [])
    duration   = deploy_result.get("duration", "N/A")

    tracker_prompt = (
        f"Log this deployment result for the Vibrant project:\n"
        f"  - Status:              {status}\n"
        f"  - Job ID:              {job_id}\n"
        f"  - Org:                 {org}\n"
        f"  - Components deployed: {deployed} of {total}\n"
        f"  - Errors:              {errors}\n"
        f"  - Duration:            {duration}\n"
        f"  - Triggered by:        Development Agent + Deployment Agent pipeline\n"
        f"  - Original task:       {user_task}\n\n"
        f"Save this entry using save_deployment_log tool."
    )

    tracker_result = tracker_agent.run(tracker_prompt)
    print(f"\n[Orchestrator] Tracker Agent result: {json.dumps(tracker_result, indent=2)}")

    # ──────────────────────────────────────────────────────────────
    # Final report to user
    # ──────────────────────────────────────────────────────────────
    print("\n" + "="*60)
    print("  PIPELINE COMPLETE")
    print("="*60)
    print(f"  Dev Agent:     {dev_result.get('status')} ({files_checked} files)")
    print(f"  Deploy Agent:  {status} — {deployed}/{total} components")
    print(f"  Tracker Agent: Logged ✓")
    if errors:
        print(f"  Errors: {errors}")
    print("="*60)

    return {
        "outcome":    status,
        "job_id":     job_id,
        "deployed":   f"{deployed}/{total} components",
        "tracked":    True,
        "errors":     errors
    }


# ──────────────────────────────────────────────────────────────────────────────
# Entry point — run from command line
# ──────────────────────────────────────────────────────────────────────────────
if __name__ == "__main__":
    import sys

    if len(sys.argv) > 1:
        task = " ".join(sys.argv[1:])
    else:
        task = "Validate and deploy all Vibrant metadata to the org"

    result = run_pipeline(task)
    print(f"\nFinal Result: {json.dumps(result, indent=2)}")
