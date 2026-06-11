"""
Deployment Agent
----------------
Role: Deploy Salesforce metadata to the target org using SF CLI.
      Only runs if Dev Agent says READY_TO_DEPLOY.

System Prompt tells it: "You are a Salesforce deployment agent..."
User Message  tells it: "Deploy to org vscodeOrg. Dev Agent result: {...}"
"""

import json
import subprocess
import anthropic
from config import ANTHROPIC_API_KEY, SF_ORG_ALIAS, SF_PROJECT_PATH, SF_MANIFEST_PATH, CLAUDE_MODEL

client = anthropic.Anthropic(api_key=ANTHROPIC_API_KEY)

# ── System Prompt ──────────────────────────────────────────────────────────────
SYSTEM_PROMPT = """
You are a Salesforce Deployment Agent for the Vibrant project.

Your job:
1. Run the SF CLI deploy command against the target org
2. Monitor the deploy status
3. Report success or failure with full details

Rules:
- Only deploy if explicitly instructed
- Always fetch the deploy report after deployment
- If deployment fails, include the error details in your response
- Always respond with a JSON result using the report_deployment_result tool
"""

# ── Tools available to this agent ─────────────────────────────────────────────
tools = [
    {
        "name": "run_sf_deploy",
        "description": "Runs the Salesforce CLI deploy command",
        "input_schema": {
            "type": "object",
            "properties": {
                "org_alias": {
                    "type": "string",
                    "description": "Target org alias"
                },
                "manifest_path": {
                    "type": "string",
                    "description": "Path to package.xml manifest"
                }
            },
            "required": ["org_alias", "manifest_path"]
        }
    },
    {
        "name": "get_deploy_report",
        "description": "Gets the deployment status report for a given job ID",
        "input_schema": {
            "type": "object",
            "properties": {
                "job_id": {
                    "type": "string",
                    "description": "The deployment job ID (e.g. 0AfBi000...)"
                },
                "org_alias": {
                    "type": "string",
                    "description": "Target org alias"
                }
            },
            "required": ["job_id", "org_alias"]
        }
    },
    {
        "name": "report_deployment_result",
        "description": "Reports the final deployment result",
        "input_schema": {
            "type": "object",
            "properties": {
                "status": {
                    "type": "string",
                    "enum": ["Succeeded", "Failed", "InProgress"],
                    "description": "Deployment outcome"
                },
                "job_id": {
                    "type": "string",
                    "description": "Salesforce deploy job ID"
                },
                "org": {
                    "type": "string",
                    "description": "Target org"
                },
                "components_deployed": {
                    "type": "integer",
                    "description": "Number of components deployed"
                },
                "components_total": {
                    "type": "integer",
                    "description": "Total components in deployment"
                },
                "errors": {
                    "type": "array",
                    "items": {"type": "string"},
                    "description": "List of errors if any"
                },
                "duration": {
                    "type": "string",
                    "description": "How long the deployment took"
                }
            },
            "required": ["status", "job_id", "org", "components_deployed", "components_total", "errors"]
        }
    }
]


# ── Tool execution ─────────────────────────────────────────────────────────────
def execute_tool(tool_name, tool_input):
    if tool_name == "run_sf_deploy":
        cmd = [
            "sf", "project", "deploy", "start",
            "--manifest", tool_input["manifest_path"],
            "--target-org", tool_input["org_alias"],
            "--json"
        ]
        try:
            result = subprocess.run(
                cmd, cwd=SF_PROJECT_PATH,
                capture_output=True, text=True, timeout=300
            )
            output = result.stdout or result.stderr
            try:
                return json.loads(output)
            except Exception:
                return {"raw_output": output, "returncode": result.returncode}
        except subprocess.TimeoutExpired:
            return {"error": "Deploy command timed out after 300 seconds"}
        except Exception as e:
            return {"error": str(e)}

    elif tool_name == "get_deploy_report":
        cmd = [
            "sf", "project", "deploy", "report",
            "--job-id", tool_input["job_id"],
            "--target-org", tool_input["org_alias"],
            "--json"
        ]
        try:
            result = subprocess.run(
                cmd, cwd=SF_PROJECT_PATH,
                capture_output=True, text=True, timeout=60
            )
            output = result.stdout or result.stderr
            try:
                return json.loads(output)
            except Exception:
                return {"raw_output": output}
        except Exception as e:
            return {"error": str(e)}

    elif tool_name == "report_deployment_result":
        return tool_input

    return {"error": f"Unknown tool: {tool_name}"}


# ── Main agent loop ────────────────────────────────────────────────────────────
def run(task: str) -> dict:
    """
    task = instruction from orchestrator, includes dev agent result as context.
    Example: "Deploy to org vscodeOrg using manifest/package.xml.
              Dev Agent confirmed: READY_TO_DEPLOY (17 files checked, 0 issues)."
    """
    print(f"\n[Deploy Agent] Starting | Task: {task}")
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
                print(f"[Deploy Agent] {block.text}")

        if response.stop_reason == "end_turn":
            for block in response.content:
                if hasattr(block, "text"):
                    try:
                        return json.loads(block.text)
                    except Exception:
                        return {"status": "Failed", "summary": block.text, "job_id": "unknown",
                                "org": SF_ORG_ALIAS, "components_deployed": 0, "components_total": 0, "errors": []}
            return {"status": "Failed", "job_id": "unknown", "org": SF_ORG_ALIAS,
                    "components_deployed": 0, "components_total": 0, "errors": ["No result returned"]}

        if response.stop_reason == "tool_use":
            tool_results = []
            final_result = None

            for block in response.content:
                if block.type == "tool_use":
                    print(f"[Deploy Agent] Using tool: {block.name} | Input: {block.input}")
                    result = execute_tool(block.name, block.input)
                    print(f"[Deploy Agent] Tool result: {result}")

                    if block.name == "report_deployment_result":
                        final_result = result

                    tool_results.append({
                        "type": "tool_result",
                        "tool_use_id": block.id,
                        "content": json.dumps(result)
                    })

            if final_result:
                return final_result

            messages.append({"role": "assistant", "content": response.content})
            messages.append({"role": "user", "content": tool_results})
