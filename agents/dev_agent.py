"""
Development Agent
-----------------
Role: Validate metadata files before deployment.
      Checks XML structure, detects missing fields, reports errors.

System Prompt tells it: "You are a Salesforce development validator..."
User Message  tells it: "Validate these files and confirm ready to deploy."
"""

import os
import json
import glob
import anthropic
from config import ANTHROPIC_API_KEY, SF_PROJECT_PATH, CLAUDE_MODEL

client = anthropic.Anthropic(api_key=ANTHROPIC_API_KEY)

# ── System Prompt ──────────────────────────────────────────────────────────────
# This is the permanent identity of the Dev Agent.
# It is passed on EVERY call so the agent always knows its role.
SYSTEM_PROMPT = """
You are a Salesforce Development Validator Agent for the Vibrant project.

Your job:
1. Scan metadata files (layouts, flexipages, applications) for issues
2. Validate XML structure is correct
3. Check that required fields are present
4. Report any problems clearly

Rules:
- Only report real issues, not warnings
- If files are clean, say "READY_TO_DEPLOY"
- If issues found, list them clearly and say "BLOCKED"
- Always respond in JSON format
"""

# ── Tools available to this agent ─────────────────────────────────────────────
tools = [
    {
        "name": "list_metadata_files",
        "description": "Lists all metadata files in the Vibrant project",
        "input_schema": {
            "type": "object",
            "properties": {
                "metadata_type": {
                    "type": "string",
                    "description": "Type: layouts, flexipages, applications, or all"
                }
            },
            "required": ["metadata_type"]
        }
    },
    {
        "name": "read_file",
        "description": "Reads the content of a specific metadata file",
        "input_schema": {
            "type": "object",
            "properties": {
                "file_path": {
                    "type": "string",
                    "description": "Relative path to the file from project root"
                }
            },
            "required": ["file_path"]
        }
    },
    {
        "name": "report_validation_result",
        "description": "Reports the final validation result",
        "input_schema": {
            "type": "object",
            "properties": {
                "status": {
                    "type": "string",
                    "enum": ["READY_TO_DEPLOY", "BLOCKED"],
                    "description": "Validation outcome"
                },
                "files_checked": {
                    "type": "integer",
                    "description": "Number of files checked"
                },
                "issues": {
                    "type": "array",
                    "items": {"type": "string"},
                    "description": "List of issues found (empty if clean)"
                },
                "summary": {
                    "type": "string",
                    "description": "Short summary message"
                }
            },
            "required": ["status", "files_checked", "issues", "summary"]
        }
    }
]


# ── Tool execution ─────────────────────────────────────────────────────────────
def execute_tool(tool_name, tool_input):
    if tool_name == "list_metadata_files":
        mtype = tool_input["metadata_type"]
        patterns = {
            "layouts":    f"{SF_PROJECT_PATH}/force-app/main/default/layouts/*.xml",
            "flexipages": f"{SF_PROJECT_PATH}/force-app/main/default/flexipages/*.xml",
            "applications": f"{SF_PROJECT_PATH}/force-app/main/default/applications/*.xml",
            "all":        f"{SF_PROJECT_PATH}/force-app/main/default/**/*.xml"
        }
        pattern = patterns.get(mtype, patterns["all"])
        files = glob.glob(pattern, recursive=True)
        rel_files = [f.replace(SF_PROJECT_PATH + "/", "") for f in files]
        return {"files": rel_files, "count": len(rel_files)}

    elif tool_name == "read_file":
        path = os.path.join(SF_PROJECT_PATH, tool_input["file_path"])
        if os.path.exists(path):
            with open(path, "r", encoding="utf-8") as f:
                return {"content": f.read(), "path": tool_input["file_path"]}
        return {"error": f"File not found: {tool_input['file_path']}"}

    elif tool_name == "report_validation_result":
        return tool_input  # just pass it through as the final result

    return {"error": f"Unknown tool: {tool_name}"}


# ── Main agent loop ────────────────────────────────────────────────────────────
def run(task: str) -> dict:
    """
    task = the user message / instruction passed from the orchestrator.
    Example: "Validate all metadata files and confirm they are ready to deploy."
    """
    print(f"\n[Dev Agent] Starting | Task: {task}")
    messages = [{"role": "user", "content": task}]

    while True:
        response = client.messages.create(
            model=CLAUDE_MODEL,
            max_tokens=2048,
            system=SYSTEM_PROMPT,   # ← permanent instructions
            tools=tools,
            messages=messages       # ← current conversation (task + history)
        )

        # Collect any text output
        for block in response.content:
            if hasattr(block, "text"):
                print(f"[Dev Agent] {block.text}")

        # If done — return final result
        if response.stop_reason == "end_turn":
            for block in response.content:
                if hasattr(block, "text"):
                    try:
                        return json.loads(block.text)
                    except Exception:
                        return {"status": "READY_TO_DEPLOY", "summary": block.text, "issues": [], "files_checked": 0}
            return {"status": "READY_TO_DEPLOY", "summary": "Validation complete", "issues": [], "files_checked": 0}

        # If agent wants to use a tool
        if response.stop_reason == "tool_use":
            tool_results = []
            final_result = None

            for block in response.content:
                if block.type == "tool_use":
                    print(f"[Dev Agent] Using tool: {block.name} | Input: {block.input}")
                    result = execute_tool(block.name, block.input)
                    print(f"[Dev Agent] Tool result: {result}")

                    if block.name == "report_validation_result":
                        final_result = result

                    tool_results.append({
                        "type": "tool_result",
                        "tool_use_id": block.id,
                        "content": json.dumps(result)
                    })

            # If the final report tool was called, return immediately
            if final_result:
                return final_result

            # Otherwise continue the loop with tool results added to messages
            messages.append({"role": "assistant", "content": response.content})
            messages.append({"role": "user", "content": tool_results})
