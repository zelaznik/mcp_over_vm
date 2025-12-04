# MCP VM Proxy Setup Instructions

This guide walks through setting up MCP server isolation using a KVM virtual machine.

## Architecture Overview

- **Host**: Runs Claude Code (or other MCP clients)
- **VM**: Runs untrusted MCP server code in isolation
- **Proxy**: SSH-based stdio forwarding between host and VM

## Prerequisites

- KVM VM running Ubuntu (or similar)
- Node.js installed in VM (for npx)
- SSH access from host to VM

## Setup Steps

### 1. Configure VM Network

Your VM should be accessible from the host. Based on your setup:
- VM IP: `192.168.122.2` (adjust in mcp-vm-proxy if different)
- Host IP from VM perspective: `192.168.122.1`

Test connectivity:
```bash
# From host
ping 192.168.122.2
```

### 2. Set Up SSH Key Authentication

Generate SSH key on host (if you don't have one):
```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_mcp_vm -N ""
```

Copy public key to VM:
```bash
ssh-copy-id -i ~/.ssh/id_mcp_vm ubuntu@192.168.122.2
```

Test passwordless SSH:
```bash
ssh -i ~/.ssh/id_mcp_vm ubuntu@192.168.122.2 echo "SSH works"
```

Add to `~/.ssh/config` for convenience:
```
Host mcp-vm
  HostName 192.168.122.2
  User ubuntu
  IdentityFile ~/.ssh/id_mcp_vm
  StrictHostKeyChecking accept-new
  ServerAliveInterval 60
```

### 3. Install Node.js on VM

SSH into the VM:
```bash
ssh ubuntu@192.168.122.2
```

Install Node.js (Ubuntu example):
```bash
# Using NodeSource repository for latest LTS
curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash -
sudo apt-get install -y nodejs

# Verify
node --version
npx --version
```

### 4. Install MCP Runner on VM

While still SSH'd into the VM:
```bash
# Create directory
sudo mkdir -p /opt/mcp-runner

# You'll need to copy vm-mcp-runner.sh to the VM first
# Exit the VM and run from host:
exit
```

From host, copy the runner script to VM:
```bash
scp vm-mcp-runner.sh ubuntu@192.168.122.2:/tmp/
ssh ubuntu@192.168.122.2 "sudo mv /tmp/vm-mcp-runner.sh /opt/mcp-runner/run && sudo chmod +x /opt/mcp-runner/run"
```

Verify installation:
```bash
ssh ubuntu@192.168.122.2 "/opt/mcp-runner/run playwright --help"
```

### 5. Install MCP Proxy on Host

Copy the proxy script to your PATH:
```bash
sudo cp mcp-vm-proxy /usr/local/bin/
sudo chmod +x /usr/local/bin/mcp-vm-proxy
```

Or for user-local installation:
```bash
mkdir -p ~/bin
cp mcp-vm-proxy ~/bin/
chmod +x ~/bin/mcp-vm-proxy
# Ensure ~/bin is in your PATH
```

Set environment variables (optional, if your VM config differs):
```bash
# Add to ~/.bashrc or ~/.zshrc
export MCP_VM_HOST=192.168.122.2
export MCP_VM_USER=ubuntu
export MCP_VM_RUNNER=/opt/mcp-runner/run
```

Test the proxy:
```bash
echo '{"jsonrpc":"2.0","method":"initialize","params":{},"id":1}' | mcp-vm-proxy playwright
```

### 6. Configure Claude Code

Edit your Claude Code configuration (typically `~/.config/claude/config.json`):

```json
{
  "mcpServers": {
    "playwright": {
      "command": "mcp-vm-proxy",
      "args": ["playwright"]
    }
  }
}
```

Or if you installed to a custom location:
```json
{
  "mcpServers": {
    "playwright": {
      "command": "/full/path/to/mcp-vm-proxy",
      "args": ["playwright"]
    }
  }
}
```

### 7. Test End-to-End

Restart Claude Code and verify the MCP server is available. You should see "playwright" in the list of available MCP servers.

## Adding More MCP Servers

To add additional MCP servers:

1. Edit `vm-mcp-runner.sh` on the VM and add a new case:
```bash
  myserver)
    exec npx -y @modelcontextprotocol/server-myserver "$@"
    ;;
```

2. Update the script on the VM:
```bash
scp vm-mcp-runner.sh ubuntu@192.168.122.2:/tmp/
ssh ubuntu@192.168.122.2 "sudo mv /tmp/vm-mcp-runner.sh /opt/mcp-runner/run"
```

3. Add to Claude Code config:
```json
{
  "mcpServers": {
    "myserver": {
      "command": "mcp-vm-proxy",
      "args": ["myserver"]
    }
  }
}
```

## Troubleshooting

### SSH connection fails
- Verify VM is running: `virsh list`
- Check VM IP: `virsh domifaddr <vm-name>`
- Test SSH manually: `ssh ubuntu@192.168.122.2`

### npx not found
- SSH to VM and verify Node.js: `ssh ubuntu@192.168.122.2 "which npx"`
- Reinstall Node.js if needed

### MCP server errors
- Check VM logs: `ssh ubuntu@192.168.122.2 "journalctl -f"`
- Test MCP server directly in VM: `ssh ubuntu@192.168.122.2 "npx -y @modelcontextprotocol/server-playwright"`

### Browser automation fails (Playwright)
- Playwright may need additional dependencies in VM:
```bash
ssh ubuntu@192.168.122.2
npx -y playwright install-deps
```

## Security Notes

- The VM should be considered untrusted - don't store credentials there
- MCP servers in the VM can access the internet and your host's services at 192.168.122.1
- Consider firewall rules if you want to restrict VM → host communication
- SSH keys are only used for authentication, not for MCP protocol encryption
