#!/bin/bash
# VM MCP Runner - executes MCP servers in isolation
#
# This script runs ON THE VM and is invoked by the host-side mcp-vm-proxy.
# It acts as a registry/dispatcher for MCP servers, executing the appropriate
# server based on the name provided.
#
# Installation on VM:
#   sudo mkdir -p /opt/mcp-runner
#   sudo cp vm-mcp-runner.sh /opt/mcp-runner/run
#   sudo chmod +x /opt/mcp-runner/run
#
# Usage: /opt/mcp-runner/run <server-name> [args...]

set -euo pipefail

if [ $# -lt 1 ]; then
  echo '{"jsonrpc":"2.0","error":{"code":-32602,"message":"Missing server name"}}' >&2
  exit 1
fi

SERVER_NAME="$1"
shift

# Ensure Node.js and npx are available
if ! command -v npx &> /dev/null; then
  echo '{"jsonrpc":"2.0","error":{"code":-32603,"message":"npx not found - install Node.js"}}' >&2
  exit 1
fi

# Dispatch to the appropriate MCP server
case "$SERVER_NAME" in
  playwright)
    # Playwright MCP server for browser automation
    # Runs headless by default - browser executes in VM
    exec npx -y @modelcontextprotocol/server-playwright "$@"
    ;;

  filesystem)
    # Filesystem MCP server
    # SECURITY: Only expose safe directories to MCP
    # Example: exec npx -y @modelcontextprotocol/server-filesystem /safe/path
    if [ $# -lt 1 ]; then
      echo '{"jsonrpc":"2.0","error":{"code":-32602,"message":"filesystem server requires path argument"}}' >&2
      exit 1
    fi
    exec npx -y @modelcontextprotocol/server-filesystem "$@"
    ;;

  github)
    # GitHub MCP server
    # Note: Will need GITHUB_TOKEN in VM environment if using authenticated endpoints
    exec npx -y @modelcontextprotocol/server-github "$@"
    ;;

  # Add more MCP servers here as needed
  # template)
  #   exec npx -y @modelcontextprotocol/server-template "$@"
  #   ;;

  *)
    # Unknown server - return JSON-RPC error
    echo "{\"jsonrpc\":\"2.0\",\"error\":{\"code\":-32601,\"message\":\"Unknown MCP server: $SERVER_NAME\"}}" >&2
    exit 1
    ;;
esac
