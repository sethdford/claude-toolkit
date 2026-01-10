#!/usr/bin/env node
/**
 * CLI wrapper for team server
 */

import { spawn } from 'child_process';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const args = process.argv.slice(2);
const command = args[0];

if (command === 'start' || !command) {
  // Start the MCP server
  const server = spawn('node', [join(__dirname, 'index.js')], {
    stdio: 'inherit',
    env: process.env,
  });

  server.on('error', (err) => {
    console.error('Failed to start server:', err);
    process.exit(1);
  });

  process.on('SIGINT', () => {
    server.kill();
    process.exit(0);
  });
} else if (command === 'help') {
  console.log(`
Claude Toolkit Team Server

Usage:
  claude-team-server [command]

Commands:
  start     Start the MCP server (default)
  help      Show this help

Environment Variables:
  TEAM_NAME      Team identifier (default: dev-team)
  AGENT_ROLE     lead or worker (default: worker)
  AGENT_NAME     Display name for this agent

Example:
  TEAM_NAME=my-team AGENT_ROLE=lead claude-team-server start
  `);
} else {
  console.error(`Unknown command: ${command}`);
  console.error('Run "claude-team-server help" for usage');
  process.exit(1);
}
