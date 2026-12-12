# Tiny Thieves — agent guide

Roblox game. Players are mouse-sized thieves stealing loot from a sleeping giant's bedroom.
Noise fills a shared meter; at 100 the giant wakes, hunts the loudest player, and catching
someone empties their bag. Loot is sold in the hideout (mouse hole) for cash; cash buys upgrades.
Design doc: `docs/GDD.md` (Russian).

## Stack

- Luau, `--!strict` in every file.
- Rojo 7 (`default.project.json`) syncs `src/` into Studio. Toolchain pinned in `rokit.toml`.
- No external packages yet. Wally is set up for later (ProfileStore is the planned data layer).
- Roblox Studio MCP (built into Studio: Assistant Settings → MCP Servers) lets agents inspect
  and playtest the open place.

## Layout

```
src/shared  -> ReplicatedStorage.Shared   Config (all tunables), Net (remote names)
src/server  -> ServerScriptService.Server init.server.luau boots Services/* in order;
                                          Util/ holds helpers (RateLimiter, Analytics), not services
src/client  -> StarterPlayerScripts.Client init.client.luau builds HUD + controllers
docs/       -> design docs
```

Server services (each a ModuleScript with optional `:Init()` then `:Start()`):

| Service | Owns |
| --- | --- |
| MapBootstrap | Builds a grey-box map if no part is tagged `Hideout` |
| DataService | DataStore load/save of `PlayerData` (cash, upgrades, purchases, streak, index, tutorial) |
| OnboardingService | First-session tutorial steps, `TutorialHint` attribute, onboarding funnel analytics |
| PlayerStateService | Runtime bag/sneak/hideout state; mirrors to Player attributes; notifications |
| AntiCheatService | Movement checks (noclip, speed/teleport, fly) with rubber-banding; `:Flag`, `:TeleportTo` |
| MonetizationService | Gamepasses, ProcessReceipt (idempotent via ProcessedPurchases), Sleeping Potion |
| DailyRewardService | Automatic daily login reward with a streak |
| IndexService | Loot collection book: first steal of each loot kind pays a bonus |
| NoiseService | Server-side noise from real velocity/jumps/falls; workspace `GiantNoise` |
| GiantService | Giant NPC state machine; workspace `GiantState` |
| LootService | Spawns loot on `LootSpawn` parts, ProximityPrompt pickup |
| HideoutService | Safe-zone detection, sells bag for cash |
| ShopService | Validates and applies upgrade purchases |

## Map contract (CollectionService tags)

- `Hideout`: invisible box parts = safe zone + sell area. Put the SpawnLocation inside.
- `GiantBed`: the giant lies on its top surface and returns to it.
- `LootSpawn`: loot points. Optional number attribute `MinValue` for richer spots.
- `GiantBlocker`: floor and walls. The giant collides ONLY with these; the hideout must be
  behind a blocker wall with a hole too small for the giant.

## Rules

1. Server is authoritative. Never trust client values: remotes carry intent only
   (`SetSneak(bool)`, `BuyUpgrade(id)`); validate types, rate-limit, check state.
2. Replicate state with attributes, not extra remotes:
   - Player: `Cash`, `BagWeight`, `BagCapacity`, `BagValue`, `Sneaking`, `InHideout`, `Upgrade_<Id>`, `DoubleCash`, `TimesCaught`,
     `TutorialHint`, `DailyStreak`, `IndexCount`, `IndexTotal`
   - workspace: `GiantNoise`, `GiantState`
3. All numbers live in `src/shared/Config.luau`. No magic numbers in services.
4. New remotes: add the name to `Net.Names`, create with `Net.Get` on the server.
5. Services must not require each other in cycles. Current order is in `src/server/init.server.luau`.
   A service that must call one loaded later registers a callback instead
   (e.g. GiantService gives MonetizationService its sleep handler).
9. Anti-cheat: rate-limit every client remote with `Util/RateLimiter` (limits in `Config.RemoteLimits`).
   Move characters on the server only with `AntiCheatService:TeleportTo`, otherwise the movement
   checks pull them back. Report suspicious actions with `AntiCheatService:Flag(player, reason)`.
10. Log economy changes with `Util/Analytics` (Source for cash in, Sink for cash out).
6. Use only real Roblox APIs. If unsure an API exists, check https://create.roblox.com/docs
   (or ask the Studio MCP to run a snippet) instead of guessing.
7. Player-facing text is English (global audience). Code comments in English.
8. Keep files small and focused; prefer adding a service over growing one past ~300 lines.

## Commands

```bash
rokit install                 # once: installs rojo, wally, lune
rojo serve                    # live sync into an open Studio place (Rojo plugin → Connect)
rojo build -o TinyThieves.rbxl
```

Lint/format (optional, after `rokit add Kampfkarren/selene` and `rokit add JohnnyMorganz/StyLua`):

```bash
selene src
stylua src
```

## Testing checklist (Studio, Play / Start Server with 2 players)

- Spawn in the hideout; HUD shows meter, cash, bag.
- Running raises the meter; sneaking (C) barely does; jumping off the table spikes it.
- At 100 the giant stands up, chases the loudest player, catch empties the bag and sends them home.
- Entering the hideout sells loot; cash updates; shop upgrades apply (walk speed, bag size).
- Rejoin keeps cash and upgrades (needs "Enable Studio Access to API Services").
- New player: the blue tutorial hint walks through sneak → leave hole → steal → sell → upgrade, then hides.
- First steal of each loot kind shows "New in your Index" and pays a bonus; HUD shows Index x/6.
- Daily reward toast appears ~5 s after joining; HUD shows the streak.
- Anti-cheat: a client-side speed or teleport script (Studio command bar on the client) gets pulled
  back and Output shows `[AntiCheat]` warnings; normal running, jumping off the table and getting
  caught by the giant must produce none.

## Known gaps / next tasks

- Swap DataService internals for ProfileStore (session locking) before public launch.
- Sounds (snoring, footsteps, stomp) and giant wake animation.
- Rewarded Video ad for a temporary 2x cash.
- Shop buttons for the Sleeping Potion and cash packs (product IDs in Config first).
- Co-op heavy items that need two players to carry.
- Weekly event ("Midnight Snack": more cookies, angrier giant).
