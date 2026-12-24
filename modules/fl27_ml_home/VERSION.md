# fl27_ml_home (ML Home)

- Version: 0.6.3 (22 Dec 2026: flow_count(name) for other modules, so Technical Area can count the hours of deadline day). 0.6.2 (21 Dec 2026: layout "hub", the game's own panels in the shape of Technical Area's Matchday hub). 0.6.1 (15 Dec 2026: opens Technical Area on its home page, the Matchday hub; auto_open "after" also opens it right after a career loads). 0.6.0 was copied from the test PC 11 Dec 2026 (MD5 E77458F9E48657ECF11F0510C0442941).
- What: the Master League home screen arranged around Technical Area (a "Technical Area" item in the menu). Checks every byte it touches is the stock FL27 27.1.x value first.
- Files: fl27_ml_home.lua to SiderAddons\modules; content\fl27-ml-home (flow, layout, settings.txt) to SiderAddons\content. The text\ folder is made by the module at run time from the game's own text file; it is not shipped.
- Install: lua.module = "fl27_ml_home.lua" in sider.ini, after technical_area.lua.
