#!/usr/bin/env python3
"""
Claude Toolkit Team Server - MCP server for multi-instance coordination.
"""

import json
import os
import sqlite3
import sys
import time
import random
import string
from pathlib import Path

# Database setup
DB_DIR = Path.home() / ".claude-toolkit"
DB_DIR.mkdir(parents=True, exist_ok=True)
DB_PATH = DB_DIR / "team.db"

def get_db():
    conn = sqlite3.connect(str(DB_PATH))
    conn.row_factory = sqlite3.Row
    return conn

def init_db():
    conn = get_db()
    conn.executescript("""
        CREATE TABLE IF NOT EXISTS teams (
            name TEXT PRIMARY KEY,
            created_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS agents (
            id TEXT PRIMARY KEY,
            team_name TEXT,
            role TEXT DEFAULT 'worker',
            display_name TEXT,
            last_heartbeat DATETIME DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS tasks (
            id TEXT PRIMARY KEY,
            team_name TEXT,
            title TEXT NOT NULL,
            status TEXT DEFAULT 'open',
            assigned_to TEXT,
            created_by TEXT,
            created_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS messages (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            team_name TEXT,
            from_agent TEXT,
            content TEXT,
            created_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS file_claims (
            file_path TEXT PRIMARY KEY,
            team_name TEXT,
            agent_id TEXT,
            claimed_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );
    """)
    conn.commit()
    return conn

def generate_id(prefix):
    chars = string.ascii_lowercase + string.digits
    suffix = ''.join(random.choices(chars, k=8))
    return f"{prefix}-{int(time.time())}-{suffix}"

# Config from environment
TEAM_NAME = os.environ.get("TEAM_NAME", "dev-team")
AGENT_ROLE = os.environ.get("AGENT_ROLE", "worker")
AGENT_NAME = os.environ.get("AGENT_NAME", f"agent-{generate_id('a')[-6:]}")
AGENT_ID = generate_id("agent")

def register_agent(conn):
    conn.execute("INSERT OR REPLACE INTO teams (name) VALUES (?)", (TEAM_NAME,))
    conn.execute("""
        INSERT OR REPLACE INTO agents (id, team_name, role, display_name, last_heartbeat)
        VALUES (?, ?, ?, ?, CURRENT_TIMESTAMP)
    """, (AGENT_ID, TEAM_NAME, AGENT_ROLE, AGENT_NAME))
    conn.commit()

# Tool implementations
def team_status(conn, args):
    agents = conn.execute("""
        SELECT display_name, role, last_heartbeat FROM agents
        WHERE team_name = ? AND last_heartbeat > datetime('now', '-5 minutes')
        ORDER BY role DESC, display_name
    """, (TEAM_NAME,)).fetchall()
    
    tasks = conn.execute("""
        SELECT status, COUNT(*) as count FROM tasks
        WHERE team_name = ? GROUP BY status
    """, (TEAM_NAME,)).fetchall()
    
    return {
        "team": TEAM_NAME,
        "you": {"id": AGENT_ID, "name": AGENT_NAME, "role": AGENT_ROLE},
        "online": [dict(a) for a in agents],
        "tasks": [dict(t) for t in tasks]
    }

def team_broadcast(conn, args):
    message = args.get("message", "")
    conn.execute("""
        INSERT INTO messages (team_name, from_agent, content) VALUES (?, ?, ?)
    """, (TEAM_NAME, AGENT_NAME, message))
    conn.commit()
    
    count = conn.execute("""
        SELECT COUNT(*) FROM agents
        WHERE team_name = ? AND last_heartbeat > datetime('now', '-5 minutes')
    """, (TEAM_NAME,)).fetchone()[0]
    
    return {"sent": True, "recipients": count, "message": message}

def team_tasks(conn, args):
    filter_type = args.get("filter", "all")
    
    query = """
        SELECT t.id, t.title, t.status, a.display_name as assigned_name
        FROM tasks t LEFT JOIN agents a ON t.assigned_to = a.id
        WHERE t.team_name = ?
    """
    params = [TEAM_NAME]
    
    if filter_type == "mine":
        query += " AND t.assigned_to = ?"
        params.append(AGENT_ID)
    elif filter_type == "unassigned":
        query += " AND t.assigned_to IS NULL"
    
    tasks = conn.execute(query + " ORDER BY t.created_at DESC", params).fetchall()
    return {"tasks": [dict(t) for t in tasks], "filter": filter_type}

