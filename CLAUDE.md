@AGENTS.md

## Claude Code notes

- Codex reads AGENTS.md too; keep project rules there so both agents share them.
- Before editing a service, read it and `src/shared/Config.luau`.
- If the Roblox Studio MCP server is connected, after a change: start a playtest, check the
  Output for errors, and report what you saw. If it is not connected, say so; do not pretend you tested.
- Work in small commits, one feature per branch when Codex works in parallel.
