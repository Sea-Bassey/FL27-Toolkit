# Learnings

What we found while building these modules, written up so the next person does not have to find it again. Each note says where it came from. Facts are marked **[seen]** (observed), **[tested]** (changed and watched the result) or **[inferred]** (fits the evidence, not tested) where the source did so.

| File | What |
|---|---|
| `setup-learnings.md` | Running a heavily modded FL27: sider.ini, load order, crashes and how they were traced, the 27.1.2 update, database layering, PRDX, minifaces, stadium and scoreboard add-ons |
| `sider-and-ml-knowledge-base.md` | The Sider Lua sandbox, research techniques, the Master League memory map and game behaviour |
| `gigapack-memory-offsets.md` | How FL Mod Studio's caps module moves every Master League table, with the moved offsets |
| `hidden-potential-table.md` | The game's hidden per-player potential and growth-rate table |
| `module-interfaces.md` | What our modules read and write in a career, money fields, and the `ctx.fl27` interfaces other modules can call |
| `heap-and-luajit-crashes.md` | The two crashes behind `fl27_write_guard` and `jit.enabled = 0` |

Offsets are for FL27 27.1.x (`FL_2027.exe`, base 0x140000000). Check them again after any game or Mod Studio update.
