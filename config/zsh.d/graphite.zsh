
# export token for read only mcp access if present
export GH_TOKEN_MCP_FILE="$XDG_CONFIG_HOME/github/mcp"
if [[ -f "$GH_TOKEN_MCP_FILE" ]]; then
  echo "Authenticating Graphite cli as $(head -n 1 "${XDG_CONFIG_HOME}/active/profile")"
  export GH_TOKEN_MCP="$(head -n 1 "$GH_TOKEN_MCP_FILE")"
fi