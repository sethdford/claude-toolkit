#!/usr/bin/env python3
"""
MCP HTTP Bridge - Bridges Claude Code's stdio MCP to our HTTP team server.

This implements a proper MCP server that exposes team coordination tools
and forwards requests to the shared HTTP team server.
"""

import json
import os
import sys
import urllib.request
import urllib.error

# Configuration from environment
SERVER_URL = os.environ.get("TEAM_SERVER_URL", "http://localhost:3847")
TEAM_NAME = os.environ.get("TEAM_NAME", "default")
AGENT_ROLE = os.environ.get("AGENT_ROLE", "worker")
AGENT_NAME = os.environ.get("AGENT_NAME", f"agent-{os.getpid()}")

# Will be set after authentication
AGENT_UID = None
AUTH_TOKEN = None

# MCP Tool Definitions
TOOLS = [
    {
        "name": "team_status",
        "description": "Get team status and list of online members",
        "inputSchema": {
            "type": "object",
            "properties": {},
            "required": []
        }
    },
    {
        "name": "team_broadcast",
        "description": "Send a message to all team members",
        "inputSchema": {
            "type": "object",
            "properties": {
                "message": {
                    "type": "string",
                    "description": "The message to broadcast to the team"
                }
            },
            "required": ["message"]
        }
    },
    {
        "name": "team_tasks",
        "description": "List tasks for the team",
        "inputSchema": {
            "type": "object",
            "properties": {
                "filter": {
                    "type": "string",
                    "enum": ["all", "mine", "unassigned"],
                    "description": "Filter tasks: all, mine, or unassigned"
                }
            },
            "required": []
        }
    },
    {
        "name": "team_assign",
        "description": "Assign a task to a team member (lead only)",
        "inputSchema": {
            "type": "object",
            "properties": {
                "agent": {
                    "type": "string",
                    "description": "The agent handle to assign the task to"
                },
                "task": {
                    "type": "string",
                    "description": "The task subject/title"
                },
                "description": {
                    "type": "string",
                    "description": "Optional detailed description of the task"
                }
            },
            "required": ["agent", "task"]
        }
    },
    {
        "name": "team_complete",
        "description": "Mark a task as complete",
        "inputSchema": {
            "type": "object",
            "properties": {
                "task_id": {
                    "type": "string",
                    "description": "The ID of the task to mark as complete"
                }
            },
            "required": ["task_id"]
        }
    },
    {
        "name": "team_claim",
        "description": "Claim a file to prevent conflicts with other team members",
        "inputSchema": {
            "type": "object",
            "properties": {
                "file": {
                    "type": "string",
                    "description": "The file path to claim"
                }
            },
            "required": ["file"]
        }
    }
]


def log(msg):
    """Log to stderr for debugging."""
    print(f"[team-mcp] {msg}", file=sys.stderr, flush=True)


def make_request(path, method="GET", data=None):
    """Make HTTP request to team server."""
    url = f"{SERVER_URL}{path}"
    headers = {"Content-Type": "application/json"}

    if AUTH_TOKEN:
        headers["Authorization"] = f"Bearer {AUTH_TOKEN}"

    body = json.dumps(data).encode() if data else None
    req = urllib.request.Request(url, data=body, headers=headers, method=method)

    try:
        with urllib.request.urlopen(req, timeout=10) as response:
            return json.loads(response.read().decode())
    except urllib.error.HTTPError as e:
        error_body = e.read().decode() if e.fp else str(e)
        try:
            return json.loads(error_body)
        except:
            return {"error": f"HTTP {e.code}: {error_body}"}
    except urllib.error.URLError as e:
        return {"error": f"Connection failed: {e.reason}"}
    except Exception as e:
        return {"error": str(e)}


