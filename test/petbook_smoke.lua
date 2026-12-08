-- Petbook smoke test against a stubbed WoW API (not the real client).
-- Run from the repository root:  lua5.1 test/petbook_smoke.lua
local ADDON_DIR = "Petbook/"
local pass, fail = 0, 0
local function check(cond, msg) if cond then pass = pass + 1; io.write("PASS  ", msg, "\n") else fail = fail + 1; io.write("FAIL  ", msg, "\n") end end

-- ---------- mock frames ----------
local mockmt = {}
local function mock() return setmetatable({}, mockmt) end
mockmt.__index = function(t, k)
  if type(k) == "string" and k:find("^%l") then return nil end
  return function() return mock() end
end
local allFrames = {}
local function newRegion()
  local r = mock()
  local txt, color, shown, desat, checked, enabled, texture = "", { 1, 1, 1 }, true, false, false, true, nil
  rawset(r, "SetText", function(self, x) txt = x or "" end)
  rawset(r, "GetStringWidth", function(self) return #(txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) * 6 * (rawget(self, "_fsz") or 10) / 10 end)
  rawset(r, "SetFont", function(self, path, size) rawset(self, "_fpath", path); rawset(self, "_fsz", size) end)
  rawset(r, "GetFont", function(self) return rawget(self, "_fpath") or "Fonts\\FRIZQT__.TTF", rawget(self, "_fsz") or 10, "" end)
  rawset(r, "SetFontObject", function(self, o) rawset(self, "_fo", o) end)
  rawset(r, "GetFontObject", function(self) return rawget(self, "_fo") end)
  rawset(r, "GetText", function() return txt end)
  rawset(r, "SetTextColor", function(self, a, b, c) color = { a, b, c } end)
  rawset(r, "GetTextColor", function() return color[1], color[2], color[3] end)
  rawset(r, "SetDesaturated", function(self, v) desat = v and true or false end)
  rawset(r, "IsDesaturated", function() return desat end)
  rawset(r, "SetChecked", function(self, v) checked = v and true or false end)
  rawset(r, "GetChecked", function() return checked end)
  rawset(r, "SetTexture", function(self, x) texture = x end)
  rawset(r, "GetTexture", function() return texture end)
  rawset(r, "SetEnabled", function(self, v) enabled = v and true or false end)
  rawset(r, "Enable", function() enabled = true end)
  rawset(r, "Disable", function() enabled = false end)
  rawset(r, "IsEnabled", function() return enabled end)
  local scripts, hooks = {}, {}
  local alpha, scale = 1, 1
  rawset(r, "GetRight", function() return 800 end); rawset(r, "GetBottom", function() return 100 end)
  rawset(r, "GetEffectiveScale", function() return 1 end)
  rawset(r, "IsVisible", function() return shown end)
  rawset(r, "SetAlpha", function(self, v) alpha = v end); rawset(r, "GetAlpha", function() return alpha end)
  rawset(r, "SetScale", function(self, v) scale = v end); rawset(r, "GetScale", function() return scale end)
  rawset(r, "HookScript", function(self, s2, fn) hooks[s2] = hooks[s2] or {}; table.insert(hooks[s2], fn) end)
  rawset(r, "_hooks", hooks)
  rawset(r, "Raise", function() end)
  rawset(r, "SetScript", function(self, s, fn) scripts[s] = fn end)
  rawset(r, "GetScript", function(self, s) return scripts[s] end)
  rawset(r, "_s", scripts)
  rawset(r, "IsShown", function() return shown end)
  rawset(r, "EnableMouse", function(self, v) rawset(self, "_mouse", v and true or false) end)
  rawset(r, "EnableMouseWheel", function(self, v) rawset(self, "_mouseWheel", v and true or false) end)
  rawset(r, "Show", function(self) local was = shown; shown = true; if not was then if scripts.OnShow then scripts.OnShow(self) end for _, fn in ipairs(hooks.OnShow or {}) do fn(self) end end end)
  rawset(r, "Hide", function(self) local was = shown; shown = false; if was then if scripts.OnHide then scripts.OnHide(self) end for _, fn in ipairs(hooks.OnHide or {}) do fn(self) end end end)
  rawset(r, "SetShown", function(self, v) if v then self:Show() else self:Hide() end end)
  rawset(r, "CreateFontString", function(self, _, _, template) local c = newRegion(); rawset(c, "_parent", self); rawset(c, "_fo", template); return c end)
  rawset(r, "CreateTexture", function(self) local c = newRegion(); rawset(c, "_parent", self); return c end)
  rawset(r, "SetHeight", function(self, h) rawset(self, "_h", h) end)
  rawset(r, "GetHeight", function(self) return rawget(self, "_h") or 560 end)
  rawset(r, "SetWidth", function(self, w) rawset(self, "_w", w) end)
  rawset(r, "GetWidth", function(self) return rawget(self, "_w") or 800 end)
  rawset(r, "SetSize", function(self, w, h) rawset(self, "_w", w); rawset(self, "_h", h) end)
  -- the client refuses an anchor to itself, to its own descendant, or to anything anchored to it ("Cannot anchor to a region dependent on it")
  local function dependsOn(x, target, seen)
    if type(x) ~= "table" or seen[x] then return false end
    seen[x] = true
    if x == target then return true end
    local p = rawget(x, "_parent")
    if p and dependsOn(p, target, seen) then return true end
    for _, rel in ipairs(rawget(x, "_anch") or {}) do if dependsOn(rel, target, seen) then return true end end
    return false
  end
  local function anchorTo(self, rel)
    if type(rel) ~= "table" or rel == UIParent then return end
    if dependsOn(rel, self, {}) then error("Cannot anchor to a region dependent on it (circular anchor)", 3) end
    local a = rawget(self, "_anch"); if not a then a = {}; rawset(self, "_anch", a) end
    a[#a + 1] = rel
  end
  rawset(r, "SetPoint", function(self, ...) local args = { ... }; rawset(self, "_pt", args); local pts = rawget(self, "_pts") or {}; pts[#pts + 1] = args; rawset(self, "_pts", pts); anchorTo(self, args[2]) end)
  rawset(r, "SetAllPoints", function(self, rel) anchorTo(self, rel) end)
  rawset(r, "ClearAllPoints", function(self) rawset(self, "_anch", nil); rawset(self, "_pts", nil) end)
  rawset(r, "GetPoint", function() return "CENTER", nil, "CENTER", 10, 20 end)
  local attrs = {}
  rawset(r, "SetAttribute", function(self, k, v) attrs[k] = v end)
  rawset(r, "GetAttribute", function(self, k) return attrs[k] end)
  rawset(r, "RegisterForClicks", function(self, ...) rawset(self, "_clicks", { ... }) end)
  rawset(r, "SetWordWrap", function(self, v) rawset(self, "_wrap", v and true or false) end)
  rawset(r, "SetMaxLines", function(self, v) rawset(self, "_maxLines", v) end)
  rawset(r, "SetPropagateKeyboardInput", function(self, v) rawset(self, "_propagate", v and true or false) end)
  rawset(r, "EnableKeyboard", function(self, v) rawset(self, "_kb", v) end)
  return r
end
local events = {}
function CreateFrame(kind, name, parent, tmpl)
  local f = newRegion()
  rawset(f, "_tmpl", tmpl)
  rawset(f, "_kind", kind)
  if tmpl == "PortraitFrameTemplate" then   -- what the native template gives the frame
    local title, portrait = "", nil
    rawset(f, "SetTitle", function(_, t) title = t end); rawset(f, "GetTitleText", function() return title end)
    rawset(f, "SetPortraitToAsset", function(_, a) portrait = a end); rawset(f, "GetPortraitAsset", function() return portrait end)
    rawset(f, "CloseButton", newRegion())
  end
  if type(parent) == "table" then rawset(f, "_parent", parent) end
  local plevel = type(parent) == "table" and type(rawget(parent, "_level")) == "number" and rawget(parent, "_level") or 1
  rawset(f, "_level", plevel + 1)   -- like WoW: a child starts one level above its parent
  rawset(f, "GetParent", function(self) return rawget(self, "_parent") end)
  rawset(f, "SetFrameLevel", function(self, n) rawset(self, "_level", n) end)
  rawset(f, "GetFrameLevel", function(self) return rawget(self, "_level") end)
  rawset(f, "RegisterEvent", function(self, e) events[e] = self end)
  rawset(f, "UnregisterEvent", function(self, e) events[e] = nil end)
  if name then _G[name] = f end
  -- frames start hidden only if the addon hides them; mimic WoW (shown by default)
  allFrames[#allFrames + 1] = f
  return f
end
UIParent = newRegion()
addonErrors = {}
function geterrorhandler() return function(e) addonErrors[#addonErrors + 1] = tostring(e); io.write("ERROR ", tostring(e), "\n"); return e end end
Minimap = newRegion()
Minimap:SetSize(140, 140)
rawset(Minimap, "GetCenter", function() return 1000, 500 end)
rawset(Minimap, "GetEffectiveScale", function() return 1 end)
rawset(Minimap, "GetFrameLevel", function() return 8 end)
cursorX, cursorY = 1000, 500
function GetCursorPosition() return cursorX, cursorY end
local panelCallbacks = {}
EventRegistry = {
  RegisterCallback = function(_, e, fn, owner) panelCallbacks[owner] = { e, fn } end,
  UnregisterCallback = function(_, _, owner) panelCallbacks[owner] = nil end,
}
local function showPanel(frame) for _, cb in pairs(panelCallbacks) do cb[2](nil, frame) end end
UIParent:SetSize(1920, 1080)
GameTooltip = newRegion()
rawset(GameTooltip, "SetSpellByID", function() end)
GameTooltip.lines = {}
rawset(GameTooltip, "AddLine", function(_, text) GameTooltip.lines[#GameTooltip.lines + 1] = text end)
rawset(GameTooltip, "SetOwner", function() GameTooltip.lines = {} end)
DEFAULT_CHAT_FRAME = { lines = {} }
function DEFAULT_CHAT_FRAME:AddMessage(m) self.lines[#self.lines + 1] = m end
local printed = {}
local realprint = print
print = function(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end printed[#printed + 1] = table.concat(t, " ") end
local function out(...) realprint(...) end
local soundCalls = 0
function PlaySound() soundCalls = soundCalls + 1 end
function PlaySoundFile() soundCalls = soundCalls + 1 end
StaticPopupDialogs = {}
YES, NO, CANCEL, SAVE = "Yes", "No", "Cancel", "Save"
local popupShown = {}
function StaticPopup_Show(which, a1, a2, data) popupShown[#popupShown + 1] = { which = which, text = a1, data = data }; return {} end
local menuInit, menuButtons, menuText = nil, {}, {}
function UIDropDownMenu_CreateInfo() return {} end
function UIDropDownMenu_AddButton(info, level) menuButtons[level or 1] = menuButtons[level or 1] or {}; table.insert(menuButtons[level or 1], info) end
function UIDropDownMenu_SetWidth() end
function UIDropDownMenu_Initialize(frame, fn) menuInit = fn end
function UIDropDownMenu_SetText(frame, text) menuText[frame] = text end
function UIDropDownMenu_EnableDropDown(frame) frame.ddOff = false end
function UIDropDownMenu_DisableDropDown(frame) frame.ddOff = true end
function CloseDropDownMenus() end
UISpecialFrames = {}
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function time() return 1000 end
issecretvalue = function() return false end
local combat = false
function InCombatLockdown() return combat end
stateDrivers = {}
function RegisterStateDriver(f, state, v) stateDrivers[#stateDrivers + 1] = { f, state, v } end
SlashCmdList = {}
C_Timer = { After = function(_, fn) fn() end }
C_Texture = { GetAtlasInfo = function(a) if a:find("^spellbook") then return { width = 1 } end end }
local closeCalls = 0
function CloseTrainer() closeCalls = closeCalls + 1 end
local bought = {}
function SelectTrainerService(i) bought.sel = i end
function BuyTrainerService(i) bought.buy = i end
-- pet stat mocks
function UnitExists(u) return u == "pet" end
function UnitName() return "Batty" end
function UnitHealth() return 1200 end
function UnitHealthMax() return 1500 end
function UnitPower() return 90 end
function UnitPowerMax() return 100 end
function UnitPowerType() return 2, "FOCUS" end
armorEff, statPos, inCombat, petBuffs, petDebuffs = 1000, 5, false, {}, {}
function UnitArmor() return 900, armorEff, 900, 100 end
function UnitStat(_, i) return 10 * i, 10 * i, statPos, 0 end
function UnitAttackPower() return 200, 20, 0 end
function UnitDamage() return 50, 70 end
function UnitAttackSpeed() return 2 end
function GetPetCritChance() return 5 end
function GetPetDodgeChance() return 7 end
function GetPetIcon() return "Interface\\Icons\\Ability_Hunter_Pet_Bat" end
function GetHitModifier() return 3 end
function GetPetHitChanceModifier() return 1 end
function UnitResistance(_, i) return 0, 0, (i == 5 and 120 or 0), (i == 5 and 20 or 0) end
function UnitAffectingCombat() return inCombat end
C_UnitAuras = { GetAuraDataByIndex = function(_, i, filter) local t = filter == "HARMFUL" and petDebuffs or petBuffs; return t[i] end }
function GetPetExperience() return 500, 2000 end
C_PetInfo = { GetPetLoyalty = function() return "Best Friend" end, GetPetHappiness = function() return 3, 125, 1 end, GetPetTrainingPoints = function() return 300, 180 end }

-- player / pet / trainer state
date = os.date
local playerLevel = 60
function UnitLevel(u) if u == "player" then return playerLevel end return 60 end
petFamily = "Bat"
function UnitCreatureFamily(u) if u == "pet" then return petFamily end end
Enum = { TrainerType = { General = 0, Pet = 3 }, SpellBookSpellBank = { Player = 0, Pet = 1 } }
local trainerType = 3
local services = {}
C_Trainer = { GetTrainerType = function() return trainerType end }
function GetNumTrainerServices() return #services end
function GetTrainerServiceInfo(i) local s = services[i]; return s[1], s[2], "tex", s[4], s[3] end
function GetTrainerServiceCost(i) return services[i][5] end
local petSpells = {}
C_SpellBook = {
  HasPetSpells = function() if #petSpells > 0 then return #petSpells end end,
  GetSpellBookItemInfo = function(i) return { spellID = petSpells[i] } end,
}
local wp = {}
C_Map = {
  CanSetUserWaypointOnMap = function(m) return m ~= 9999 end,
  SetUserWaypoint = function(p) wp.set = p end,
  ClearUserWaypoint = function() wp.set = nil end,
}
C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) wp.super = v end }
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { uiMapID = m, x = x, y = y } end }

-- ---------- load the addon like the client does (toc order) ----------
local ns = {}
local function load(file)
  local chunk, err = loadfile(ADDON_DIR .. file)
  if not chunk then error(err) end
  local okRun, e = pcall(chunk, "Petbook", ns)
  check(okRun, "loads " .. file .. (okRun and "" or (": " .. tostring(e))))
end
local toc = io.open(ADDON_DIR .. "Petbook.toc"):read("*a")
check(toc:find("## Interface: 16001", 1, true) ~= nil, "toc Interface 16001")
check(toc:find("## IconTexture: 1506460", 1, true) ~= nil, "toc icon is FileDataID 1506460")
check(toc:find("Minimap.lua", 1, true) ~= nil, "toc loads Minimap.lua")
for line in toc:gmatch("[^\n]+") do if line:match("%.lua$") then load(line) end end
do   -- the addon folder holds the toc, the licence and exactly the Lua files the toc loads
  local listed, stray = {}, {}
  for line in toc:gmatch("[^\n]+") do if line:match("%.lua$") then listed[line] = true end end
  local ls = io.popen("ls -A " .. ADDON_DIR)
  for name in ls:lines() do if not listed[name] and name ~= "Petbook.toc" and name ~= "LICENSE" then stray[#stray + 1] = name end end
  ls:close()
  check(#stray == 0, "no stray files in the addon folder" .. (#stray > 0 and (": " .. table.concat(stray, ", ")) or ""))
end
local function fire(e, ...) local f = events[e]; if f then f:GetScript("OnEvent")(f, e, ...) end end
fire("ADDON_LOADED", "Petbook")
fire("PLAYER_LOGIN")
check(#addonErrors == 0, "addon load and PLAYER_LOGIN raised no errors")
check(type(ns.Data) == "table" and #ns.Data.abilities >= 30, "data loaded: " .. #ns.Data.abilities .. " abilities")

-- ---------- data coverage ----------
local fams, totalRanks, withSpell, withBeasts, pinnable = {}, 0, 0, 0, 0
for _, ab in ipairs(ns.Data.abilities) do
  for _, f in ipairs(ab.families) do fams[f] = true end
  for _, r in ipairs(ab.ranks) do
    totalRanks = totalRanks + 1
    if r.spell then withSpell = withSpell + 1 end
    if r.beasts then withBeasts = withBeasts + 1; for _, b in ipairs(r.beasts) do if b.map then pinnable = pinnable + 1 end end end
  end
end
local famList = {} for f in pairs(fams) do famList[#famList + 1] = f end table.sort(famList)
out("      families: " .. table.concat(famList, ", "))
for _, f in ipairs({ "Bat", "Bear", "Bird of Prey", "Boar", "Carrion Bird", "Cat", "Crab", "Crocolisk", "Fox", "Gorilla", "Hyena", "Raptor", "Scorpid", "Spider", "Tallstrider", "Turtle", "Wind Serpent", "Wolf", "ALL" }) do
  check(fams[f], "family covered: " .. f)
end
check(totalRanks == 153, "153 ranks in data (got " .. totalRanks .. ")")
out(string.format("      ranks with spell id %d/%d, ranks with creatures %d, creature entries with a Forever pin %d", withSpell, totalRanks, withBeasts, pinnable))
for _, nm in ipairs({ "Sonic Blast", "Mine!", "Dismember", "Swipe", "Dash", "Demoralizing Screech" }) do check(ns.byName[nm:lower()] ~= nil, "Forever ability present: " .. nm) end
check(ns.byName["screech"] == nil, "old Screech is gone (Owl/Bat lost it)")
check(ns.byKey.mine.families[1] == "Bird of Prey", "Mine! belongs to Bird of Prey")

-- ---------- pet spellbook scan + rank gap ----------
petSpells = { 17257, 23145, 4188, 2649 }   -- Bite 4, Dive 1, Great Stamina 2, Growl 1
fire("UNIT_PET", "player")
check(ns.IsKnown("bite", 4), "pet spellbook scan: Bite 4 known")
check(not ns.IsKnown("bite", 3), "Bite 3 not known (a higher rank never covers a lower one)")
local miss = ns.MissingRanks("bite")
local has3 = false for _, r in ipairs(miss) do if r == 3 then has3 = true end end
check(has3, "rank gap: knowing Bite R4 without R3 lists R3 missing (missing = " .. table.concat(miss, ",") .. ")")
check(#miss == 7, "Bite missing 7 of 8 ranks")
check(ns.cdb.checkedFamilies.Bat == true, "the Bat's spellbook was read: family checked")

-- ---------- sorting + separate / condense ----------
petFamily = nil -- no pet family: nothing is filtered out yet
local list, n = ns.BuildEntries("Active", true, true)
local sorted = true
for i = 2, n do
  local a, b = list[i - 1], list[i]
  if a.ab.name:lower() > b.ab.name:lower() or (a.ab == b.ab and a.rank >= b.rank) then sorted = false end
end
check(sorted, "separate list sorted alphabetically, ranks ascending (" .. n .. " entries)")
local activeRanks, activeAbilities = 0, 0
for _, ab in ipairs(ns.Data.abilities) do if ab.kind == "Active" then activeAbilities = activeAbilities + 1; activeRanks = activeRanks + #ab.ranks end end
check(n == activeRanks, "separate + missing: one entry per rank (" .. n .. " = " .. activeRanks .. ")")
local bite3
for i = 1, n do if list[i].ab.key == "bite" and list[i].rank == 3 then bite3 = list[i] end end
check(bite3 and not bite3.known, "separate list shows greyed Bite Rank 3")
local _, nKnown = ns.BuildEntries("Active", true, false)
check(nKnown == 3, "separate, missing hidden: only known ranks (Bite 4, Dive 1, Growl 1) = " .. nKnown)
local clist, cn = ns.BuildEntries("Active", false, true)
check(cn == activeAbilities, "condensed + missing: one entry per ability (" .. cn .. " = " .. activeAbilities .. ")")
local cb
for i = 1, cn do if clist[i].ab.key == "bite" then cb = clist[i] end end
check(cb and cb.rank == 4 and cb.missing == 7, "condensed Bite shows highest known rank 4 with 7 missing")
local _, cnk = ns.BuildEntries("Active", false, false)
check(cnk == 3, "condensed, missing hidden: 3 abilities with a known rank")
local plist, pn = ns.BuildEntries("Passive", true, true)
local pk = {} for i = 1, pn do pk[plist[i].ab.name] = true end
check(pk["Shadow Resistance"] and pk["Great Stamina"] and not pk["Bite"], "Passives tab holds resistances/stamina only")
local a, at = ns.Progress("Active"); local p, pt = ns.Progress("Passive")
out(string.format("      progress: Abilities %d/%d ranks, Passives %d/%d ranks", a, at, p, pt))
check(a == 3 and p == 1, "progress counter counts known ranks")
petFamily = "Bat"

-- ---------- chat learn + pet spellbook + manual ----------
ns.OnLearnMessage("You have learned a new ability: |cff71d5ff|Hspell:17256|h[Bite]|h|r.")
check(ns.IsKnown("bite", 3), "learn message with spell link marks Bite 3")
ns.OnLearnMessage("You have learned a new ability: Claw (Rank 2).")
check(ns.IsKnown("claw", 2), "plain learn message marks Claw 2")
petSpells = { 1264478 } -- Sonic Blast 1 (0 TP family special)
fire("UNIT_PET", "player")
check(ns.IsKnown("sonicblast", 1), "innate special counts as known when a pet has it")
ns.ToggleManual("sonicblast", 1)
check(not ns.IsKnown("sonicblast", 1), "right-click unmark overrides a pet sighting")
ns.ToggleManual("web", 2)
check(ns.IsKnown("web", 2), "manual mark")

-- ---------- tab filtering: All = Passives + Abilities ----------
petFamily = nil
local UI, S = ns.UI, ns.Stats
local function count(kind, sep, miss) local _, n = ns.BuildEntries(kind, sep, miss); return n end
local nP, nA, nAll = count("Passive", true, true), count("Active", true, true), count("All", true, true)
check(nAll == nP + nA, string.format("All tab = Passives + Abilities (%d = %d + %d)", nAll, nP, nA))
check(nP == 40 and nA == 113, "Passive tab 40 ranks, Abilities tab 113 ranks")
check(count("All", false, true) == count("Passive", false, true) + count("Active", false, true), "condensed All = Passives + Abilities (" .. count("All", false, true) .. ")")
local allList = ns.BuildEntries("All", true, true)
local sortedAll = true
for i = 2, nAll do if allList[i - 1].ab.name:lower() > allList[i].ab.name:lower() then sortedAll = false end end
check(sortedAll, "All tab is one alphabetical list mixing both kinds")
petFamily = "Bat"

-- ---------- right page tabs: family filtering, Family-Specific, per-rank toggle, greying ----------
do
  local universeSize, seen = 0, {}
  for _, ab in ipairs(ns.Data.abilities) do for _, f in ipairs(ab.families) do if f ~= "ALL" and not seen[f] then seen[f] = true; universeSize = universeSize + 1 end end end
  local function learns(ab, fam) if ab.families[1] == "ALL" then return true end for _, f in ipairs(ab.families) do if f == fam then return true end end return false end
  check(table.concat(ns.TABS, ",") == "All,Active,Passive,Family", "four tabs: All, Abilities, Passives, Family-Specific")
  for _, kind in ipairs({ "All", "Active", "Passive" }) do
    local es, n = ns.BuildEntries(kind, true, true)
    local foreign, flagged, want = 0, 0, 0
    for i = 1, n do
      if not learns(es[i].ab, "Bat") then foreign = foreign + 1; if es[i].learn == false then flagged = flagged + 1 end end
    end
    for _, ab in ipairs(ns.Data.abilities) do if (kind == "All" or ab.kind == kind) and (kind ~= "Passive" or learns(ab, "Bat")) then want = want + #ab.ranks end end
    if kind == "Passive" then
      check(foreign == 0 and n == want, "Passives tab with a Bat out: only Bat-learnable ranks (" .. n .. " = " .. want .. ")")
    else
      check(n == want and foreign > 0 and flagged == foreign, kind .. " tab with a Bat out: every rank, foreign ones flagged cannot-learn (" .. n .. " = " .. want .. ", " .. flagged .. "/" .. foreign .. " flagged)")
    end
  end
  local boarOnly
  for _, ab in ipairs(ns.Data.abilities) do if #ab.families == 1 and ab.families[1] == "Boar" then boarOnly = ab; break end end
  local function has(kind, ab, sep) local es, n = ns.BuildEntries(kind, sep ~= false, true); for i = 1, n do if es[i].ab == ab then return es[i] end end end
  local eAll, eAct = has("All", boarOnly), has("Active", boarOnly)
  check(boarOnly and eAll and eAll.learn == false and eAct and eAct.learn == false, (boarOnly and boarOnly.name or "?") .. " (Boar only) listed on All/Abilities for a Bat, flagged cannot-learn")
  petFamily = nil
  local es, n = ns.BuildEntries("All", true, true)
  local anyFlag = false; for i = 1, n do if es[i].learn == false then anyFlag = true end end
  check(not anyFlag, "no pet: no entry is flagged cannot-learn")
  petFamily = "Boar"
  local eB = has("Active", boarOnly)
  check(eB and eB.learn == true, "same ability with a Boar out: not flagged")
  petFamily = "Bat"
  check(has("All", boarOnly), "no pet: nothing is filtered")
  petFamily = "Bat"

  -- Family-Specific: every family-unique ability, all families, flagged by what the Bat can learn
  local want, wantRanks = 0, 0
  for _, ab in ipairs(ns.Data.abilities) do
    if ab.families[1] ~= "ALL" and #ab.families == 1 then want = want + 1; wantRanks = wantRanks + #ab.ranks end
  end
  -- the tab shows only single-family abilities; the warning-icon rule (any ability not every family learns) is a different, wider rule
  local multi, multiN = nil, 0
  for _, ab in ipairs(ns.Data.abilities) do
    if ab.families[1] ~= "ALL" and #ab.families > 1 and #ab.families < universeSize then multiN = multiN + 1; multi = multi or ab end
  end
  check(multi ~= nil and ns.FamilySpecific(multi) and not ns.SingleFamily(multi), "warning rule still covers a " .. (multi and #multi.families or 0) .. "-family ability (" .. multiN .. " such), tab rule does not")
  local fam, nf = ns.BuildEntries("Family", true, false)
  do local anyMulti = false for i = 1, nf do if #fam[i].ab.families ~= 1 then anyMulti = true end end
    check(not anyMulti, "Family-Specific lists no ability with more than one family") end
  check(nf == wantRanks and want > 0, "Family-Specific lists every single-family rank even with unlearned hidden (" .. nf .. " = " .. wantRanks .. " ranks, " .. want .. " abilities)")
  local wrong, otherFamily = 0, 0
  for i = 1, nf do
    local e = fam[i]
    if e.learn ~= learns(e.ab, "Bat") then wrong = wrong + 1 end
    if not learns(e.ab, "Bat") then otherFamily = otherFamily + 1 end
  end
  check(wrong == 0 and otherFamily > 0, "Family-Specific flags what the Bat cannot learn (" .. otherFamily .. " ranks of other families)")
  local _, nfc = ns.BuildEntries("Family", false, true)
  check(nfc == want, "Family-Specific, one entry per ability when condensed (" .. nfc .. ")")
  local boarEntry = has("Family", boarOnly)
  check(boarEntry and boarEntry.learn == false and table.concat(boarOnly.families, ",") == "Boar", "Boar-only ability listed on the Family tab, marked not learnable by the Bat")

  -- per-rank toggle
  for _, kind in ipairs({ "All", "Active", "Passive", "Family" }) do
    local es, ns1 = ns.BuildEntries(kind, true, true)
    local ranks, abil, seenAb = ns1, 0, {}
    for i = 1, ns1 do if not seenAb[es[i].ab] then seenAb[es[i].ab] = true; abil = abil + 1 end end
    local _, nc = ns.BuildEntries(kind, false, true)
    check(nc == abil and ranks >= abil, kind .. ": per-rank on = " .. ranks .. " entries, off = one per ability (" .. nc .. ")")
  end

  -- what the page shows: greyed, bordered, square vs round
  local O = ns.opts
  UI.Create(); UI.main:Show()
  O.separate, O.showMissing = true, true
  UI.SetTab("Family")
  local function findSlot(ab) for pg = 1, 40 do UI.SetPage(pg); for _, sl in ipairs(UI.rp.slots) do if sl.entry and sl.entry.ab == ab and sl:IsShown() then return sl end end end end
  local boarSlot = findSlot(boarOnly)
  check(boarSlot and boarSlot.icon:IsDesaturated() and boarSlot.borderKey:find("inactive") and boarSlot.name:GetAlpha() == 0.6, "other-family ability: desaturated, inactive frame, dimmed text")
  check(boarSlot.sub:GetText():find("Boar", 1, true), "Family tab names the family that learns it: " .. tostring(boarSlot.sub:GetText()))
  local batAb
  for _, ab in ipairs(ns.Data.abilities) do if ab.families[1] ~= "ALL" and #ab.families == 1 and learns(ab, "Bat") then batAb = ab; break end end
  local prevKnown = ns.cdb.known[batAb.key]; ns.cdb.known[batAb.key] = nil
  ns.MarkKnown(batAb.key, 1, "manual"); UI.Refresh()
  local batSlot = findSlot(batAb)
  check(batSlot and not batSlot.icon:IsDesaturated() and not batSlot.borderKey:find("inactive") and batSlot.name:GetAlpha() == 1, "learned Bat ability: full colour, active frame")
  ns.cdb.known[batAb.key] = prevKnown; UI.Refresh()
  UI.SetTab("All")
  local pas = ns.byKey.greatstamina or ns.byName["great stamina"]
  local actv = ns.byKey.bite
  local ps = findSlot(pas); local psKey, psSet = ps and ps.borderKey, ps and ps.set
  local as = findSlot(actv); local asKey, asSet = as and as.borderKey, as and as.set
  check(psKey and asKey and psKey ~= asKey and asKey:find("spellbook%-item%-iconframe") ~= nil and psKey:find("passive") ~= nil, "square frame for abilities, passive frame differs: " .. tostring(asKey) .. " / " .. tostring(psKey))
  check(psSet ~= asSet, "passives use the round art set, abilities the square one")
  check(UI.rp.pageText:GetText():find("^Page %d+/%d+$") ~= nil, "paging reads Page n/N: " .. tostring(UI.rp.pageText:GetText()))
  UI.SetTab("All"); UI.SetPage(1)
  UI.main:Hide()
end
petFamily = nil
ns.opts.tab = "All"
UI.Create(); UI.main:Show(); UI.SetTab("All")
check(UI.count == nAll, "window All tab shows " .. UI.count .. " entries")
UI.SetTab("Passive"); check(UI.count == nP and UI.rp.slots[1].entry.ab.kind == "Passive", "window Passives tab first entry is a passive")
UI.SetTab("Active"); check(UI.count == nA, "window Abilities tab " .. UI.count)
check(UI.main.tabs.Passive and UI.main.tabs.Active and UI.main.tabs.All and UI.main.tabs.Family, "four category tabs exist (All, Abilities, Passives, Family-Specific)")
UI.SetTab("All")
check(UI.rp.progress:GetText():find("Abilities %d+/113   Passives %d+/40") ~= nil, "All tab shows both counts: " .. UI.rp.progress:GetText())
do
  local function tabText(kind) UI.SetTab(kind); return UI.rp.progress:GetText() end
  local _, aT = ns.Progress("Active"); local _, pT = ns.Progress("Passive"); local fh, fT = ns.Progress("Family")
  check(tabText("Active") == string.format("Abilities %d/%d", (ns.Progress("Active")), aT), "Abilities tab counts only abilities: " .. UI.rp.progress:GetText())
  check(tabText("Passive") == string.format("Passives %d/%d", (ns.Progress("Passive")), pT), "Passives tab counts only passives: " .. UI.rp.progress:GetText())
  check(tabText("Family") == string.format("Family-Specific %d/%d", fh, fT) and fT > 0 and fT < aT + pT, "Family-Specific counts its own set: " .. UI.rp.progress:GetText())
  local n = 0; for _, ab in ipairs(ns.Data.abilities) do if ns.SingleFamily(ab) then n = n + #ab.ranks end end
  check(fT == n, "Family-Specific total = ranks of single-family abilities (" .. n .. ")")
  UI.SetTab("All")
end
do
  -- with no pet, the All tab uses the grand totals; with a pet, both sides of each count are only what that family can learn
  petFamily = nil
  local _, grandA = ns.Progress("Active"); local _, grandP = ns.Progress("Passive")
  check(grandA == 113 and grandP == 40, "no pet: progress uses the grand totals 113 / 40")
  petFamily = "Bat"
  local function learnable(kind)
    local have, total = 0, 0
    for _, ab in ipairs(ns.Data.abilities) do
      if (kind == "All" or ab.kind == kind) and ns.CanLearn(ab, "Bat") then
        total = total + #ab.ranks
        for _, r in ipairs(ab.ranks) do if ns.IsKnown(ab.key, r.r) then have = have + 1 end end
      end
    end
    return have, total
  end
  local aH, aT = ns.Progress("Active"); local pH, pT = ns.Progress("Passive")
  local eAH, eAT = learnable("Active"); local ePH, ePT = learnable("Passive")
  check(aT == grandA and pT == ePT, "with a Bat, Abilities counts every ability rank (" .. aT .. "); Passives stays family-scoped (" .. pT .. ")")
  check(pH == ePH, "Passives numerator uses the same family scope")
  local allH, allT = ns.Progress("All"); local famH, famT = ns.Progress("Family")
  check(allT == grandA + grandP, "All counts every rank of every ability and passive (" .. allT .. ")")
  local es, n = ns.BuildEntries("Family", true, true)
  check(famT == n, "Family-Specific count matches its list (" .. famT .. " = " .. n .. ")")
  UI.SetTab("All")
  check(UI.rp.progress:GetText() == string.format("Abilities %d/%d   Passives %d/%d", aH, aT, pH, pT), "All tab count follows the active pet: " .. UI.rp.progress:GetText())
  petFamily = nil
  UI.SetTab("All")
end
local foundGrey = false
for _, s in ipairs(UI.rp.slots) do if s.entry and not s.entry.known and s.icon:IsDesaturated() then foundGrey = true end end
check(foundGrey, "missing entries draw desaturated icons")
UI.rp.sep:SetChecked(false); UI.rp.sep:GetScript("OnClick")(UI.rp.sep)
check(UI.count == 31, "condense checkbox: one entry per ability on All (31)")
petFamily = "Bat"
UI.rp.sep:SetChecked(true); UI.rp.sep:GetScript("OnClick")(UI.rp.sep)
check(UI.rp.sep:GetChecked() and UI.rp.miss:GetChecked(), "both checkboxes live on the right page")

-- ---------- workspace populates on click ----------
local ws = UI.ws
check(ws.empty:IsShown() and not ws.info:IsShown(), "workspace starts empty with a hint")
local slot
for _, s in ipairs(UI.rp.slots) do if s.entry and s.entry.ab.key == "bite" and s.entry.rank == 3 then slot = s end end
if not slot then UI.SetTab("Active"); for pg = 1, 20 do UI.SetPage(pg); for _, s in ipairs(UI.rp.slots) do if s.entry and s.entry.ab.key == "bite" and s.entry.rank == 3 then slot = s end end if slot then break end end end
check(slot ~= nil, "found the Bite 3 grid slot")
slot:GetScript("OnClick")(slot, "LeftButton")
local st = ws.strip
check(ws.info:IsShown() and st.name:GetText():find("^Bite") ~= nil, "click fills the summary strip name: " .. st.name:GetText())
check(slot.checked and slot.checked:IsShown() and slot.band and slot.band:IsShown(), "the selected grid entry has a persistent checked glow and name band")
check(st.name:GetText() == "Bite  |cffd8d8d8Rank 3|r", "summary strip: name with rank: " .. st.name:GetText())
check(st.cost:GetText() == "|cffffd100Cost|r  7 TP" and st.level:GetText() == "|cffffd100Pet level|r  16", "summary strip: TP cost and minimum pet level: " .. st.cost:GetText() .. " | " .. st.level:GetText())
check(st.status:GetText() == "Learned", "summary strip: learned / unlearned status: " .. tostring(st.status:GetText()))
check(ws.src.heading:GetText():find("^Sources"), "details sources heading: " .. ws.src.heading:GetText())
check(ws.tip == nil and ws.meta == nil, "the custom tooltip box and the separate info panel are gone")
do
  local allv, allsp = true, 0
  for _, ab in ipairs(ns.Data.abilities) do for _, rk in ipairs(ab.ranks) do allsp = allsp + 1; if rk.dwh ~= true then allv = false end end end
  local function R(key, r) return ns.byKey[key].ranks[r] end
  check(R("charge", 6).effect:find("adds 520 melee", 1, true) and R("charge", 5).range == "8-25 yd range", "Charge R6 520 AP, range 8-25 yd")
  check(R("furioushowl", 1).range == "Self" and R("furioushowl", 3).range == "Self" and R("furioushowl", 4).range == "30 yd range", "Furious Howl R1-3 self, R4 30 yd")
  check(R("thunderstomp", 2).range == "Self (8 yd radius)", "Thunderstomp self, 8 yd radius")
  check(R("mine", 1).cd == "1.5 min", "Mine! cooldown wording 1.5 min")
  check(R("demoralizingscreech", 2).effect:find("lowers the attack power", 1, true) and not R("demoralizingscreech", 2).effect:find("melee attack power", 1, true), "Demoralizing Screech R2 says attack power")
  check(not R("dismember", 3).effect:find("targets", 1, true), "Dismember is not described as hitting several targets")
  local famSummary = {}
  for _, f in ipairs(ns.Families) do famSummary[f.key] = f.summary end
  check(not famSummary.cat:find("%d") and not famSummary.crocolisk:find("targets") and famSummary.crocolisk:find("25%%") ~= nil, "Cat summary has no rank-specific number; Crocolisk's is single-target with the 25% healing reduction: " .. famSummary.cat .. " / " .. famSummary.crocolisk)
  check(R("shadowresistance", 4).level == 50, "Shadow Resistance R4 keeps displayed level 50")
  check(R("trickstersdance", 1).level == 20 and R("lightningbreath", 1).level == 1 and R("greatstamina", 10).level == 60, "Wowhead levels applied")
end
UI.ShowDetails(ns.byKey.bite, 3)
UI.SetTab("All")

-- ---------- per-rank spell details ----------
local nd, nfocus, nwh = 0, 0, 0
for _, ab in ipairs(ns.Data.abilities) do for _, r in ipairs(ab.ranks) do
  if r.effect then nd = nd + 1 end
  if r.focus then nfocus = nfocus + 1 end
  if r.dwh then nwh = nwh + 1 end
end end
check(nd == 153, "all 153 ranks carry spell details (" .. nd .. "), " .. nfocus .. " with a Focus cost, " .. nwh .. " matched on Wowhead")
local sb5 = ns.byKey.sonicblast.ranks[5]
check(sb5.focus == 80 and sb5.cd == "1 min" and sb5.dmin == 77 and sb5.dmax == 91 and sb5.range == "Melee Range", "Sonic Blast 5: 80 Focus, 1 min, 77-91, Melee Range")
check(ns.byKey.greatstamina.ranks[4].effect == "Health increased by 100." and ns.byKey.greatstamina.ranks[4].focus == nil, "passive Great Stamina 4: effect only, no Focus")

-- ---------- sources are complete: every teacher in every (non-raid) zone is kept ----------
local ranksWithBeasts, afterCount, sameZone = 0, 0, 0
for _, ab in ipairs(ns.Data.abilities) do for _, r in ipairs(ab.ranks) do
  if r.beasts then
    ranksWithBeasts = ranksWithBeasts + 1
    local seenZ = {}
    for _, b in ipairs(r.beasts) do
      afterCount = afterCount + 1
      if seenZ[b.zone] then sameZone = sameZone + 1 end
      seenZ[b.zone] = true
    end
  end
end end
check(afterCount >= 500, "no lowest-in-zone cull: " .. afterCount .. " teacher rows over " .. ranksWithBeasts .. " ranks")
check(sameZone > 0, "ranks may list more than one teacher in the same zone (" .. sameZone .. " extras)")
local bite1 = ns.byKey.bite.ranks[1]
local fox, hasScavenger
for _, b in ipairs(bite1.beasts) do
  if b.name == "Ragged Scavenger" and b.zone == "Tirisfal Glades" then hasScavenger = b end
  if b.name == "Juvenile Vuldren" and b.zone == "Zephras Isle" then fox = b end
end
check(hasScavenger, "Bite 1 still lists Ragged Scavenger in Tirisfal Glades")
check(fox and fox.min == 1, "Bite 1 still lists Juvenile Vuldren on Zephras Isle")

-- ---------- multi-creature pick list ----------
local multi, multiRank
for _, ab in ipairs(ns.Data.abilities) do for _, r in ipairs(ab.ranks) do if not multi and r.beasts and #r.beasts >= 8 then multi, multiRank = ab, r end end end
local bl = ns.BeastsFor(multiRank)
UI.ShowDetails(multi, multiRank.r)
local src = ws.src
local shownRows = 0
for _, row in ipairs(src.rows) do if row:IsShown() then shownRows = shownRows + 1 end end
check(src.visible >= 4 and shownRows == math.min(src.visible, #bl), multi.name .. " " .. multiRank.r .. ": Sources list shows " .. shownRows .. " of " .. #bl .. " (room for " .. src.visible .. ")")
local r1 = src.rows[1]
check(r1.name:GetText() == bl[1].name and r1.family:GetText() == bl[1].family and r1.level:GetText() == ns.LevelText(bl[1]) and r1.zone:GetText() == ns.ZoneText(bl[1]), "sources table columns: Name, Family, Level, Zone (no brackets)")
check(src.headers and src.headers.name and src.headers.name.label:GetText() == "Name", "sources table has Name, Family, Level, Zone headers")
check(UI.BeastLabel({ name = "N", family = "Wolf", min = 1, max = 2, zone = "Durotar" }) == "N, [Wolf], (1-2), Durotar", "BeastLabel: Name, [Family], (levels), Zone")
-- mouse wheel scrolls the list
local seen = {}
for _ = 1, 40 do
  for _, row in ipairs(src.rows) do if row:IsShown() then seen[row.beast] = true end end
  src:GetScript("OnMouseWheel")(src, -1)
end
local cnt = 0 for _ in pairs(seen) do cnt = cnt + 1 end
check(cnt == #bl, "mouse wheel reaches ALL " .. #bl .. " kept creatures")
check(src.bar:IsShown() and #bl > src.visible, "scroll bar shows when the list overflows")
src:GetScript("OnMouseWheel")(src, 100)
check(src.rows[1].beast == bl[1], "wheel up returns to the top")
check(ws.src:GetScript("OnMouseWheel") ~= nil, "Sources wheel handler is on its own frame")
check(ws.src.heading:GetText() == "Sources (" .. #bl .. ")", "sources heading counts the creatures: " .. ws.src.heading:GetText())

-- ---------- over-level greying + pin + one subdued message ----------
local target, targetRank
for _, ab in ipairs(ns.Data.abilities) do for _, r in ipairs(ab.ranks) do for _, b in ipairs(r.beasts or {}) do
  if not target and b.map and b.min and b.min >= 40 then target, targetRank = b, { ab, r.r } end end end end
check(target ~= nil, "creature with Forever coords: " .. target.name .. " npc " .. tostring(target.npc))
UI.ShowDetails(targetRank[1], targetRank[2])
local idx
for _ = 1, 30 do
  for i, row in ipairs(ws.src.rows) do if row:IsShown() and row.beast == target then idx = i end end
  if idx then break end
  UI.ScrollSources(-1)
end
playerLevel = 20
UI.UpdateRows()
check(ws.src.rows[idx].above == true, "creature above player level is flagged")
local r, g, b = ws.src.rows[idx].text:GetTextColor()
check(r < 0.6 and g < 0.6 and b < 0.6, "over-level row is greyed")
DEFAULT_CHAT_FRAME.lines = {}; soundCalls = 0; wp = {}
ws.src.rows[idx]:GetScript("OnClick")(ws.src.rows[idx])
check(ws.src.rows[idx].sel:IsShown() and wp.set == nil and #DEFAULT_CHAT_FRAME.lines == 0, "click selects the entry and opens its skin page without pinning")
local skinPin = ns.FamUI.frame.skin.pin
skinPin:GetScript("OnClick")(skinPin)
check(wp.set and wp.set.uiMapID == target.map and math.abs(wp.set.x - target.x / 100) < 1e-9, string.format("C_Map.SetUserWaypoint(%s, %.3f, %.3f)", tostring(wp.set and wp.set.uiMapID), wp.set and wp.set.x or -1, wp.set and wp.set.y or -1))
check(wp.super == true, "C_SuperTrack.SetSuperTrackedUserWaypoint(true)")
local line = DEFAULT_CHAT_FRAME.lines[1] or ""
out("      chat: " .. line)
check(#DEFAULT_CHAT_FRAME.lines == 1 and line:find("^|cff9d9d9d%[Petbook%] ") and line:find("is above your level; you may not be able to tame it.", 1, true) and line:find(target.name .. " (level " .. ns.LevelText(target) .. ")", 1, true) and soundCalls == 0, "one grey single-line message, no sound")
playerLevel = 60; DEFAULT_CHAT_FRAME.lines = {}
ws.src.rows[idx]:GetScript("OnClick")(ws.src.rows[idx], "LeftButton")
check(#DEFAULT_CHAT_FRAME.lines == 0, "no message when the hunter is high enough")
local cm = 0
for _, ab in ipairs(ns.Data.abilities) do for _, r2 in ipairs(ab.ranks) do for _, b2 in ipairs(r2.beasts or {}) do if b2.cmap or b2.cx or b2.cy then cm = cm + 1 end end end end
check(cm == 0 and ns.opts.classicCoords == nil, "no Classic-era coordinates anywhere in the data or options")
check(select(1, ns.PinLocation(target)) == target.map and ns.PinLocation({ name = "x" }) == nil, "PinLocation returns the Wowhead pin or nothing")
check(ns.SetPin({ name = "Nowhere" }) == false, "pin refused without coords")

-- ---------- Requires Level, status colours, source click handlers ----------
do
  local function firstRank(pred)
    for _, ab in ipairs(ns.Data.abilities) do for _, rk in ipairs(ab.ranks) do
      if pred(ab, rk) then return ab, rk end
    end end
  end
  -- lowest level across ALL sources of a rank
  local ab, rk = firstRank(function(a, r) return r.beasts and #r.beasts >= 3 and not ns.IsKnown(a.key, r.r) end)
  local lo = math.huge
  for _, b in ipairs(rk.beasts) do if b.min and b.min < lo then lo = b.min end end
  check(ns.LowestSourceLevel(rk) == lo, "LowestSourceLevel = absolute minimum across all sources (" .. lo .. ")")
  check(ns.LowestSourceLevel({ beasts = {} }) == nil and ns.LowestSourceLevel(nil) == nil, "no sources, no level")
  check(ns.RequiresLevel(ab, rk.r, lo - 1) == lo, "player below the lowest source: Requires Level " .. lo)
  check(ns.RequiresLevel(ab, rk.r, lo) == nil and ns.RequiresLevel(ab, rk.r, lo + 20) == nil, "at or above it: nothing")
  -- an unlearned rank whose creatures all need a higher level shows it in the grid, in red
  local hi, hiRank
  for _, a in ipairs(ns.Data.abilities) do for _, r in ipairs(a.ranks) do
    local m = ns.LowestSourceLevel(r)
    if not hi and m and m >= 30 and not ns.IsKnown(a.key, r.r) then hi, hiRank = a, r end
  end end
  playerLevel = 12
  ns.opts.tab = "All"; ns.opts.separate = true; ns.opts.showMissing = true
  UI.SetTab("All")
  local found
  for pg = 1, 40 do
    UI.SetPage(pg)
    for _, s in ipairs(UI.rp.slots) do
      if s.entry and s.entry.ab == hi and s.entry.rank == hiRank.r then found = s end
    end
    if found then break end
  end
  check(found ~= nil and found.sub:GetText():find("Requires Level " .. ns.LowestSourceLevel(hiRank), 1, true) ~= nil, "grid slot shows the red Requires Level line: " .. tostring(found and found.sub:GetText()))
  playerLevel = 60; UI.Refresh()
  check(found.sub:GetText():find("Not learned", 1, true) or not found.sub:GetText():find("Requires Level", 1, true), "no Requires Level once the player is high enough: " .. found.sub:GetText())
  playerLevel = 12
  UI.ShowDetails(hi, hiRank.r)
  playerLevel = 60

  -- status: green learned, red unlearned, yellow unknown
  local S1 = UI.STATUS
  check(S1.learned[1] == "Learned" and S1.learned[2][2] == 1 and S1.learned[2][1] < 0.3, "Learned is green")
  check(S1.unlearned[1] == "Unlearned" and S1.unlearned[2][1] == 1 and S1.unlearned[2][2] < 0.3, "Unlearned is red")
  check(S1.unknown[1] == "Unknown" and S1.unknown[2][1] == 1 and S1.unknown[2][2] > 0.7 and S1.unknown[2][3] == 0, "Unknown is yellow")
  local sureAb, sureRank, unkAb, unkRank, knownAb, knownRank
  for _, a in ipairs(ns.Data.abilities) do for _, r in ipairs(a.ranks) do
    local known = ns.IsKnown(a.key, r.r)
    if known and not knownAb then knownAb, knownRank = a, r.r end
    if not known and ns.UnknownState(a) and not unkAb then unkAb, unkRank = a, r.r end
    if not known and not ns.UnknownState(a) and not sureAb then sureAb, sureRank = a, r.r end
  end end
  check(ns.StatusOf(knownAb, knownRank) == "learned" and ns.StatusOf(sureAb, sureRank) == "unlearned" and ns.StatusOf(unkAb, unkRank) == "unknown", "StatusOf: learned / unlearned / unknown")
  local function statusColor(a, r)
    UI.ShowDetails(a, r)
    local sr, sg, sb = ws.strip.status:GetTextColor()
    return ws.strip.status:GetText(), sr, sg, sb
  end
  local s, cr, cg = statusColor(knownAb, knownRank)
  check(s == "Learned" and cg == 1 and cr < 0.3, "summary strip status Learned in green")
  s, cr, cg = statusColor(sureAb, sureRank)
  check(s == "Not Learned" and cr == 1 and cg < 0.3, "summary strip status Not Learned in red")
  s, cr, cg = statusColor(unkAb, unkRank)
  check((s == "Learned" or s == "Not Learned") and (s ~= "Not Learned" or (cr == 1 and cg < 0.3)), "summary strip status is only Learned or Not Learned, whatever the active pet's family: " .. tostring(s))

  -- source click: opens the creature's skin page on the left
  local target
  for _, a in ipairs(ns.Data.abilities) do for _, r in ipairs(a.ranks) do for _, b in ipairs(r.beasts or {}) do
    if not target and b.map and ns.FamilyEntryFor(b.npc) then target = { a, r.r, b } end
  end end end
  UI.ShowDetails(target[1], target[2])
  local idx
  for i, row in ipairs(ws.src.rows) do if row:IsShown() and row.beast == target[3] then idx = i end end
  if not idx then UI.ScrollSources(-100); for i, row in ipairs(ws.src.rows) do if row:IsShown() and row.beast == target[3] then idx = i end end end
  check(idx ~= nil, "source entry found for the click tests")
  wp = {}
  ws.src.rows[idx]:GetScript("OnClick")(ws.src.rows[idx])
  check(wp.set == nil, "clicking a source no longer sets a pin")
  local hit = ns.FamilyEntryFor(target[3].npc)
  check(hit.creature.npc == target[3].npc and hit.skin and hit.family, "NPC index resolves to family, skin and creature")
  check(ns.FamUI.frame:IsShown() and ns.FamUI.frame.skin:IsShown(), "click opens the creature's skin page on the left page")
  local sv = ns.FamUI.frame.skin
  local sel
  for _, r in ipairs(sv.src.rows) do if r:IsShown() and r.sel:IsShown() then sel = r.c end end
  check(sel == hit.creature, "that exact source is preselected on the map")
  ns.FamUI.frame.skin.pin:GetScript("OnClick")(ns.FamUI.frame.skin.pin)
  check(ns.PinLocation(hit.creature) == nil or (wp.set and wp.set.uiMapID ~= nil), "Set Map Pin on that page pins it")
  check(ns.FamilyEntryFor(-5) == nil and ns.FamilyEntryFor(nil) == nil, "unknown NPC has no catalog entry")
  DEFAULT_CHAT_FRAME.lines = {}
  local gone = { name = "Gone", npc = -5, min = 1, max = 1, zone = "X", family = hit.family.name }
  ws.src.rows[idx].beast = gone
  local clicked = UI.ClickSource(idx)
  check(clicked == false and #DEFAULT_CHAT_FRAME.lines == 1 and ns.FamUI.frame.grid:IsShown(), "a creature missing from the catalog opens its family page with one chat line")
  ns.FamUI.Back()
  UI.ShowDetails(target[1], target[2])
  -- structure: tabs framed, footer bar, bigger grid text
  local on, off = UI.main.tabs.All, UI.main.tabs.Active
  UI.SetTab("All")
  check(on.selected == true and off.selected == false and #on.box.edges == 4, "tabs are framed boxes with a selected state")
  check(UI.rp.footRule and #UI.rp.footRule.edges == 4, "footer separator bar exists")
end

-- ---------- stat calculations with known inputs ----------
check(string.format("%.2f", S.ArmorReduction(1000, 60)) == "15.38", "armor 1000 vs lvl 60 = " .. string.format("%.2f", S.ArmorReduction(1000, 60)) .. "%")
check(S.ArmorReduction(1e9, 60) == 75, "armor reduction capped at 75%")
local d0, d1 = S.DPS(50, 70, 2, 5)
check(d0 == 30 and math.abs(d1 - 31.5) < 1e-9, "DPS (50-70 @2.0s, 5% crit) = " .. d0 .. " / " .. d1)
check(string.format("%.1f", S.EffectiveHealth(1500, S.ArmorReduction(1000, 60))) == "1772.7", "effective health 1500 @15.38% = " .. string.format("%.1f", S.EffectiveHealth(1500, S.ArmorReduction(1000, 60))))
check(S.MaxTP(60, 6) == 300 and S.MaxTP(60, 5) == 240, "max TP = level x (loyalty-1): 300 / 240")
check(S.HealthFromOwnerStamina(30) == 60 and S.PET_HP_PER_OWNER_STAMINA == 2, "pet inherits 2 HP per point of the hunter's Stamina (not the player 15)")
check(S.LoyaltyLevel("Best Friend") == 6 and S.LoyaltyLevel("Rebellious") == 1, "loyalty name -> level")
function GetUnitSpeed() return 0, 10.43, 10.43, 10.43 end
local pet = S.Read()
check(pet.name == "Batty" and pet.healthMax == 1500 and pet.dodge == 7 and pet.crit == 5 and pet.ap == 220 and pet.hit == 4 and pet.res[5] == 120, "S.Read gathers pet stats from the (mocked) API")
-- native pet sheet: sections, stats and order, formatting, green when buffed, hidden at 0
local sheet, ns2 = S.Sheet(pet, {})
local order = {}
for i = 1, ns2 do order[#order + 1] = sheet[i].header and ("[" .. sheet[i].header .. "]") or sheet[i].label end
check(table.concat(order, ",") == "[General],Health,Movement Speed,[Combat],Armor,Damage,Attack Speed,Attack Power,Hit Chance,Critical Strike,Dodge Chance,[Resistances],Arcane,Fire,Frost,Nature,Shadow", "sheet = native pet sheet order: " .. table.concat(order, ","))
local val = {}
for i = 1, ns2 do if sheet[i].label then val[sheet[i].label] = sheet[i].value end end
check(val["Health"] == "1,500" and val["Movement Speed"] == "149%", "health uses thousands separators, movement speed is the run speed: " .. val["Health"] .. " / " .. val["Movement Speed"])
check(val["Armor"] == "|cff19ff191,000|r" and val["Attack Power"] == "|cff19ff19220|r" and val["Shadow"] == "|cff19ff19120|r", "armor, attack power and a buffed resistance are green")
check(val["Attack Speed"] == "2.00", "Attack Speed row reads UnitAttackSpeed(\"pet\") as 2.00: " .. tostring(val["Attack Speed"]))
check(val["Arcane"] == "0" and val["Damage"] == "50-70" and val["Hit Chance"] == "4.0%" and val["Critical Strike"] == "5.0%" and val["Dodge Chance"] == "7.0%", "plain values, 50-70 damage, one-decimal percentages")
check(sheet[2].odd == true and sheet[3].odd == false and sheet[5].odd == true, "alternate row shading starts on the first stat of each section")
local p0 = S.SnapStats(pet, {}, true); p0 = S.FromSnap({ s = p0, n = "x", f = "Bat", l = 60 }); p0.ap, p0.hit, p0.dodge = 0, 0, 0
local sh0, n0 = S.Sheet(p0, {})
local has0 = {}; for i = 1, n0 do has0[sh0[i].label or sh0[i].header] = true end
check(not has0["Attack Power"] and not has0["Hit Chance"] and has0["Dodge Chance"] and has0["Armor"], "dodge is always listed (GetPetDodgeChance); attack power and hit hide at exactly 0")
-- native-style tooltips
local tip = S.Tip(pet, "res3")
local p94 = { level = 60, res = { [3] = 94 } }
local t94 = S.Tip(p94, "res3")
check(t94.title == "Nature 94" and t94.lines[1][1]:find("level 60 enemy: 23%%") and t94.lines[1][1]:find("nature%-based"), "Nature 94 tooltip matches the native text: " .. t94.title .. " / 23%")
ExpectedSpellResistance = function() return 0.5 end
check(S.Tip(p94, "res3").lines[1][1]:find("50%%") ~= nil, "uses the client's ExpectedSpellResistance when it exists")
ExpectedSpellResistance = nil
check(t94 and #t94.lines == 1 and tip and #tip.lines == 1, "resistance tooltip is the native text only, with no added note (" .. tostring(t94 and #t94.lines) .. " line)")
check(S.ResistChance == nil and S.ResistK == nil, "the community resistance fit is removed")
do
  local saved = _G.PaperDollFrame_SetResistanceTooltips
  local calls = 0
  _G.PaperDollFrame_SetResistanceTooltips = function(frame, name, r, unit, dc)
    calls = calls + 1
    frame.tooltip = "|cffffffff" .. name .. " " .. r .. "|r"
    frame.tooltip2 = "native subtext " .. unit .. " " .. dc
  end
  local nt = S.Tip(p94, "res3")
  _G.PaperDollFrame_SetResistanceTooltips = saved
  check(calls == 1 and nt.title == "|cffffffffNature 94|r" and #nt.lines == 1 and nt.lines[1][1] == "native subtext pet 3",
    "resistance tooltip comes from Blizzard's PaperDollFrame_SetResistanceTooltips when the client has it")
end
check(S.Tip(pet, "armor").title == "Armor 1,000" and S.Tip(pet, "dodge").title == "Dodge Chance 7.0%" and S.Tip(pet, "crit").title == "Critical Strike 5.0%" and S.Tip(pet, "move").title == "Movement Speed 149%", "native-style tooltip titles")
do
  -- leftover '%%' from a format string must never reach the tooltip
  _G.STAT_PET_HIT_TOOLTIP = "8.00%% Melee\n17.00%% Spells\n5.00%% Melee\n4.00%% Spells"
  local tip = S.Tip(pet, "hit")
  local bad = 0
  for _, id in ipairs({ "health", "move", "armor", "speed", "damage", "ap", "hit", "crit", "dodge", "res6", "res2", "res4", "res3", "res5" }) do
    local t = S.Tip(pet, id)
    if t then
      if t.title and tostring(t.title):find("%%", 1, true) then bad = bad + 1 end
      for _, line in ipairs(t.lines or {}) do
        if type(line[1]) == "string" and line[1]:find("%%", 1, true) then bad = bad + 1 end
      end
    end
  end
  check(bad == 0 and tip.lines[1] and not tip.lines[1][1]:find("%%", 1, true) and tip.lines[1][1]:find("8.00%% Melee", 1, true) == nil, "no stat tooltip line contains a literal %%")
  _G.STAT_PET_HIT_TOOLTIP = nil
end

local dt = S.Tip(pet, "damage")
check(dt.lines[1].double and dt.lines[1][2] == "2.00" and dt.lines[2][2] == "50 - 70" and dt.lines[3][2]:find("30.0"), "damage tooltip: speed, damage range, estimated DPS")
check(S.Tip(pet, "health").lines[#S.Tip(pet, "health").lines][1]:find("effective health"), "health tooltip carries the derived estimates, labelled")
check(S.Tip(pet, "nonsense") == nil, "unknown row id has no tooltip")
out("      sheet rows: " .. ns2)
ns.ScanPetSpells()
local LP = ns.LeftPage
LP.Update()
check(LP.page.xp.text:GetText() == "500 / 2,000", "left page XP bar: " .. LP.page.xp.text:GetText())
check(LP.page.tp.text:GetText() == "120 / 300", "left page TP remaining / max: " .. LP.page.tp.text:GetText())
check(LP.page.loy.text:GetText() == "6 / 6", "left page loyalty bar: " .. LP.page.loy.text:GetText())
check(LP.page.sub:GetText():find("Level 60") and LP.page.sub:GetText():find("Bat") and LP.page.sub:GetText():find("Best Friend"), "left page identity: " .. LP.page.sub:GetText())
check(LP.page.famIcon and LP.page.famIcon:IsShown() and LP.page.famIcon:GetTexture() ~= nil, "left page shows the pet family icon beside the name")

do -- layout: every block inside the page, nothing overlapping, proportions fixed by fractions
  local page = LP.page
  local sz = LP.size
  local sheetH, sheetW = page.sheet._h, page.sheet._w
  local bottom, shown, headers = 0, 0, 0
  for _, r in ipairs(page.rows) do
    if r:IsShown() then
      shown = shown + 1
      bottom = math.max(bottom, -r._pt[5] + r:GetHeight())
      if r.title:GetText() ~= "" then headers = headers + 1 end
    end
  end
  check(shown == 17 and headers == 3, "stat sheet: 3 section headers + 14 stats (" .. shown .. " rows, " .. headers .. " headers)")
  check(bottom <= sheetH, "stat rows end at " .. bottom .. ", inside the framed sheet (" .. sheetH .. " high)")
  local top = -page.sheet._pt[5]
  local free = sz.bodyBottom - (top + sheetH)
  check(free >= sz.h * 0.08, "free space under the stat sheet for future use: " .. math.floor(free) .. " px (" .. string.format("%.0f%%", 100 * free / sz.h) .. " of the page)")
  local st, mb = page.strip, page.modelBox
  check(st._w == mb._w and st._pt[2] == mb._pt[2] and st._pt[4] == mb._pt[4] and page.xp._w == mb._w and page.loy._w == mb._w and page.tp._w == mb._w and page.xp._pt[4] == mb._pt[4],
    "Trained block, model and the three bars share one x and one width (" .. mb._w .. ")")
  local tpBottom = -page.tp._pt[5] + page.tp._h
  local stripTop = sz.bodyBottom - st._h
  check(stripTop >= tpBottom, "Trained block sits under the Training Points bar (" .. stripTop .. " >= " .. tpBottom .. ") and ends at the body bottom")
  check(st.title:GetText() == "Trained", "Trained block has its own small header")
  local hdrFramed = 0
  for _, r in ipairs(page.rows) do if r:IsShown() and r.title:GetText() ~= "" and r.hdr:IsShown() and #r.hdr.edges == 4 then hdrFramed = hdrFramed + 1 end end
  check(hdrFramed == 3 and #page.sheet.outline == 4 and #page.sheet.edges == 4, "stat sheet: slim border plus dark outline, all 3 section headers framed")
  check(page.modelBox._h > sheetH * 0.4 and page.modelBox._w + sheetW <= sz.w, "model column left of the sheet, together within the page width (" .. page.modelBox._w .. " + " .. sheetW .. " <= " .. sz.w .. ")")
  check(page.sheet.fill ~= nil and page.strip.fill ~= nil and #page.sheet.edges == 4 and #page.strip.edges == 4, "stat sheet and trained-build strip use the same shaded, bordered inset")
end
check(LP.trained == 1 and ns.petNow.sonicblast == 1, "trained-build strip shows the pet's spellbook (" .. LP.trained .. " icon)")

-- ---------- scalable layout: book size from the screen, fractions of the book ----------
do
  local function layoutAt(sw, sh)
    UIParent:SetSize(sw, sh); UI.Layout()
    return UI.size.w, UI.size.h
  end
  local resolutions = { { 1280, 720 }, { 1920, 1080 }, { 2560, 1440 }, { 3840, 2160 } }
  for _, r in ipairs(resolutions) do
    local w, h = layoutAt(r[1], r[2])
    local rows = UI.rp.slots
    local rowStep = (rows[3]._pt[5] - rows[1]._pt[5])      -- one grid row (negative y)
    check(math.abs(w / h - 1154 / 718) < 0.01 and w <= r[1] * 0.94 and h <= r[2] * 0.92 and w <= 1154, string.format("%dx%d: book %dx%d keeps the Spellbook ratio, never larger than its 1154x718 footprint, fits the screen", r[1], r[2], w, h))
    check(rowStep < 0 and UI.main._w == w and UI.main._h == h, string.format("%dx%d: main frame sized to the book", r[1], r[2]))
  end
  local w4, h4 = layoutAt(3840, 2160)
  local sz = LP.size
  check(w4 == 1154 and h4 == 718 and sz.h > 600, "4K: native footprint 1154x718, left page " .. math.floor(sz.w) .. "x" .. math.floor(sz.h))
  local gridRows = {}
  for i, s in ipairs(UI.rp.slots) do gridRows[math.floor((i - 1) / 2)] = -s._pt[5] end
  local step = gridRows[1] - gridRows[0]
  local okStep = true
  for r = 1, 4 do if math.abs((gridRows[r] - gridRows[r - 1]) - step) > 0.001 then okStep = false end end
  check(okStep and step > 0, "ability grid rows sized from the page, equal steps of " .. string.format("%.1f", step))
  local slot1 = UI.rp.slots[1]
  check(slot1.icon._w == math.floor(step * 0.78) - 4, "slot icon is just under 78% of the row step (" .. tostring(slot1.icon._w) .. ")")
  layoutAt(1920, 1080)
  local small = UI.size.h
  layoutAt(3840, 2160)
  check(UI.size.h >= small, "bigger screen never shrinks the book")
  layoutAt(1920, 1080)
end

-- ---------- trained-build strip: two rows, highest rank first, then alphabetical ----------
do
  local map = {}
  for _, ab in ipairs(ns.Data.abilities) do map[ab.key] = (#ab.ranks > 1) and math.min(#ab.ranks, 3) or 1 end
  local t = ns.BuildTrained(map, {})
  local function sorted(list)
    for i = 2, #list do
      local a2, b2 = list[i - 1], list[i]
      if a2.rank < b2.rank then return false end
      if a2.rank == b2.rank and a2.ab.name:lower() > b2.ab.name:lower() then return false end
    end
    return true
  end
  check(#t.abilities + #t.passives == 31, "strip lists every trained ability once: " .. #t.abilities .. " abilities + " .. #t.passives .. " passives")
  local mixed = false
  for _, e in ipairs(t.abilities) do if e.ab.kind == "Passive" then mixed = true end end
  for _, e in ipairs(t.passives) do if e.ab.kind ~= "Passive" then mixed = true end end
  check(not mixed, "Abilities row holds only abilities, Passives row only passives")
  check(sorted(t.abilities) and sorted(t.passives), "both rows: highest rank first, then A-Z within a rank")
  local fixed = ns.BuildTrained({ bite = 2, claw = 5, dash = 1, cower = 5, growl = 2, dive = 1 }, {})
  local names = {}
  for _, e in ipairs(fixed.abilities) do names[#names + 1] = e.ab.name .. e.rank end
  check(table.concat(names, ",") == "Claw5,Cower5,Bite2,Growl2,Dash1,Dive1", "fixed example: " .. table.concat(names, ","))
  -- what the page draws
  ns.petNow = { bite = 2, claw = 5, dash = 1, cower = 5, growl = 2, greatstamina = 4, naturalarmor = 4 }
  LP.Update()
  local row1, row2 = LP.page.strip.rows[1], LP.page.strip.rows[2]
  local first = row1.icons[1]
  check(first.ab == ns.byKey.claw and first.r == 5 and row1.icons[2].ab == ns.byKey.cower and row1.icons[3].ab == ns.byKey.bite, "Abilities row draws Claw 5, Cower 5, Bite 2 left to right")
  check(row2.icons[1].ab and row2.icons[1].ab.kind == "Passive" and row2.label:GetText() == "Passives" and row1.label:GetText() == "Abilities", "labelled rows: Abilities, then Passives")
  check(row1.icons[1]._pt[2] == LP.page.strip and row2.icons[1]._pt[2] == LP.page.strip and row1.icons[1]._pt[4] == row2.icons[1]._pt[4], "both rows start at the same x on the strip's grid")
  ns.petNow = { sonicblast = 1 }
  LP.Update()
end

-- ---------- happiness icon ----------
do
  local t = newRegion()
  local atlas
  t.SetAtlas = function(_, a) atlas = a end
  local want = { [1] = "UI-PetMad", [2] = "UI-PetNeutral", [3] = "UI-PetHappiness" }
  C_Texture.GetAtlasInfo = function(a) if a:find("^spellbook") or a:find("^UI%-Pet") then return { width = 1 } end end
  for lvl = 1, 3 do
    atlas = nil
    check(LP.SetHappiness(t, lvl) and atlas == want[lvl], "happiness " .. lvl .. " maps to atlas " .. want[lvl])
  end
  -- fallback (client without the atlases): Classic texture holds Happy, Content, Unhappy left to right
  C_Texture.GetAtlasInfo = function(a) if a:find("^spellbook") then return { width = 1 } end end
  local coords
  t.SetTexCoord = function(_, a, b, c, d) coords = { a, b, c, d } end
  LP.SetHappiness(t, 3); check(coords[1] == 0 and coords[2] == 0.1875, "fallback: Happy is the left-most cell of UI-PetHappiness")
  LP.SetHappiness(t, 1); check(coords[1] == 0.375 and coords[2] == 0.5625, "fallback: Unhappy is the third cell")
  LP.SetHappiness(t, 2); check(coords[1] == 0.1875 and coords[2] == 0.375, "fallback: Content is the second cell")
  C_Texture.GetAtlasInfo = function(a) if a:find("^spellbook") then return { width = 1 } end end
  check(not LP.SetHappiness(t, 0) and not LP.SetHappiness(t, nil), "no icon for an unknown happiness value")
end

-- ---------- no trainer integration ----------
do
  local registered = {}
  for e in pairs(events) do registered[#registered + 1] = e end
  table.sort(registered)
  local trainerEvents = {}
  for _, e in ipairs(registered) do if e:find("^TRAINER_") then trainerEvents[#trainerEvents + 1] = e end end
  check(#trainerEvents == 0, "no TRAINER_ events are registered: " .. table.concat(registered, ", "))
  check(ns.Trainer == nil and toc:find("Trainer.lua", 1, true) == nil, "Trainer.lua is gone (file and toc)")
  UI.main:Hide()
  fire("TRAINER_SHOW"); fire("TRAINER_UPDATE")
  check(not UI.main:IsShown(), "a trainer window opening does not open Petbook")
  local files = {}
  for line in toc:gmatch("[^\n]+") do if line:match("%.lua$") then files[#files + 1] = line end end
  local hits = {}
  for _, f in ipairs(files) do
    local src = io.open(ADDON_DIR .. f):read("*a")
    for _, pat in ipairs({ "BuyTrainerService", "GetTrainer", "TrainerType", "TRAINER_", "CloseTrainer", "SelectTrainerService" }) do
      if src:find(pat, 1, true) then hits[#hits + 1] = f .. ":" .. pat end
    end
  end
  check(#hits == 0, "no trainer API in the addon code: " .. table.concat(hits, ", "))
end

-- ---------- zone consistency (teachers and skins) ----------
do
  -- places that are instanced: the dungeons in the data plus the Excavation Site: Wetlands dungeon (Wowhead Forever zone 16732)
  local INSTANCED = { ["Alcaz Prison"] = true, ["Blackfathom Deeps"] = true, ["Blackrock Depths"] = true, ["Blackrock Spire"] = true,
    ["Excavation Site: Wetlands"] = true, ["Krol'dok Stronghold"] = true, ["Maraudon"] = true, ["Razorfen Kraul"] = true,
    ["Ruins of Lordaeron"] = true, ["Scarlet Monastery"] = true, ["Shadowfang Keep"] = true, ["The Drowned City"] = true,
    ["The Temple of Atal'Hakkar"] = true, ["Uldaman"] = true, ["Wailing Caverns"] = true }
  local function instanced(z)
    if INSTANCED[z] then return true end
    local tail = z:match(",%s*(.+)$")
    return tail ~= nil and INSTANCED[tail] == true
  end
  local rows, badD, badFmt, badInst, badFlag = 0, {}, {}, {}, {}
  local function audit(b, where)
    rows = rows + 1
    local z = b.zone or ""
    if z:find("(D)", 1, true) or ns.ZoneText(b):find("(D)", 1, true) then badD[#badD + 1] = where .. ": " .. z end
    if z:find("(Dungeon)", 1, true) or z:find("(Excavation Site)", 1, true) or z:find("(Battleground)", 1, true) or z:find("(Raid)", 1, true)
      or z:find(" - ", 1, true) then badFmt[#badFmt + 1] = where .. ": " .. z end
    if instanced(z) and ns.CoordText(b) ~= "(Dungeon)" then badInst[#badInst + 1] = where .. ": " .. z end
    if b.dungeon and not instanced(z) then badFlag[#badFlag + 1] = where .. ": " .. z end
  end
  for _, a in ipairs(ns.Data.abilities) do for _, rk in ipairs(a.ranks) do for _, b in ipairs(rk.beasts or {}) do audit(b, "teacher " .. tostring(b.name)) end end end
  for _, f in ipairs(ns.Families) do for _, m in ipairs(f.models) do for _, sk in ipairs(m.skins) do for _, c in ipairs(sk.creatures) do audit(c, "skin " .. tostring(c.name)) end end end end
  check(rows > 0 and #badD == 0, "no zone contains '(D)' (" .. #badD .. "): " .. table.concat(badD, "; "))
  check(#badFmt == 0, "zone names are uniform: no '(Dungeon)' / '(Excavation Site)' / '(Battleground)' labels or ' - ' forms (" .. #badFmt .. "): " .. table.concat(badFmt, "; "))
  check(#badInst == 0, "every instanced source shows '(Dungeon)' in Coordinates (" .. #badInst .. "): " .. table.concat(badInst, "; "))
  check(#badFlag == 0, "no outdoor source is flagged as a dungeon (" .. #badFlag .. "): " .. table.concat(badFlag, "; "))
  local exc = {}
  for _, f in ipairs(ns.Families) do for _, m in ipairs(f.models) do for _, sk in ipairs(m.skins) do for _, c in ipairs(sk.creatures) do
    if c.npc == 260796 or c.npc == 260798 or c.npc == 260797 then exc[c.npc] = ns.ZoneText(c) .. " / " .. ns.CoordText(c) end
  end end end end
  check(exc[260796] == "Excavation Site: Wetlands / (Dungeon)" and exc[260798] == exc[260796] and exc[260797] == exc[260796],
    "Marsh, Young and Elder Crocolisk read alike: " .. tostring(exc[260796]) .. " | " .. tostring(exc[260798]) .. " | " .. tostring(exc[260797]))
end

-- ---------- source labels: canonical zone text, no "(D)" ----------
check(ns.ZoneText({ zone = "Alterac Valley" }) == "Alterac Valley" and ns.ZoneText({ zone = "Excavation Site: Wetlands", dungeon = true }) == "Excavation Site: Wetlands"
  and ns.ZoneText({ zone = "Blackfathom Deeps", dungeon = true }) == "Blackfathom Deeps" and ns.ZoneText({ zone = "Elwynn Forest" }) == "Elwynn Forest",
  "zone text is the stored canonical name, with no '(D)' or '<Type> - <Name>' rewriting")

-- ---------- title bar (native PortraitFrameTemplate) ----------
do
  local m = UI.main
  check(m._tmpl == "PortraitFrameTemplate" and m:GetTitleText() == "Petbook", "window is a PortraitFrameTemplate titled Petbook")
  check(m:GetPortraitAsset() == 1506460, "portrait is the official paper-bundle book icon: " .. tostring(m:GetPortraitAsset()))
  m:Show(); m.CloseButton:GetScript("OnClick")(m.CloseButton)
  check(not m:IsShown(), "the template's red close button hides Petbook")
  local info = { file = "tex", leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0.2, bottomTexCoord = 0.8 }
  local old = C_Texture.GetAtlasInfo; C_Texture.GetAtlasInfo = function() return info end
  local t, coords = newRegion(), nil
  t.SetTexCoord = function(_, a, b, c, d) coords = { a, b, c, d } end
  check(ns.W.CropAtlas(t, "x", 0.1) and math.abs(coords[3] - 0.26) < 1e-9 and coords[4] == 0.8, "page art crops the dark band off the top of the atlas (top coord 0.26)")
  C_Texture.GetAtlasInfo = old
end

-- ---------- other default panels close Petbook ----------
do
  UI.main:Show()
  check(next(panelCallbacks) ~= nil, "while open, Petbook listens to the panel manager's ShowUIPanel event")
  showPanel(newRegion())
  check(not UI.main:IsShown() and next(panelCallbacks) == nil, "opening another panel (character, map, spellbook) closes Petbook and stops listening")
  showPanel(newRegion()); check(not UI.main:IsShown(), "panels opening while Petbook is closed do nothing")
  UI.main:Show()
  local trainer = newRegion(); trainer.GetName = function() return "ClassTrainerFrame" end
  showPanel(trainer)
  check(UI.main:IsShown(), "the Beast Training window (ClassTrainerFrame) leaves Petbook open")
  showPanel(newRegion())
  check(not UI.main:IsShown(), "another panel still closes Petbook afterwards")
  check(UIPanelWindows == nil, "no UIPanelWindows entry")
end

-- ---------- Escape (UISpecialFrames) ----------
do
  local n = 0
  for _, name in ipairs(UISpecialFrames) do if name == "PetbookFrame" then n = n + 1 end end
  check(n == 1 and #UISpecialFrames == 1, "PetbookFrame is in UISpecialFrames exactly once (created once, " .. #UISpecialFrames .. " entry)")
  local function escape() for _, name in ipairs(UISpecialFrames) do local f = _G[name]; if f and f:IsShown() then f:Hide(); return true end end return false end
  UI.main:Show(); closeCalls = 0
  check(escape() and not UI.main:IsShown() and closeCalls == 0, "Escape closes Petbook")
  check(not escape(), "a second Escape finds nothing of ours to close")
end

-- ---------- click-drag rotation ----------
do
  local cursor = 100
  function GetCursorPosition() return cursor, 0 end
  local function drag(m, dx)
    cursor = 100
    m:GetScript("OnMouseDown")(m, "LeftButton")
    local upd = m:GetScript("OnUpdate")
    cursor = 100 + dx; upd(m, 0.016)
    local moved = m.facing
    m:GetScript("OnMouseUp")(m, "LeftButton")
    return moved, m:GetScript("OnUpdate")
  end
  local m = LP.page.model
  local f0 = m.facing
  local moved, after = drag(m, 100)
  check(math.abs(moved - (f0 + 1.0)) < 1e-9 and after == nil, "pet model: dragging 100 px rotates 1.0 rad (native 0.010 rad/px); OnUpdate is removed on release")
  m:GetScript("OnMouseDown")(m, "RightButton"); check(m:GetScript("OnUpdate") == nil, "right button does not rotate")
  m.facing = 1.5; LP.Update(); check(m.facing == 1.5, "a refresh of the same pet keeps the rotation you set")
  m:GetScript("OnMouseDown")(m, "LeftButton"); check(m:GetScript("OnUpdate") ~= nil, "drag in progress"); m:Hide()
  check(m:GetScript("OnUpdate") == nil and m.shownKey == nil, "hiding the model ends a drag and forgets the loaded pet (cleared)")
  m:Show(); LP.Update(); check(m.facing == 0, "re-shown model starts facing front")
  local sm = ns.FamUI.frame.skin.model
  local mv = drag(sm, -50)
  check(math.abs(mv - (2 * math.pi - 0.5)) < 1e-9, "skin catalog model rotates the same way (wraps below 0)")
  check(m:GetScript("OnMouseDown") and not m:GetScript("OnKeyDown") and rawget(m, "_kb") == nil, "rotation is mouse only")
end

-- ---------- model lifecycle ----------
do
  local fpanel = ns.FamUI.frame
  local count, unloading = 0, 0
  for _, c in ipairs(fpanel.grid.cells) do count = count + 1; if c.model:GetScript("OnHide") then unloading = unloading + 1 end end
  check(count == 12 and unloading == 12 and fpanel.skin.model:GetScript("OnHide") ~= nil and ns.LeftPage.page.model:GetScript("OnHide") ~= nil, "every model (12 grid cells, skin view, pet model) empties itself when hidden")
end

-- ---------- no keyboard handling ----------
UI.main:Show()
check(UI.main:GetScript("OnKeyDown") == nil and rawget(UI.main, "_kb") == nil and rawget(UI.main, "_propagate") == nil, "book registers no keyboard handling")

-- ---------- slash fallback + SavedVariables ----------
UI.main:Hide()
SlashCmdList.PETBOOK("")
check(UI.main:IsShown(), "/petbook still opens the book (debug fallback)")
SlashCmdList.PETBOOK("native"); check(printed[#printed]:find("/petbook - open or close", 1, true) ~= nil and ns.opts.replaceBlizzard == nil, "/petbook native no longer exists; the help line is shown")
check(PetbookDB.o.separate ~= nil and PetbookDB.o.showMissing ~= nil and PetbookDB.o.tab ~= nil, "toggles saved in PetbookDB.o")
UI.main:GetScript("OnDragStop")(UI.main)
check(type(PetbookDB.pos) == "table", "window position saved")
check(PetbookCharDB.known.bite[4] ~= nil, "known ranks saved per character")

-- ---------- minimap button ----------
do
  check(ns.ICON == 1506460, "shared icon is FileDataID 1506460")
  check(UI.main:GetPortraitAsset() == 1506460, "the book's title bar uses the paper-bundle book icon")
  local mini = _G.PetbookMinimapButton
  check(mini ~= nil and mini:IsShown() and PetbookDB.minimapHide == false, "minimap button is created and shown")
  check(PetbookDB.minimapAngle == 220, "default angle is 220 (lower-left of the minimap)")
  local tip
  mini:GetScript("OnEnter")(mini)
  -- GameTooltip:AddLine is a mock no-op; check the script exists and leave hides it
  local ipt = rawget(mini.icon, "_pt")
  check(rawget(mini, "_w") == 32 and ipt and ipt[1] == "TOPLEFT" and ipt[2] == 7 and ipt[3] == -6, "button 32x32 with the icon at TOPLEFT (7,-6) like Blizzard's tracking buttons")
  check(mini:GetScript("OnEnter") ~= nil and mini:GetScript("OnLeave") ~= nil, "tooltip on mouseover: Petbook, click to open or close")
  mini:GetScript("OnLeave")(mini)
  UI.main:Hide()
  mini:GetScript("OnClick")(mini, "LeftButton")
  check(UI.main:IsShown(), "left-click opens Petbook")
  mini:GetScript("OnClick")(mini, "LeftButton")
  check(not UI.main:IsShown(), "left-click again closes it")
  -- drag to due east of the minimap centre (angle 0). Rebind: earlier model-drag tests replace GetCursorPosition.
  function GetCursorPosition() return cursorX, cursorY end
  cursorX, cursorY = 1080, 500
  mini:GetScript("OnDragStart")(mini)
  check(mini:GetScript("OnUpdate") ~= nil, "drag runs OnUpdate only while the button is held")
  mini:GetScript("OnUpdate")(mini)
  mini:GetScript("OnDragStop")(mini)
  check(mini:GetScript("OnUpdate") == nil, "OnUpdate is removed on release")
  check(math.abs(PetbookDB.minimapAngle) < 0.5, "drag saves the angle in PetbookDB: " .. tostring(PetbookDB.minimapAngle))
  local pt = rawget(mini, "_pt")
  check(pt and pt[1] == "CENTER" and pt[2] == Minimap and math.abs((pt[4] or 0) - 75) < 0.5 and math.abs(pt[5] or 0) < 0.5, "button sits on the east edge after the drag")
  SlashCmdList.PETBOOK("minimap")
  check(not mini:IsShown() and PetbookDB.minimapHide == true, "/petbook minimap hides the button")
  check(printed[#printed]:find("Minimap button hidden", 1, true) ~= nil, "hiding prints a short confirmation")
  SlashCmdList.PETBOOK("minimap")
  check(mini:IsShown() and PetbookDB.minimapHide == false, "/petbook minimap shows it again")
end

-- ---------- Build Planner ----------
do
  local P, Calc = ns.Plan, ns.Calc
  local pet = { name = "Batty", family = "Bat", level = 60 }
  ns.petNow = {}
  ns.cdb.plans = {}
  local bite = ns.byKey.bite
  local passive
  for _, ab in ipairs(ns.Data.abilities) do if not passive and ab.kind == "Passive" and #ab.ranks >= 3 and ns.CanLearn(ab, "Bat") and not ab.innate then passive = ab end end
  for r = 1, #bite.ranks do ns.MarkKnown("bite", r, "manual") end
  for r = 1, #passive.ranks do ns.MarkKnown(passive.key, r, "manual") end
  local function tp(ab, r) return ns.RankData(ab, r).tp end

  -- saved format
  check(P.Encode({ bite = 5, [passive.key] = 3 }) == (bite.key < passive.key and ("bite:5," .. passive.key .. ":3") or (passive.key .. ":3,bite:5")), "plan saves compactly as key:rank pairs")
  local dec = P.Decode("bite:5,nonsense:2,bite:99,junk")
  local ndec = 0; for _ in pairs(dec) do ndec = ndec + 1 end
  check(dec.bite == 5 and ndec == 1, "decoding drops unknown abilities, impossible ranks and junk")

  -- TP rules
  ns.petNow = { bite = 2 }
  local st, need = P.RankState(bite, 3, { level = 10, family = "Bat", name = "x" })
  check(st == "level" and need == ns.RankData(bite, 3).level, "pet level requirement enforced (needs " .. tostring(need) .. ")")
  check(P.RankState(bite, 3, pet) == "ok", "a known rank at a high enough level is selectable")
  local famAb
  for _, ab in ipairs(ns.Data.abilities) do if not famAb and not ab.innate and not ns.CanLearn(ab, "Bat") then famAb = ab end end
  check(famAb and P.RankState(famAb, 1, pet) == "family", "an ability the family cannot learn is blocked")

  -- the known list: every learned rank, A-Z, one entry per rank
  local known = P.KnownRanks({})
  local sorted, nBite, nPas, notKnown = true, 0, 0, false
  for i, e in ipairs(known) do
    if i > 1 and known[i - 1].ab.name:lower() > e.ab.name:lower() then sorted = false end
    if e.ab == bite then nBite = nBite + 1 end
    if e.ab == passive then nPas = nPas + 1 end
    if not ns.IsKnown(e.ab.key, e.rank) or e.ab.innate then notKnown = true end
  end
  check(sorted and nBite == #bite.ranks and nPas == #passive.ranks and not notKnown, "known list is A-Z, one row per learned rank, no unlearned or innate entries")

  -- the build starts as the pet's trained set until the first edit
  ns.cdb.plans = {}
  ns.petNow = { bite = 2 }
  check(P.Get().bite == 2 and ns.cdb.plans["Batty|Bat"] == nil, "nothing saved: the build mirrors the trained ranks and is not stored yet")
  check(P.Toggle(bite, 5) and P.Get().bite == 5 and ns.cdb.plans["Batty|Bat"] == "bite:5", "pick Bite 5: it replaces Bite 2 and is saved for the pet")
  ns.petNow = { bite = 3 }
  check(P.Get().bite == 5, "once saved, the build no longer follows the trained set")

  -- row costs against the build, live
  local plan = P.Get()
  local c, rel = P.RowCost(bite, 7, plan)
  check(rel and c == tp(bite, 7) - tp(bite, 5), "Bite 7 shows its difference to the planned Bite 5: " .. c)
  c, rel = P.RowCost(bite, 3, plan)
  check(rel and c == tp(bite, 3) - tp(bite, 5) and c < 0, "a lower rank shows a refund")
  c, rel = P.RowCost(passive, 2, plan)
  check(not rel and c == tp(passive, 2), "an ability not in the build shows its full cost")
  check(P.Toggle(bite, 7) and P.Get().bite == 7 and ns.cdb.plans["Batty|Bat"] == "bite:7", "picking another rank trades the old one out")

  -- totals: blank slate
  P.Clear()
  check(ns.cdb.plans["Batty|Bat"] == "" and next((P.Get())) == nil, "Clear empties the build and the empty build is what is saved")
  check(P.Toggle(bite, 5) and P.Toggle(passive, 3), "pick two ranks")
  local tot = P.Totals()
  local want = tp(bite, 5) + tp(passive, 3)
  check(tot.total == 300 and tot.cost == want and tot.remaining == 300 - want and tot.count == 2 and not tot.over, string.format("totals: blank-slate total %d, cost %d, remaining %d", tot.total, tot.cost, tot.remaining))
  check(P.Toggle(bite, 5) and P.Get().bite == nil, "picking the same rank again removes it")
  check(P.Remove(passive) and next((P.Get())) == nil and P.Remove(passive) == false, "removing an icon takes it out of the build")
  check(P.Toggle(famAb, 1) == false and P.Toggle(ns.byKey.bite, 99) == false, "blocked ranks are refused")
  P.Toggle(bite, 5); P.Toggle(passive, 3)
  ns.petNow = { bite = 3 }

  -- the window
  check(Calc.frame == nil, "planner not built until first opened")
  check(Calc.Open() and Calc.frame:IsShown() and UI.main:IsShown(), "Open builds the window (and the book)")
  local n = 0; for _, name in ipairs(UISpecialFrames) do if name == "PetbookBuildFrame" then n = n + 1 end end
  check(n == 1, "Escape closes the planner (UISpecialFrames, once)")
  local f = Calc.frame
  check(f.total:GetText() == "300" and f.cost:GetText() == tostring(want) and f.left:GetText() == tostring(300 - want), "bar shows the pet's total TP, the build's cost and what is left")
  local gr, gg = f.left:GetTextColor(); check(gg == 1 and gr < 0.3, "remaining is green within budget")
  local shown = 0; for _, s in ipairs(f.build.sections) do for _, b in ipairs(s.tiles) do if b:IsShown() then shown = shown + 1 end end end
  check(shown == 2, "build icons: one per planned rank")
  local tile = f.build.sections[1].tiles[1]
  check(tile.cost:GetText() == tostring(tp(bite, 5)) and tile.rank:GetText() == "5" and tile.ab == bite, "an icon shows its rank and TP")
  -- right list
  local rows = f.list.rows
  check(rows[1]:IsShown() and rows[1].e.ab.name:lower() <= rows[#rows].e.ab.name:lower(), "right list is filled and alphabetical")
  local biteRow
  for _, r in ipairs(rows) do if r:IsShown() and r.e.ab == bite and r.e.rank == 7 then biteRow = r end end
  Calc.Scroll(0)
  if not biteRow then
    for _ = 1, 60 do Calc.Scroll(-1); for _, r in ipairs(rows) do if r:IsShown() and r.e.ab == bite and r.e.rank == 7 then biteRow = r end end; if biteRow then break end end
  end
  check(biteRow and biteRow.cost:GetText() == string.format("%+d TP", tp(bite, 7) - tp(bite, 5)), "row shows the live difference against the planned rank: " .. tostring(biteRow and biteRow.cost:GetText()))
  biteRow:GetScript("OnClick")(biteRow)
  check(P.Get().bite == 7 and f.cost:GetText() == tostring(tp(bite, 7) + tp(passive, 3)), "clicking a row trades the rank out and the bar follows")
  local tile2 = f.build.sections[1].tiles[1]
  tile2 = tile2.ab == bite and tile2 or f.build.sections[1].tiles[2]
  check(tile2.ab == bite and tile2.rank:GetText() == "7", "the icon now shows Rank 7")
  tile2:GetScript("OnClick")(tile2)
  check(P.Get().bite == nil and f.cost:GetText() == tostring(tp(passive, 3)), "clicking an icon removes it and the bar follows")
  f.list.visible = 4; Calc.Update(); f.list.visible = #rows
  check(f.list.thumb:IsShown() == true, "a longer list shows a scroll thumb")
  check(f.list:GetScript("OnMouseWheel") ~= nil, "list scrolls with the mouse wheel")
  Calc.Scroll(1000)
  -- drag handle
  check(f.drag:GetScript("OnDragStart") ~= nil and f.drag:GetScript("OnDragStop") ~= nil, "title bar drags the window")
  f.drag:GetScript("OnDragStop")()
  check(type(ns.db.planPos) == "table", "drag end saves the position")
  check(ns.LeftPage.page.calc.title:GetText() == "Build Planner" and ns.LeftPage.page.calc.summary:GetText():find("TP planned", 1, true) and ns.LeftPage.page.calc.button:GetText() == "Close Planner", "left page block says Build Planner, summarises the build, button reads Close Planner")
  -- over budget
  P.Toggle(bite, 7); P.Toggle(ns.byKey.growl, 7)
  C_PetInfo.GetPetTrainingPoints = function() return 5, 0 end
  Calc.Update()
  local lr, lg = f.left:GetTextColor()
  check(lr == 1 and lg < 0.3 and P.Totals().over, "build over the pet's total: remaining red")
  C_PetInfo.GetPetTrainingPoints = function() return 300, 180 end
  P.Remove(ns.byKey.growl)
  Calc.Update()
  check(f.clear:IsEnabled(), "Clear enabled with a build")

  -- saved builds
  P.Clear()
  check(ns.cdb.builds and #ns.cdb.builds == 0, "no saved builds to begin with")
  check(P.SaveBuild("x") == nil, "an empty build is not saved")
  P.Toggle(bite, 5); P.Toggle(passive, 3)
  check(P.SaveBuild("  Zeta|cffff0000 ") == "Zeta" .. "cffff0000", "saved under a cleaned name (no colour codes, trimmed)")
  check(P.SaveBuild("alpha") == "alpha" and ns.cdb.builds[1].name == "alpha" and #ns.cdb.builds == 2, "builds are kept A-Z in the character's saved variables")
  check(ns.cdb.builds[1].plan == P.Encode(P.Get()), "a saved build is the plan's key:rank text")
  P.Toggle(bite, 7)
  check(P.SaveBuild("ALPHA") == "ALPHA" and #ns.cdb.builds == 2 and P.FindBuild("alpha").plan:find("bite:7", 1, true), "the same name (any case) overwrites")
  P.Clear()
  check(P.LoadBuild("alpha") and P.Get().bite == 7 and P.Get()[passive.key] == 3 and P.loaded == "ALPHA", "loading replaces the planner's build")
  P.Toggle(bite, 5)
  check(P.loaded == nil, "editing the build detaches it from the loaded name")
  check(P.LoadBuild("nothing") == false, "unknown build refused")
  ns.cdb.builds[#ns.cdb.builds + 1] = { name = "Other", plan = "bite:3,nonsense:2," .. (famAb and (famAb.key .. ":1") or "") }
  check(P.LoadBuild("Other") and P.Get().bite == 3 and (not famAb or P.Get()[famAb.key] == nil), "a build loaded onto another pet drops what its family cannot learn")
  -- the dropdown
  menuButtons = {}
  local menuFrame = Calc.frame and Calc.frame.menu
  Calc.Update()
  check(menuFrame and menuInit ~= nil and menuText[menuFrame] == "Other", "dropdown text shows the loaded build")
  menuInit(menuFrame, 1)
  local names = {}; for _, i in ipairs(menuButtons[1]) do names[#names + 1] = i.text end
  check(#menuButtons[1] == 4 and names[#names] == "Delete" and menuButtons[1][#menuButtons[1]].hasArrow and menuButtons[1][1].text == "ALPHA", "dropdown lists the saved builds and a Delete submenu")
  P.Clear()
  menuButtons[1][1].func()
  check(P.Get().bite == 7 and P.loaded == "ALPHA", "choosing an entry loads it into the planner")
  menuButtons = {}; menuInit(menuFrame, 2, "delete")
  check(#menuButtons[2] == 3, "Delete submenu lists every build")
  popupShown = {}
  menuButtons[2][1].func()
  check(popupShown[1] and popupShown[1].which == "PETBOOK_DELETE_BUILD" and popupShown[1].data == "ALPHA" and #ns.cdb.builds == 3, "deleting asks first")
  StaticPopupDialogs.PETBOOK_DELETE_BUILD.OnAccept(nil, "ALPHA")
  check(P.FindBuild("ALPHA") == nil and #ns.cdb.builds == 2, "confirmed delete removes it")
  P.DeleteBuild("Other")
  -- Save Build popup
  popupShown = {}
  f.save:GetScript("OnClick")(f.save)
  local sp = StaticPopupDialogs.PETBOOK_SAVE_BUILD
  check(popupShown[1] and popupShown[1].which == "PETBOOK_SAVE_BUILD" and sp.hasEditBox, "Save Build opens the native name prompt with an edit box")
  local fakeEB = { text = "", SetText = function(s, x) s.text = x end, GetText = function(s) return s.text end, HighlightText = function() end, SetFocus = function() end }
  sp.OnShow({ editBox = fakeEB })
  fakeEB.text = "  Bat PvP "
  popupShown = {}
  sp.OnAccept({ editBox = fakeEB })
  check(P.FindBuild("Bat PvP") and #popupShown == 0, "Accept stores the build under the typed name")
  fakeEB.text = "bat pvp"
  sp.OnAccept({ editBox = fakeEB })
  check(popupShown[1] and popupShown[1].which == "PETBOOK_OVERWRITE_BUILD" and popupShown[1].data == "bat pvp", "an existing name asks before overwriting")
  P.Toggle(passive, 2)
  StaticPopupDialogs.PETBOOK_OVERWRITE_BUILD.OnAccept(nil, "bat pvp")
  check(#ns.cdb.builds == 3 - 1 + 0 and P.FindBuild("Bat PvP").name == "bat pvp", "Yes overwrites the build in place")
  fakeEB.text = "   "
  popupShown = {}
  sp.OnAccept({ editBox = fakeEB })
  check(#popupShown == 0, "a blank name does nothing")
  P.DeleteBuild("bat pvp"); P.DeleteBuild("Zetacffff0000")

  -- the planner only plans: no Train Pet button, no purchase popup
  check(f.apply == nil and StaticPopupDialogs.PETBOOK_TRAIN_PET == nil and P.Queue == nil and P.ButtonState == nil, "planner has no Train Pet button, popup or purchase chain")

  -- hidden window holds nothing; combat; closing with the book
  Calc.frame:Hide()
  check(not Calc.frame.list.rows[1].e, "hiding the planner drops its list data")
  P.Clear(); ns.petNow = {}
  combat = true
  check(Calc.Open() == false and not Calc.IsOpen(), "no planner in combat")
  combat = false
  Calc.Open(); UI.main:Hide()
  check(not Calc.IsOpen(), "closing the book closes the planner")
  UI.main:Show(); trainerType = 3; services = {}
end

-- ---------- Pet Families (0.3.0) ----------
do
  local FU = ns.FamUI
  check(#ns.Families == 18, "18 tameable families in Families.lua")
do local bad = false; for _, f in ipairs(ns.Families) do if f.name:find("Hound") then bad = true end end; check(not bad and ns.byKey["lavabreath"] == nil, "no untameable family or its exclusive ability in the data") end
  local styled, counts = 0, {}
  for _, f in ipairs(ns.Families) do if f.style and ns.FamilyStyles[f.style] then styled = styled + 1; counts[f.style] = (counts[f.style] or 0) + 1 end end
  check(styled == 18 and ns.FamilyStyles.ferocity.label == "Offense" and ns.FamilyStyles.cunning.label == "General" and ns.FamilyStyles.tenacity.label == "Defense", "every family has a Petopia combat style (Offense/General/Defense)")
  check(ns.FamilyStyles.tenacity.color == "#1070ff" and ns.FamilyStyles.ferocity.color == "#a40000" and ns.FamilyStyles.cunning.color == "#159908", "style colors are Petopia's")
  local bat; for _, f in ipairs(ns.Families) do if f.key == "bat" then bat = f end end
  local function fam(key) for _, f in ipairs(ns.Families) do if f.key == key then return f end end end
  check(FU.DietText(fam("bear")) == "All" and FU.DietText(fam("boar")) == "All" and FU.DietText(fam("bat")) == "Fruit, Fungus" and FU.DietText(fam("turtle")) == "Fish, Fruit, Fungus, Raw Fish", "diet lists the food types, comma separated")
  local fox = fam("fox"); local sk
  local function mk(flags) local cs = {} for i, fl in ipairs(flags) do cs[i] = { flag = fl ~= "" and fl or nil } end return { creatures = cs } end
  check(FU.SkinFlagText(mk({ "" })) == nil, "no qualifier without rare or elite sources")
  check(FU.SkinFlagText(mk({ "elite", "elite" })):find("Elite|r$") ~= nil and not FU.SkinFlagText(mk({ "elite" })):find("source"), "all-elite skin: 'Elite', no 'source'")
  check(FU.SkinFlagText(mk({ "rareelite" })):find("Rare Elite|r$") ~= nil, "all-rare-elite skin: 'Rare Elite'")
  check(FU.SkinFlagText(mk({ "", "elite" })):find("Elite source|r$") ~= nil, "mixed plain and elite sources keep 'Elite source'")
  local sorted = FU.SortedFamilies(false)
  local az = true; for i = 2, #sorted do if sorted[i - 1].name > sorted[i].name then az = false end end
  check(az and #sorted == 18, "families are alphabetical by default")
  local byRole = FU.SortedFamilies(true)
  local rank = { ferocity = 1, cunning = 2, tenacity = 3 }
  local okRole = true
  for i = 2, #byRole do
    local a, b = byRole[i - 1], byRole[i]
    if rank[a.style] > rank[b.style] or (rank[a.style] == rank[b.style] and a.name > b.name) then okRole = false end
  end
  check(okRole and byRole[1].style == "ferocity" and byRole[#byRole].style == "tenacity", "role sort: Offense > General > Defense, A-Z inside each")
  -- cull invariants: at most one non-flagged creature per zone per skin; every flagged creature kept; model npc set; displayID never invented
  local skins, multi, badcull, nodisp, flagged, creatureTotal = 0, 0, 0, 0, 0, 0
  for _, f in ipairs(ns.Families) do for _, m in ipairs(f.models) do for _, sk in ipairs(m.skins) do
    skins = skins + 1
    local seen = {}
    for _, c in ipairs(sk.creatures) do
      creatureTotal = creatureTotal + 1
      if c.flag then flagged = flagged + 1 else
        local z = c.zone:match("([^,]+)$"):gsub("^%s+", "")
        if seen[z] then badcull = badcull + 1 end; seen[z] = true
      end
    end
    if sk.displayID == nil then nodisp = nodisp + 1 end
    if #sk.creatures > 1 then multi = multi + 1 end
  end end end
  check(skins > 100 and multi > 20, "skin catalog loaded: " .. skins .. " skins")
  check(flagged > 100, "elite/rare creatures always kept and flagged (" .. flagged .. ")")
  check(creatureTotal >= 700, "skin catalog keeps every non-raid source (" .. creatureTotal .. ")")
  check(nodisp <= 8 and skins - nodisp > 140, "display ids come from client data: " .. (skins - nodisp) .. " of " .. skins .. " skins have one")
  local owner, shared = {}, 0
  for _, f in ipairs(ns.Families) do for _, m in ipairs(f.models) do for _, sk in ipairs(m.skins) do
    if sk.displayID then
      if sk.model ~= nil then shared = shared + 1 end
      if owner[sk.displayID] and owner[sk.displayID] ~= f.key then shared = shared + 1 end
      owner[sk.displayID] = f.key
    end
  end end end
  check(shared == 0, "no display id is used by two families, and no skin carries a creature-id model any more")
  do
    -- WoW Forever has no raids open; no teacher or skin source may sit in a raid instance
    local RAID = {
      ["molten core"] = true, ["onyxia's lair"] = true, ["blackwing lair"] = true,
      ["zul'gurub"] = true, ["ruins of ahn'qiraj"] = true, ["temple of ahn'qiraj"] = true,
      ["ahn'qiraj"] = true, ["naxxramas"] = true,
    }
    local function isRaid(z)
      if type(z) ~= "string" or z == "" then return false end
      if z:find("%(Raid%)%s*$") then return true end
      local name = z:match("([^,]+)$") or z
      name = name:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s*%([%a ]+%)%s*$", "")
      return RAID[name:lower()] == true
    end
    local bad = {}
    for _, ab in ipairs(ns.Data.abilities) do
      for _, r in ipairs(ab.ranks) do
        for _, b in ipairs(r.beasts or {}) do
          if isRaid(b.zone) then bad[#bad + 1] = string.format("%s %s <- %s in %s", ab.name, r.r, b.name, b.zone) end
        end
      end
    end
    for _, f in ipairs(ns.Families) do
      for _, m in ipairs(f.models) do
        for _, sk in ipairs(m.skins) do
          for _, c in ipairs(sk.creatures) do
            if isRaid(c.zone) then bad[#bad + 1] = string.format("%s / %s <- %s in %s", f.name, sk.name, c.name, c.zone) end
          end
        end
      end
    end
    check(#bad == 0, "no teacher or skin source is in a raid zone" .. (#bad > 0 and (": " .. table.concat(bad, "; ")) or ""))
    -- every ability teacher with an NPC id opens a skin page (no fallback to the family grid)
    local missing = {}
    for _, ab in ipairs(ns.Data.abilities) do
      for _, r in ipairs(ab.ranks) do
        for _, b in ipairs(r.beasts or {}) do
          if b.npc and not ns.FamilyEntryFor(b.npc) then
            missing[#missing + 1] = string.format("%s (%s)", b.name, tostring(b.npc))
          end
        end
      end
    end
    check(#missing == 0, "every teacher NPC resolves to a skin page" .. (#missing > 0 and (": " .. table.concat(missing, "; ")) or ""))
    local function entry(npc) return ns.FamilyEntryFor(npc) end
    local fs, jg, ta = entry(7432), entry(2522), entry(268231)
    check(fs and fs.skin.name == "White Cat" and fs.creature.name == "Frostsaber Stalker", "Frostsaber Stalker opens White Cat (display 11445), not Lavender Saber Cat")
    check(jg and jg.skin.name == "Black Cat" and jg.creature.name == "Jaguero Stalker", "Jaguero Stalker opens Black Cat")
    check(ta and ta.skin.name == "Orange-Striped Green Cat" and ta.creature.name == "Ta'shkal", "Ta'shkal opens Orange-Striped Green Cat")
  end
  -- UI: no pet -> home view with the Pet Families button
  local realExists = UnitExists
  UnitExists = function() return false end
  UI.main:Show(); UI.Refresh()
  check(FU.shown == "home" and FU.frame:IsShown() and not ns.LeftPage.page:IsShown(), "no pet: left page shows the resources view")
  FU.frame.home.fam:GetScript("OnClick")(FU.frame.home.fam)
  check(FU.shown == "list", "Pet Families button opens the family list")
  local lst = FU.frame.list
  local rowb = lst.boxes[1]
  check(rowb.fam ~= nil and rowb.fam.name == "Bat" and rowb.name:GetText() == "Bat", "family boxes are populated A-Z (first: Bat)")
  check(rowb.dietBox.text:GetText() == "Fruit, Fungus", "diet column lists the food types: " .. tostring(rowb.dietBox.text:GetText()))
  local rn = 0; for i = 1, 6 do if lst.boxes[i]:IsShown() then rn = rn + 1 end end
  check(#lst.boxes == 6 and rn == 6 and lst.pager:IsShown(), "one column of 6 full-width boxes per page, with the pager for 3 pages")
  check(lst.pager.text:GetText() == "Page 1 / 3", "pager reads Page 1 / 3")
  check(lst.more == nil, "the More families hint is gone (the bottom-centre pager replaces it)")
  check(lst.boxes[1].box:GetFrameLevel() < lst.boxes[1]:GetFrameLevel(), "the box shade is behind its text (one frame level below its parent)")
  lst.pager.next:GetScript("OnClick")(lst.pager.next)
  check(lst.boxes[1].fam.name == FU.SortedFamilies(false)[7].name and lst.pager.text:GetText() == "Page 2 / 3", "the pager turns to page 2")
  lst.pager.prev:GetScript("OnClick")(lst.pager.prev)
  check(lst.pager.text:GetText() == "Page 1 / 3" and lst.boxes[1].fam.name == "Bat", "previous page returns to page 1")
  lst:GetScript("OnMouseWheel")(lst, -1)
  check(lst.boxes[1].fam.name == FU.SortedFamilies(false)[7].name, "mouse wheel turns to page 2")
  lst:GetScript("OnMouseWheel")(lst, 1)
  check(rowb.ability:GetText():find("Sonic Blast", 1, true) and not rowb.ability:GetText():find("cooldown", 1, true), "unique ability with its summarised effect")
  check(not FU.frame.crumb.parts[1].go == false and FU.frame.crumb.parts[2].go == nil and FU.frame.crumb.parts[2].label:GetText() == "Pet Families", "breadcrumb: Active Pet (clickable) > Pet Families (current)")
  check(lst.sortCheck ~= nil and not lst.sortCheck:GetChecked(), "sort-by-role checkbox sits at the bottom, off by default")
  lst.sortCheck:SetChecked(true); lst.sortCheck:GetScript("OnClick")(lst.sortCheck)
  check(ns.opts.familyRole == true and lst.boxes[1].fam.style == "ferocity" and FU.SortedFamilies(true)[18].style == "tenacity", "checkbox groups Offense > General > Defense and is saved in the options")
  lst.sortCheck:SetChecked(false); lst.sortCheck:GetScript("OnClick")(lst.sortCheck)
  check(lst.boxes[1].fam.name == "Bat", "unchecking returns to A-Z")
  check(not rowb.role:GetText():find("Defense|r") and rowb.box.SetTint ~= nil, "only the role text is coloured; boxes use one neutral tint")
  lst.boxes[1]:GetScript("OnClick")(lst.boxes[1])
  check(FU.shown == "grid", "family button opens the family page")
  local cell = FU.frame.grid.cells[1]
  check(cell.skin ~= nil and cell:IsShown(), "skin catalog populated")
  check(FU.frame.crumb.parts[3].label:GetText() == "Bat" and FU.frame.crumb.parts[3].go == nil and FU.frame.crumb.parts[2].go ~= nil, "breadcrumb: Active Pet > Pet Families > Bat")
  check(FU.frame.grid.head.text:GetText() == FU.RoleWord(ns.Families[1]) and FU.frame.grid.head.stats ~= nil, "family page: the coloured role word and role icons under the crumb")
  check(not FU.AtActivePet(), "family page is not the Active Pet page: stable slots hidden")
  FU.frame.crumb.parts[2].go(); check(FU.shown == "list", "clicking Pet Families in the crumb returns to the list")
  FU.frame.list.boxes[1]:GetScript("OnClick")(FU.frame.list.boxes[1])
  UnitExists = realExists
  -- pet present: stat page returns, button reachable
  FU.frame.crumb.parts[1].go()
  UI.Refresh()
  check(FU.shown == nil and ns.LeftPage.page:IsShown(), "Active Pet in the crumb returns to the stat sheet")
  check(FU.AtActivePet(), "stable slots return on the Active Pet page")
  FU.btn:GetScript("OnClick")(FU.btn)
  check(FU.shown == "list", "Pet Families button on the stat page opens the list")
  -- family abilities box
  local batFam = fam("bat")
  FU.OpenFamily(batFam)
  local abl = FU.FamilyAbilities(batFam)
  local ab1 = FU.frame.grid.abilities.items[1]
  check(#abl > 0 and ab1.ab == abl[1] and ab1:IsShown(), "abilities box lists what the family can be trained in (" .. #abl .. ")")
  local knownOne, missOne
  for i, ab in ipairs(abl) do if ns.HighestKnown(ab.key) then knownOne = knownOne or i else missOne = missOne or i end end
  if missOne then local it = FU.frame.grid.abilities.items[missOne]; check(it.icon:IsDesaturated() and select(1, it.name:GetTextColor()) == 0.5, "an ability you lack is greyed out") end
  local target = abl[1]
  FU.frame.grid.abilities.items[1]:GetScript("OnClick")(FU.frame.grid.abilities.items[1])
  check(ns.UI.ws.strip.name:GetText():find("^" .. target.name) ~= nil, "clicking an ability opens it in the summary strip on the right page")
  -- mouse wheel over the skin grid pages the grid like its arrows
  do
    local g = FU.frame.grid
    local big, small
    for _, f in ipairs(ns.Families) do
      local n = #FU.FlatSkins(f)
      if n > 12 and (not big or n > #FU.FlatSkins(big)) then big = f end
      if n <= 12 and not small then small = f end
    end
    local wheel = g.wheel:GetScript("OnMouseWheel")
    FU.OpenFamily(big)
    local pages = g.pages
    wheel(g.wheel, -1)
    local afterDown = g.pager.text:GetText()
    wheel(g.wheel, -1); wheel(g.wheel, -1); wheel(g.wheel, -1); wheel(g.wheel, -1); wheel(g.wheel, -1); wheel(g.wheel, -1); wheel(g.wheel, -1)
    local atEnd = g.pager.text:GetText()
    wheel(g.wheel, 1)
    local afterUp = g.pager.text:GetText()
    for _ = 1, 10 do wheel(g.wheel, 1) end
    local atStart = g.pager.text:GetText()
    check(pages > 1 and afterDown == "Page 2 / " .. pages and atEnd == "Page " .. pages .. " / " .. pages and afterUp == "Page " .. (pages - 1) .. " / " .. pages and atStart == "Page 1 / " .. pages,
      "model grid wheel: down = next, up = previous, clamped (" .. big.name .. ": " .. afterDown .. ", end " .. atEnd .. ", up " .. afterUp .. ", start " .. atStart .. ")")
    local cellWheel = g.cells[1]:GetScript("OnMouseWheel")
    cellWheel(g.cells[1], -1)
    check(g.pager.text:GetText() == "Page 2 / " .. pages, "wheel over a grid cell pages the grid too")
    local modelsOff = true
    for _, m in ipairs(g.models) do if m._mouseWheel ~= false or m._mouse ~= false then modelsOff = false end end
    check(modelsOff, "grid model frames have mouse and mouse-wheel input off (no zoom or rotation on the wheel)")
    local top, bottom = g.wheel._pt, nil
    local c1 = g.cells[1]._pt
    check(top and c1 and top[5] == c1[5], "wheel area starts at the top of the model cells, under the role strip")
    FU.OpenFamily(small)
    local one = g.pager.text:GetText()
    wheel(g.wheel, -1); cellWheel(g.cells[1], -1)
    check(g.pages == 1 and g.pager.text:GetText() == one, "one-page grid: the wheel does nothing (" .. small.name .. ")")
  end
  -- skin sources + pin + over-level note
  local fam; for _, f in ipairs(ns.Families) do if f.key == "wolf" then fam = f end end
  FU.OpenFamily(fam)
  local target
  for _, e in ipairs(FU.FlatSkins(fam)) do for _, c in ipairs(e.skin.creatures) do if c.map and not target then target = c; FU.OpenSkin(e.skin) end end end
  if not target then for _, f in ipairs(ns.Families) do for _, m in ipairs(f.models) do for _, sk in ipairs(m.skins) do for _, c in ipairs(sk.creatures) do if c.map and not target then target = c; FU.OpenSkin(sk); end end end end end end
  check(FU.shown == "skin" and target ~= nil, "skin view opens (found a creature with Forever coordinates)")
  local sv = FU.frame.skin
  local idx; for i = 1, sv.visible do if sv.rows[i].c == target then idx = i end end
  if not idx then FU.ScrollSources(100); for i = 1, sv.visible do if sv.rows[i].c == target then idx = i end end end
  check(idx ~= nil and sv.rows[idx].name:GetText() == target.name and sv.rows[idx].family:GetText() == fam.name and sv.rows[idx].level:GetText():find("%d") and sv.rows[idx].zone:GetText() ~= "", "source rows list Name, Family, Level, Zone without brackets")
  playerLevel = (target.min or 1) - 1; if playerLevel < 1 then playerLevel = 1 end
  wp.set = nil
  FU.Update()
  sv.rows[idx]:GetScript("OnClick")(sv.rows[idx])
  check(wp.set == nil and sv.pin:IsEnabled(), "left-click selects the source and shows its map; the pin is set by the button")
  local mapShown = ns.PinLocation(target) and (sv.map.mapID == target.map or C_Map.GetMapArtLayers == nil)
  check(mapShown, "selecting a source puts its zone on the map preview")
  DEFAULT_CHAT_FRAME.lines = {}
  sv.pin:GetScript("OnClick")(sv.pin)
  check(wp.set ~= nil and wp.set.uiMapID == target.map, "Set Map Pin sets the map waypoint")
  if (target.min or 0) > 1 then
    check(#DEFAULT_CHAT_FRAME.lines == 1 and DEFAULT_CHAT_FRAME.lines[1]:find("is above your level", 1, true), "over-level skin source: subtle chat note")
    local gr = sv.rows[idx].text:GetTextColor(); check(gr == 0.5, "over-level skin source is greyed")
  end
  playerLevel = 60
    check(FU.frame.crumb.parts[3].go ~= nil and FU.frame.crumb.parts[4].go == nil, "breadcrumb: Wolf is clickable, the skin is current")
  -- scrolling: the longest skin lists every kept source, level ascending
  local big, bigf
  for _, f in ipairs(ns.Families) do for _, m in ipairs(f.models) do for _, sk in ipairs(m.skins) do if not big or #sk.creatures > #big.creatures then big, bigf = sk, f end end end end
  FU.OpenFamily(bigf); FU.OpenSkin(big)
  local sv2 = FU.frame.skin
  sv2.visible = 4; FU.Update()
  check(#big.creatures > 4, "test skin has more sources than rows (" .. #big.creatures .. ")")
  local asc = true
  for i = 2, #big.creatures do if (big.creatures[i].min or 0) < (big.creatures[i - 1].min or 0) then asc = false end end
  check(asc, "sources sorted by level ascending")
  local seenNames = {}
  for _ = 1, 20 do
    for i = 1, 4 do if sv2.rows[i]:IsShown() and sv2.rows[i].c then seenNames[sv2.rows[i].c] = true end end
    sv2.src:GetScript("OnMouseWheel")(sv2.src, -1)
  end
  local reach = 0; for _ in pairs(seenNames) do reach = reach + 1 end
  check(reach == #big.creatures, "every source reachable with the mouse wheel (" .. reach .. "/" .. #big.creatures .. ")")
  local flaggedReach, flaggedAll = 0, 0
  for _, c in ipairs(big.creatures) do if c.flag then flaggedAll = flaggedAll + 1; if seenNames[c] then flaggedReach = flaggedReach + 1 end end end
  check(flaggedReach == flaggedAll, "all elite/rare sources reachable")
  check(sv2.bar:IsShown(), "native scroll bar shown when the list overflows")
  sv2.bar:Update(3, 4, 0); check(not sv2.bar:IsShown(), "scroll bar hides when everything fits")
  sv2.bar:Update(#big.creatures, 4, 0)
  FU.ScrollSources(-100); check(sv2.scroll == 0, "scroll clamps at the top")
  FU.ScrollSources(100); check(sv2.scroll == #big.creatures - 4, "scroll clamps at the bottom")
  sv2.visible = 14; FU.Update()
  -- families button sits at the bottom of the stat page
  check(FU.btn ~= nil, "Pet Families button exists on the stat page")
  FU.Back(); check(FU.shown == nil, "back to the stat sheet")
  -- models: display ids only, cleared first, never SetCreature
  local calls, setCreature = {}, 0
  local m = FU.frame.skin.model
  rawset(m, "ClearModel", function() calls[#calls + 1] = "clear" end)
  rawset(m, "SetDisplayInfo", function(_, id) calls[#calls + 1] = id end)
  rawset(m, "SetCreature", function() setCreature = setCreature + 1 end)
  local sk1 = ns.Families[1].models[1].skins[1]
  FU.OpenSkin(sk1)
  check(calls[1] == "clear" and calls[2] == sk1.displayID and setCreature == 0, "skin model: ClearModel, then SetDisplayInfo(displayID); SetCreature never used")
  calls = {}; m:GetScript("OnShow")(m)
  check(calls[1] == "clear" and calls[2] == sk1.displayID, "model is applied again when its frame is shown")
  calls = {}; m:GetScript("OnSizeChanged")(m, 0, 0); check(#calls == 0, "no re-apply before the frame has a size")
  m:GetScript("OnSizeChanged")(m, 300, 200); check(calls[2] == sk1.displayID, "re-applied once the frame has a size")
  m:GetScript("OnHide")(m); check(m.skin == nil, "hiding empties the model")
  local none = { creatures = {}, name = "x" }
  FU.OpenSkin(none)
  check(not m:IsShown() and FU.frame.skin.noModel:IsShown() and setCreature == 0, "a skin with no known display shows '?' and no model")
  FU.OpenSkin(sk1)
  check(m:IsShown() and not FU.frame.skin.noModel:IsShown(), "and a skin with a display shows the model again")
  local sab = FU.frame.skin.abilities
  check(sab:IsShown() and sab.items[1]:IsShown() and sab.items[1].ab == FU.FamilyAbilities(FU.SelectedFamily and FU.SelectedFamily() or ns.Families[1])[1], "skin page carries the same Abilities box as the family page")
  sab.items[1]:GetScript("OnClick")(sab.items[1])
  check(ns.UI.ws.strip.name:GetText():find("^" .. sab.items[1].ab.name) ~= nil, "an ability on the skin page jumps the right page to it")
end

-- ---------- zone map preview, ability jump, attribution ----------
do
  local layerCalls = 0
  C_Map.GetMapArtLayers = function(id) layerCalls = layerCalls + 1; return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end
  C_Map.GetMapArtLayerTextures = function(id, layer) local t = {} for i = 1, 12 do t[i] = 1000 + i end return t end
  local host = CreateFrame("Frame"); host:SetSize(300, 200)
  local ZM = ns.W.ZoneMap(host); ZM:SetSize(300, 200)
  check(ZM:ShowPin(1411, 50, 25) == true and #ZM.tiles == 12, "zone map builds the 4 x 3 tile grid of the map art: " .. #ZM.tiles)
  C_Map.GetMapArtLayers = nil
  check(ZM:ShowPin(1411, 10, 10) == false, "no map art API: the preview declines cleanly")
  C_Map.GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end
  ZM:ShowPin(1411, 50, 25)
  local tex = ZM.tiles[1]
  ZM:Hide()
  check(ZM.mapID == nil and not tex:IsShown() and not ZM.marker:IsShown(), "hiding the map releases its tile textures")
  -- ability jump rank
  local bite = ns.byKey.bite
  playerLevel = 60
  local hi = ns.TargetRank(bite)
  check(hi >= 1 and hi <= #bite.ranks, "ability jump picks a rank: " .. hi)
  local allKnown = ns.byKey.growl
  for r = 1, #allKnown.ranks do ns.MarkKnown("growl", r, "manual") end
  check(ns.TargetRank(allKnown) == #allKnown.ranks, "all ranks known: the highest rank opens")
  -- attribution culled from user-facing data
  local bad = 0
  for _, f in ipairs(ns.Families) do for _, k in ipairs({ "summary", "ability", "diet" }) do if f[k] and (f[k]:find("Forever") or f[k]:find("Petopia")) then bad = bad + 1 end end end
  check(bad == 0 and ns.Families[1].newInForever == nil, "no source or attribution wording in the family data shown to the player")
end

-- ---------- dungeon sources without coordinates ----------
do
  local dun = { name = "Test Beast", min = 20, max = 22, zone = "Blackfathom Deeps", dungeon = true }
  check(ns.ZoneText(dun) == "Blackfathom Deeps" and ns.CoordText(dun) == "(Dungeon)", "dungeon source reads 'Blackfathom Deeps' with '(Dungeon)' as its coordinates")
  check(UI.BeastLabel(dun):find(", Blackfathom Deeps", 1, true) ~= nil and not UI.BeastLabel(dun):find("(D)", 1, true), "ability source label uses the plain dungeon name")
  local pinned = { name = "Pinned", min = 1, max = 2, zone = "Wailing Caverns", dungeon = true, map = 1413, x = 50, y = 50 }
  check(ns.ZoneText(pinned) == "Wailing Caverns" and ns.CoordText(pinned) == "(Dungeon)", "a dungeon with a pin reads the same way")
  check(ns.ZoneText({ name = "x", zone = "Durotar" }) == "Durotar", "outdoor zones unchanged")
  check(ns.PinLocation(dun) == nil, "no pin location for the dungeon source")
  -- ability workspace: pick a real dungeon source without coordinates, pin button disabled
  local ab, rank, src
  for _, a in ipairs(ns.Data.abilities) do for _, rk in ipairs(a.ranks) do for _, b in ipairs(ns.BeastsFor(rk) or {}) do
    if not src and b.dungeon and not ns.PinLocation(b) then ab, rank, src = a, rk.r, b end
  end end end
  check(src ~= nil, "data has a dungeon ability source without coordinates")
  if src then
    UI.ShowDetails(ab, rank)
    local rd = ns.RankData(ab, rank)
    local list = ns.BeastsFor(rd); local idx
    for i, b in ipairs(list) do if b == src then idx = i end end
    check(UI.ClickSource(idx - UI.ws.src.visible > 0 and 1 or idx) ~= nil, "clicking a source without coordinates is handled")
    check(UI.BeastLabel(src):find(", " .. src.zone, 1, true) ~= nil and not UI.BeastLabel(src):find("(D)", 1, true), "ability source row shows the plain zone name")
  end
  -- skin catalog
  local fsk
  for _, f in ipairs(ns.Families) do for _, m in ipairs(f.models) do for _, sk in ipairs(m.skins) do for _, c in ipairs(sk.creatures) do
    if not fsk and c.dungeon and not ns.PinLocation(c) then fsk = { sk = sk, f = f, c = c } end
  end end end end
  check(fsk ~= nil, "skin data has a dungeon source without coordinates")
  if fsk then
    local FU = ns.FamUI
    FU.OpenFamily(fsk.f); FU.OpenSkin(fsk.sk)
    local sv = FU.frame.skin
    local row; for i = 1, sv.visible do if sv.rows[i].c == fsk.c then row = sv.rows[i] end end
    if not row then FU.ScrollSources(100); for i = 1, sv.visible do if sv.rows[i].c == fsk.c then row = sv.rows[i] end end end
    check(row ~= nil and row.zone:GetText() == fsk.c.zone and row.coords:GetText() == "(Dungeon)", "skin source row shows the plain zone name and '(Dungeon)' as coordinates")
    row:GetScript("OnClick")(row)
    check(sv.mapNote:GetText() == fsk.c.zone .. "   (Dungeon)", "map note beside Set Map Pin reads the same for a dungeon: " .. tostring(sv.mapNote:GetText()))
    check(sv.pin:IsEnabled() == false, "skin pin button disabled for a dungeon source without coordinates")
    FU.Back()
  end
end

-- ---------- battleground sources show "(BG)" in Coordinates ----------
do
  local bgs = {}
  for _, f in ipairs(ns.Families) do for _, m in ipairs(f.models) do for _, sk in ipairs(m.skins) do for _, c in ipairs(sk.creatures) do
    if c.zone == "Alterac Valley" or c.bg then bgs[#bgs + 1] = { f = f, sk = sk, c = c } end
  end end end end
  for _, a in ipairs(ns.Data.abilities) do for _, rk in ipairs(a.ranks) do for _, b in ipairs(rk.beasts or {}) do
    if b.zone == "Alterac Valley" or b.bg then bgs[#bgs + 1] = { c = b } end
  end end end
  local names, allBG, plainZone = {}, true, true
  for _, e in ipairs(bgs) do
    names[#names + 1] = e.c.name .. " " .. ns.CoordText(e.c)
    if not e.c.bg or ns.CoordText(e.c) ~= "(BG)" then allBG = false end
    if ns.ZoneText(e.c) ~= "Alterac Valley" then plainZone = false end
  end
  check(#bgs == 2 and allBG and plainZone, "battleground sources (Stormpike Owl, Frostwolf) show '(BG)' in Coordinates with the plain zone name: " .. table.concat(names, "; "))
  local pinnedBG = { name = "Pinned BG", zone = "Alterac Valley", bg = true, map = 2597, x = 50, y = 71.9 }
  check(ns.CoordText(pinnedBG) == "(BG)" and ns.SetPin(pinnedBG) == false, "a battleground source with map coordinates still reads '(BG)' and sets no pin")
  local FU = ns.FamUI
  for _, e in ipairs(bgs) do
    if e.sk then
      FU.OpenFamily(e.f); FU.OpenSkin(e.sk)
      local sv = FU.frame.skin
      local row; for i = 1, sv.visible do if sv.rows[i].c == e.c then row = sv.rows[i] end end
      if not row then FU.ScrollSources(100); for i = 1, sv.visible do if sv.rows[i].c == e.c then row = sv.rows[i] end end end
      check(row ~= nil and row.coords:GetText() == "(BG)" and row.zone:GetText() == "Alterac Valley", "skin Sources row for " .. e.c.name .. " shows '(BG)' and 'Alterac Valley'")
      if row then row:GetScript("OnClick")(row) end
      check(sv.mapNote:GetText() == "Alterac Valley   (BG)", "map note beside Set Map Pin for " .. e.c.name .. ": " .. tostring(sv.mapNote:GetText()))
      check(sv.pin:IsEnabled() == false, "Set Map Pin disabled for battleground source " .. e.c.name)
      FU.Back()
    end
  end
end

-- ---------- Stable slots and pet snapshots ----------
do
  local ST = ns.Stable
  local nslots = 1
  local infos = {
    [1] = { petNumber = 11, name = "Batty", familyName = "Bat", level = 60, icon = "icon1", displayID = 100, creatureID = 1512, loyaltyLevel = 6, loyaltyName = "Best Friend", petAbilities = {} },
    [2] = { petNumber = 12, name = "Snowblind", familyName = "Bear", level = 58, icon = "icon2", displayID = 200, creatureID = 1500, loyaltyLevel = 5, loyaltyName = "Faithful", petAbilities = { 17258 } },
  }
  C_StableInfo = { GetNumStableSlots = function() return nslots end, GetStablePetInfo = function(i) return infos[i] end }
  UI.main:Show()
  fire("PET_STABLE_SHOW")
  local P = ns.cdb.pets
  check(P["#11"] and P["#12"] and P["#12"].n == "Snowblind" and P["#12"].d == 200 and P["#12"].c == 1500, "stable scan stores identity, displayID and creatureID per pet")
  check(P["#12"].a and P["#12"].a.bite == 5, "stored pet's trained ranks read from petAbilities")
  check(ns.cdb.slots[1] == "#11" and ns.cdb.slots[2] == "#12", "slot -> pet map saved")
  ST.UpdateBar()
  local sl = ST.bar.slots
  check(#sl == 3 and sl[1].state == "filled" and sl[2].state == "filled" and sl[3].state == "locked", "current pet and stable slot filled, third slot locked")
  nslots = 2; ST.UpdateBar()
  check(sl[3].state == "empty", "unlocked slot with no pet is empty")
  check(sl[1].sel:IsShown() and not sl[2].sel:IsShown(), "current-pet slot selected by default")
  -- active pet capture
  ST.CaptureActive()
  local s = P["#11"].s
  check(s and s.healthMax == 1500 and P["#11"].at == 1000, "active pet stats captured with a last-seen time")
  local cnt = 0; for _ in pairs(s) do cnt = cnt + 1 end
  check(cnt <= 30 and P["#11"].history == nil, "snapshot is compact, no history (" .. cnt .. " fields)")
  -- clean capture keeps effective values (owner-inherited bonuses and talents included)
  local pl = ns.Stats.Read()
  check(pl.stats[1] == 10 and pl.armor == 1000 and pl.ap == 220 and pl.res[5] == 120, "live read shows the game's effective numbers, buff fields not subtracted")
  check(s.armor == 1000 and s.stats[1] == 10 and s.stats[2] == 20 and s.ap == 220 and s.res[5] == 120, "clean snapshot stores the effective values (inherited bonuses kept)")
  check(P["#11"].cleanAt == 1000 and s.healthMax == 1500, "clean capture stamped with a clean time")
  local realMax = UnitHealthMax
  UnitHealthMax = function() return 1800 end; armorEff = 1200
  petBuffs = { { name = "Blessing of Kings", spellId = 20217 } }
  ST.CaptureActive()
  check(P["#11"].s.healthMax == 1500 and P["#11"].s.armor == 1000 and P["#11"].s.ap == 220, "external buff: no stat is overwritten (previous clean values kept)")
  petBuffs = {}; petDebuffs = { { name = "Curse of Weakness", spellId = 702 } }
  ST.CaptureActive(); check(P["#11"].s.healthMax == 1500 and P["#11"].s.armor == 1000, "debuff blocks the capture")
  petDebuffs = {}; inCombat = true
  ST.CaptureActive(); check(P["#11"].s.healthMax == 1500 and P["#11"].s.armor == 1000, "in combat: capture skipped")
  inCombat = false; petBuffs = { { name = "Great Stamina", spellId = 1 }, { name = "Unleashed Fury", spellId = 2 } }
  ST.CaptureActive(); check(P["#11"].s.healthMax == 1800 and P["#11"].s.armor == 1200, "whitelisted permanent passives/talents do not block the capture")
  UnitHealthMax = realMax; armorEff = 1000; petBuffs = {}
  -- view a stored pet without recorded stats
  sl[2]:GetScript("OnClick")(sl[2])
  local LPp = ns.LeftPage
  check(ST.view == 2 and LPp.last.stable == true and LPp.last.name == "Snowblind" and LPp.last.family == "Bear", "clicking a stable slot shows that pet on the stat page")
  check(LPp.page.snapNote == nil, "no Last Seen text in the pet header")
  check(LPp.page.model.cover.text:GetText() == "Stabled\nLast Seen: not recorded", "stabled banner without a scan: " .. tostring(LPp.page.model.cover.text:GetText()))
  check(LPp.page.model ~= nil and LPp.page.model.cover:IsShown(), "caveat overlay over the 3D model for a stabled pet")
  check(LPp.page:IsShown() and not ns.FamUI.frame:IsShown(), "stat page (not the no-pet view) is shown while viewing a stabled pet")
  check(LPp.trained == 1, "stabled pet's trained abilities shown (" .. tostring(LPp.trained) .. ")")
  -- with recorded stats
  P["#12"].s = ns.Stats.SnapStats({ level = 58, healthMax = 4000, health = 4000, stats = { 1, 2, 3, 4, 5 }, res = { 1, 2, 3, 4, 5, 6 } }, nil, true); P["#12"].at = 1000; P["#12"].cleanAt = 1000
  UI.Refresh()
  check(LPp.page.model.cover.text:GetText():find("^Stabled\nLast Seen: ") ~= nil and not LPp.page.model.cover.text:GetText():find("not recorded", 1, true) and LPp.last.healthMax == 4000, "stabled banner: 'Stabled' and 'Last Seen: <date of the latest scan>': " .. tostring(LPp.page.model.cover.text:GetText()))
  -- back to the live pet
  sl[1]:GetScript("OnClick")(sl[1])
  check(ST.view == nil and not LPp.last.stable and not LPp.page.model.cover:IsShown(), "current-pet slot returns to the live view (caveat hidden)")
  -- model released when hidden
  local cleared = 0; rawset(LPp.page.model, "ClearModel", function() cleared = cleared + 1 end)
  LPp.page.model:GetScript("OnHide")(LPp.page.model)
  check(cleared == 1, "3D model emptied when hidden")
  -- pruning only on a full scan
  infos[2] = nil
  ST.Scan(false); check(P["#12"] ~= nil, "partial scan keeps stored pets")
  ST.Scan(true); check(P["#12"] == nil, "full stable scan forgets pets that left the stable")
  -- API missing: everything stays quiet
  C_StableInfo = nil
  check(pcall(ST.Scan, true) and pcall(ST.UpdateBar) and pcall(ST.CaptureActive), "no stable API: no errors")
  check(ST.bar:IsShown() == false, "stable bar hidden when the client has no stable API")
end

-- ---------- Family-specific "unknown" warning ----------
do
  local cdb = ns.cdb
  local savedChecked = cdb.checkedFamilies
  cdb.checkedFamilies = {}
  -- derivation from the data
  local uni, specific, shared = {}, 0, 0
  for _, ab in ipairs(ns.Data.abilities) do for _, f in ipairs(ab.families) do if f ~= "ALL" then uni[f] = true end end end
  local nu = 0; for _ in pairs(uni) do nu = nu + 1 end
  local derivedOk = nu == 18
  for _, ab in ipairs(ns.Data.abilities) do
    local expect = ab.families[1] ~= "ALL" and #ab.families < nu
    if ns.FamilySpecific(ab) ~= expect then derivedOk = false end
    if expect then specific = specific + 1 else shared = shared + 1 end
  end
  check(derivedOk and specific > 0 and shared > 0, "family-specific = family list is a subset of the " .. nu .. " families (" .. specific .. " specific, " .. shared .. " shared)")
  check(ns.FamilySpecific(ns.byKey.growl) == false and ns.FamilySpecific(ns.byKey.bite) == true, "Growl (all families) is shared, Bite is family-specific")
  -- icon on greyed rows
  ns.opts.tab = "All"; ns.opts.separate = true; ns.opts.showMissing = true
  local function slotFor(key, wantKnown)
    for _, sl in ipairs(UI.rp.slots) do if sl:IsShown() and sl.entry and sl.entry.ab.key == key and (wantKnown == nil or (sl.entry.known and true or false) == wantKnown) then return sl end end
  end
  local function find(pred)
    for pg = 1, 40 do
      UI.SetPage(pg)
      for _, sl in ipairs(UI.rp.slots) do if sl:IsShown() and sl.entry and pred(sl) then return sl end end
    end
  end
  local spec = find(function(sl) return not sl.entry.known and ns.FamilySpecific(sl.entry.ab) end)
  check(spec ~= nil and spec.warn:IsShown(), "greyed family-specific row shows the warning icon while its families are unchecked")
  local sh = find(function(sl) return not sl.entry.known and not ns.FamilySpecific(sl.entry.ab) end)
  check(sh ~= nil and not sh.warn:IsShown(), "greyed shared ability never shows the icon")
  local txt = ns.UnknownText(spec.entry.ab)
  check(txt:find("Summon one to check", 1, true) and not txt:find("Beast Training", 1, true) and txt:find(spec.entry.ab.families[1], 1, true), "warning text lists the family names: " .. txt)
  check(ns.UnknownText(ns.byKey.growl) == nil, "no warning text for a shared ability")
  -- not ready: pet spellbook empty -> not checked yet
  local realHas = C_SpellBook.HasPetSpells
  C_SpellBook.HasPetSpells = function() return 0 end
  check(ns.CheckFamily() == false and not cdb.checkedFamilies.Bat, "spellbook not ready: family stays unchecked")
  C_SpellBook.HasPetSpells = realHas
  -- summon with the book closed / no trainer data: spellbook read only (internal partial state), no chat prompt, no trainer scan
  local savedType = trainerType
  trainerType = 0
  DEFAULT_CHAT_FRAME.lines = {}
  UI.main:Hide()
  fire("PET_UI_UPDATE")
  check(cdb.checkedFamilies.Bat == true, "summoning a Bat reads its spellbook: partial (internal) check only")
  check(#DEFAULT_CHAT_FRAME.lines == 0, "no chat note or prompt")
  check(ns.CheckFamily() == false, "a checked family is not re-read")
  local batAb, nonBat
  for _, ab in ipairs(ns.Data.abilities) do
    if ns.FamilySpecific(ab) then
      local hasBat = false
      for _, f in ipairs(ab.families) do if f == "Bat" then hasBat = true end end
      if hasBat then batAb = batAb or ab else nonBat = nonBat or ab end
    end
  end
  trainerType = savedType
  check(ns.UnknownState(batAb) == nil and ns.UnknownState(batAb) == nil, "a Bat having been out checks the Bat: its abilities drop the warning")
  check(ns.UnknownState(nonBat) ~= nil, "icon stays for an ability whose families are all still unchecked (" .. nonBat.name .. ")")
  local okRanks = true
  for _, ab in ipairs(ns.Data.abilities) do
    if ns.FamilySpecific(ab) and ns.petNow[ab.key] then
      local inBat = false; for _, f in ipairs(ab.families) do if f == "Bat" then inBat = true end end
      if inBat and not ns.IsKnown(ab.key, ns.petNow[ab.key]) then okRanks = false end
    end
  end
  check(okRanks, "ranks the Bat has for its family-specific abilities are recorded as known")
  UI.SetTab("Family") -- abilities of families that are still unchecked only appear on the Family-Specific tab
  UI.SetPage(1)
  local stillShown, goneShown, goneGrey
  find(function(sl) if not sl.entry.known and ns.UnknownState(sl.entry.ab) ~= nil then stillShown = sl.warn:IsShown(); return true end end)
  find(function(sl) if not sl.entry.known and ns.FamilySpecific(sl.entry.ab) and ns.UnknownState(sl.entry.ab) == nil then goneShown = sl.warn:IsShown(); goneGrey = sl.icon:IsDesaturated(); return true end end)
  local batUnlearnedNoWarn = true
  for _, ab in ipairs(ns.Data.abilities) do
    local hasBat = false; for _, f in ipairs(ab.families) do if f == "Bat" then hasBat = true end end
    if ns.FamilySpecific(ab) and hasBat and ns.UnknownState(ab) ~= nil then batUnlearnedNoWarn = false end
  end
  check(stillShown == true and (goneShown == false or (goneShown == nil and batUnlearnedNoWarn)), "after the check: warning gone for Bat abilities, kept for unchecked families")
  check(PetbookCharDB.checkedFamilies.Bat == true, "checked family persisted in the character SavedVariables")
  UI.SetPage(1)
  cdb.checkedFamilies = savedChecked
end

-- ---------- feedback round: data, right page, left page ----------
do
  local FU, W = ns.FamUI, ns.W
  -- no bracketed annotation anywhere in tooltip text
  local brackets = 0
  for _, ab in ipairs(ns.Data.abilities) do
    if ab.text and ab.text:find("[", 1, true) then brackets = brackets + 1 end
    for _, r in ipairs(ab.ranks) do
      for _, k in ipairs({ "text", "effect", "tip" }) do if type(r[k]) == "string" and r[k]:find("[", 1, true) then brackets = brackets + 1 end end
    end
  end
  check(brackets == 0, "no ability text contains '[' (" .. brackets .. ")")

  -- coordinates
  check(ns.CoordText({ map = 1435, x = 45.2, y = 61.8 }) == "45.2, 61.8" and ns.CoordText({}) == "-", "CoordText formats a pin, a dash without one")
  local skinSrc, detSrc = FU.frame.skin.src, UI.ws.src
  check(skinSrc.headers.coords ~= nil and skinSrc.rows[1].coords ~= nil, "left-page skin Sources table has a Coordinates column")
  check(detSrc.headers.coords == nil and detSrc.rows[1].coords == nil, "right-page Sources table has no Coordinates column")
  do
    local order = {}
    local x = -1
    -- column order from the header anchors
    for _, key in ipairs({ "name", "family", "level", "coords", "zone" }) do order[#order + 1] = key end
    check(table.concat(skinSrc.cols, ",") == "name,family,level,coords,zone", "skin Sources columns: Name, Family, Level, Coordinates, Zone")
    for _, t in ipairs({ skinSrc, detSrc }) do
      local which = t == skinSrc and "skin" or "right-page"
      local sum, bad = 0, {}
      for _, key in ipairs(t.cols) do sum = sum + (t.colW[key] or 0) end
      for _, key in ipairs(t.cols) do
        local titles = { name = "Name", family = "Family", level = "Level", coords = "Coordinates", zone = "Zone" }
        local need = #titles[key] * 6 + 8
        for _, b in ipairs(t.list or {}) do
          local txt = ({ name = b.name, family = b.family or (t.info and t.info.family), level = ns.LevelText(b), coords = ns.CoordText(b), zone = ns.ZoneText(b) })[key] or ""
          need = math.max(need, #txt * 6)
        end
        if (t.colW[key] or 0) < need then bad[#bad + 1] = key .. " " .. tostring(t.colW[key]) .. "<" .. need end
      end
      local shown = {}; for _, key in ipairs(t.cols) do shown[#shown + 1] = key .. "=" .. tostring(t.colW[key]) end
      check(#bad == 0 and math.abs(sum - (t.inner or 0)) <= #t.cols, which .. " Sources columns fit every value and the headers, summing to the table width (" .. table.concat(shown, " ") .. "; inner " .. tostring(t.inner) .. ")" .. (#bad > 0 and ": " .. table.concat(bad, ", ") or ""))
      local ell = {}
      for _, row in ipairs(t.rows) do if row.c then for _, key in ipairs(t.cols) do local x = row[key]:GetText() or ""; if x:find("...", 1, true) then ell[#ell + 1] = key .. ":" .. x end end end end
      check(#ell == 0, which .. " Sources rows show no ellipsis" .. (#ell > 0 and ": " .. table.concat(ell, ", ") or ""))
    end
  end
  -- duplicate names: each row's own zone opens its own entry
  local dupNames, dupChecked, dupBad = {}, 0, 0
  for _, f in ipairs(ns.Families) do for _, e in ipairs(FU.FlatSkins(f)) do for _, c in ipairs(e.skin.creatures) do
    dupNames[c.name] = dupNames[c.name] or {}; dupNames[c.name][#dupNames[c.name] + 1] = c
  end end end
  for name, list in pairs(dupNames) do
    local zones = {}
    for _, c in ipairs(list) do if c.npc then zones[c.zone or ""] = true end end
    local nz = 0; for _ in pairs(zones) do nz = nz + 1 end
    if nz > 1 then
      for _, c in ipairs(list) do
        if c.npc then
          dupChecked = dupChecked + 1
          local got = ns.FamilyEntryFor(c.npc, c.zone)
          if not got or got.creature ~= c then dupBad = dupBad + 1 end
        end
      end
    end
  end
  check(dupChecked > 0 and dupBad == 0, "same-name creatures in different zones each resolve to their own row (" .. dupChecked .. " rows, " .. dupBad .. " wrong)")
  local sc = dupNames["Sand Crawler"]
  if sc then
    local z = {}; for _, c in ipairs(sc) do z[#z + 1] = tostring(c.zone) .. " " .. ns.LevelText(c) .. " " .. (ns.CoordText(c) ~= "" and ns.CoordText(c) or "no pin") end
    out("      Sand Crawler rows: " .. table.concat(z, " | "))
  end

  -- abilities boxes: active only, rank counter
  local allActive, maxN = true, 0
  for _, f in ipairs(ns.Families) do
    local l = FU.FamilyAbilities(f); maxN = math.max(maxN, #l)
    for _, ab in ipairs(l) do if ab.kind ~= "Active" then allActive = false end end
  end
  check(allActive and maxN <= 6, "family/skin Abilities boxes list active abilities only (max " .. maxN .. ")")
  local bite = ns.byKey.bite
  local box = FU.frame.grid.abilities
  FU.OpenFamily(ns.Families[1])
  local item
  for _, b in ipairs(box.items) do if b:IsShown() and b.ab and #b.ab.ranks > 1 then item = b; break end end
  check(item and item.name:GetText():find("(" .. (ns.HighestKnown(item.ab.key) or 0) .. "/" .. #item.ab.ranks .. " Ranks Known)", 1, true) ~= nil, "ranked ability shows '(X of Y Ranks Known)': " .. tostring(item and item.name:GetText()))
  do
    -- two columns x three rows: each entry is wide enough for its name and rank counter
    local slots, overlap = 0, false
    local seen, xs, ys = {}, {}, {}
    for _, b in ipairs(box.items) do
      if b:IsShown() then
        slots = slots + 1
        local p = b._pt; local key = tostring(p and p[4]) .. "," .. tostring(p and p[5])
        if seen[key] then overlap = true end; seen[key] = true
        xs[p and p[4]] = true; ys[p and p[5]] = true
      end
    end
    local nx, ny = 0, 0; for _ in pairs(xs) do nx = nx + 1 end; for _ in pairs(ys) do ny = ny + 1 end
    check(nx == 2 and ny == 3 and not overlap, "Abilities box: " .. nx .. " columns x " .. ny .. " rows of distinct slots (" .. tostring(overlap and "overlap" or "no overlap") .. ")")
  end

  do
    -- the longest entry (Demoralizing Screech with its rank counter) fits its column at every window size
    local carrion
    for _, f in ipairs(ns.Families) do if f.key == "carrionbird" then carrion = f end end
    for _, r in ipairs({ { 1280, 720 }, { 1920, 1080 } }) do
      UIParent:SetSize(r[1], r[2]); UI.Layout()
      FU.OpenFamily(carrion)
      local box, widest, room, tooBig = FU.frame.grid.abilities, 0, 0, nil
      for _, b in ipairs(box.items) do
        if b:IsShown() then
          widest = math.max(widest, b.name:GetStringWidth()); room = b:GetWidth() - 23
          if b.name:GetText():find("Demoralizing Screech", 1, true) then tooBig = b.name:GetText() end
        end
      end
      local _, size = box.items[1].name:GetFont()
      check(tooBig and tooBig:find("(%d/%d Ranks Known)") and widest <= room and size >= 8, string.format("%dx%d: '%s' fits its Abilities column (%.0f of %.0f px, font %.1f)", r[1], r[2], tooBig and tooBig:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or "?", widest, room, size))
    end
    UIParent:SetSize(1920, 1080); UI.Layout()
    FU.Back()
  end

  -- skin tile order
  local sortOk, lastOk = true, true
  for _, f in ipairs(ns.Families) do
    local l = FU.FlatSkins(f)
    for i = 2, #l do
      if l[i - 1].last and not l[i].last then sortOk = false end
      if l[i - 1].last == l[i].last and (l[i - 1].level > l[i].level or (l[i - 1].level == l[i].level and l[i - 1].skin.name > l[i].skin.name)) then lastOk = false end
    end
  end
  check(sortOk, "skin tiles: skins whose sources are all Rare/Elite come last")
  check(lastOk, "skin tiles: lowest level ascending, then name")

  -- family boxes
  view = "list"; FU.Update()
  local fb = FU.frame.list.boxes[1]
  local fam = fb.fam
  local shown, nonzero = 0, 0
  for _, it in ipairs(fb.stats.items) do if it:IsShown() then shown = shown + 1 end end
  for _, k in ipairs({ "dmg", "armor", "health" }) do if fam[k] and fam[k] ~= 0 then nonzero = nonzero + 1 end end
  check(fb.stats ~= nil and shown == nonzero, "family box: one role icon per non-zero stat (" .. shown .. " = " .. nonzero .. ")")
  check(fb.role:GetText() == FU.RoleWord(fam), "family box: coloured role word")
  check(fb.ability:GetText() == fam.ability and fb.summary:GetText() == fam.summary, "family box: unique ability name and description in the right half")
  check(fb.icon._pt and fb.icon._pt[1] == "LEFT" and fb.icon._pt[3] == "LEFT", "ability block anchored from the box's left edge at a fixed x")
  local zeroOk = true
  for _, b in ipairs(FU.frame.list.boxes) do if b:IsShown() then
    for i, it in ipairs(b.stats.items) do
      local k = ({ "dmg", "armor", "health" })[i]
      if (not b.fam[k] or b.fam[k] == 0) and it:IsShown() then zeroOk = false end
    end
  end end
  check(zeroOk, "no role icon for a 0% stat")
  local fixed = true
  for _, b in ipairs(FU.frame.list.boxes) do if b:IsShown() then
    for i, it in ipairs(b.stats.items) do
      if not (it._pt and it._pt[4] == (i - 1) * 38) then fixed = false end
    end
  end end
  check(fixed, "families list: role icons sit in three fixed slots (damage, armor, health), neutral stats leave their slot empty")

  -- breadcrumb backdrop
  local c = FU.frame.crumb
  c._w = 330
  FU.SetCrumb({ { "Active Pet" }, { "Pet Families" }, { "Wolf" }, { "Charcoal Black Wolf" } })
  local w1 = c.bg._w
  FU.SetCrumb({ { "Active Pet" }, { "Pet Families" } })
  local w2 = c.bg._w
  check(w1 and w2 and w2 < w1 and w1 <= 330, "breadcrumb backdrop follows the visible crumbs (" .. tostring(w2) .. " < " .. tostring(w1) .. ", max 330)")
  c._w = 150
  FU.SetCrumb({ { "Active Pet" }, { "Pet Families" }, { "Wolf" }, { "Charcoal Black Wolf" } })
  check(c.parts[4].label:GetText():find("%.%.%.$") ~= nil and c.bg._w <= 150, "a trail too long for the space truncates the last crumb with an ellipsis: " .. c.parts[4].label:GetText())
  c._w = nil

  -- no-pet group centred
  local h = FU.frame.home
  check(h.group ~= nil and h.group._pt and h.group._pt[1] == "CENTER" and (h.group._pt[4] or 0) == 0 and (h.group._pt[5] or 0) == 0, "no-pet group is centred in the page")

  -- pet header fonts
  check(LP.page.name._fo == "GameFontNormalHuge" and LP.page.sub._fo == "GameFontHighlight", "pet header: gold huge name, highlighted level line")

  do
    local slot = UI.rp.slots[1]
    local r1, g1 = slot.name:GetTextColor()
    local r2 = slot.sub:GetTextColor()
    local lr = UI.rp.title:GetTextColor()
    check(r1 < 0.5 and g1 < 0.5 and r2 < 0.5, string.format("right-page grid entries keep the dark ink (%.2f, %.2f)", r1, g1))
    check(lr > 0.9, string.format("right-page title uses the gold label colour (%.2f)", lr))
  end
  do
    local fb = FU.frame.list.boxes[1]
    local it = fb.stats.items[1]
    local pct = it.pct:GetText() or ""
    check(it._w == 36 and it._h == 48 and it.icon._w == 36 and it.pct._pt[1] == "TOP" and it.pct._pt[2] == it.icon, "families list: role icons are 36 px with the percentage underneath (" .. tostring(it._w) .. "x" .. tostring(it._h) .. ")")
    check(pct == "" or pct:match("^[+-]%d+%%$") ~= nil, "role icon percentage format unchanged: " .. pct)
    check(fb.summary._wrap == true and fb.summary._maxLines == 3, "unique ability description wraps up to 3 lines")
    do
      local b = FU.frame.list.boxes[1]
      local d, sp = b.dietBox, b.stats._pt
      local split = b.icon._pt[4]
      local dp = d._pt
      local np = b.name._pt
      local g1, g2 = np[4], sp[4] - (np[4] + b.name:GetWidth())
      local g3, g4 = (dp[4] - d._w) - (sp[4] + b.stats:GetWidth()), split - dp[4]
      check(dp[1] == "TOPRIGHT" and d._w == 80 and np[4] >= 10 and np[4] <= 12 and g2 >= 4 and math.abs(g3 - 4) < 0.01 and math.abs(g4 - 4) < 0.01,
        string.format("diet column is a fixed 80 px; name inset %.1f; name to role slots %.1f; role slots to diet %.1f; diet to ability column %.1f", np[4], g2, g3, g4))
      check(np[1] == "LEFT" and np[3] == "LEFT" and np[4] >= 4 and np[5] > 0, "name/role column is left-aligned, its pair centred on the row's vertical centre")
      check(sp[1] == "TOPLEFT" and sp[2] == b and sp[3] == "TOPLEFT" and sp[4] >= np[4] + (b.name:GetWidth() or 0),
        "role-icon slots sit to the right of the name/role column (x " .. tostring(sp[4]) .. ", name column ends " .. tostring(np[4] + (b.name:GetWidth() or 0)) .. ")")
      local bh = b._h or 0
      local border = 8
      check(sp[5] == -(border + 3) and math.abs(dp[5] - (sp[5] + border)) < 0.01,
        "the role icons and Feed Pet border sit 3 px under the row's top edge, level with each other (bh " .. bh .. ", top " .. tostring(-sp[5]) .. ")")
      local frame = d.border._w or 0
      check(d.text._wrap == true and d.text._maxLines == 3 and math.abs(frame - 52) < 0.01 and math.abs((d.icon._w or 0) - frame * 36 / 64) < 0.01,
        string.format("diet: quickslot border %.1f px (unchanged) with the Feed Pet icon %.1f px inside it; food types wrap on up to 3 lines", frame, d.icon._w or 0))
      check(d.border:GetTexture() == "Interface\\Buttons\\UI-Quickslot2", "diet: Feed Pet icon uses the regular icon border, not the spellbook frame")
      local bear
      for _, x in ipairs(FU.frame.list.boxes) do if x.fam and x.fam.key == "bear" then bear = x end end
      check(bear == nil or bear.dietBox.text:GetText() == "All", "omnivores (Bear) read All under the Feed Pet icon")
    end
    check(FU.frame.grid.head._h == 50 and FU.frame.skin.head._h == 50, "family/skin role bars are 50 px tall, fitting icon + percentage")
    local last = FU.frame.crumb and FU.frame.crumb.parts and FU.frame.crumb.parts[FU.frame.crumb.n].label
    check(last == nil or (last._w or 0) > 0, "breadcrumb last crumb has a non-zero width")
  end
  do
    local st = UI.ws.strip
    local saved = UI.current
    for _, r in ipairs({ { 1280, 720 }, { 1920, 1080 } }) do
      UIParent:SetSize(r[1], r[2]); UI.Layout()
      -- the longest name with a rank, for a family that cannot learn it
      local pick
      for _, ab in ipairs(ns.Data.abilities) do if ab.name == "Demoralizing Screech" then pick = ab end end
      UI.ShowDetails(pick, #pick.ranks)
      local status = st.status:GetText()
      local lp, cp = st.level._pt, st.cost._pt
      local chained = lp[1] == "RIGHT" and lp[2] == st.status and lp[3] == "LEFT" and lp[4] <= -10
        and cp[1] == "RIGHT" and cp[2] == st.level and cp[3] == "LEFT" and cp[4] <= -10
      local sw = (0.957 - 0.528) * UI.size.w   -- the mock does not size frames from their anchors
      local room = sw - 10 - st.status:GetStringWidth() - 20 - st.level:GetStringWidth() - 20 - st.cost:GetStringWidth() - 10 - st.nameX
      local need = st.name:GetStringWidth()
      local _, size = st.name:GetFont()
      check(chained and (status == "Learned" or status == "Not Learned") and need <= room + 1 and size >= 8,
        string.format("%dx%d: status '%s'; '%s' fits between the icon and Cost (%.0f of %.0f px, font %.1f)", r[1], r[2], status, st.name:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), need, room, size))
    end
    UIParent:SetSize(1920, 1080); UI.Layout()
  end
  -- Beast Training button
  local bt = LP.page.calc.beastTraining
  local attrs = { bt:GetAttribute("type"), bt:GetAttribute("spell") }
  check(bt._tmpl == "UIPanelButtonTemplate,SecureActionButtonTemplate" and attrs[1] == "spell" and (attrs[2] == 5149 or attrs[2] == "Beast Training"), "Beast Training button is secure, type spell: " .. tostring(bt._tmpl) .. " / " .. tostring(attrs[2]))
  local clicks = bt._clicks or {}
  local up, down = false, false
  for _, c in ipairs(clicks) do if c:find("Up", 1, true) then up = true end if c:find("Down", 1, true) then down = true end end
  check(up and down, "Beast Training listens for both key-up and key-down clicks (" .. table.concat(clicks, ", ") .. ")")
  check(attrs[2] == 5149, "Beast Training casts spell 5149 by ID, not by name: " .. tostring(attrs[2]))
  check(LP.page.calc.button:GetText() == "Close Planner" or LP.page.calc.button:GetText() == "Open Planner", "planner button reads Open/Close Planner: " .. tostring(LP.page.calc.button:GetText()))
  check(bt:GetText() == "Beast Training", "Beast Training button label: " .. tostring(bt:GetText()))
  local slot = LP.page.calc.btSlot
  local a1, a2 = slot._pt, LP.page.calc.button._pt
  local sameCol = a1 and a2 and a1[3] == a2[3] and a1[4] == a2[4]
  check(a1 and a1[1] == "BOTTOMRIGHT" and a2 and a2[1] == "BOTTOMRIGHT" and sameCol and a2[5] == a1[5] + bt:GetHeight() + 4, "Beast Training's slot sits at the bottom, the Build Planner button directly above it (" .. tostring(a1 and a1[5]) .. " / " .. tostring(a2 and a2[5]) .. ")")

  -- the secure button must not be a descendant of Petbook's window, or the window could not be hidden in combat
  local anc, inside = bt, false
  while type(anc) == "table" do if anc == UI.main then inside = true end; anc = rawget(anc, "_parent") end
  check(rawget(bt, "_parent") == UIParent and not inside, "the secure Beast Training button is parented to UIParent, outside Petbook's window")
  local drv
  for _, d in ipairs(stateDrivers) do if d[1] == bt then drv = d end end
  check(drv and drv[2] == "visibility" and drv[3]:find("[combat] hide", 1, true), "combat hides the button through a visibility state driver")
  check(bt._pt and bt._pt[2] == UIParent and bt._pt[4] == slot:GetRight() and bt._pt[5] == slot:GetBottom(), "the button is anchored to UIParent over its slot, never to the window")

  local realKnown = C_SpellBook.IsSpellKnown
  UI.main:Show()
  C_SpellBook.IsSpellKnown = function(id) return id ~= 5149 end
  LP.SetupBeastTraining(); check(not bt:IsShown(), "hidden for a character without Beast Training")
  C_SpellBook.IsSpellKnown = function() return true end
  LP.SetupBeastTraining(); check(bt:IsShown(), "shown once the spell is known and the window is open")
  UI.main:Hide(); check(not bt:IsShown(), "closing the window hides the button")
  UI.main:Show(); check(bt:IsShown(), "opening the window shows it again")
  C_SpellBook.IsSpellKnown = realKnown

  -- in combat: the window opens and closes with no protected call, and the secure button is never touched
  local blocked = 0
  local realShow, realHide = rawget(bt, "Show"), rawget(bt, "Hide")
  rawset(bt, "Show", function(self, ...) if combat then blocked = blocked + 1 end return realShow(self, ...) end)
  rawset(bt, "Hide", function(self, ...) if combat then blocked = blocked + 1 end return realHide(self, ...) end)
  rawset(bt, "SetPoint", function() if combat then blocked = blocked + 1 end end)
  combat = true
  LP.SetupBeastTraining()
  check(bt:GetAttribute("spell") == attrs[2], "in combat the secure attributes are left alone")
  UI.main:Hide(); UI.main:Show(); UI.main:Hide()
  UI.Layout(); UI.main:Show(); UI.main:Hide()
  check(blocked == 0 and not UI.main:IsShown(), "the window opens, lays out and closes in combat without touching the protected button")
  combat = false
  fire("PLAYER_REGEN_ENABLED")
  check(not bt:IsShown(), "after combat the button stays hidden while the window is closed")
  UI.main:Show(); fire("PLAYER_REGEN_ENABLED")
  check(bt:IsShown(), "after combat the button returns with the open window")
  UI.main:Hide()
  rawset(bt, "Show", realShow); rawset(bt, "Hide", realHide); rawset(bt, "SetPoint", nil)
end

  do
    -- the left block holds the longest family name at the final name font, the three role slots and the diet column
    local FU = ns.FamUI
    for _, r in ipairs({ { 1280, 720 }, { 1920, 1080 } }) do
      UIParent:SetSize(r[1], r[2]); UI.Layout()
      if FU.btn and FU.btn._s and FU.btn._s.OnClick then FU.btn._s.OnClick(FU.btn) end
      UI.Layout()
      local b = FU.frame.list.boxes[1]
      local split = b.icon._pt[4]
      local saved = b.name:GetText()
      local nameW, longest = 0, ""
      for _, fam in ipairs(ns.Families) do
        b.name:SetText(fam.name)
        local v = b.name:GetStringWidth()
        if v > nameW then nameW, longest = v, fam.name end
      end
      b.name:SetText(saved)
      local slots = b.stats:GetWidth()
      local diet = b.dietBox._w
      local gap = b.name._pt[4]
      local nameEnd = b.name._pt[4] + b.name:GetWidth()
      local need = nameEnd + 2 + slots + 4 + diet + 4
      local _, size = b.name:GetFont()
      local aligned, rolesRight = true, b.stats._pt[4]
      for _, x in ipairs(FU.frame.list.boxes) do
        if x.icon._pt[4] ~= split then aligned = false end
        if math.abs(x.stats._pt[4] - rolesRight) > 0.01 then aligned = false end
      end
      local want = math.floor(b:GetWidth() * 0.625 + 0.5)
      local _, roleSize = b.role:GetFont()
      check(need <= split + 0.01 and nameW <= b.name:GetWidth() + 0.01 and split == want and aligned and size >= roleSize,
        string.format("%dx%d: ability column starts at %d px (%.1f%% of %.1f); left block fits '%s' %.0f px (name font %.1f) + slots %.0f + diet %.0f + fixed gaps (name inset %.1f) = %.0f; aligned %s",
          r[1], r[2], split, 100 * split / b:GetWidth(), b:GetWidth(), longest, nameW, size, slots, diet, gap, need, tostring(aligned)))
      FU.Back()
    end
    UIParent:SetSize(1920, 1080); UI.Layout()
  end

-- ---------- round: portrait border, ability text centring, diet lines ----------
do
  local pg = ns.LeftPage.page
  local bw, iw = pg.famBorder._w or 0, pg.famIcon._w or 0
  local bp = pg.famBorder._pt
  local ip = pg.famIcon._pt
  local concentric = ip and ip[1] == "CENTER" and ip[2] == pg.famBorder and ip[3] == "CENTER" and (ip[4] or 0) == 0 and (ip[5] or 0) == 0
  check(bp[1] == "CENTER" and concentric and math.abs(iw - bw * 36 / 64) < 0.01,
    string.format("active pet portrait: quickslot border %.1f px keeps its size, icon %.1f px is centred inside it", bw, iw))
  local FU = ns.FamUI
  UIParent:SetSize(1280, 720); UI.Layout()
  if FU.btn and FU.btn._s and FU.btn._s.OnClick then FU.btn._s.OnClick(FU.btn) end
  UI.Layout()
  local turtle
  for _ = 1, 3 do
    for _, b in ipairs(FU.frame.list.boxes) do if b.fam and b.fam.key == "turtle" then turtle = b end end
    local lp = FU.frame.list.pager
    if lp.next and lp.next._s and lp.next._s.OnClick then lp.next._s.OnClick(lp.next) end
  end
  check(turtle and turtle.dietBox.text:GetText() == "Fish, Fruit, Fungus, Raw Fish" and turtle.dietBox.text._maxLines == 3,
    "Turtle diet text is complete and may use 3 lines (font " .. tostring(turtle and select(2, turtle.dietBox.text:GetFont())) .. ")")
  local centred = true
  for _, b in ipairs(FU.frame.list.boxes) do
    local top
    for _, q in ipairs(b.ability._pts or {}) do if q[1] == "TOPLEFT" and q[2] == b.icon then top = q end end
    if not top then centred = false end
  end
  check(centred, "unique-ability text block is anchored from the ability icon (centred from its measured height)")
  FU.Back()
end

-- ---------- ability description wraps; Beast Training toggle ----------
do
  local FU = ns.FamUI
  UIParent:SetSize(1280, 720); UI.Layout()
  if FU.btn and FU.btn._s and FU.btn._s.OnClick then FU.btn._s.OnClick(FU.btn) end
  UI.Layout()
  local ok, why = true, {}
  for _, b in ipairs(FU.frame.list.boxes) do
    if b.fam then
      local sm = b.summary
      local w = rawget(sm, "_w")
      local split = b.icon._pt[4]
      local want = b:GetWidth() - split - (b.icon._w or 26) - 7 - 10
      local top
      for _, q in ipairs(sm._pts or {}) do if q[1] == "TOPLEFT" and q[2] == b.ability then top = q end end
      if not w or w < 60 or math.abs(w - want) > 0.5 then ok = false; why[#why + 1] = b.fam.name .. " width " .. tostring(w) .. "/" .. string.format("%.1f", want) end
      if sm._wrap ~= true then ok = false; why[#why + 1] = b.fam.name .. " wrap off" end
      if sm._maxLines ~= 3 then ok = false; why[#why + 1] = b.fam.name .. " maxlines " .. tostring(sm._maxLines) end
      if not top then ok = false; why[#why + 1] = b.fam.name .. " not under ability name" end
    end
  end
  check(ok, "unique-ability description has its fixed width, wraps, up to 3 lines" .. (ok and "" or ": " .. table.concat(why, "; ")))
  FU.Back()
end
do
  local bt = ns.LeftPage.page.calc.beastTraining
  local pre = bt and bt._s and bt._s.PreClick
  check(pre ~= nil and bt:GetText() == "Beast Training", "Beast Training button has a PreClick toggle and reads 'Beast Training'")
  if pre then
    local savedTrainer, savedHide = _G.ClassTrainerFrame, _G.HideUIPanel
    local hidden = 0
    local trainer = newRegion(); local shown = true
    trainer.IsShown = function() return shown end
    trainer.Hide = function() shown = false end
    _G.ClassTrainerFrame = trainer
    _G.HideUIPanel = function(f) hidden = hidden + 1; f:Hide() end
    UI.main:Show()
    pre(bt, "LeftButton", false)   -- act-on-release phase (ActionButtonUseKeyDown off)
        check(not shown and hidden == 1 and bt:GetAttribute("type") == nil and UI.main:IsShown(), "trainer open: click closes it, no cast, Petbook stays open")
    pre(bt, "LeftButton", false)
    check(bt:GetAttribute("type") == "spell" and bt:GetAttribute("spell") == 5149 and UI.main:IsShown(), "trainer closed: click casts Beast Training, Petbook stays open")
    pre(bt, "LeftButton", true)    -- the non-acting phase changes nothing
    check(bt:GetAttribute("type") == "spell", "the non-acting click phase leaves the cast alone")
    _G.ClassTrainerFrame, _G.HideUIPanel = savedTrainer, savedHide
  end
end

-- ---------- open/close and paging: nothing accumulates, models are unloaded ----------
do
  local models, loadedNow = {}, {}
  for _, f in ipairs(allFrames) do
    if rawget(f, "_kind") == "PlayerModel" then
      models[#models + 1] = f
      rawset(f, "ClearModel", function(self) loadedNow[self] = nil end)
      rawset(f, "SetDisplayInfo", function(self, id) loadedNow[self] = id end)
    end
  end
  local FU = ns.FamUI
  local timers = 0
  local realAfter = C_Timer.After
  C_Timer.After = function(d, fn) timers = timers + 1; return realAfter(d, fn) end

  local function countTables()
    local seen, n = { [ns.Data] = true, [ns.Families] = true, [_G] = true }, 0
    local function walk(t)
      if seen[t] then return end
      seen[t] = true; n = n + 1
      for k, v in pairs(t) do
        if type(k) ~= "string" or k:sub(1, 1) ~= "_" then   -- "_" keys are mock bookkeeping, not addon state
          if type(v) == "table" then walk(v) end
          if type(k) == "table" then walk(k) end
        end
      end
    end
    walk(ns)
    return n
  end
  local function hookCount()
    local n = 0
    for _, f in ipairs(allFrames) do for _, l in pairs(rawget(f, "_hooks") or {}) do n = n + #l end end
    return n
  end
  local function callbackCount() local n = 0; for _ in pairs(panelCallbacks) do n = n + 1 end; return n end
  local function eventCount() local n = 0; for _ in pairs(events) do n = n + 1 end; return n end

  local function cycle()
    UI.main:Show()
    for _, tab in ipairs(ns.TABS) do UI.SetTab(tab); for pg = 1, 6 do UI.SetPage(pg) end end
    UI.SetTab("All"); UI.SetPage(1)
    FU.Back()
    for _, fam in ipairs(ns.Families) do
      FU.OpenFamily(fam)
      local g = FU.frame.grid
      for _ = 1, 6 do g.wheel:GetScript("OnMouseWheel")(g.wheel, -1) end
      for _ = 1, 6 do g.wheel:GetScript("OnMouseWheel")(g.wheel, 1) end
      local first = fam.models[1] and fam.models[1].skins[1]
      if first then FU.OpenSkin(first) end
    end
    FU.Back()
    UI.main:Hide()
    -- the client hides every descendant with its ancestor and fires OnHide on each
    for _, m in ipairs(models) do local h = m:GetScript("OnHide"); if h then h(m) end end
  end

  for _ = 1, 3 do cycle() end   -- warm up: lazily built frames, pooled tables
  collectgarbage("collect")
  local base = { frames = #allFrames, tables = countTables(), hooks = hookCount(), callbacks = callbackCount(),
                 events = eventCount(), special = #UISpecialFrames, mem = collectgarbage("count") }
  timers = 0; cycle(); local perCycle = timers; timers = 0
  for _ = 1, 40 do cycle() end
  collectgarbage("collect")
  local now = { frames = #allFrames, tables = countTables(), hooks = hookCount(), callbacks = callbackCount(),
                events = eventCount(), special = #UISpecialFrames, mem = collectgarbage("count") }
  out(string.format("      40 open/close + paging cycles: frames %d -> %d, tables %d -> %d, memory %.0f -> %.0f KB, %d model frames",
    base.frames, now.frames, base.tables, now.tables, base.mem, now.mem, #models))
  check(now.frames == base.frames, "open/close and paging create no new frames")
  check(now.tables == base.tables, "open/close and paging leave the addon's table count unchanged")
  check(now.hooks == base.hooks and now.callbacks == base.callbacks and now.events == base.events and now.special == base.special,
    "no hooks, panel callbacks, events or special-frame entries pile up")
  check(timers / 40 == perCycle, "the one-frame-later model timer fires the same number of times every cycle (" .. perCycle .. ")")
  check(next(loadedNow) == nil, "every model frame is unloaded once the window is closed")
  check(now.mem - base.mem < 50, "memory stays flat across open/close cycles")
  check(#models >= 13, "model frames are pooled: " .. #models .. " in total (12 grid cells, the skin page, the pet)")
  C_Timer.After = realAfter
  UI.main:Show(); UI.SetTab("All"); UI.SetPage(1); FU.Back()
end

-- ---------- memory churn ----------
collectgarbage("collect"); local mb = collectgarbage("count")
for _ = 1, 200 do ns.BuildEntries("All", true, true); ns.BuildEntries("All", false, true); UI.Refresh() end
collectgarbage("collect"); local ma = collectgarbage("count")
out(string.format("      memory before %.0f KB, after 400 rebuilds + 200 refreshes %.0f KB", mb, ma))
check(ma - mb < 50, "no memory growth from repeated rebuilds/refreshes")

check(#addonErrors == 0 and UI.failed == nil, "no addon error was raised anywhere in the run: " .. table.concat(addonErrors, " | "))
out(string.format("\n%d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)
