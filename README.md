<div align="center">

<a href="https://osmfxmods.com/atlas"><img width="100%" alt="Atlas Agent by OsmFX Mods. Your server is a city. See all of it." src="docs/media/banner.webp" /></a>

[![Start free](https://img.shields.io/badge/Start%20free-atlas.osmfxmods.com-DCF26A?style=for-the-badge&labelColor=12130F)](https://atlas.osmfxmods.com/?signup)
[![Download](https://img.shields.io/github/v/release/OsmFX-Mods/atlas-agent?style=for-the-badge&label=Download&color=DCF26A&labelColor=12130F)](https://github.com/OsmFX-Mods/atlas-agent/releases/latest)
[![Discord](https://img.shields.io/badge/Discord-Join%20us-5865F2?style=for-the-badge&logo=discord&logoColor=white)](https://www.osmfxmods.com/discord)

**[What you get](#what-you-get) · [Install](#install) · [What it collects](#what-the-agent-collects) · [Logs](#logs) · [Configuration](#configuration) · [For developers](#for-developers) · [Troubleshooting](#troubleshooting)**

</div>

[Atlas](https://osmfxmods.com/atlas) is analytics for FiveM roleplay servers. It shows you where people spend their time, where money comes from and goes, whether new players stay, and what looks wrong, in plain words and with the evidence one click away. There are no dashboards to build and no queries to write.

This repository is the **Atlas agent**, the resource you install on your game server. It records what happens in your city and sends it to your Atlas dashboard. The analysis runs on the Atlas side, so the agent stays light.

> **Open to everyone.** Atlas is free for servers up to 50 players at peak, on Qbox, QBCore and ESX. [Create your account](https://atlas.osmfxmods.com/?signup), add your server, and paste the lines it gives you into `server.cfg`. Bigger servers can move to [Pro](https://osmfxmods.com/atlas).

<img width="100%" alt="Atlas Home: the live city map with players, city services and server load around it" src="docs/media/home.webp" />

---

## What you get

<table>
<tr>
<td width="50%" valign="top">
<img width="100%" alt="City Map showing where people hang out over the last 7 days" src="docs/media/map.webp" />
<br /><b>City Map</b><br />
Where people hang out, drive, fight, die and spend money, live or over any period. Filter by hour, day, job, gang or a single player.
</td>
<td width="50%" valign="top">
<img width="100%" alt="Rewind replaying a fight, with every player's path and a timeline of shots and deaths" src="docs/media/rewind.webp" />
<br /><b>Rewind</b><br />
Find a moment in plain words, then replay it: who was there, where they moved, who hit whom. Save it as a case with its evidence.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<img width="100%" alt="Economy page showing where money enters and leaves the city" src="docs/media/economy.webp" />
<br /><b>Economy</b><br />
Where money enters your city, where it leaves and who holds it, with the script behind each change where it can be identified.
</td>
<td width="50%" valign="top">
<img width="100%" alt="Leads page listing unusual things, the most urgent first" src="docs/media/leads.webp" />
<br /><b>Leads</b><br />
The unusual things first, such as a job that suddenly pays far more or staff giving themselves money. Each lead shows how it crossed the line, and you decide what happens next.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<img width="100%" alt="A player's story with their timeline, places, money and vehicles" src="docs/media/player.webp" />
<br /><b>People</b><br />
Who is new, who stays and who is drifting away, plus a story for every player: visits, places, money, items and vehicles.
</td>
<td width="50%" valign="top">
<img width="100%" alt="Logs page with a searchable timeline of server activity" src="docs/media/logs.webp" />
<br /><b>Logs</b><br />
Money, items, combat, chat commands and script errors on one searchable timeline, each line linked to its player and its moment in Rewind.
</td>
</tr>
</table>

<sub>Every screen shows a simulated city, not real players.</sub>

**And also**

- **Changes** compares the days before and after an update, restart or new resource, and says whether the shift is likely yours.
- **Server Health** shows smoothness and script errors, grouped by resource.
- **Atlas AI** (early access) answers questions about your city and links to what it looked at.
- **Alerts** send urgent leads or a daily digest to your Discord.
- **Teams** let you invite staff by email and choose what each role can do.

### In production

| | Per minute | Per day | Per week |
| :--- | ---: | ---: | ---: |
| **Records ingested** | 6,700+ | 9.7 million+ | 68 million+ |
| **Requests handled** | 290+ | 420,000+ | 2.9 million+ |

**480 million+** records since launch · **10+** active game servers · **225+** players on a single server

<sub>As of 31 December 2026. Rates are averages for 24 to 30 December. Records are positions, game events, snapshots, logs and server metrics.</sub>

---

## Install

You need a FiveM server with **OneSync** enabled. Everything else is optional or already on your server.

1. **Create your account** at [atlas.osmfxmods.com](https://atlas.osmfxmods.com/?signup) and add your server.
2. **Download** [`atlas-agent.zip`](https://github.com/OsmFX-Mods/atlas-agent/releases/latest/download/atlas-agent.zip) and extract the `atlas-agent` folder into your server's `resources` directory.
3. **Add these lines** to `server.cfg`, with the values your dashboard shows:

   ```cfg
   set atlas:endpoint "https://atlas.osmfxmods.com"
   set atlas:token    "atl_live_..."     # shown once in your dashboard; keep it secret
   ensure atlas-agent
   ```

4. **Restart the server.** Your city appears on the map as people play.

> [!IMPORTANT]
> Always use `set` for the token. `setr` sends it to every player and `sets` publishes it. The agent tries to detect both and stop, but it cannot catch every setup, so check your cfg.

### Check that it works

Run these in the server console:

| Command | What it does |
| :--- | :--- |
| `atlas_selftest` | Checks the token, the connection to Atlas, the database and the clock, and lists which framework and scripts the agent attached to. |
| `atlas_bench` | Shows what the agent costs on your server, measured live. |

Other people need the ACE permission `command.atlas_selftest` or `command.atlas_bench`.

### What it works with

The agent finds what you run and attaches to it, in any start order.

| | Supported |
| :--- | :--- |
| **Framework** | [Qbox](https://github.com/Qbox-project), [QBCore](https://github.com/qbcore-framework) or [ESX Legacy](https://github.com/esx-framework/esx_core). Without one you still get sessions, positions and combat, and [your own framework](docs/frameworks.md#servers-with-their-own-framework) can report the rest. |
| **Inventory** | [`ox_inventory`](https://github.com/overextended/ox_inventory) on Qbox and ESX, `qb-inventory` on QBCore, and ESX's own inventory. |
| **Database** | [`oxmysql`](https://github.com/overextended/oxmysql), for money, item and vehicle snapshots. |
| **Vehicles, medical, banking** | [`qbx_vehicles`](https://github.com/Qbox-project/qbx_vehicles), [`qbx_medical`](https://github.com/Qbox-project/qbx_medical), `qb-ambulancejob`, `esx_ambulancejob`, `qb-banking` and [`Renewed-Banking`](https://github.com/Renewed-Scripts/Renewed-Banking). |

`ox_lib` is not required. It adds one thing: the text of your scripts' own log lines (see [Logs](#logs)). [Frameworks](docs/frameworks.md) lists what is read from each framework and what is not covered.

---

## What the agent collects

The agent reads facts that already exist on your server. It does not change gameplay.

| Area | What is captured |
| :--- | :--- |
| **Movement** | Player positions every 3 seconds, or every second near a fight. A player who stands still is reported every 30 seconds instead. |
| **Combat** | Damage, deaths and explosions. Shots fired are counted on the client and checked by the server. |
| **Money** | Cash and bank changes with their reason and, where it can be identified, the script behind them. Balances every 15 minutes. |
| **Items** | Moves, uses, purchases, crafting, and items that scripts add or remove, plus a daily census. |
| **Vehicles and medical** | Ownership and transfers, check-ins, deaths and revives. |
| **Sessions** | Joins, leaves, characters, job and gang changes, resource restarts. |
| **Staff** | Staff ranks, admin menu actions, and txAdmin warnings, kicks and bans. |
| **Chat** | Message length and command name only. Message text is off unless you turn it on. |
| **Logs** | Script errors and warnings from the console, and `ox_lib` log lines if you point them at Atlas. |

**What identifies a player.** Names and the identifiers `license`, `license2`, `discord`, `fivem`, `steam`, `xbl` and `live` are sent, so Atlas can tell players apart. **IP addresses are never sent.**

**If Atlas cannot be reached,** events are kept on your disk (200 MB by default) and sent in order once the connection is back.

---

## Logs

Atlas gets log text in two ways.

**Script errors and warnings** arrive with no setup. The agent listens to the server console and sends lines that contain `SCRIPT ERROR`, `error`, `failed`, `warning` or `hitch`, plus the stack lines that follow a script error. Set `atlas:console 0` to turn it off.

**Your scripts' own log lines** arrive if you point `ox_lib`'s logger at Atlas. Every script that calls `lib.logger`, including `qbx_core` and `ox_inventory`, then logs to Atlas:

```cfg
set ox:logger "loki"
set loki:endpoint "https://atlas.osmfxmods.com"   # same value as atlas:endpoint
set loki:user "atlas"
set loki:password "atl_live_..."                  # same value as atlas:token
```

`ox_lib` sends to one service only. If it already sends to Fivemanage, Datadog or Grafana Loki, keep that: you lose only the script log text in Atlas, and everything else still works.

<details>
<summary><b>Limits</b></summary>

- Console capture relies on the `RegisterConsoleListener` native, which has not been confirmed on every server build. The agent reports whether it is active, so Atlas can show it.
- The agent does not read `fxserver.log`, and does not collect logs from scripts that neither use `lib.logger` nor print to the console.

</details>

---

## Configuration

The defaults suit most servers. These are the settings people change most, added to `server.cfg` with `set` above the `ensure` line:

| Convar | Default | What it does |
| :--- | :--- | :--- |
| `atlas:framework` | `auto` | Which framework to read: `auto`, `qbox`, `qbcore`, `esx` or `none`. |
| `atlas:sample_ms` | `3000` | How often each player's position is read, in milliseconds (500 or more). |
| `atlas:chat_content` | `0` | `1` sends chat text as well. |
| `atlas:console` | `1` | Capture script errors and warnings from the console. |
| `atlas:census_hour` | `5` | Hour of the day (server time) for the daily item and vehicle census. |
| `atlas:spool_mb` | `200` | Disk space for events kept while Atlas is unreachable. |

[Configuration](docs/configuration.md) has every convar and everything in `config.lua`.

---

## For developers

Any server script can send its own events, money and places to Atlas:

```lua
local atlas = exports['atlas-agent']

atlas:track('heist_started', { bank = 'fleeca', crew = 4 }, source)     -- your own event; the player is optional
atlas:money(source, -250, 'bank', 'rent')                               -- a money change your framework does not report
atlas:place('Drug lab', vector3(1391.8, 3605.9, 38.9), 30.0)            -- a place to name on the map
```

- [Servers with their own framework](docs/frameworks.md#servers-with-their-own-framework): report characters, jobs and gangs through exports.
- [Adding a framework](docs/frameworks.md#adding-a-framework): write an adapter.

The agent is Lua (server and client) plus one Node script for the network. Tests need Node.js and Lua 5.4:

```sh
node tests/transport.test.js    # sending, disk spool, retries, token checks
lua5.4 tests/run.lua            # everything in Lua, against a FiveM stub
```

<details>
<summary><b>Publishing a release</b></summary>

Run the **Release** workflow from the Actions tab with a version such as `0.4.0`, or push a tag such as `v0.4.0`. It runs the tests, stamps the version into `fxmanifest.lua`, and attaches `atlas-agent-v0.4.0.zip`, its SHA-256 checksum and a copy named `atlas-agent.zip`, so the download link above always points at the newest release.

</details>

---

## Updating

Download the [latest release](https://github.com/OsmFX-Mods/atlas-agent/releases/latest), replace the files in the `atlas-agent` folder and restart the resource.

- Keep the `spool` folder if there is one. It holds events that are still waiting to be sent.
- If you edited `config.lua`, copy your changes into the new file.

## Troubleshooting

**Nothing arrives.** Run `atlas_selftest` in the server console. Lines marked `FAIL` say what is wrong. If the token is reported as not set, make sure the `set` lines are above `ensure atlas-agent`.

**`Filesystem permission check from 'atlas-agent' ... server.cfg' - no device found`** is printed by v0.3.3 and older on FXServer builds with Node 22. Update to the latest release. Do not give the resource extra filesystem permissions.

**`server/item_ledger.lua:80: attempt to perform 'n%0'`** is a bug in v0.3.2 and v0.3.3 that stops the item ledger until the resource restarts. Update to the latest release.

**You renamed the folder.** That works, as long as `ensure` in `server.cfg` uses the same name. Older setups that say `ensure atlas` need the name of the folder too.

Still stuck? Ask on [Discord](https://www.osmfxmods.com/discord).

---

<div align="center">

[Atlas](https://osmfxmods.com/atlas) · [Dashboard](https://atlas.osmfxmods.com) · [Releases](https://github.com/OsmFX-Mods/atlas-agent/releases) · [Discord](https://www.osmfxmods.com/discord) · [OsmFX Mods](https://osmfxmods.com)

<sub>Built by <a href="https://osmfxmods.com">OsmFX Mods</a>. Every line of Atlas, including this agent, is written by AI agents.</sub>

</div>
