# Threes

A Roblox card game: sit at a table across from toy animals (or friends) and play Threes.

## Layout
| Path | Goes to | What |
|---|---|---|
| `src/shared` | `ReplicatedStorage.Threes` | Rules, bot, table view, layout, remotes |
| `src/server` | `ServerScriptService` | Tables, seats, turns |
| `src/client` | `StarterPlayer.StarterPlayerScripts` | Input, captions, event playback |
| `src/build` | `ServerStorage` | Edit-time builders (the lobby). Not run in a live game |
| `src/tests` | `ServerStorage.ThreesTests` | Rule and bot tests. Never sent to players |
| `dev/` | — | Test helpers that are not synced into the place |
| `place/Threes.rbxl` | — | Snapshot of the whole place: models, map, lighting |

Rojo manages scripts only. Models, the map and the animals live in the place; the snapshot versions them.

## Working on it
1. `rokit install`
2. `rojo serve` in this folder, then connect from the Rojo plugin in Studio.
3. Edit files here. Studio updates as you save.

Standards for code and models are in the project doc `threes-engineering-standards.md`.
