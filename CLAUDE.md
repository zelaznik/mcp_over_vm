# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Purpose

This repository implements an **MCP VM Proxy** - a security pattern for running untrusted MCP (Model Context Protocol) servers in an isolated KVM virtual machine while allowing MCP clients (like Claude Code) on the host to interact with them safely.

## Architecture

### High-Level Design

```
┌─────────────────────────────────────────────────────────────┐
│ Host Machine                                                 │
│                                                              │
│  ┌──────────────┐         ┌─────────────────┐              │
│  │ Claude Code  │────────▶│  mcp-vm-proxy   │              │
│  │  (MCP Client)│         │  (stdio proxy)  │              │
│  └──────────────┘         └────────┬────────┘              │
│                                     │                        │
│                                     │ SSH over             │
│                                     │ stdio                │
└─────────────────────────────────────┼────────────────────────┘
                                      │
                                      ▼
┌─────────────────────────────────────────────────────────────┐
│ KVM Virtual Machine (Untrusted)                             │
│                                                              │
│  ┌─────────────────┐         ┌──────────────────┐          │
│  │ vm-mcp-runner   │────────▶│  MCP Server      │          │
│  │ (dispatcher)    │         │  (playwright,    │          │
│  │                 │         │   filesystem,    │          │
│  │                 │         │   github, etc.)  │          │
│  └─────────────────┘         └──────────────────┘          │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

### Communication Flow

1. **Claude Code** invokes `mcp-vm-proxy <server-name> [args]` as a stdio-based process
2. **mcp-vm-proxy** (host script) forwards stdio over SSH to the VM
3. **vm-mcp-runner** (VM script) receives the request and dispatches to the appropriate MCP server
4. **MCP Server** (e.g., `npx @modelcontextprotocol/server-playwright`) executes in the VM
5. All MCP protocol messages flow back through the same stdio channel

### Security Model

**Threat Model**: Assume the VM is actively trying to exfiltrate credentials, API keys, and sensitive data from the host.

**Protections**:
- VM cannot initiate connections to host (only responds to host-initiated SSH)
- No credentials or API keys are sent to the VM
- Stdio provides unidirectional data flow controlled by the host
- MCP server code executes in complete isolation from host filesystem and processes

**Acceptable Risks**:
- VM has internet access (needed for Playwright to navigate URLs)
- VM can access host services at 192.168.122.1 (e.g., development servers)
- VM can learn about website structure/content being tested

## Key Components

### mcp-vm-proxy (Host)
- Location: `/usr/local/bin/mcp-vm-proxy` (or `~/bin/mcp-vm-proxy`)
- Purpose: Stdio proxy that forwards MCP requests over SSH
- Invoked by: Claude Code configuration
- Configuration: Environment variables `MCP_VM_HOST`, `MCP_VM_USER`, `MCP_VM_RUNNER`

### vm-mcp-runner.sh (VM)
- Location: `/opt/mcp-runner/run` (on the VM)
- Purpose: Registry/dispatcher for MCP servers
- Execution: Via SSH from mcp-vm-proxy
- Extensibility: Add new MCP servers by adding case statements

### Claude Code Configuration
- Location: `~/.config/claude/config.json`
- Format: Standard MCP server configuration pointing to `mcp-vm-proxy`
- Example: See `claude-config-example.json`

## Development Workflow

### Adding a New MCP Server

1. Edit `vm-mcp-runner.sh` and add a new case for your server:
   ```bash
   myserver)
     exec npx -y @modelcontextprotocol/server-myserver "$@"
     ;;
   ```

2. Copy updated script to VM:
   ```bash
   scp vm-mcp-runner.sh ubuntu@192.168.122.2:/tmp/
   ssh ubuntu@192.168.122.2 "sudo mv /tmp/vm-mcp-runner.sh /opt/mcp-runner/run"
   ```

3. Update Claude Code config to include the new server:
   ```json
   {
     "mcpServers": {
       "myserver": {
         "command": "mcp-vm-proxy",
         "args": ["myserver", "arg1", "arg2"]
       }
     }
   }
   ```

4. Restart Claude Code

### Testing the Proxy

Test SSH connectivity:
```bash
ssh ubuntu@192.168.122.2 echo "works"
```

Test MCP runner directly:
```bash
ssh ubuntu@192.168.122.2 "/opt/mcp-runner/run playwright --help"
```

Test proxy end-to-end:
```bash
echo '{"jsonrpc":"2.0","method":"initialize","params":{},"id":1}' | mcp-vm-proxy playwright
```

### Debugging

**MCP server not found**:
- Check if server is registered in `vm-mcp-runner.sh`
- Verify script is up-to-date on VM

**SSH connection issues**:
- Verify VM is running and accessible
- Check SSH key authentication is configured
- Test manual SSH: `ssh ubuntu@192.168.122.2`

**npx/Node.js issues**:
- SSH to VM and verify: `which npx`
- Check Node.js version: `node --version`

**Playwright-specific issues**:
- Install browser dependencies in VM: `ssh ubuntu@192.168.122.2 "npx -y playwright install-deps"`

## Network Configuration

- **VM IP**: 192.168.122.2 (default, configurable via `MCP_VM_HOST`)
- **Host IP from VM**: 192.168.122.1
- **VM Internet Access**: Enabled (required for Playwright and npm packages)
- **Host Service Access from VM**: Allowed (for testing local dev servers)

## File Structure

```
.
├── CLAUDE.md                    # This file
├── SETUP.md                     # Step-by-step setup instructions
├── mcp-vm-proxy                 # Host-side proxy script
├── vm-mcp-runner.sh            # VM-side runner script
└── claude-config-example.json  # Example Claude Code configuration
```

## Common Tasks

**Update proxy configuration**: Edit environment variables in `~/.bashrc`:
```bash
export MCP_VM_HOST=192.168.122.2
export MCP_VM_USER=ubuntu
```

**Add Playwright browser support**: SSH to VM and run:
```bash
npx -y playwright install chromium firefox webkit
npx -y playwright install-deps
```

**Check MCP server logs**: SSH to VM during execution and monitor:
```bash
journalctl -f
```

**Restart Claude Code**: Required after changing configuration or adding new MCP servers
