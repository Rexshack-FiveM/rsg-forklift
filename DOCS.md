# rsg-forklift documentation

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

## Overview
A forklift job for players. The server keeps the shift, the list of crates and the pay. The crates and the belt exist only on the worker's own screen; the forklift is a normal server vehicle.

## Why not the import and export warehouse
That company (rsg-importexport) belongs to a player and is closed while nobody owns it. A starter job has to be open for everybody, so this one has the warehouse the game itself uses for it.

## Requirements
rsg-core 2.21.0 or newer (job `forklift`, Discord channel `forklift`). Optional: rsg-ipl, rsg-target (without it markers and the E key are used), rsg-fuel, rsg-economy, rsg-reputation, rsg-jobcentre, rsg-anticheat.

## A shift
1. The player's place at the door is saved, and they go into their own copy of the warehouse (routing bucket `Config.Bucket` plus their server id). After a disconnect they are back at the door.
2. Their game looks for free floor in the room, and proposes a place for the forklift. The server checks that it is in the room and makes the forklift there.
3. 15 crates are put on the other free places, in a random order. When there is not enough room, the rest come in after a van has left.
4. A crate that touches the belt slides to the nearest free place on it. It cannot be taken off again.
5. With `PerVan` crates on the belt the worker starts it from within `BeltDistance`, on foot or from the forklift. The server checks the crates and pays.
6. After the last van a new set of crates comes in, and the forklift is refuelled.

A shift ends when the worker ends it, changes job, is knocked out, is moved by another script, or loads no van for `IdleSeconds`. They are brought to the door, also when they are knocked out, so a medic can reach them. Money already earned is kept. A wrecked forklift is replaced.

## Help on the way
- The panel shows the goods on the belt and the name of the nearest crate. Arrows mark the crates that go with the first one on the belt.
- The key for the cinematic camera switches to a camera on the forks.
- A crate that lies on its side or fell somewhere high goes back to its place after 10 seconds. **Put loose crates back** at the belt (rsg-target) does that at once for all of them.
- A forklift on its side is put back on its wheels.

## Pay
- Every van: `Pay.van` ($12), plus `Pay.same` ($6) when all its crates are the same goods.
- The last van of a set: `Pay.bonus` ($15) extra.
- rsg-economy's fare multiplier is applied to all of it. Ledger reason: `job:forklift`.
- A set of five vans pays $75 to $105. The wage per payday is set in rsg-economy `Config.Payroll.Wages.forklift`.

## Reputation
Needs rsg-reputation (optional). The points go to its Citizen track: 3 for a set of vans, 1 extra when every van had one kind of goods. Change them in `Config.Reputation`, or set it to `false` for none.

## Configuration
`shared/config.lua`:
| Option | Purpose |
|---|---|
| `Job`, `Grade`, `OpenHiring` | Job name in rsg-core, grade for new workers, and whether anyone may sign up |
| `CounterDistance`, `UseTarget`, `Command`, `Blip` | The door, rsg-target, shift command and map icon |
| `Forklift` | Model, plate and fuel |
| `PerVan`, `Goods` | Crates in a van (1 to 3) and the kinds of goods. There is one van for each kind |
| `CrateTurn` | Turns every crate; try `90.0` when the forks only fit from the side |
| `Pay`, `PayTo` | Pay (see above) and the account it goes to |
| `Reputation` | Reputation points (see above) |
| `MinSeconds`, `IdleSeconds`, `StartCooldown` | Fastest believable van, longest pause and time between two shifts, in seconds |
| `BeltDistance` | How near the belt the worker must be to start it |
| `PanelPosition` | `right`, `left`, `top-left` or `top` |
| `LogHire`, `LogShift`, `LogRuns` | Discord log switches |
| `Door`, `Room`, `BeltModel`, `Bucket` | Places, the belt, and the first routing bucket (53000 and up) |

A new kind of goods needs a text `goods_<name>` in every locale file.

## Commands
`/forkliftshift` starts a shift at the door and ends it anywhere inside (`Config.Command`).

## Exports
Client: `IsOnShift()`. Server: `IsOnShift(src)`, and `GetWorkers()` with the server ids of everyone on a shift.

## Database
None. Nothing to import. A shift is not kept after a logout or restart.

## Security
Job, place, routing bucket and distance to the belt are checked on the server. The client only sends the numbers of the crates on the belt; each can be used once per set. Because the crates are not on the server, a modified client could claim crates it never moved. `MinSeconds` limits that: a van that is faster is refused and reported to rsg-anticheat (`forklift_van`). Raise it when that is not enough.

## Check in game
- The door, and that the room loads. Both places come from the game's own script.
- Where the crates and the forklift stand. The places are found by the script in game, because the game loads its own list from its servers.
- Whether the forks fit under the crates from the front (`CrateTurn`), and whether a crate slides onto the belt when it is lowered there.
- The belt: its height, its movement and its sound.
- Whether a set of vans takes about 7 minutes, which the pay is based on.

Languages: en, de, el, es, fr, ja, nl, pl, pt-br, ro.

## Discord log
Uses the shared webhook system of rsg-core, channel `forklift`. Set `set rsg_webhook_forklift "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Events: `hire`, `shift`, `set` (`Config.LogHire`, `LogShift`, `LogRuns`). Use `/webhooktest forklift` to check it.

## 1.0.1: fixes
A player who is cuffed or in jail (rsg-police) can no longer start a shift. The way in put them in their own copy of the warehouse, away from the officers.

## Support
https://buymeacoffee.com/rexshack · https://rexshack.tebex.store
