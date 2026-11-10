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

@test "_init-parse: host/owner/repo (no scheme) keeps owner intact" {
  run "$SRC" _init-parse github.com/russelltsherman/ae-agent
  [ "$status" -eq 0 ]
  [ "$output" = "$(tsv github.com russelltsherman ae-agent)" ]
}

@test "_init-parse: host/group/subgroup/repo (no scheme) on a non-github host" {
  run "$SRC" _init-parse gitlab.com/acme/sub/widget
  [ "$status" -eq 0 ]
  [ "$output" = "$(tsv gitlab.com acme/sub widget)" ]
}

@test "_init-parse: bare word (no owner) is rejected" {
  run "$SRC" _init-parse ae-agent
  [ "$status" -ne 0 ]
  [[ "$output" == *"unsupported repo reference"* ]]
}

# --- init: full local sequence (push stubbed) ------------------------------

# Put fake `git` and `gh` on PATH so the whole local flow runs for real without
# touching the network:
#   git   passes everything through to the real git except `push`, which it
#         records to push.log and reports success for.
#   gh    `repo view` exits 0 iff GH_REPO_EXISTS is set (simulating whether the
#         remote already exists); `repo create` records to gh.log and succeeds.
_stub_bin() {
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
  cat > "$bin/gh" <<EOF
#!/usr/bin/env bash
if [ "\$1" = "repo" ] && [ "\$2" = "view" ]; then
  [ -n "\${GH_REPO_EXISTS:-}" ]; exit \$?
fi
if [ "\$1" = "repo" ] && [ "\$2" = "create" ]; then
  printf '%s\n' "\$*" >> "$TMP/gh.log"
  exit 0
fi
echo "unexpected gh call: \$*" >&2; exit 2
EOF
  chmod +x "$bin/git" "$bin/gh"
  PATH="$bin:$PATH"
}

@test "init: seeds README, commits on main, adds ssh origin, pushes" {
  local work="$TMP/work"
  mkdir -p "$work"
  cd "$work"
  _stub_bin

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
  _stub_bin

  run "$SRC" init https://github.com/acme/widget.git
  [ "$status" -eq 0 ]
  [ "$(cat README.md)" = "# widget" ]
  [ "$("$REAL_GIT" -C "$work" remote get-url origin)" = "git@github.com:acme/widget.git" ]
}

@test "init: creates the github repo (private) when it does not exist" {
  local work="$TMP/newrepo"
  mkdir -p "$work"
  cd "$work"
  _stub_bin   # GH_REPO_EXISTS unset -> repo view fails -> repo is created

  run "$SRC" init russelltsherman/ae-agent
  [ "$status" -eq 0 ]
  [ "$(grep -c 'repo create russelltsherman/ae-agent --private' "$TMP/gh.log")" -eq 1 ]
  [ "$(grep -c 'push -u origin main' "$TMP/push.log")" -eq 1 ]
}

@test "init: does not create the repo when it already exists" {
  local work="$TMP/existing"
  mkdir -p "$work"
  cd "$work"
  export GH_REPO_EXISTS=1
  _stub_bin

  run "$SRC" init russelltsherman/ae-agent
  [ "$status" -eq 0 ]
  [[ "$output" == *"already exists"* ]]
  [ ! -f "$TMP/gh.log" ]                       # no create attempted
  [ "$(grep -c 'push -u origin main' "$TMP/push.log")" -eq 1 ]
}

@test "init: --public overrides the default visibility" {
  local work="$TMP/pub"
  mkdir -p "$work"
  cd "$work"
  _stub_bin

  run "$SRC" init --public russelltsherman/ae-agent
  [ "$status" -eq 0 ]
  [ "$(grep -c 'repo create russelltsherman/ae-agent --public' "$TMP/gh.log")" -eq 1 ]
}

@test "init: non-github host does not invoke gh" {
  local work="$TMP/gitlab"
  mkdir -p "$work"
  cd "$work"
  _stub_bin

  run "$SRC" init https://gitlab.com/acme/widget
  [ "$status" -eq 0 ]
  [ ! -f "$TMP/gh.log" ]                        # gh never called for non-github
  [ "$("$REAL_GIT" -C "$work" remote get-url origin)" = "git@gitlab.com:acme/widget.git" ]
  [ "$(grep -c 'push -u origin main' "$TMP/push.log")" -eq 1 ]
}

@test "init: preserves an existing README.md" {
  local work="$TMP/work-readme"
  mkdir -p "$work"
  cd "$work"
  printf 'pre-existing content\n' > README.md
  _stub_bin

  run "$SRC" init russelltsherman/ae-agent
  [ "$status" -eq 0 ]

  # README left untouched (not overwritten, not appended to).
  [ "$(cat README.md)" = "pre-existing content" ]
  [[ "$output" == *"already exists"* ]]

  # It is still committed and pushed.
  [ "$("$REAL_GIT" -C "$work" log -1 --pretty=%s)" = "initial commit" ]
  [ "$(grep -c 'push -u origin main' "$TMP/push.log")" -eq 1 ]
}

