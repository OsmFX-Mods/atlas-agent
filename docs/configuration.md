# Configuration

Everything has a sensible default, so most servers only set `atlas:endpoint` and `atlas:token`.

- [Settings in `server.cfg`](#settings-in-servercfg)
- [Settings in `config.lua`](#settings-in-configlua)

## Settings in `server.cfg`

The common settings are convars. Add them with `set`, above the `ensure atlas-agent` line, because the agent reads them when it starts.

| Convar | Default | What it does |
| :--- | :--- | :--- |
| `atlas:endpoint` | `http://127.0.0.1:7271` | Where Atlas listens. Copy the value from your dashboard. |
| `atlas:token` | none | Your server token. Required. |
| `atlas:sample_ms` | `3000` | How often each player position is sampled (minimum 500). |
| `atlas:combat_boost` | `1` | Sample more often near a fight. |
| `atlas:client_combat` | `1` | Count shots fired on the client and report them in aggregate. |
| `atlas:chat_content` | `0` | Send chat text. Off means length and command name only. |
| `atlas:framework` | `auto` | Which framework to read: `auto`, `qbox`, `qbcore`, `esx` or `none`. See [Frameworks](frameworks.md). |
| `atlas:snapshots` | `1` | Money, account and item snapshots from the database (needs `oxmysql`). |
| `atlas:census_hour` | `5` | Hour of day (server time) for the daily item and vehicle census. |
| `atlas:place_visits` | `1` | Record shop and stash visits as places. |
| `atlas:attribute` | `1` | Name the script behind each money and item change, from the call stack. Adds 100 to 200 µs to a money or item call. |
| `atlas:ox_createitem` | `1` | Record items that scripts and staff create through `ox_inventory`. Without it, Atlas sees items leave the city but never arrive. |
| `atlas:qb_createitem` | `1` | The same for `qb-inventory`. |
| `atlas:item_ledger_sec` | `60` | Seconds between checks of one online player's items against the item events, which finds what scripts removed. `0` turns it off. |
| `atlas:census_full_weekday` | `0` | Weekday of the full item census, 0 for Sunday. Other days send changes only. |
| `atlas:spool_mb` | `200` | Disk space for events kept while Atlas is unreachable. |
| `atlas:console` | `1` | Capture script errors and warnings from the server console. |
| `atlas:debug` | `0` | Verbose console output. |

If Atlas cannot be reached, events are kept on disk (up to `atlas:spool_mb`) and sent in order once the connection is back.

## Settings in `config.lua`

Everything else is in [`config.lua`](../config.lua). These are plain values, so changes are lost when you replace the files. Copy your edits into the new file when you update.

| Setting | Default | What it does |
| :--- | :--- | :--- |
| `boostRadius` | `150.0` | Metres around a fight where players are sampled more often. |
| `boostMs` | `60000` | How long the faster sampling lasts. |
| `boostSampleMs` | `1000` | Time between samples during a fight. |
| `moveMeters` | `1.0` | Distance a player must move to count as moved. |
| `turnDegrees` | `20` | Turn a player must make to count as moved. |
| `stillEveryMs` | `30000` | How often a player who stands still is reported. |
| `damageRatePerSec` | `100` | Most damage events accepted from one player per second. |
| `explosionRatePerSec` | `20` | Most explosion events accepted from one player per second. |
| `killWindowMs` | `10000` | How long after a hit it still counts as the cause of a death. |
| `moneyEveryMin` | `15` | Minutes between money snapshots. |
| `accountsEveryMin` | `15` | Minutes between bank account snapshots. |
| `moneyFullEveryDays` | `7` | Days between full money snapshots. Other runs send changes only. |
| `moneyFullEveryMin` | `60` | Minutes between full money snapshots on a framework that cannot list changed rows. |
| `censusFullMaxDays` | `8` | A full item census also runs when the last one is older than this. |
| `deleteCheckMs` | `3000` | How long to wait after a character delete request before checking it is gone. |
| `staffAces` | `god`, `admin`, `mod`, `command` (as admin) | ACE permissions that make a player staff and the rank each means, highest first. ESX uses the player's group instead. |
| `placeRadius` | per kind | Size in metres of each kind of place: `shop`, `garage`, `hospital`, `police`, `bank` and `custom`. |
| `qbox.tables` | `players`, `player_vehicles`, `properties` | Qbox table names, for servers that renamed them. |
| `esx.tables` | `users`, `owned_vehicles`, `vehicles`, `items`, `addon_account_data` | ESX table names, for servers that renamed them. |
| `esx.accounts` | `money` as cash, `bank` as bank, `black_money` as its own type | Money type per ESX account. Cash, bank and crypto are included in money snapshots; any other name is reported in money changes only. Accounts left out are not tracked. |
| `esx.deathSettleMs` | `500` | Older ESX: how long to wait after the dead state changes for the matching client event. |
| `esx.deathSignalMs` | `5000` | Older ESX: how recent a client death or respawn event must be to count. |
| `esx.changedColumn` | `last_seen` | `users` column that updates when a row changes, used to read only changed rows. |
| `esx.createdColumn` | `created_at` | `users` column set when a character is made. Characters made from 23 October 2026 on are keyed by identifier and this time, so a new character in an emptied slot starts fresh. Empty keys by identifier only. |
| `esx.keyTries` | `3` | Tries at reading a new character's key, a second apart, before it is sent by its plain identifier. |
| `qbcore.tables` | `players`, `player_vehicles`, `bank_accounts`, `management_funds`, `inventories`, `stashitems`, `trunkitems`, `gloveboxitems` | QBCore table names, for servers that renamed them. |
| `qbcore.moneyTypes` | `cash`, `bank`, `crypto` as themselves, `blackmoney` as `black_money` | Money type per QBCore money type. Cash, bank and crypto are included in money snapshots; any other name is reported in money changes only. Types left out keep their own name. |
| `qbcore.changedColumn` | `last_updated` | `players` column that updates when a row changes, used to read only changed rows. |
| `consoleWords` | `error`, `failed`, `warning`, `hitch` | Words that make a console line worth sending, in any letter case. |
| `consoleMaxLines` | `100` | Most console lines sent per second. |
| `consoleMaxChars` | `1000` | Console lines are cut to this length. |
| `consoleStackMs` | `2000` | How long the lines after a script error are kept. |
| `flushMs` | `250` | How often queued events are handed to the sender. |
| `heartbeatMs` | `10000` | How often the agent reports that it is alive. |
