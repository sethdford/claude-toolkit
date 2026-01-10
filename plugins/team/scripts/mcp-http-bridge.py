#!/usr/bin/env python3
"""
MCP HTTP Bridge - Bridges Claude Code's stdio MCP to our HTTP team server.

Claude Code spawns this script (stdio), which forwards requests to the shared HTTP server.
This allows all Claude instances to share a single team server.
"""

import json
import os
import sys
import urllib.request
import urllib.error

# Configuration
SERVER_URL = os.environ.get("TEAM_SERVER_URL", "http://localhost:3456")
TEAM_NAME = os.environ.get("TEAM_NAME", "default")
AGENT_ROLE = os.environ.get("AGENT_ROLE", "worker")
AGENT_NAME = os.environ.get("AGENT_NAME", f"agent-{os.getpid()}")
AGENT_ID = os.environ.get("AGENT_ID", f"agent-{os.getpid()}-{id(sys)}")


def make_request(path, method="GET", data=None):
    """Make HTTP request to team server."""
    url = f"{SERVER_URL}{path}"
    headers = {
        "Content-Type": "application/json",
        "X-Agent-ID": AGENT_ID,
        "X-Team-Name": TEAM_NAME,
    }

    if data:
        data = json.dumps(data).encode()

    req = urllib.request.Request(url, data=data, headers=headers, method=method)

    try:
        with urllib.request.urlopen(req, timeout=10) as response:
            return json.loads(response.read().decode())
    except urllib.error.URLError as e:
        return {"error": f"Server connection failed: {e}"}
    except json.JSONDecodeError:
        return {"error": "Invalid JSON response"}


def handle_mcp_request(request):
    """Forward MCP request to HTTP server."""
    # Add agent info to request
    request["agent_id"] = AGENT_ID
    request["agent_name"] = AGENT_NAME
    request["agent_role"] = AGENT_ROLE
    request["team_name"] = TEAM_NAME

    return make_request("/mcp", method="POST", data=request)


def main():
    # Register with server on startup
    make_request("/register", method="POST", data={
        "agent_id": AGENT_ID,
        "agent_name": AGENT_NAME,
        "agent_role": AGENT_ROLE,
        "team_name": TEAM_NAME
    })

    print(f"MCP bridge started: {AGENT_NAME} -> {SERVER_URL}", file=sys.stderr)

    # Process stdin line by line (JSON-RPC over stdio)
    for line in sys.stdin:
        try:
            request = json.loads(line.strip())
            response = handle_mcp_request(request)

            # Ensure response has correct JSON-RPC structure
            if "jsonrpc" not in response:
                response = {
                    "jsonrpc": "2.0",
                    "id": request.get("id"),
                    "result": response
                }

            print(json.dumps(response), flush=True)

        except json.JSONDecodeError:
            print(json.dumps({
                "jsonrpc": "2.0",
                "error": {"code": -32700, "message": "Parse error"}
            }), flush=True)
        except Exception as e:
            print(json.dumps({
                "jsonrpc": "2.0",
                "error": {"code": -32603, "message": str(e)}
            }), flush=True)


if __name__ == "__main__":
    main()