@test "init: host/owner/repo input produces a correct ssh origin and gh call" {
  local work="$TMP/hostpath"
  mkdir -p "$work"
  cd "$work"
  _stub_bin

  run "$SRC" init --private github.com/russelltsherman/ios-punchy
  [ "$status" -eq 0 ]
  [ "$("$REAL_GIT" -C "$work" remote get-url origin)" = "git@github.com:russelltsherman/ios-punchy.git" ]
  grep -qx 'repo create russelltsherman/ios-punchy --private' "$TMP/gh.log"
  [ "$(grep -c 'push -u origin main' "$TMP/push.log")" -eq 1 ]
}

@test "init: is a no-op when origin is configured and main tracks it" {
  local work="$TMP/hasorigin"
  mkdir -p "$work"
  cd "$work"
  "$REAL_GIT" init -q -b main .
  "$REAL_GIT" commit -q --allow-empty -m "pre-existing commit"
  "$REAL_GIT" remote add origin git@github.com:russelltsherman/ae-agent.git
  "$REAL_GIT" update-ref refs/remotes/origin/main HEAD
  "$REAL_GIT" branch -q -u origin/main main
  _stub_bin

  run "$SRC" init russelltsherman/ae-agent
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to do"* ]]
  [ ! -f "$TMP/push.log" ]                     # nothing pushed
  [ ! -f "$TMP/gh.log" ]                       # no repo created
}

@test "init: resumes and pushes when origin matches but main was never pushed" {
  local work="$TMP/resume"
  mkdir -p "$work"
  cd "$work"
  "$REAL_GIT" init -q .
  "$REAL_GIT" remote add origin git@github.com:russelltsherman/ae-agent.git
  _stub_bin

  GH_REPO_EXISTS=1 run "$SRC" init russelltsherman/ae-agent
  [ "$status" -eq 0 ]
  [[ "$output" == *"resuming"* ]]
  [ "$("$REAL_GIT" -C "$work" log -1 --pretty=%s)" = "initial commit" ]
  [ "$("$REAL_GIT" -C "$work" remote get-url origin)" = "git@github.com:russelltsherman/ae-agent.git" ]
  [ "$(grep -c 'push -u origin main' "$TMP/push.log")" -eq 1 ]
  [ ! -f "$TMP/gh.log" ]                       # repo already existed
}

@test "init: errors when origin points at a different URL" {
  local work="$TMP/mismatch"
  mkdir -p "$work"
  cd "$work"
  "$REAL_GIT" init -q .
  "$REAL_GIT" remote add origin git@github.com:github.com/russelltsherman/ae-agent.git
  _stub_bin

  run "$SRC" init russelltsherman/ae-agent
  [ "$status" -ne 0 ]
  [[ "$output" == *"different URL"* ]]
  [[ "$output" == *"git remote set-url origin git@github.com:russelltsherman/ae-agent.git"* ]]
  [ ! -f "$TMP/push.log" ]
  [ ! -f "$TMP/gh.log" ]
}

@test "init: wires up remote and pushes an existing repo that has no origin" {
  local work="$TMP/noorigin"
  mkdir -p "$work"
  cd "$work"
  "$REAL_GIT" init -q .
  printf 'hello\n' > file.txt
  "$REAL_GIT" add file.txt
  "$REAL_GIT" commit -q -m "pre-existing commit"
  _stub_bin

  run "$SRC" init russelltsherman/ae-agent
  [ "$status" -eq 0 ]

  # Existing history is preserved — no extra "initial commit" is created.
  [ "$("$REAL_GIT" -C "$work" log -1 --pretty=%s)" = "pre-existing commit" ]
  [ "$("$REAL_GIT" -C "$work" rev-list --count HEAD)" -eq 1 ]

  # Remote wired up (on 'main') and pushed.
  [ "$("$REAL_GIT" -C "$work" symbolic-ref --short HEAD)" = "main" ]
  [ "$("$REAL_GIT" -C "$work" remote get-url origin)" = "git@github.com:russelltsherman/ae-agent.git" ]
  [ "$(grep -c 'push -u origin main' "$TMP/push.log")" -eq 1 ]
}

@test "init: no URL defaults to <user>/<current-dir-name>" {
  local work="$TMP/widget-app"
  mkdir -p "$work"
  cd "$work"
  _stub_bin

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
  _stub_bin

  SRC_GITHUB_USER=acme run "$SRC" init
  [ "$status" -eq 0 ]
  [ "$("$REAL_GIT" -C "$work" remote get-url origin)" = "git@github.com:acme/gadget.git" ]
}
