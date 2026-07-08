#!/usr/bin/env bats
#
# Tests for `src init`.
#
# Run with:  bats test/src_init.bats
#
# Two layers:
#   1. _init-parse   — pure URL parsing across the three accepted forms.
#   2. init          — the full local sequence (init, README, commit, branch,
#                      remote add) run for real against a temp dir, with only
#                      `git push` stubbed so no network access is required.

setup() {
  SRC="${BATS_TEST_DIRNAME}/../bin/src"
  REAL_GIT="$(command -v git)"
  TMP="$(mktemp -d)"

  # Neutralize the host's git config so the test is hermetic. Without this, a
  # user's global `url.<x>.insteadOf` rewrite would silently change what
  # `git remote get-url` reports back.
  export GIT_CONFIG_GLOBAL="$TMP/gitconfig"
  export GIT_CONFIG_SYSTEM=/dev/null

  # Deterministic committer identity so `git commit` works without a user's
  # global git config being present.
  export GIT_AUTHOR_NAME="src test"
  export GIT_AUTHOR_EMAIL="src-test@example.com"
  export GIT_COMMITTER_NAME="src test"
  export GIT_COMMITTER_EMAIL="src-test@example.com"
}

teardown() {
  rm -rf "$TMP"
}

tsv() { printf '%s\t%s\t%s' "$1" "$2" "$3"; }

# --- _init-parse: URL forms ------------------------------------------------

@test "_init-parse: https url" {
  run "$SRC" _init-parse https://github.com/russelltsherman/ae-agent
  [ "$status" -eq 0 ]
  [ "$output" = "$(tsv github.com russelltsherman ae-agent)" ]
}

@test "_init-parse: https url with .git suffix and trailing slash" {
  run "$SRC" _init-parse https://github.com/russelltsherman/ae-agent.git/
  [ "$status" -eq 0 ]
  [ "$output" = "$(tsv github.com russelltsherman ae-agent)" ]
}

@test "_init-parse: ssh (git@) url" {
  run "$SRC" _init-parse git@github.com:russelltsherman/ae-agent.git
  [ "$status" -eq 0 ]
  [ "$output" = "$(tsv github.com russelltsherman ae-agent)" ]
}

@test "_init-parse: owner/repo shorthand defaults host to github.com" {
  run "$SRC" _init-parse russelltsherman/ae-agent
  [ "$status" -eq 0 ]
  [ "$output" = "$(tsv github.com russelltsherman ae-agent)" ]
}

@test "_init-parse: owner/repo shorthand with .git suffix" {
  run "$SRC" _init-parse russelltsherman/ae-agent.git
  [ "$status" -eq 0 ]
  [ "$output" = "$(tsv github.com russelltsherman ae-agent)" ]
}

@test "_init-parse: non-github host is preserved" {
  run "$SRC" _init-parse https://gitlab.com/acme/widget
  [ "$status" -eq 0 ]
  [ "$output" = "$(tsv gitlab.com acme widget)" ]
}

@test "_init-parse: bare word (no owner) is rejected" {
  run "$SRC" _init-parse ae-agent
  [ "$status" -ne 0 ]
  [[ "$output" == *"unsupported repo reference"* ]]
}

# --- init: full local sequence (push stubbed) ------------------------------

# Put a fake `git` on PATH that passes everything through to the real git
# except `push`, which it records and reports success for. Lets the whole
# local flow run for real without touching the network.
_stub_git() {
  local bin="$TMP/bin"
  mkdir -p "$bin"
  cat > "$bin/git" <<EOF
#!/usr/bin/env bash
if [ "\$1" = "push" ]; then
  printf '%s\n' "\$*" >> "$TMP/push.log"
  exit 0
fi
exec "$REAL_GIT" "\$@"
EOF
  chmod +x "$bin/git"
  PATH="$bin:$PATH"
}

@test "init: seeds README, commits on main, adds ssh origin, pushes" {
  local work="$TMP/work"
  mkdir -p "$work"
  cd "$work"
  _stub_git

  run "$SRC" init russelltsherman/ae-agent
  [ "$status" -eq 0 ]

  # README seeded with the repo name as the heading.
  [ "$(cat README.md)" = "# ae-agent" ]

  # First commit exists with the expected message.
  [ "$("$REAL_GIT" -C "$work" log -1 --pretty=%s)" = "initial commit" ]

  # Branch renamed to main.
  [ "$("$REAL_GIT" -C "$work" symbolic-ref --short HEAD)" = "main" ]

  # origin normalized to the SSH form regardless of input.
  [ "$("$REAL_GIT" -C "$work" remote get-url origin)" = "git@github.com:russelltsherman/ae-agent.git" ]

  # Push was invoked exactly once with -u origin main.
  [ "$(grep -c 'push -u origin main' "$TMP/push.log")" -eq 1 ]
}

@test "init: https input still produces an ssh origin" {
  local work="$TMP/work2"
  mkdir -p "$work"
  cd "$work"
  _stub_git

  run "$SRC" init https://github.com/acme/widget.git
  [ "$status" -eq 0 ]
  [ "$(cat README.md)" = "# widget" ]
  [ "$("$REAL_GIT" -C "$work" remote get-url origin)" = "git@github.com:acme/widget.git" ]
}

@test "init: preserves an existing README.md" {
  local work="$TMP/work-readme"
  mkdir -p "$work"
  cd "$work"
  printf 'pre-existing content\n' > README.md
  _stub_git

  run "$SRC" init russelltsherman/ae-agent
  [ "$status" -eq 0 ]

  # README left untouched (not overwritten, not appended to).
  [ "$(cat README.md)" = "pre-existing content" ]
  [[ "$output" == *"already exists"* ]]

  # It is still committed and pushed.
  [ "$("$REAL_GIT" -C "$work" log -1 --pretty=%s)" = "initial commit" ]
  [ "$(grep -c 'push -u origin main' "$TMP/push.log")" -eq 1 ]
}

@test "init: refuses to run inside an existing git repository" {
  local work="$TMP/work3"
  mkdir -p "$work"
  cd "$work"
  "$REAL_GIT" init -q .
  _stub_git

  run "$SRC" init russelltsherman/ae-agent
  [ "$status" -ne 0 ]
  [[ "$output" == *"already a git repository"* ]]
  # Nothing was pushed.
  [ ! -f "$TMP/push.log" ]
}

@test "init: no URL defaults to <user>/<current-dir-name>" {
  local work="$TMP/widget-app"
  mkdir -p "$work"
  cd "$work"
  _stub_git

  run "$SRC" init
  [ "$status" -eq 0 ]
  [ "$(cat README.md)" = "# widget-app" ]
  [ "$("$REAL_GIT" -C "$work" remote get-url origin)" = "git@github.com:russelltsherman/widget-app.git" ]
  [ "$(grep -c 'push -u origin main' "$TMP/push.log")" -eq 1 ]
}

@test "init: no URL honors SRC_GITHUB_USER override" {
  local work="$TMP/gadget"
  mkdir -p "$work"
  cd "$work"
  _stub_git

  SRC_GITHUB_USER=acme run "$SRC" init
  [ "$status" -eq 0 ]
  [ "$("$REAL_GIT" -C "$work" remote get-url origin)" = "git@github.com:acme/gadget.git" ]
}