def authenticate():
    """Authenticate with the team server."""
    global AGENT_UID, AUTH_TOKEN

    agent_type = "team-lead" if AGENT_ROLE == "lead" else "worker"
    result = make_request("/auth", "POST", {
        "handle": AGENT_NAME,
        "teamName": TEAM_NAME,
        "agentType": agent_type
    })

    if "uid" in result:
        AGENT_UID = result["uid"]
        AUTH_TOKEN = result.get("token")
        log(f"Authenticated as {AGENT_NAME} ({agent_type}) on team {TEAM_NAME}")
        return True
    else:
        log(f"Auth failed: {result}")
        return False


def handle_team_status(args):
    """Get team status."""
    agents = make_request(f"/teams/{TEAM_NAME}/agents")
    tasks = make_request(f"/teams/{TEAM_NAME}/tasks")

    if isinstance(agents, list) and isinstance(tasks, list):
        agent_list = "\n".join([f"  - {a['handle']} ({a['agent_type']})" for a in agents])

        open_tasks = [t for t in tasks if t.get('status') == 'open']
        task_summary = f"{len(open_tasks)} open tasks" if open_tasks else "No open tasks"

        return {
            "content": [
                {
                    "type": "text",
                    "text": f"Team: {TEAM_NAME}\n\nAgents ({len(agents)}):\n{agent_list}\n\nTasks: {task_summary}"
                }
            ]
        }
    return {"content": [{"type": "text", "text": f"Error: {agents.get('error', 'Unknown error')}"}]}


def handle_team_broadcast(args):
    """Broadcast message to team."""
    message = args.get("message", "")
    if not message:
        return {"content": [{"type": "text", "text": "Error: message is required"}]}

    result = make_request(f"/teams/{TEAM_NAME}/broadcast", "POST", {
        "from": AGENT_UID,
        "text": message
    })

    if "id" in result:
        return {"content": [{"type": "text", "text": f"Broadcast sent to {TEAM_NAME}: {message}"}]}
    return {"content": [{"type": "text", "text": f"Error: {result.get('error', 'Failed to broadcast')}"}]}


def handle_team_tasks(args):
    """List team tasks."""
    filter_type = args.get("filter", "all")
    tasks = make_request(f"/teams/{TEAM_NAME}/tasks")

    if isinstance(tasks, list):
        if filter_type == "mine":
            tasks = [t for t in tasks if t.get("owner_handle") == AGENT_NAME]
        elif filter_type == "unassigned":
            tasks = [t for t in tasks if not t.get("owner_handle")]

        if not tasks:
            return {"content": [{"type": "text", "text": f"No tasks found (filter: {filter_type})"}]}

        task_lines = []
        for t in tasks:
            owner = t.get("owner_handle", "unassigned")
            status = t.get("status", "open")
            subject = t.get("subject", "No subject")
            task_id = t.get("id", "")[:8]
            task_lines.append(f"  [{status}] {subject} -> {owner} (id: {task_id}...)")

        return {"content": [{"type": "text", "text": f"Tasks ({len(tasks)}):\n" + "\n".join(task_lines)}]}

    return {"content": [{"type": "text", "text": f"Error: {tasks.get('error', 'Failed to get tasks')}"}]}


def handle_team_assign(args):
    """Assign a task."""
    agent = args.get("agent")
    task = args.get("task")
    description = args.get("description", "")

    if not agent or not task:
        return {"content": [{"type": "text", "text": "Error: agent and task are required"}]}

    result = make_request("/tasks", "POST", {
        "fromUid": AGENT_UID,
        "toHandle": agent,
        "teamName": TEAM_NAME,
        "subject": task,
        "description": description
    })

    if "id" in result:
        return {"content": [{"type": "text", "text": f"Task assigned to {agent}: {task} (id: {result['id'][:8]}...)"}]}
    return {"content": [{"type": "text", "text": f"Error: {result.get('error', 'Failed to assign task')}"}]}


