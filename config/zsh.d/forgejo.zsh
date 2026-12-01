
export FORGEJO_TOKEN_FILE="$XDG_CONFIG_HOME/forgejo/token"

if [[ -f "$FORGEJO_TOKEN_FILE" ]]
then
  FORGEJO_TOKEN="$(head -n 1 $FORGEJO_TOKEN_FILE)"
  export FORGEJO_TOKEN
  export FORGEJO_URL="http://localhost:3000"
else
  unset FORGEJO_TOKEN
  unset FORGEJO_URL
fi
