# fl27_budget

- Version: v6.16 (copied from the test PC 11 Dec 2026; comments made neutral)
- Files and MD5:
  - fl27_budget.lua  3284FDAC01AD1B026CBE2C142151ABBB
  - fl27_budget.ini  0EBAEB9C4BDE04D130B9A4629FF4B05D
- Install: both files in `SiderAddons\modules`, `lua.module = "fl27_budget.lua"` in sider.ini.

Master League board budgets for the human club. On the first July day it sees, it grants a transfer budget: a base grant (club tier from squad strength, times a league factor) times a multiplier for the finish against a pre-season expectation, times owners' money and board mood, reduced as the club's war chest grows. On the first day seen in January and July it caps the wage ceiling at the club's wage base plus a wage room, so the game's own income does not keep raising it. It writes only two fields, the human club's transfer budget and wage ceiling, and writes a report per season. Settings live in the ini and on its Sider overlay page (grant on or off, generosity, wage room); a command file and the `ctx.fl27.budget` interface (version, status(), set()) serve tests and Technical Area. It finds the human club from the game's club field and, when that reads unset after a load, from the manager contract record. Needs FL27 27.1.2 with Sider 7.3.3 (LuaJIT ffi on); works with the stock layout and the GigaPack (Mod Studio fl26caps) layout; MatchFocus off or loaded after it, as for the regen module. Per-career runtime files (`fl27_budget_expect_*`, `_wages_*`, `_season.txt`, `_report_*`, `_cmd.txt`, the log) are created by the module.
