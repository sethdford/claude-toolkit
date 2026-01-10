# Recommended Claude Code Settings for Team Plugin

These settings optimize Claude Code for multi-agent team coordination.

## Enable in Claude Code Settings

Add these to your Claude Code configuration (`~/.claude/settings.json` or project settings):

```json
{
  "permissions": {
    "allow": [
      "mcp:team_*",
      "Bash(curl:*localhost:3847*)",
      "Read",
      "Write",
      "Edit"
    ]
  },
  "mcpServers": {
    "team": {
      "command": "python3",
      "args": ["/path/to/plugins/team/scripts/mcp-http-bridge.py"],
      "env": {
        "TEAM_SERVER_URL": "http://localhost:3847",
        "TEAM_NAME": "${CLAUDE_TEAM_NAME:-dev-team}",
        "AGENT_ROLE": "${CLAUDE_TEAM_ROLE:-worker}",
        "AGENT_NAME": "${CLAUDE_TEAM_AGENT:-agent}"
      }
    }
  }
}
```

## Environment Setup Script

Create a shell alias for easy team launching:

```bash
# Add to ~/.zshrc or ~/.bashrc

# Team coordination functions
team-lead() {
  local name="${1:-alice}"
  local team="${2:-dev-team}"
  CLAUDE_TEAM_AGENT="$name" CLAUDE_TEAM_ROLE=lead CLAUDE_TEAM_NAME="$team" claude
}

team-worker() {
  local name="${1:-worker}"
  local team="${2:-dev-team}"
  CLAUDE_TEAM_AGENT="$name" CLAUDE_TEAM_ROLE=worker CLAUDE_TEAM_NAME="$team" claude
}

# Usage:
# team-lead alice my-project
# team-worker bob my-project
```

## Project-Level Configuration

For project-specific team settings, create `.claude/settings.local.json`:

```json
{
  "env": {
    "CLAUDE_TEAM_NAME": "my-project-team",
    "TEAM_SERVER_URL": "http://localhost:3847"
  }
}
```

## Recommended Workflows

### 1. Feature Development Team

```bash
# Terminal 1: Lead coordinates
team-lead alice feature-team

# Terminal 2-4: Workers implement
team-worker bob feature-team
team-worker carol feature-team
team-worker dave feature-team
```

### 2. Code Review Setup

```bash
# Reviewer terminal
CLAUDE_TEAM_AGENT=reviewer CLAUDE_TEAM_ROLE=lead claude

# Author terminal
CLAUDE_TEAM_AGENT=author CLAUDE_TEAM_ROLE=worker claude
```

### 3. Parallel Testing

```bash
# Test coordinator
team-lead test-lead qa-team

# Test runners
team-worker test-unit qa-team
team-worker test-integration qa-team
team-worker test-e2e qa-team
```

## Server Management

### Auto-start Server

Add to your shell profile to auto-start the team server:

```bash
# Auto-start team server if not running
if ! curl -s http://localhost:3847/health > /dev/null 2>&1; then
  (cd ~/path/to/claude-code-collab && node server.js &)
  echo "Team server started"
fi
```

### Systemd Service (Linux)

Create `/etc/systemd/system/claude-team-server.service`:

```ini
[Unit]
Description=Claude Team Coordination Server
After=network.target

[Service]
Type=simple
User=your-user
WorkingDirectory=/path/to/claude-code-collab
ExecStart=/usr/bin/node server.js
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

### LaunchAgent (macOS)

Create `~/Library/LaunchAgents/com.claude.team-server.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.claude.team-server</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/local/bin/node</string>
        <string>/path/to/claude-code-collab/server.js</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
</dict>
</plist>
```

Load with: `launchctl load ~/Library/LaunchAgents/com.claude.team-server.plist`