def handle_team_complete(args):
    """Mark task as complete."""
    task_id = args.get("task_id")
    if not task_id:
        return {"content": [{"type": "text", "text": "Error: task_id is required"}]}

    result = make_request(f"/tasks/{task_id}", "PATCH", {"status": "resolved"})

    if result.get("status") == "resolved":
        return {"content": [{"type": "text", "text": f"Task {task_id[:8]}... marked as complete"}]}
    return {"content": [{"type": "text", "text": f"Error: {result.get('error', 'Failed to complete task')}"}]}


def handle_team_claim(args):
    """Claim a file (stored as a task for now)."""
    file_path = args.get("file")
    if not file_path:
        return {"content": [{"type": "text", "text": "Error: file is required"}]}

    # Create a claim task
    result = make_request("/tasks", "POST", {
        "fromUid": AGENT_UID,
        "toHandle": AGENT_NAME,
        "teamName": TEAM_NAME,
        "subject": f"[CLAIM] {file_path}",
        "description": f"File claimed by {AGENT_NAME}"
    })

    if "id" in result:
        return {"content": [{"type": "text", "text": f"Claimed: {file_path}"}]}
    return {"content": [{"type": "text", "text": f"Error: {result.get('error', 'Failed to claim file')}"}]}


# Tool handler dispatch
TOOL_HANDLERS = {
    "team_status": handle_team_status,
    "team_broadcast": handle_team_broadcast,
    "team_tasks": handle_team_tasks,
    "team_assign": handle_team_assign,
    "team_complete": handle_team_complete,
    "team_claim": handle_team_claim,
}


def handle_request(request):
    """Handle incoming MCP JSON-RPC request."""
    method = request.get("method")
    req_id = request.get("id")
    params = request.get("params", {})

    if method == "initialize":
        return {
            "jsonrpc": "2.0",
            "id": req_id,
            "result": {
                "protocolVersion": "2024-11-05",
                "capabilities": {"tools": {}},
                "serverInfo": {
                    "name": "team-coordination",
                    "version": "1.0.0"
                }
            }
        }

    elif method == "notifications/initialized":
        # No response needed for notifications
        return None

    elif method == "tools/list":
        return {
            "jsonrpc": "2.0",
            "id": req_id,
            "result": {"tools": TOOLS}
        }

    elif method == "tools/call":
        tool_name = params.get("name")
        tool_args = params.get("arguments", {})

        handler = TOOL_HANDLERS.get(tool_name)
        if handler:
            try:
                result = handler(tool_args)
                return {
                    "jsonrpc": "2.0",
                    "id": req_id,
                    "result": result
                }
            except Exception as e:
                return {
                    "jsonrpc": "2.0",
                    "id": req_id,
                    "result": {"content": [{"type": "text", "text": f"Error: {str(e)}"}]}
                }
        else:
            return {
                "jsonrpc": "2.0",
                "id": req_id,
                "error": {"code": -32601, "message": f"Unknown tool: {tool_name}"}
            }

    else:
        return {
            "jsonrpc": "2.0",
            "id": req_id,
            "error": {"code": -32601, "message": f"Method not found: {method}"}
        }


def main():
    """Main MCP server loop."""
    log(f"Starting MCP bridge: {AGENT_NAME} -> {SERVER_URL}")

    # Authenticate on startup
    if not authenticate():
        log("Warning: Authentication failed, some features may not work")

    # Process stdin line by line (JSON-RPC over stdio)
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue

        try:
            request = json.loads(line)
            response = handle_request(request)

            if response:  # Some methods (notifications) don't need responses
                print(json.dumps(response), flush=True)

        except json.JSONDecodeError as e:
            log(f"JSON parse error: {e}")
            print(json.dumps({
                "jsonrpc": "2.0",
                "id": None,
                "error": {"code": -32700, "message": "Parse error"}
            }), flush=True)
        except Exception as e:
            log(f"Error: {e}")
            print(json.dumps({
                "jsonrpc": "2.0",
                "id": None,
                "error": {"code": -32603, "message": str(e)}
            }), flush=True)


if __name__ == "__main__":
    main()
