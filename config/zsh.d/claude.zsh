# Launch Claude Code with agent-scoped secrets resolved from 1Password.
#
# Variables and their op:// references live in $CLAUDE_OP_ENV_FILE
# (default: $XDG_CONFIG_HOME/claude/op.env, linked from config/claude/).
# `op run` resolves them for the claude process only; the parent shell is
# unchanged.
#
# `op run` also resolves every op:// reference already exported in the shell
# (e.g. the personal GH_TOKEN, FORGEJO_TOKEN, GITLAB_TOKEN). Those are removed
# from claude's environment first, so only values from the env file reach it.
#
# --no-masking is required: with masking on, `op run` pipes stdout and claude
# no longer has a terminal.

if chk::command "claude"
then
  CLAUDE_OP_ENV_FILE="${CLAUDE_OP_ENV_FILE:-$XDG_CONFIG_HOME/claude/op.env}"

  claude() {
    if ! chk::command "op"; then
      echo "claude: op (1Password CLI) not found; refusing to launch without agent secrets" >&2
      return 1
    fi
    if [[ ! -r "$CLAUDE_OP_ENV_FILE" ]]; then
      echo "claude: env file not readable: $CLAUDE_OP_ENV_FILE" >&2
      return 1
    fi

    local -a strip
    local name
    for name in ${(k)parameters[(R)*export*]}; do
      [[ ${(P)name} == op://* ]] && strip+=(-u "$name")
    done

    # `op run` execs claude from PATH, not this function, so there is no recursion.
    env "${strip[@]}" op run --no-masking --env-file="$CLAUDE_OP_ENV_FILE" -- claude "$@"
  }
fi
