


save api token to 1pass
op item create \
  --category="API Credential" \
  --title="Claude OAuth Token" \
  --vault="Private" \
  "credential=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"

fetch api token from 1pass
op read "op://Private/Claude OAuth Token/credential"

injected as evn var
CLAUDE_OAUTH_TOKEN="op://Private/Claude OAuth Token/credential" op run -- your-command-here
