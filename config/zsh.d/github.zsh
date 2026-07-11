
# authenticate gh cli if token is present
export GH_TOKEN_FILE="$XDG_CONFIG_HOME/github/token"
if [[ -f "$GH_TOKEN_FILE" ]]; then
  export GH_TOKEN="$(head -n 1 "$GH_TOKEN_FILE")"
  echo "Authenticating Github cli as $(head -n 1 "${XDG_CONFIG_HOME}/active/profile")"

  # echo "$GH_TOKEN" | gh auth login --with-token \
  #   || echo "warning: gh auth failed (check token / proxy)" >&2
fi
