# How the modules share a career

`fl27_ai_transfers`, `fl27_regens` and `fl27_budget` work on the same Master League careers and some of the same files. This is the contract between them. Change it only with all three modules in mind.

## Files one module reads from another
- `modules\fl27_regens_career.txt`: first line = key of the save last played (written by regens).
- `modules\fl27_regens_regennames_<key>.txt`: `|`-separated, one line per regen. Fields used by the transfer module: 1 id, 2 season (July year), 9 kind (only `n` used), 13 age at creation, 14 potential. Fields after 15 are allowed (16 playing style, 17 COM styles). January and catch-up regens use the same format; an id can have a later line for a later generation.
- A regen's potential is used only if his age fits: age now = field 13 + (season now - field 2), within 1.
- Each module has its own command file (`fl27_ai_cmd.txt`, `fl27_regens_cmd.txt`, `fl27_budget_cmd.txt`). Do not write another module's command file.

## What each module writes
**Transfer module** (all CPU clubs and free agents; never the human club's players or budgets)
- Club moves (transfers, loans, free agents) from its planned moves; salary +0x15C on a permanent move = max(old x 1.1, wage model x tier factor), wage model = 10^(-0.5556 + 0.657 x log10(value in M)) M EUR a year. Loans keep the salary.
- Abilities once a season, the day after the season change.
- Value +0x174 with marker +0x178/+0x179 once a season, and after a fee above value.
- Windows: summer 1 Jul to 31 Aug (at most 260 moves), winter 1 to 31 Jan (at most 90). A window is planned only if the module sees at least one game day of it.
- With regens: a drop in age since last July = new player; growth uses the regen module's potential from the first July after he appears; his first value is re-priced then. Never writes names, faces, bodies or abilities of new regens.

**Regen module**
- Once, at creation: body, abilities, age, playing style, COM styles, skills, nationality, salary, value (with marker), contract status bits 0-1 of +0x13C. Names after every load.
- Later values belong to the transfer module.

**Budget module**
- Only the human club's transfer budget and wage ceiling (u32, units of 100 EUR, written with `ffi.copy`): the July grant once a season (the report file is the done marker) and the wage cap on the first day seen in January and in July.

## Money fields
| Field | Meaning |
|---|---|
| player +0x15C | annual salary, units of 100 EUR. The weekly figure on screen is that / 52. |
| ML context +0x16ECBF4 (GigaPack 0x41B9374) | transfer budget, 100 EUR |
| ML context +0x16ECC08 (GigaPack 0x41B9388) | annual wage ceiling, 100 EUR. The game's "Salary Budget" = ceiling minus the squad's salaries; it is not stored. |
| ML context +0x16ECC10 (GigaPack 0x41B9390) | unknown; goes below 0, read it signed. Unused. |

Budgets written by a module survive save and reload.

## In-memory interface (`ctx.fl27`)
Both tables live on Sider's shared ctx: `ctx.fl27 = ctx.fl27 or {}`. Load order decides whether a table exists yet when another module initialises: look it up at use time.

`ctx.fl27.budget` (fl27_budget.lua 6.11)
- `version` = "6.11".
- `status()` returns `career_found`, `club`, `transfer_budget`, `wage_ceiling`, `squad_salaries` (M EUR, annual, refreshed once a game day), `salary_budget_weekly` (EUR, as on screen), `expectation`, `last_verdict`, `generosity` (0.75/1.0/1.25) and `generosity_name`, `wage_room` (0.05-0.25 or false), `grant` (bool).
- `set(key, value)` returns true, or false and a reason. Keys: `generosity`, `wage_room`, `grant`, `add_transfer`, `add_salary` (M EUR, may be negative; refused while the human club is not known yet).

`ctx.fl27.regens` (fl27_regens.lua 1.32)
- `version` = "1.32".
- `status()` returns nil until a career key is known or when the career has no regens, else `{season, count, gems}` for the latest season.
- `potential(id)` returns the module's potential for that player id, or nil.

`ctx.fl27.friendlies` (fl27_friendlies.lua 0.5.4)
- `version` = "0.5.4".
- `enabled()` and `set_enabled(on)`: the automatic tour join, saved in `modules\fl27_friendlies.cfg`.
- `last_join()` returns nil or `{day, comp, comp_name, opponents, text}`; `text` is the invitation line in the player's language.
- All-Star: `allstar_enabled()`, `allstar_set_enabled(on)`, `allstar_set_rule(rule)` ("overall" or "match_rating"), `allstar_invite(when)`, `allstar_offer()`, `allstar_accept()`, `allstar_decline()`, `allstar_scheduled()`. Uses `ctx.fl27.transfers.best_players` and `best_players_ready()`.

## Research findings on the player record
- +0x13C bits 6-7 are not a growth type (re-rolled each season).
- +0x13C bits 0-3 = 4: the game turns that player into a regen at the rollover; it then sets status 2, no contract end and value 0.
- +0x147 bit 6 = at a club; the low bits change each season.
- No readable potential in the player record; it lives in a side table (see `hidden-potential-table.md`).
- The Development Sheet's expected curve exists only for the human club's players; the game's own growth ignores the regen module's potential.
- Ages go up on 1 January. Regens come about 1,100 at the July rollover and, from about 3 January, from players released on 1 January (mostly calendar-year leagues).
- After a load the human club field is often unset (0xFFFFFFFF) and only briefly valid; see `gigapack-memory-offsets.md` for the fallback.

## Lessons
- Key career files by career, not only by club: two careers at the same club otherwise share files.
- A database update can give an old id to a younger player. Anything keyed by id from an older world (for example a stored ages file) has to be rebuilt.
- After a Mod Studio Build, redo the `fl26regen.lua` edit (FLAGS = 0) because Build reinstalls Mod Studio's modules.
- A module whose `display_frame` never runs may be blocked by a module loaded before it (seen with an earlier Match Focus version).
