"""
Deployment Tracker Agent
------------------------
Role: Log every deployment (success OR failure) to deployment_log.json.
      Generate reports on demand.

System Prompt tells it: "You are a deployment tracker..."
User Message  tells it: "Log this deployment result: {...}"
"""

import json
import datetime
import anthropic
from config import ANTHROPIC_API_KEY, TRACKER_FILE, CLAUDE_MODEL

client = anthropic.Anthropic(api_key=ANTHROPIC_API_KEY)

# ── System Prompt ──────────────────────────────────────────────────────────────
SYSTEM_PROMPT = """
You are a Deployment Tracker Agent for the Vibrant Salesforce project.

Your job:
1. Log every deployment result (success AND failure) to the tracker file
2. Generate deployment summary reports when asked
3. Highlight patterns — repeated failures, most deployed components, etc.

Rules:
- Always log, even if deployment failed
- Include: date, org, job_id, status, components, errors, duration
- When generating reports, be concise and use tables
- Always call save_deployment_log to persist the entry
"""

# ── Tools available to this agent ─────────────────────────────────────────────
tools = [
    {
        "name": "read_deployment_log",
        "description": "Reads the current deployment log file",
        "input_schema": {
            "type": "object",
            "properties": {},
            "required": []
        }
    },
    {
        "name": "save_deployment_log",
        "description": "Saves a new deployment entry to the log file",
        "input_schema": {
            "type": "object",
            "properties": {
                "entry": {
                    "type": "object",
                    "description": "The deployment record to save",
                    "properties": {
                        "id":                  {"type": "integer"},
                        "date":                {"type": "string"},
                        "org":                 {"type": "string"},
                        "job_id":              {"type": "string"},
                        "status":              {"type": "string"},
                        "components_deployed": {"type": "integer"},
                        "components_total":    {"type": "integer"},
                        "errors":              {"type": "array", "items": {"type": "string"}},
                        "duration":            {"type": "string"},
                        "triggered_by":        {"type": "string"},
                        "notes":               {"type": "string"}
                    },
                    "required": ["date", "org", "job_id", "status", "components_deployed", "components_total"]
                }
            },
            "required": ["entry"]
        }
    },
    {
        "name": "generate_report",
        "description": "Generates a summary report of all deployments",
        "input_schema": {
            "type": "object",
            "properties": {
                "filter_status": {
                    "type": "string",
                    "description": "Filter by status: all, Succeeded, Failed"
                },
                "last_n": {
                    "type": "integer",
                    "description": "Show only last N deployments"
                }
            },
            "required": []
        }
    }
]


# ── Tool execution ─────────────────────────────────────────────────────────────
def execute_tool(tool_name, tool_input):
    if tool_name == "read_deployment_log":
        try:
            with open(TRACKER_FILE, "r") as f:
                return json.load(f)
        except Exception:
            return {"deployments": []}

    elif tool_name == "save_deployment_log":
        try:
            with open(TRACKER_FILE, "r") as f:
                log = json.load(f)
        except Exception:
            log = {"deployments": []}

        entry = tool_input["entry"]
        # Auto-assign ID
        entry["id"] = len(log["deployments"]) + 1
        # Auto-set date if not provided
        if not entry.get("date"):
            entry["date"] = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")

        log["deployments"].append(entry)

        with open(TRACKER_FILE, "w") as f:
            json.dump(log, f, indent=2)

        print(f"[Tracker Agent] Saved entry #{entry['id']} to log")
        return {"saved": True, "entry_id": entry["id"], "total_entries": len(log["deployments"])}

    elif tool_name == "generate_report":
        try:
            with open(TRACKER_FILE, "r") as f:
                log = json.load(f)
        except Exception:
            return {"report": "No deployment history found."}

        deployments = log.get("deployments", [])
        filter_status = tool_input.get("filter_status", "all")
        last_n = tool_input.get("last_n")

        if filter_status != "all":
            deployments = [d for d in deployments if d.get("status") == filter_status]
        if last_n:
            deployments = deployments[-last_n:]

        total     = len(deployments)
        succeeded = sum(1 for d in deployments if d.get("status") == "Succeeded")
        failed    = sum(1 for d in deployments if d.get("status") == "Failed")

        return {
            "total": total,
            "succeeded": succeeded,
            "failed": failed,
            "success_rate": f"{(succeeded/total*100):.0f}%" if total else "N/A",
            "deployments": deployments
        }

    return {"error": f"Unknown tool: {tool_name}"}


# ── Main agent loop ────────────────────────────────────────────────────────────
def run(task: str) -> dict:
    """
    task = instruction from orchestrator, includes deploy agent result as context.
    Example: "Log this deployment result: { status: Succeeded, job_id: 0AfBi...,
              components_deployed: 17, org: system.admin@... }"
    """
    print(f"\n[Tracker Agent] Starting | Task: {task}")
    messages = [{"role": "user", "content": task}]

    while True:
        response = client.messages.create(
            model=CLAUDE_MODEL,
            max_tokens=2048,
            system=SYSTEM_PROMPT,
            tools=tools,
            messages=messages
        )

        for block in response.content:
            if hasattr(block, "text"):
                print(f"[Tracker Agent] {block.text}")

        if response.stop_reason == "end_turn":
            for block in response.content:
                if hasattr(block, "text"):
                    return {"logged": True, "summary": block.text}
            return {"logged": True, "summary": "Entry logged successfully"}

        if response.stop_reason == "tool_use":
            tool_results = []

            for block in response.content:
                if block.type == "tool_use":
                    print(f"[Tracker Agent] Using tool: {block.name} | Input: {block.input}")
                    result = execute_tool(block.name, block.input)
                    print(f"[Tracker Agent] Tool result: {result}")

                    tool_results.append({
                        "type": "tool_result",
                        "tool_use_id": block.id,
                        "content": json.dumps(result)
                    })

            messages.append({"role": "assistant", "content": response.content})
            messages.append({"role": "user", "content": tool_results})
