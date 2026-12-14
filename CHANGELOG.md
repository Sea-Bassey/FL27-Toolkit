# Changelog

## 2026-12-07: fl27_friendlies 0.5.4
- New module `fl27_friendlies`: joins your club to one of the game's summer pre-season tours (competitions 105 and 107) each season, with an interface for Technical Area (`ctx.fl27.friendlies`).
- All-Star match: a World Selection side of the best players per position can be invited into next summer's tour after a trophy (needs `fl27_ai_transfers` v102 or later).
- Offline test harness `offline_test.py`.
- README: the transfer module row now says v98, and the requirements add `jit.enabled = 0`.

## 2026-11-30: fl27_ai_transfers v98
- v98 fixes v97, which did not load (`season_review` was defined before the interface table existed).
- Moves into and out of your club for Technical Area: free-agent signings, purchases, sales, loans both ways, contracts and shirt numbers.
- Job changes after a long skip, a manager club switch (`set_manager_club`), national team call-ups in `squad()` and `player()`.
- Training: `training_step`, `add_position`, and a season-end rule for your club that uses Technical Area's training (better training speeds growth and slows decline; no individual work costs growth and, since v97, adds decline).
- Match fitness: `set_fitness`, plus `fitness` and `form` on squad rows.
- `season_review()`: each of your players' July rating change split into its parts (age, playing time, form, luck, training, ceiling, cap).
- `player(id)` adds team role, personality sliders and impact.

## 2026-11-26: first upload
- `fl27_ai_transfers` v76 (25 Nov 2026). Public default `research commands = no`.
- `fl27_regens` 1.32 (23 Nov 2026).
- `fl27_budget` 6.11 (24 Nov 2026).
- `fl27_joinattack` release of 17 Nov 2026 (stock and Carabao layouts only).
- `fl27_write_guard` 1.1 (16 Nov 2026).
- `BootRotation` 2.0 (11 Nov 2026).
- Tactics builder release of 25 Nov 2026 (attacking-area zone fix).
- Database-layer tools as used on 24 Nov 2026 (with the 27.1.2 merge step `db12`).
- `docs/`: learnings (Sider and Master League knowledge base, GigaPack memory offsets, hidden potential table, heap and LuaJIT crashes, module interfaces, setup learnings).
- `pages/`: tactics board, board budget model, player values calculator.
- Helpers: 27.1.2 database extraction and compare, PRDX random add-ons and grip-sock socks, GigaPack minifaces step, FC26 soundtrack converter.

Earlier history is in each module's own change notes inside its source.
