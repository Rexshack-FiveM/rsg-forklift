# rsg-forklift

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

A forklift job in the Alpha Mail warehouse, as an easy starter job. Players sort crates with a forklift, put three on the conveyor belt for each van, and load five vans. It follows the game's own forklift job from A Safehouse in the Hills: the same door, warehouse, belt and crates.

1. Go to the **Alpha Mail warehouse** (crate icon on the map, near the airport) and sign up at the door. This makes forklift driver your working job; switch between jobs with `/jobs`.
2. Choose **Start shift**. You go inside, where a forklift and 15 crates are ready: antiques, counterfeit goods, hazardous goods, jewellery and tobacco, three of each.
3. Drive the forks under a crate, raise them, and lower the crate onto the belt. It slides into place by itself.
4. With three crates on the belt, press **E** beside it. The van is loaded and you are paid. Three crates of the same goods pay extra.
5. After five vans new crates come in. Go on as long as you like.
6. End the shift at the belt, or anywhere inside with `/forkliftshift`.

Every worker has their own copy of the warehouse, so nobody can get in the way.

## Install
1. Requires rsg-core 2.21.0 or newer (it adds the `forklift` job). Add `ensure rsg-forklift` to server.cfg after it.
2. rsg-ipl, rsg-target, rsg-fuel, rsg-economy (1.6.0 adds the wage), rsg-reputation, rsg-jobcentre and rsg-anticheat are used when they run.
3. No database tables and nothing to import. The server needs a game build with A Safehouse in the Hills.
4. If you keep your own rsg-core config, add this to `Config.Jobs`: `forklift = { label = 'Forklift Driver', grades = { [0] = 'Trainee', [1] = 'Driver', [2] = 'Senior Driver' } },`

Settings: `shared/config.lua`. Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

See DOCS.md for details and for what to check in game.

## Discord log
Uses the shared webhook system of rsg-core, channel `forklift`. Set `set rsg_webhook_forklift "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Logged: new workers (`Config.LogHire`), the end of every shift with vans and earnings (`Config.LogShift`) and, off by default, every set of five vans (`Config.LogRuns`).

## 1.0.1: fixes
A player who is cuffed or in jail (rsg-police) can no longer start a shift. The way in put them in their own copy of the warehouse, away from the officers.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
