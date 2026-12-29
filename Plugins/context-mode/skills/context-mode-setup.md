---
name: Context Mode Setup
description: Install, repair, verify or remove the context-mode OpenCode plugin so the ctx_* tools and the ctx-doctor, ctx-stats and ctx-upgrade skills work.
---

# Context Mode setup for OpenCode (Pico Dev)

Context Mode is an OpenCode plugin plus a local MCP server. The three bundled helper skills
(`ctx-doctor`, `ctx-stats`, `ctx-upgrade`) only work after the plugin and its MCP server are
installed in the same Linux environment where OpenCode runs. It needs **Node 24.15.0 or later**.

Open `skills/context-mode-setup/opencode.md` (or the upstream
[OpenCode install guide](https://github.com/mksglu/context-mode/blob/main/docs/install/opencode.md))
for the full upstream notes. The short version:

1. Open Pico Dev's terminal (Linux / proot / chroot environment where OpenCode is installed).
2. Check the runtime: `node -v` must be 24.15.0 or newer. Check `opencode --version`.
3. Install the plugin:
   - OpenCode 2.x: `opencode plugin add context-mode`
   - OpenCode 1.19.x (`opencode-ai`): `opencode plugin context-mode --global`
   On 1.19, `opencode plugin add` only prints help and `opencode plugin update` installs the package `update`.
4. If `context-mode` is not on PATH or the hooks/MCP entry needs repair:
   `npm i -g context-mode` then `context-mode setup --yes --agents opencode`.
5. Verify:
   - `context-mode doctor --agents opencode` (all checks PASS)
   - OpenCode 2: `opencode mcp list --standalone`; OpenCode 1.19: `opencode mcp list --pure`
   - `context-mode` must show as connected. Then run `/ctx-doctor` in OpenCode.
6. Back in Pico Dev, refresh the OpenCode MCP list and enable the `context-mode` server to expose
   `ctx_execute`, `ctx_batch`, `ctx_index`, `ctx_search`, `ctx_resume`, `ctx_stats`, `ctx_doctor`,
   `ctx_upgrade` and `ctx_purge`.

Never run `npx @context-mode/cli` for this local plugin; that installs the separate Private AI Gateway CLI.

To remove it: `opencode plugin remove context-mode` (OpenCode 2) or
`context-mode setup --remove --agents opencode` (OpenCode 1.19), optionally followed by
`context-mode setup --remove --agents opencode` on OpenCode 2. Keep `~/.context-mode` if you want to
keep your local index; delete it to remove all stored context.
