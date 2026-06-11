import os

# Anthropic API key - set this in your environment
ANTHROPIC_API_KEY = os.environ.get("ANTHROPIC_API_KEY")

# Salesforce org details
SF_ORG_ALIAS       = "vscodeOrg"
SF_PROJECT_PATH    = "c:/Users/BAPS/Documents/Vibrant"
SF_MANIFEST_PATH   = "manifest/package.xml"

# Model to use for all agents
CLAUDE_MODEL = "claude-sonnet-4-6"

# Deployment tracker file
TRACKER_FILE = "c:/Users/BAPS/Documents/Vibrant/agents/shared/deployment_log.json"