def team_assign(conn, args):
    agent_name = args.get("agent", "")
    task_title = args.get("task", "")
    
    target = conn.execute(
        "SELECT id FROM agents WHERE team_name = ? AND display_name = ?",
        (TEAM_NAME, agent_name)
    ).fetchone()
    
    task_id = generate_id("task")
    conn.execute("""
        INSERT INTO tasks (id, team_name, title, assigned_to, created_by)
        VALUES (?, ?, ?, ?, ?)
    """, (task_id, TEAM_NAME, task_title, target["id"] if target else None, AGENT_ID))
    conn.commit()
    
    return {"task_id": task_id, "assigned_to": agent_name or "unassigned"}

def team_complete(conn, args):
    task_id = args.get("task_id", "")
    conn.execute("""
        UPDATE tasks SET status = 'completed' WHERE id = ? AND team_name = ?
    """, (task_id, TEAM_NAME))
    conn.commit()
    return {"completed": task_id}

def team_claim(conn, args):
    file_path = args.get("file", "")
    
    existing = conn.execute("""
        SELECT a.display_name FROM file_claims fc
        JOIN agents a ON fc.agent_id = a.id
        WHERE fc.file_path = ? AND fc.team_name = ? AND fc.agent_id != ?
    """, (file_path, TEAM_NAME, AGENT_ID)).fetchone()
    
    if existing:
        return {"claimed": False, "owner": existing["display_name"], "file": file_path}
    
    conn.execute("""
        INSERT OR REPLACE INTO file_claims (file_path, team_name, agent_id)
        VALUES (?, ?, ?)
    """, (file_path, TEAM_NAME, AGENT_ID))
    conn.commit()
    return {"claimed": True, "file": file_path}

TOOLS = {
    "team_status": team_status,
    "team_broadcast": team_broadcast,
    "team_tasks": team_tasks,
    "team_assign": team_assign,
    "team_complete": team_complete,
    "team_claim": team_claim,
}

def handle_request(conn, request):
    method = request.get("method", "")
    
    if method == "tools/list":
        return {
            "tools": [
                {"name": "team_status", "description": "Get team status and online members",
                 "inputSchema": {"type": "object", "properties": {}}},
                {"name": "team_broadcast", "description": "Send message to team",
                 "inputSchema": {"type": "object", "properties": {"message": {"type": "string"}}, "required": ["message"]}},
                {"name": "team_tasks", "description": "List tasks",
                 "inputSchema": {"type": "object", "properties": {"filter": {"type": "string", "enum": ["all", "mine", "unassigned"]}}}},
                {"name": "team_assign", "description": "Assign task to agent",
                 "inputSchema": {"type": "object", "properties": {"agent": {"type": "string"}, "task": {"type": "string"}}, "required": ["agent", "task"]}},
                {"name": "team_complete", "description": "Mark task complete",
                 "inputSchema": {"type": "object", "properties": {"task_id": {"type": "string"}}, "required": ["task_id"]}},
                {"name": "team_claim", "description": "Claim file to prevent conflicts",
                 "inputSchema": {"type": "object", "properties": {"file": {"type": "string"}}, "required": ["file"]}},
            ]
        }
    
    elif method == "tools/call":
        params = request.get("params", {})
        tool_name = params.get("name", "")
        tool_args = params.get("arguments", {})
        
        if tool_name in TOOLS:
            result = TOOLS[tool_name](conn, tool_args)
            return {"content": [{"type": "text", "text": json.dumps(result, indent=2)}]}
        else:
            return {"error": f"Unknown tool: {tool_name}"}
    
    return {"error": f"Unknown method: {method}"}

def main():
    conn = init_db()
    register_agent(conn)
    print(f"Team server started: {AGENT_NAME} ({AGENT_ROLE}) in {TEAM_NAME}", file=sys.stderr)
    
    # Simple JSON-RPC over stdio
    for line in sys.stdin:
        try:
            request = json.loads(line.strip())
            response = handle_request(conn, request)
            response["id"] = request.get("id")
            print(json.dumps(response), flush=True)
        except json.JSONDecodeError:
            print(json.dumps({"error": "Invalid JSON"}), flush=True)
        except Exception as e:
            print(json.dumps({"error": str(e)}), flush=True)

if __name__ == "__main__":
    main()
