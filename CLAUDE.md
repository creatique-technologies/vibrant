# Vibrant — Claude Code Project Guide

## Project Overview
Vibrant is a **Salesforce DX project** with an integrated **Claude AI agent pipeline** for automated validation, deployment, and tracking. It targets two custom apps: `Vibrant_Sales` and `Vibrant_Service`.

## Tech Stack
| Layer | Technology |
|-------|-----------|
| Platform | Salesforce DX (SF CLI v2, API v66.0) |
| Frontend | Lightning Web Components (LWC) + Aura |
| Backend | Apex classes, triggers |
| AI Agents | Python 3 + Anthropic SDK (`claude-sonnet-4-6`) |
| Code Quality | ESLint (LWC/Aura rules), Prettier (Apex + XML + JS) |
| Testing | Jest (`@salesforce/sfdx-lwc-jest`) |
| Git Hooks | Husky + lint-staged (runs Prettier + ESLint on pre-commit) |

## Project Structure
```
force-app/main/default/
  applications/       # Vibrant_Sales, Vibrant_Service custom apps
  flexipages/         # Record pages: Lead, Account, Contact, Opportunity, etc.
  layouts/            # Standard object layouts
  lwc/                # Lightning Web Components
  aura/               # Aura components
  classes/            # Apex classes
  triggers/           # Apex triggers
  objects/            # Custom object definitions
  profiles/           # Admin profile
  permissionsets/     # Permission sets
  staticresources/    # Static resources

agents/
  dev_agent.py        # Validates metadata before deployment
  deploy_agent.py     # Executes SF CLI deployment
  tracker_agent.py    # Logs deployments to JSON
  orchestrator.py     # Chains all three agents
  config.py           # API keys, org alias, paths (uses env var ANTHROPIC_API_KEY)
  shared/
    deployment_log.json  # Persistent deployment history

manifest/
  package.xml         # Deployment manifest (all components)

config/
  project-scratch-def.json  # Scratch org definition
```

## Common Commands

### Salesforce CLI
```bash
# Deploy to default org using manifest
sf project deploy start --manifest manifest/package.xml

# Deploy and wait for completion
sf project deploy start --manifest manifest/package.xml --wait 10

# Check deploy status
sf project deploy report --job-id <JOB_ID>

# Open org in browser
sf org open

# List available orgs
sf org list

# Create scratch org
sf org create scratch --definition-file config/project-scratch-def.json --alias myOrg --set-default
```

### AI Agent Pipeline
```bash
cd agents
python orchestrator.py "Validate and deploy all Vibrant metadata"

# Validate only (dev agent)
python dev_agent.py

# Deploy only
python deploy_agent.py
```

### Code Quality
```bash
npm run lint          # ESLint on JS/LWC/Aura
npm run prettier      # Format all files
npm run test:unit     # Run LWC Jest tests
npm run precommit     # Full pre-commit check (lint + format)
```

## Key Configuration Files
- `sfdx-project.json` — Salesforce DX project config, API version 66.0
- `manifest/package.xml` — Components included in deployments
- `agents/config.py` — Agent config; **always use `ANTHROPIC_API_KEY` env var**, never hardcode
- `.prettierrc` — Prettier rules for Apex, XML, HTML, JS
- `eslint.config.js` — ESLint rules for LWC and Aura

## Org Alias
Default org alias: **`vscodeOrg`**

## Agent Pipeline Architecture
```
User Task
  └─> Orchestrator
        ├─> Dev Agent       (validates metadata XML)
        │     └─ BLOCKED → logs attempt, stops
        │     └─ READY   → continues
        ├─> Deploy Agent    (runs sf project deploy start)
        └─> Tracker Agent   (logs result to deployment_log.json)
```

## Development Conventions
- LWC components live in `force-app/main/default/lwc/<componentName>/`
- Apex classes live in `force-app/main/default/classes/` with a companion `.cls-meta.xml`
- All Salesforce metadata must have a companion `-meta.xml` file
- XML files must declare `xmlns="http://soap.sforce.com/2006/04/metadata"` and correct API version
- Run `npm run prettier` before committing any Apex or XML files
- Aura bundles follow the `force-app/main/default/aura/<BundleName>/` structure
