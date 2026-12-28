# Codex notifications in Sela

Run the fork at least once so macOS registers the `sela` URL scheme. In Sela, check **Settings → Developer → AI agent notifications**.

Update previously installed Boring Notch hooks to use `sela://status/…` for this app.

Before configuring Codex, send both events from Terminal:

```sh
open -g 'sela://status/agent?state=completed&label=Codex'
open -g 'sela://status/agent?state=approval-required&label=Codex'
```

The notch glows green for a completed turn and orange for an approval request. The latest event is also visible in the Dev tab. If you send both URLs at once, the most recent event is displayed. Try each separately to see both colors.

## Install the hooks

Add these entries to your Codex user configuration, normally `~/.codex/config.toml`. If you already have a `Stop` or `PermissionRequest` hook, you can add the corresponding handler to that event instead.

```toml
[[hooks.Stop]]
[[hooks.Stop.hooks]]
type = "command"
command = "/usr/bin/open -g 'sela://status/agent?state=completed&label=Codex' </dev/null >/dev/null 2>&1; printf '{}\\n'"
timeout = 5

[[hooks.PermissionRequest]]
[[hooks.PermissionRequest.hooks]]
type = "command"
command = "/usr/bin/open -g 'sela://status/agent?state=approval-required&label=Codex' </dev/null >/dev/null 2>&1; printf '{}\\n'"
timeout = 5
```

Start a new local Codex session and review and trust the two entries in `/hooks` in the CLI, or **Settings → Hooks** in the Codex app. The commands send fixed URLs and return an empty JSON object, leaving Codex's normal approval prompt in charge. The hook sends no transcript, prompt, tool arguments, or approval response. [Codex hook documentation](https://learn.chatgpt.com/docs/hooks)

To test the hooks, finish a short Codex turn, then observe the next request that normally prompts for approval. Respond to the approval in Codex. Turning off the Sela setting hides and ignores agent events while build and test status continues to work.
