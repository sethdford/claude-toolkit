#!/usr/bin/env python3
"""
Claude Toolkit Shared Team Server - HTTP-based MCP server for real-time coordination.

All Claude Code instances connect to this single server via HTTP/SSE.
Enables real-time cross-terminal agent communication.

Usage:
    python3 shared_server.py              # Start on default port 3456
    python3 shared_server.py --port 8080  # Custom port
"""

import json
import os
import sqlite3
import sys
import time
import random
import string
import threading
import argparse
from pathlib import Path
from http.server import HTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse, parse_qs
import queue

# Configuration
DEFAULT_PORT = 3456
DB_DIR = Path.home() / ".claude-toolkit"
DB_DIR.mkdir(parents=True, exist_ok=True)
DB_PATH = DB_DIR / "team.db"
PID_FILE = DB_DIR / "team-server.pid"

# Connected clients for SSE broadcasting
connected_clients = {}  # agent_id -> queue
clients_lock = threading.Lock()


def get_db():
    conn = sqlite3.connect(str(DB_PATH), check_same_thread=False)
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
            status TEXT DEFAULT 'online',
            last_heartbeat DATETIME DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS tasks (
            id TEXT PRIMARY KEY,
            team_name TEXT,
            title TEXT NOT NULL,
            description TEXT,
            status TEXT DEFAULT 'open',
            assigned_to TEXT,
            created_by TEXT,
            created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
            completed_at DATETIME
        );
        CREATE TABLE IF NOT EXISTS messages (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            team_name TEXT,
            from_agent TEXT,
            to_agent TEXT,
            content TEXT,
            read_at DATETIME,
            created_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS file_claims (
            file_path TEXT PRIMARY KEY,
            team_name TEXT,
            agent_id TEXT,
            claimed_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            team_name TEXT,
            event_type TEXT,
            agent_id TEXT,
            payload TEXT,
            created_at DATETIME DEFAULT CURRENT_TIMESTAMP
        );
    """)
    conn.commit()
    return conn


def generate_id(prefix):
    chars = string.ascii_lowercase + string.digits
    suffix = ''.join(random.choices(chars, k=8))
    return f"{prefix}-{int(time.time())}-{suffix}"


def broadcast_event(team_name, event_type, payload, exclude_agent=None):
    """Broadcast event to all connected agents in the team."""
    event = {
        "type": event_type,
        "team": team_name,
        "payload": payload,
        "timestamp": time.time()
    }
    event_json = json.dumps(event)

    with clients_lock:
        for agent_id, q in connected_clients.items():
            if agent_id != exclude_agent:
                try:
                    q.put_nowait(event_json)
                except queue.Full:
                    pass  # Client not consuming fast enough


class TeamHandler(BaseHTTPRequestHandler):
    """HTTP handler for team coordination."""

    db = None

    def log_message(self, format, *args):
        # Quieter logging
        pass

    def send_json(self, data, status=200):
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Access-Control-Allow-Origin', '*')
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

    def send_sse_headers(self):
        self.send_response(200)
        self.send_header('Content-Type', 'text/event-stream')
        self.send_header('Cache-Control', 'no-cache')
        self.send_header('Connection', 'keep-alive')
        self.send_header('Access-Control-Allow-Origin', '*')
        self.end_headers()

    def do_OPTIONS(self):
        self.send_response(200)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, X-Agent-ID, X-Team-Name')
        self.end_headers()

    def do_GET(self):
        parsed = urlparse(self.path)
        path = parsed.path
        params = parse_qs(parsed.query)

        agent_id = self.headers.get('X-Agent-ID', 'unknown')
        team_name = self.headers.get('X-Team-Name', 'default')

        if path == '/health':
            self.send_json({"status": "ok", "clients": len(connected_clients)})

        elif path == '/events':
            # SSE endpoint for real-time events
            self.handle_sse(agent_id, team_name)

        elif path == '/status':
            self.send_json(self.get_team_status(team_name, agent_id))

        elif path == '/tasks':
            filter_type = params.get('filter', ['all'])[0]
            self.send_json(self.get_tasks(team_name, agent_id, filter_type))

        elif path == '/messages':
            self.send_json(self.get_messages(team_name, agent_id))

        else:
            self.send_json({"error": "Not found"}, 404)

    def do_POST(self):
        parsed = urlparse(self.path)
        path = parsed.path

        content_length = int(self.headers.get('Content-Length', 0))
        body = json.loads(self.rfile.read(content_length)) if content_length else {}

        agent_id = self.headers.get('X-Agent-ID', body.get('agent_id', 'unknown'))
        team_name = self.headers.get('X-Team-Name', body.get('team_name', 'default'))
        agent_name = body.get('agent_name', agent_id)
        agent_role = body.get('agent_role', 'worker')

        if path == '/register':
            result = self.register_agent(team_name, agent_id, agent_name, agent_role)
            self.send_json(result)

        elif path == '/heartbeat':
            self.update_heartbeat(agent_id)
            self.send_json({"ok": True})

        elif path == '/broadcast':
            message = body.get('message', '')
            result = self.broadcast_message(team_name, agent_id, agent_name, message)
            self.send_json(result)

        elif path == '/assign':
            task = body.get('task', '')
            target = body.get('agent', '')
            result = self.assign_task(team_name, agent_id, task, target)
            self.send_json(result)

        elif path == '/complete':
            task_id = body.get('task_id', '')
            result = self.complete_task(team_name, agent_id, task_id)
            self.send_json(result)

        elif path == '/claim':
            file_path = body.get('file', '')
            result = self.claim_file(team_name, agent_id, file_path)
            self.send_json(result)

        elif path == '/send':
            to_agent = body.get('to', '')
            message = body.get('message', '')
            result = self.send_direct_message(team_name, agent_id, agent_name, to_agent, message)
            self.send_json(result)

        elif path == '/mcp':
            # MCP JSON-RPC endpoint
            result = self.handle_mcp(body, team_name, agent_id, agent_name, agent_role)
            self.send_json(result)

        else:
            self.send_json({"error": "Not found"}, 404)

    def handle_sse(self, agent_id, team_name):
        """Handle Server-Sent Events connection."""
        self.send_sse_headers()

        # Create queue for this client
        client_queue = queue.Queue(maxsize=100)
        with clients_lock:
            connected_clients[agent_id] = client_queue

        print(f"[SSE] Agent {agent_id} connected (team: {team_name})", file=sys.stderr)

        # Notify others
        broadcast_event(team_name, "agent_connected", {"agent_id": agent_id}, exclude_agent=agent_id)

        try:
            # Send initial connection event
            self.wfile.write(f"data: {json.dumps({'type': 'connected', 'agent_id': agent_id})}\n\n".encode())
            self.wfile.flush()

            # Stream events
            while True:
                try:
                    event = client_queue.get(timeout=30)
                    self.wfile.write(f"data: {event}\n\n".encode())
                    self.wfile.flush()
                except queue.Empty:
                    # Send keepalive
                    self.wfile.write(b": keepalive\n\n")
                    self.wfile.flush()
        except (BrokenPipeError, ConnectionResetError):
            pass
        finally:
            with clients_lock:
                connected_clients.pop(agent_id, None)
            print(f"[SSE] Agent {agent_id} disconnected", file=sys.stderr)
            broadcast_event(team_name, "agent_disconnected", {"agent_id": agent_id})

    def register_agent(self, team_name, agent_id, agent_name, agent_role):
        conn = get_db()
        conn.execute("INSERT OR REPLACE INTO teams (name) VALUES (?)", (team_name,))
        conn.execute("""
            INSERT OR REPLACE INTO agents (id, team_name, role, display_name, status, last_heartbeat)
            VALUES (?, ?, ?, ?, 'online', CURRENT_TIMESTAMP)
        """, (agent_id, team_name, agent_role, agent_name))
        conn.commit()

        broadcast_event(team_name, "agent_registered", {
            "agent_id": agent_id,
            "agent_name": agent_name,
            "role": agent_role
        }, exclude_agent=agent_id)

        return {"registered": True, "agent_id": agent_id, "team": team_name}

    def update_heartbeat(self, agent_id):
        conn = get_db()
        conn.execute("UPDATE agents SET last_heartbeat = CURRENT_TIMESTAMP WHERE id = ?", (agent_id,))
        conn.commit()

    def get_team_status(self, team_name, agent_id):
        conn = get_db()
        agents = conn.execute("""
            SELECT id, display_name, role, status, last_heartbeat FROM agents
            WHERE team_name = ? AND last_heartbeat > datetime('now', '-5 minutes')
            ORDER BY role DESC, display_name
        """, (team_name,)).fetchall()

        tasks = conn.execute("""
            SELECT status, COUNT(*) as count FROM tasks
            WHERE team_name = ? GROUP BY status
        """, (team_name,)).fetchall()

        unread = conn.execute("""
            SELECT COUNT(*) FROM messages
            WHERE team_name = ? AND (to_agent = ? OR to_agent IS NULL) AND read_at IS NULL
        """, (team_name, agent_id)).fetchone()[0]

        return {
            "team": team_name,
            "online": [dict(a) for a in agents],
            "tasks": {t["status"]: t["count"] for t in tasks},
            "unread_messages": unread,
            "connected_clients": len(connected_clients)
        }

    def get_tasks(self, team_name, agent_id, filter_type):
        conn = get_db()
        query = """
            SELECT t.id, t.title, t.description, t.status, t.created_at,
                   a.display_name as assigned_name, c.display_name as created_by_name
            FROM tasks t
            LEFT JOIN agents a ON t.assigned_to = a.id
            LEFT JOIN agents c ON t.created_by = c.id
            WHERE t.team_name = ?
        """
        params = [team_name]

        if filter_type == "mine":
            query += " AND t.assigned_to = ?"
            params.append(agent_id)
        elif filter_type == "unassigned":
            query += " AND t.assigned_to IS NULL AND t.status = 'open'"
        elif filter_type == "open":
            query += " AND t.status = 'open'"

        tasks = conn.execute(query + " ORDER BY t.created_at DESC LIMIT 50", params).fetchall()
        return {"tasks": [dict(t) for t in tasks], "filter": filter_type}

    def get_messages(self, team_name, agent_id):
        conn = get_db()
        messages = conn.execute("""
            SELECT m.id, m.from_agent, a.display_name as from_name, m.content, m.created_at
            FROM messages m
            LEFT JOIN agents a ON m.from_agent = a.id
            WHERE m.team_name = ? AND (m.to_agent = ? OR m.to_agent IS NULL)
            ORDER BY m.created_at DESC LIMIT 50
        """, (team_name, agent_id)).fetchall()

        # Mark as read
        conn.execute("""
            UPDATE messages SET read_at = CURRENT_TIMESTAMP
            WHERE team_name = ? AND (to_agent = ? OR to_agent IS NULL) AND read_at IS NULL
        """, (team_name, agent_id))
        conn.commit()

        return {"messages": [dict(m) for m in messages]}

    def broadcast_message(self, team_name, agent_id, agent_name, message):
        conn = get_db()
        conn.execute("""
            INSERT INTO messages (team_name, from_agent, content) VALUES (?, ?, ?)
        """, (team_name, agent_id, message))
        conn.commit()

        broadcast_event(team_name, "broadcast", {
            "from": agent_name,
            "message": message
        }, exclude_agent=agent_id)

        return {"sent": True, "recipients": len(connected_clients) - 1}

    def assign_task(self, team_name, agent_id, task_title, target_name):
        conn = get_db()

        target = None
        if target_name:
            target = conn.execute(
                "SELECT id, display_name FROM agents WHERE team_name = ? AND display_name = ?",
                (team_name, target_name)
            ).fetchone()

        task_id = generate_id("task")
        conn.execute("""
            INSERT INTO tasks (id, team_name, title, assigned_to, created_by)
            VALUES (?, ?, ?, ?, ?)
        """, (task_id, team_name, task_title, target["id"] if target else None, agent_id))
        conn.commit()

        broadcast_event(team_name, "task_assigned", {
            "task_id": task_id,
            "title": task_title,
            "assigned_to": target_name or "unassigned"
        })

        return {"task_id": task_id, "assigned_to": target_name or "unassigned"}

    def complete_task(self, team_name, agent_id, task_id):
        conn = get_db()
        conn.execute("""
            UPDATE tasks SET status = 'completed', completed_at = CURRENT_TIMESTAMP
            WHERE id = ? AND team_name = ?
        """, (task_id, team_name))
        conn.commit()

        broadcast_event(team_name, "task_completed", {
            "task_id": task_id,
            "completed_by": agent_id
        })

        return {"completed": task_id}

    def claim_file(self, team_name, agent_id, file_path):
        conn = get_db()

        existing = conn.execute("""
            SELECT a.display_name FROM file_claims fc
            JOIN agents a ON fc.agent_id = a.id
            WHERE fc.file_path = ? AND fc.team_name = ? AND fc.agent_id != ?
        """, (file_path, team_name, agent_id)).fetchone()

        if existing:
            return {"claimed": False, "owner": existing["display_name"], "file": file_path}

        conn.execute("""
            INSERT OR REPLACE INTO file_claims (file_path, team_name, agent_id)
            VALUES (?, ?, ?)
        """, (file_path, team_name, agent_id))
        conn.commit()

        broadcast_event(team_name, "file_claimed", {
            "file": file_path,
            "agent_id": agent_id
        })

        return {"claimed": True, "file": file_path}

    def send_direct_message(self, team_name, from_id, from_name, to_name, message):
        conn = get_db()

        target = conn.execute(
            "SELECT id FROM agents WHERE team_name = ? AND display_name = ?",
            (team_name, to_name)
        ).fetchone()

        if not target:
            return {"sent": False, "error": f"Agent '{to_name}' not found"}

        conn.execute("""
            INSERT INTO messages (team_name, from_agent, to_agent, content) VALUES (?, ?, ?, ?)
        """, (team_name, from_id, target["id"], message))
        conn.commit()

        # Direct notification
        with clients_lock:
            if target["id"] in connected_clients:
                try:
                    connected_clients[target["id"]].put_nowait(json.dumps({
                        "type": "direct_message",
                        "from": from_name,
                        "message": message
                    }))
                except queue.Full:
                    pass

        return {"sent": True, "to": to_name}

    def handle_mcp(self, request, team_name, agent_id, agent_name, agent_role):
        """Handle MCP JSON-RPC requests."""
        method = request.get("method", "")
        params = request.get("params", {})

        if method == "initialize":
            return {
                "jsonrpc": "2.0",
                "id": request.get("id"),
                "result": {
                    "protocolVersion": "2024-11-05",
                    "capabilities": {"tools": {}},
                    "serverInfo": {"name": "claude-team-server", "version": "2.0.0"}
                }
            }

        elif method == "tools/list":
            return {
                "jsonrpc": "2.0",
                "id": request.get("id"),
                "result": {
                    "tools": [
                        {"name": "team_status", "description": "Get team status, online agents, and task summary",
                         "inputSchema": {"type": "object", "properties": {}}},
                        {"name": "team_broadcast", "description": "Send real-time message to all team members",
                         "inputSchema": {"type": "object", "properties": {"message": {"type": "string"}}, "required": ["message"]}},
                        {"name": "team_send", "description": "Send direct message to specific agent",
                         "inputSchema": {"type": "object", "properties": {"to": {"type": "string"}, "message": {"type": "string"}}, "required": ["to", "message"]}},
                        {"name": "team_tasks", "description": "List tasks (filter: all, mine, unassigned, open)",
                         "inputSchema": {"type": "object", "properties": {"filter": {"type": "string", "enum": ["all", "mine", "unassigned", "open"]}}}},
                        {"name": "team_assign", "description": "Create and assign task to agent",
                         "inputSchema": {"type": "object", "properties": {"agent": {"type": "string"}, "task": {"type": "string"}}, "required": ["task"]}},
                        {"name": "team_complete", "description": "Mark task as completed",
                         "inputSchema": {"type": "object", "properties": {"task_id": {"type": "string"}}, "required": ["task_id"]}},
                        {"name": "team_claim", "description": "Claim exclusive access to a file",
                         "inputSchema": {"type": "object", "properties": {"file": {"type": "string"}}, "required": ["file"]}},
                        {"name": "team_messages", "description": "Get recent messages",
                         "inputSchema": {"type": "object", "properties": {}}},
                    ]
                }
            }

        elif method == "tools/call":
            tool_name = params.get("name", "")
            tool_args = params.get("arguments", {})

            # Register on first tool call
            self.register_agent(team_name, agent_id, agent_name, agent_role)
            self.update_heartbeat(agent_id)

            result = {}
            if tool_name == "team_status":
                result = self.get_team_status(team_name, agent_id)
            elif tool_name == "team_broadcast":
                result = self.broadcast_message(team_name, agent_id, agent_name, tool_args.get("message", ""))
            elif tool_name == "team_send":
                result = self.send_direct_message(team_name, agent_id, agent_name, tool_args.get("to", ""), tool_args.get("message", ""))
            elif tool_name == "team_tasks":
                result = self.get_tasks(team_name, agent_id, tool_args.get("filter", "all"))
            elif tool_name == "team_assign":
                result = self.assign_task(team_name, agent_id, tool_args.get("task", ""), tool_args.get("agent", ""))
            elif tool_name == "team_complete":
                result = self.complete_task(team_name, agent_id, tool_args.get("task_id", ""))
            elif tool_name == "team_claim":
                result = self.claim_file(team_name, agent_id, tool_args.get("file", ""))
            elif tool_name == "team_messages":
                result = self.get_messages(team_name, agent_id)
            else:
                return {"jsonrpc": "2.0", "id": request.get("id"), "error": {"code": -32601, "message": f"Unknown tool: {tool_name}"}}

            return {
                "jsonrpc": "2.0",
                "id": request.get("id"),
                "result": {"content": [{"type": "text", "text": json.dumps(result, indent=2)}]}
            }

        return {"jsonrpc": "2.0", "id": request.get("id"), "error": {"code": -32601, "message": f"Unknown method: {method}"}}


def is_server_running(port):
    """Check if server is already running."""
    import socket
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    result = sock.connect_ex(('localhost', port))
    sock.close()
    return result == 0


def main():
    parser = argparse.ArgumentParser(description='Claude Toolkit Shared Team Server')
    parser.add_argument('--port', type=int, default=DEFAULT_PORT, help=f'Port to listen on (default: {DEFAULT_PORT})')
    parser.add_argument('--check', action='store_true', help='Check if server is running and exit')
    args = parser.parse_args()

    if args.check:
        if is_server_running(args.port):
            print(f"Server is running on port {args.port}")
            sys.exit(0)
        else:
            print(f"Server is NOT running on port {args.port}")
            sys.exit(1)

    if is_server_running(args.port):
        print(f"Server already running on port {args.port}", file=sys.stderr)
        sys.exit(0)

    # Initialize database
    init_db()

    # Write PID file
    PID_FILE.write_text(str(os.getpid()))

    # Start server
    server = HTTPServer(('0.0.0.0', args.port), TeamHandler)
    print(f"Team server started on http://localhost:{args.port}", file=sys.stderr)
    print(f"  - Status: http://localhost:{args.port}/status", file=sys.stderr)
    print(f"  - Events: http://localhost:{args.port}/events (SSE)", file=sys.stderr)
    print(f"  - MCP:    http://localhost:{args.port}/mcp", file=sys.stderr)

    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nShutting down...", file=sys.stderr)
    finally:
        PID_FILE.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
