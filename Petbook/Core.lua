-- Petbook: core data model, known-rank tracking, map pins, slash commands.
local ADDON, ns = ...

local issecret = issecretvalue or function() return false end
local function ok(v) return v ~= nil and not issecret(v) end
ns.ok = ok

ns.NAME = "Petbook"
ns.TABS = { "All", "Active", "Passive", "Family" }
ns.ICON = 1506460
local SUBDUED = "ff9d9d9d"

-- Official hunter pet family icons (Ability_Hunter_Pet_*). GetPetIcon() is preferred for the summoned pet.
local FAMILY_ICON = {
	Bat = "Interface\\Icons\\Ability_Hunter_Pet_Bat",
	Bear = "Interface\\Icons\\Ability_Hunter_Pet_Bear",
	["Bird of Prey"] = "Interface\\Icons\\Ability_Hunter_Pet_Owl",
	Boar = "Interface\\Icons\\Ability_Hunter_Pet_Boar",
	["Carrion Bird"] = "Interface\\Icons\\Ability_Hunter_Pet_Vulture",
	Cat = "Interface\\Icons\\Ability_Hunter_Pet_Cat",
	Crab = "Interface\\Icons\\Ability_Hunter_Pet_Crab",
	Crocolisk = "Interface\\Icons\\Ability_Hunter_Pet_Crocolisk",
	Fox = "Interface\\Icons\\Ability_Hunter_Pet_Fox",
	Gorilla = "Interface\\Icons\\Ability_Hunter_Pet_Gorilla",
	Hyena = "Interface\\Icons\\Ability_Hunter_Pet_Hyena",
	Raptor = "Interface\\Icons\\Ability_Hunter_Pet_Raptor",
	Scorpid = "Interface\\Icons\\Ability_Hunter_Pet_Scorpid",
	Spider = "Interface\\Icons\\Ability_Hunter_Pet_Spider",
	Tallstrider = "Interface\\Icons\\Ability_Hunter_Pet_TallStrider",
	Turtle = "Interface\\Icons\\Ability_Hunter_Pet_Turtle",
	["Wind Serpent"] = "Interface\\Icons\\Ability_Hunter_Pet_WindSerpent",
	Wolf = "Interface\\Icons\\Ability_Hunter_Pet_Wolf",
}
function ns.FamilyIcon(family)
	if GetPetIcon and UnitExists and UnitExists("pet") then
		local fam = UnitCreatureFamily and UnitCreatureFamily("pet")
		if not family or fam == family then
			local icon = GetPetIcon()
			if icon then return icon end
		end
	end
	return family and FAMILY_ICON[family] or nil
end


local DEFAULTS = { separate = true, showMissing = true, tab = "All", scale = 1, familyRole = false }

local db, cdb               -- PetbookDB (account), PetbookCharDB (character)
ns.byKey, ns.byName, ns.bySpell = {}, {}, {}

local function Print(msg) print("|cffd6a347Petbook:|r " .. msg) end
ns.Print = Print
-- Low-key one-line chat note: subdued grey, no popup, no sound.
local function Note(msg)
	local text = "|c" .. SUBDUED .. "[" .. ns.NAME .. "] " .. msg .. "|r"
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then DEFAULT_CHAT_FRAME:AddMessage(text) else print(text) end
end
ns.Note = Note

------------------------------------------------------------------------
-- Static data index
------------------------------------------------------------------------
local function lower(s) return type(s) == "string" and s:lower() or s end
function ns.BuildIndex()
	wipe(ns.byKey); wipe(ns.byName); wipe(ns.bySpell)
	for _, ab in ipairs(ns.Data.abilities) do
		ns.byKey[ab.key] = ab
		ns.byName[lower(ab.name)] = ab
		ab.maxRank = #ab.ranks
		for _, r in ipairs(ab.ranks) do
			if r.spell then ns.bySpell[r.spell] = { ab, r.r } end
		end
	end
end

------------------------------------------------------------------------
-- SavedVariables
------------------------------------------------------------------------
function ns.InitDB(acct, char)
	db = acct or {}
	cdb = char or {}
	db.o = db.o or {}
	for k, v in pairs(DEFAULTS) do if db.o[k] == nil then db.o[k] = v end end
	cdb.known = cdb.known or {}      -- [key][rank] = "pet" (in the pet's spellbook) | "chat" | "manual"
	cdb.petHas = cdb.petHas or {}    -- [key][rank] = true: one of your pets has had this rank in its spellbook
	cdb.unmark = cdb.unmark or {}    -- [key][rank] = true: you cleared this rank by hand (overrides pet sightings)
	cdb.checkedFamilies = cdb.checkedFamilies or {}  -- [family] = true once a pet of that family has been active and read
	cdb.plans = cdb.plans or {}      -- ["pet name|family"] = "bite:3,claw:2" (the Build Planner's build for that pet)
	cdb.builds = cdb.builds or {}    -- { { name = "...", plan = "bite:3,claw:2" }, ... } saved builds, A-Z
	if db.minimapAngle == nil then db.minimapAngle = 220 end
	if db.minimapHide == nil then db.minimapHide = false end
	ns.db, ns.cdb, ns.opts = db, cdb, db.o
	return db, cdb
end

------------------------------------------------------------------------
-- Known state
------------------------------------------------------------------------
local function rankTable(t, key, create)
	local x = t[key]
	if not x and create then x = {}; t[key] = x end
	return x
end

-- A rank one of your pets has in its spellbook is a rank you know, unless you cleared it by hand.
local function RecordPetRank(key, rank)
	rankTable(cdb.petHas, key, true)[rank] = true
	local u = cdb.unmark[key]
	if not (u and u[rank]) and not (cdb.known[key] and cdb.known[key][rank]) then ns.MarkKnown(key, rank, "pet") end
end

-- A rank counts as known when the chat said you learned it, you marked it by hand, or one of your pets has it in its spellbook
-- (unless you cleared it by hand).
function ns.IsKnown(key, rank)
	if not cdb then return false end
	local k = cdb.known[key]
	if k and k[rank] then return true, k[rank] end
	local u = cdb.unmark[key]
	local p = cdb.petHas[key]
	if p and p[rank] and not (u and u[rank]) then return true, "pet" end
	return false
end

------------------------------------------------------------------------
-- Family-specific abilities: any ability whose family list is a subset of all families (derived from Data.lua).
-- Until a pet of one of its families has been active, we cannot tell whether you know it, so the right page warns.
------------------------------------------------------------------------
local famUniverse, famCanon
local function universe()
	if famUniverse then return famUniverse end
	famUniverse, famCanon = {}, {}
	for _, ab in ipairs(ns.Data.abilities) do
		for _, f in ipairs(ab.families or {}) do
			if f ~= "ALL" and not famCanon[lower(f)] then famCanon[lower(f)] = f; famUniverse[#famUniverse + 1] = f end
		end
	end
	return famUniverse
end

-- The Family-Specific TAB lists abilities exactly one family can learn (Sonic Blast: Bat, Charge: Boar). Not the same rule as FamilySpecific,
-- which drives the "unknown" warning icon for anything not every family learns.
function ns.SingleFamily(ab)
	local fams = ab.families
	return fams ~= nil and #fams == 1 and fams[1] ~= "ALL"
end

function ns.FamilySpecific(ab)
	local fams = ab.families
	if not fams or #fams == 0 or fams[1] == "ALL" then return false end
	return #fams < #universe()
end

local function canonFamily(name) universe(); return famCanon[lower(name)] or name end
ns.CanonFamily = canonFamily

-- Family of the pet the book is showing (the live pet, or the stabled pet being viewed). nil when there is none.
function ns.ActiveFamily()
	local v = ns.Stable and ns.Stable.Viewed and ns.Stable.Viewed()
	local fam = v and v.family
	if not v and UnitExists and UnitExists("pet") and UnitCreatureFamily then fam = UnitCreatureFamily("pet") end
	if ok(fam) and type(fam) == "string" and fam ~= "" then return canonFamily(fam) end
end

-- Can a pet of this family learn the ability? With no pet there is nothing to filter by, so everything counts.
function ns.CanLearn(ab, family)
	if not family then return true end
	local fams = ab.families
	if not fams or fams[1] == "ALL" then return true end
	for _, f in ipairs(fams) do if f == family then return true end end
	return false
end

-- checkedFamilies[family] = true once a pet of that family has been out and its spellbook read. The warning applies to a family-specific
-- ability only while none of its families has been checked.
function ns.UnknownState(ab)
	if not cdb or not ns.FamilySpecific(ab) then return nil end
	for _, f in ipairs(ab.families) do
		if cdb.checkedFamilies[f] then return nil end
	end
	return "unchecked", ab.families
end


function ns.UnknownText(ab)
	local state, fams = ns.UnknownState(ab)
	if not state then return nil end
	if #fams == 1 then return "Unknown: you haven't had a " .. fams[1] .. " out yet. Summon one to check." end
	return "Unknown: none of its families has been out yet (" .. table.concat(fams, ", ") .. "). Summon one to check."
end

function ns.MarkKnown(key, rank, how)
	if not (ns.byKey[key] and rank) then return false end
	local t = rankTable(cdb.known, key, true)
	local changed = t[rank] ~= how
	t[rank] = how
	local u = cdb.unmark[key]; if u then u[rank] = nil end
	return changed
end

function ns.ToggleManual(key, rank)
	local known, how = ns.IsKnown(key, rank)
	if known then
		local t = cdb.known[key]
		if t then t[rank] = nil end
		if how == "pet" or (cdb.petHas[key] and cdb.petHas[key][rank]) then rankTable(cdb.unmark, key, true)[rank] = true end
		return false
	end
	ns.MarkKnown(key, rank, "manual")
	return true
end

-- Every rank of an ability that is not known, lower ranks included (Bite 4 known does not cover Bite 3).
function ns.MissingRanks(key, out)
	out = out or {}
	wipe(out)
	local ab = ns.byKey[key]
	if not ab then return out end
	for _, r in ipairs(ab.ranks) do
		if not ns.IsKnown(key, r.r) then out[#out + 1] = r.r end
	end
	return out
end

function ns.HighestKnown(key)
	local ab = ns.byKey[key]
	if not ab then return nil end
	for i = #ab.ranks, 1, -1 do
		if ns.IsKnown(key, ab.ranks[i].r) then return ab.ranks[i].r end
	end
	return nil
end

-- The rank a jump to an ability opens: the highest rank when you know them all, otherwise the highest MISSING rank you are high enough
-- to tame and learn (its lowest-level source is not above you), else the lowest missing rank.
function ns.TargetRank(ab)
	local level = ns.PlayerLevel()
	local first, best
	for _, r in ipairs(ab.ranks) do
		if not ns.IsKnown(ab.key, r.r) then
			first = first or r.r
			local lo = ns.LowestSourceLevel(r)
			if not lo or not level or level >= lo then best = r.r end
		end
	end
	if not first then return #ab.ranks end
	return best or first
end

-- Ranks known / total for what a tab holds: "All", "Active", "Passive", or "Family" (abilities exactly one family learns).
-- All / Abilities / Family-Specific count every rank of that tab's list (the list is not filtered by the pet);
-- Passives counts only what the pet's family can learn.
function ns.Progress(kind)
	local have, total = 0, 0
	local family = ns.ActiveFamily()
	for _, ab in ipairs(ns.Data.abilities) do
		if kind == "All" or ab.kind == kind or (kind == "Family" and ns.SingleFamily(ab)) then
			if kind ~= "Passive" or ns.CanLearn(ab, family) then
				for _, r in ipairs(ab.ranks) do
					total = total + 1
					if ns.IsKnown(ab.key, r.r) then have = have + 1 end
				end
			end
		end
	end
	return have, total
end

-- "learned", "unknown" (not learned and a family that could learn it has not been checked yet) or "unlearned".
function ns.StatusOf(ab, rank)
	if ns.IsKnown(ab.key, rank) then return "learned" end
	if ns.UnknownState(ab) then return "unknown" end
	return "unlearned"
end

-- The absolute lowest creature level that teaches a rank (all of its sources), nil when it has no creature source.
function ns.LowestSourceLevel(rd)
	local lo
	for _, b in ipairs(rd and rd.beasts or {}) do
		if b.min and (not lo or b.min < lo) then lo = b.min end
	end
	return lo
end

-- "Requires Level N": an unlearned rank whose lowest-level source creature is above the player's level. nil otherwise.
function ns.RequiresLevel(ab, rank, playerLevel)
	if ns.IsKnown(ab.key, rank) then return nil end
	local lo = ns.LowestSourceLevel(ns.RankData(ab, rank))
	playerLevel = playerLevel or ns.PlayerLevel()
	if lo and playerLevel and playerLevel < lo then return lo end
end

-- Zone key: the text after the last comma ("Deathknell, Tirisfal Glades" -> "tirisfal glades"), lower case.
local function zoneKey(z)
	if type(z) ~= "string" then return "" end
	return lower((z:match(",%s*([^,]+)%s*$") or z):match("^%s*(.-)%s*$"))
end

-- Which family catalog entry a source creature is: by NPC id and zone, so a creature listed in several zones opens its own zone's row.
-- Falls back to the NPC's first row. Returns { family, skin, creature } or nil. Built on first use.
local npcIndex
function ns.FamilyEntryFor(npc, zone)
	if not npcIndex then
		npcIndex = {}
		for _, fam in ipairs(ns.Families or {}) do
			for _, model in ipairs(fam.models or {}) do
				for _, skin in ipairs(model.skins or {}) do
					for _, cr in ipairs(skin.creatures or {}) do
						if cr.npc then
							local list = npcIndex[cr.npc]
							if not list then list = {}; npcIndex[cr.npc] = list end
							list[#list + 1] = { family = fam, skin = skin, creature = cr }
						end
					end
				end
			end
		end
	end
	local list = npc and npcIndex[npc]
	if not list then return nil end
	if zone then
		local key = zoneKey(zone)
		for _, e in ipairs(list) do if zoneKey(e.creature.zone) == key then return e end end
	end
	return list[1]
end

------------------------------------------------------------------------
-- Display list (pooled entry tables; no per-refresh garbage beyond the first build)
------------------------------------------------------------------------
local entryPool, entries = {}, {}
local sortedCache = {}
local function SortedAbilities(kind)
	local list = sortedCache[kind]
	if list then return list end
	list = {}
	for _, ab in ipairs(ns.Data.abilities) do
		if kind == "Family" then
			if ns.SingleFamily(ab) then list[#list + 1] = ab end
		elseif kind == "All" or ab.kind == kind then
			list[#list + 1] = ab
		end
	end
	table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
	sortedCache[kind] = list
	return list
end
ns.SortedAbilities = SortedAbilities

-- The trained-build strip: what the pet at your side has, as { abilities = {...}, passives = {...} }, each entry { ab, rank } sorted by
-- HIGHEST rank first, then alphabetically within the same rank. Filled in place (out is reused).
local function trainedOrder(a, b)
	if a.rank ~= b.rank then return a.rank > b.rank end
	return a.ab.name:lower() < b.ab.name:lower()
end
function ns.BuildTrained(map, out)
	out = out or {}
	out.abilities, out.passives = out.abilities or {}, out.passives or {}
	wipe(out.abilities); wipe(out.passives)
	for _, ab in ipairs(ns.Data.abilities) do
		local r = map and map[ab.key]
		if r then
			local list = ab.kind == "Passive" and out.passives or out.abilities
			list[#list + 1] = { ab = ab, rank = r }
		end
	end
	table.sort(out.abilities, trainedOrder)
	table.sort(out.passives, trainedOrder)
	return out
end

local function NewEntry(n)
	local e = entryPool[n]
	if not e then e = {}; entryPool[n] = e end
	e.ab, e.rank, e.known, e.how, e.missing, e.condensed, e.learn = nil, nil, nil, nil, nil, nil, nil
	return e
end

-- All / Abilities / Family-Specific list every ability of that tab, whatever pet is out; ranks this pet's family cannot learn are
-- flagged (e.learn == false, only when a pet is out). Passives keeps only what the pet's family can learn.
-- separate: one entry per rank (known, plus missing when showMissing).
-- condense: one entry per ability at its highest known rank; with showMissing an ability you know nothing of
-- shows greyed at rank 1, and e.missing carries how many ranks are still missing.
function ns.BuildEntries(kind, separate, showMissing)
	wipe(entries)
	local n = 0
	local family = ns.ActiveFamily()
	local familyTab = kind == "Family"
	if familyTab then showMissing = true end
	for _, ab in ipairs(SortedAbilities(kind)) do
		local learn = ns.CanLearn(ab, family)
		if learn or familyTab or kind == "All" or kind == "Active" then
			if separate then
				for _, r in ipairs(ab.ranks) do
					local known, how = ns.IsKnown(ab.key, r.r)
					if known or showMissing then
						n = n + 1
						local e = NewEntry(n)
						e.ab, e.rank, e.known, e.how, e.learn = ab, r.r, known, how, learn
						entries[n] = e
					end
				end
			else
				local hi = ns.HighestKnown(ab.key)
				local miss = 0
				for _, r in ipairs(ab.ranks) do if not ns.IsKnown(ab.key, r.r) then miss = miss + 1 end end
				if hi or showMissing then
					n = n + 1
					local e = NewEntry(n)
					e.ab, e.condensed, e.learn = ab, true, learn
					e.rank = hi or ab.ranks[1].r
					e.known = hi ~= nil
					e.missing = miss
					entries[n] = e
				end
			end
		end
	end
	return entries, n
end

function ns.RankData(ab, rank)
	for _, r in ipairs(ab.ranks) do if r.r == rank then return r end end
end

------------------------------------------------------------------------
-- Creature list for a rank: Wowhead-confirmed first, then by level
------------------------------------------------------------------------
local beastSorted = setmetatable({}, { __mode = "k" })
function ns.BeastsFor(rd)
	if not rd or not rd.beasts then return nil end
	local s = beastSorted[rd]
	if s then return s end
	s = {}
	for i, b in ipairs(rd.beasts) do s[i] = b end
	table.sort(s, function(a, b)
		local wa, wb = a.wh == true, b.wh == true
		if wa ~= wb then return wa end
		if (a.min or 0) ~= (b.min or 0) then return (a.min or 0) < (b.min or 0) end
		return a.name < b.name
	end)
	beastSorted[rd] = s
	return s
end

function ns.PlayerLevel()
	local l = UnitLevel and UnitLevel("player")
	if ok(l) and type(l) == "number" then return l end
	return nil
end

function ns.AboveLevel(b, level)
	level = level or ns.PlayerLevel()
	return level ~= nil and b.min ~= nil and level < b.min
end

function ns.LevelText(b)
	if not b.min then return "?" end
	if b.max and b.max ~= b.min then return b.min .. "-" .. b.max end
	return tostring(b.min)
end

-- The pin location for a creature (Wowhead Forever pin data), nil when it has none.
function ns.PinLocation(b)
	if b.map and b.x and b.y then return b.map, b.x, b.y end
	return nil
end

-- A dungeon source (inside a dungeon or the Excavation Site dungeon) carries dungeon = true in the data.
function ns.IsDungeon(b)
	return (b and b.dungeon) == true
end

-- A battleground source (Alterac Valley) carries bg = true in the data.
function ns.IsBattleground(b)
	return (b and b.bg) == true
end

-- Coordinates column: "45.2, 61.8" for a source with a pin, "(Dungeon)" for a dungeon, "(BG)" for a battleground,
-- "-" otherwise. Instanced sources show their marker even when a pin is recorded.
function ns.CoordText(b)
	if ns.IsDungeon(b) then return "(Dungeon)" end
	if ns.IsBattleground(b) then return "(BG)" end
	local map, x, y = ns.PinLocation(b or {})
	if not map then return "-" end
	return string.format("%.1f, %.1f", x, y)
end

-- Zone column: the zone text as stored, one canonical name per place.
function ns.ZoneText(b)
	local z = b and b.zone
	if type(z) ~= "string" then return "?" end
	return z
end

function ns.SetPin(b)
	local map, x, y = ns.PinLocation(b)
	if ns.IsBattleground(b) then map = nil end   -- no map pin for battleground sources, like dungeons
	if not map then
		Print("No usable coordinates for " .. b.name .. ".")
		return false
	end
	if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then
		Print("Map pins are not available in this client.")
		return false
	end
	if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(map) then
		Print("This map (" .. tostring(map) .. ") does not allow pins. Zone: " .. tostring(b.mapZone or b.zone))
		return false
	end
	local point = UiMapPoint.CreateFromCoordinates(map, x / 100, y / 100)
	C_Map.SetUserWaypoint(point)
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
	Print(string.format("Map pin set: %s, %s %.1f, %.1f", b.name, tostring(b.mapZone or b.zone), x, y))
	if ns.AboveLevel(b) then
		Note(string.format("%s (level %s) is above your level; you may not be able to tame it.", b.name, ns.LevelText(b)))
	end
	return true
end

------------------------------------------------------------------------
-- The pet at your side
------------------------------------------------------------------------
ns.petNow = {}         -- [key] = highest rank the pet at your side has

local function SetPetNow(key, rank)
	if not ns.petNow[key] or ns.petNow[key] < rank then ns.petNow[key] = rank end
end

-- The pet's spellbook: every rank it has trained is a rank you know (the exact rank only; a higher rank never covers a lower one).
function ns.ScanPetSpells()
	if not (C_SpellBook and C_SpellBook.HasPetSpells and C_SpellBook.GetSpellBookItemInfo and Enum and Enum.SpellBookSpellBank) then return 0 end
	local count = C_SpellBook.HasPetSpells()
	if not ok(count) or not count or count == 0 then return 0 end
	local found = 0
	wipe(ns.petNow)
	for i = 1, count do
		local info = C_SpellBook.GetSpellBookItemInfo(i, Enum.SpellBookSpellBank.Pet)
		if type(info) == "table" and ok(info.spellID) then
			local hit = ns.bySpell[info.spellID]
			if hit then
				local key, rank = hit[1].key, hit[2]
				RecordPetRank(key, rank)
				SetPetNow(key, rank)
				found = found + 1
			end
		end
	end
	ns.Refresh()
	return found
end

-- A family's pet is active: read what it has trained once per family, so the "unknown" warning can say a pet of that family has been out.
function ns.CheckFamily()
	if not cdb then return false end
	local fam = UnitCreatureFamily and UnitCreatureFamily("pet")
	if not (ok(fam) and type(fam) == "string" and fam ~= "") then return false end
	fam = canonFamily(fam)
	if cdb.checkedFamilies[fam] then return false end
	if C_SpellBook and C_SpellBook.HasPetSpells then
		local c = C_SpellBook.HasPetSpells()
		if not ok(c) or not c or c == 0 then return false end -- spellbook not ready yet; a later event retries
	end
	ns.ScanPetSpells()
	cdb.checkedFamilies[fam] = true
	ns.Refresh()
	return true
end

-- "You have learned a new ability: Bite (Rank 3)." (spell link or plain text)
function ns.OnLearnMessage(text)
	if not ok(text) or type(text) ~= "string" or not text:find("learned a new", 1, true) then return false end
	local id = tonumber(text:match("|Hspell:(%d+)"))
	if id and ns.bySpell[id] then
		local hit = ns.bySpell[id]
		ns.MarkKnown(hit[1].key, hit[2], "chat"); ns.Refresh(); return true
	end
	local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|r", ""):gsub("[%[%]]", "")
	local what = plain:match("learned a new %a+: (.-)%.?$")
	if not what then return false end
	local name, rank = what:match("^(.-)%s*%(Rank (%d+)%)")
	name = name or what
	local ab = ns.byName[lower(name)]
	if not ab then return false end
	ns.MarkKnown(ab.key, tonumber(rank) or 1, "chat")
	ns.Refresh()
	return true
end

function ns.Refresh()
	if ns.UIRefresh then ns.UIRefresh() end
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ns.eventFrame = ev
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, ...)
	if event == "ADDON_LOADED" then
		local loaded = ...
		if loaded ~= ADDON then return end
		PetbookDB = PetbookDB or {}
		PetbookCharDB = PetbookCharDB or {}
		ns.InitDB(PetbookDB, PetbookCharDB)
		ns.BuildIndex()
		if ns.Minimap then ns.Minimap.Sync() end
	elseif event == "PLAYER_LOGIN" then
		self:RegisterEvent("CHAT_MSG_SYSTEM")
		self:RegisterEvent("UNIT_PET")
		self:RegisterEvent("PET_STABLE_SHOW")
		self:RegisterEvent("PET_STABLE_UPDATE")
		self:RegisterEvent("PLAYER_LOGOUT")
		self:RegisterEvent("UNIT_PET_TRAINING_POINTS")
		self:RegisterEvent("PET_UI_UPDATE")
		self:RegisterEvent("SPELLS_CHANGED")
		ns.ScanPetSpells()
		if ns.Stable then ns.Stable.Scan(false); ns.Stable.Queue() end
	elseif event == "CHAT_MSG_SYSTEM" then
		ns.OnLearnMessage((...))
	elseif event == "UNIT_PET_TRAINING_POINTS" or event == "PET_UI_UPDATE" then
		if event == "PET_UI_UPDATE" then ns.CheckFamily() end
		ns.Refresh()
		if ns.Stable then ns.Stable.Queue() end
	elseif event == "PLAYER_LOGOUT" then
		if ns.Stable then ns.Stable.CaptureActive() end
	elseif event == "UNIT_PET" or event == "SPELLS_CHANGED" then
		if event == "UNIT_PET" and ... ~= "player" then return end
		ns.ScanPetSpells()
		ns.CheckFamily()
		if event == "SPELLS_CHANGED" and ns.LeftPage then ns.LeftPage.SetupBeastTraining() end
		if ns.Stable then ns.Stable.Queue() end
	elseif event == "PET_STABLE_SHOW" or event == "PET_STABLE_UPDATE" then
		ns.ScanStable()
		if ns.Stable then ns.Stable.Scan(true) end
	end
end)

-- Stabled pets: C_StableInfo lists each pet's ability spell IDs.
function ns.ScanStable()
	if not C_StableInfo then return 0 end
	local found = 0
	for _, getter in ipairs({ C_StableInfo.GetActivePetList, C_StableInfo.GetStabledPetList }) do
		local list = getter and getter()
		if type(list) == "table" then
			for _, info in ipairs(list) do
				if type(info) == "table" and type(info.petAbilities) == "table" then
					for _, id in ipairs(info.petAbilities) do
						local hit = ok(id) and ns.bySpell[id]
						if hit then RecordPetRank(hit[1].key, hit[2]); found = found + 1 end
					end
				end
			end
		end
	end
	if found > 0 then ns.Refresh() end
	return found
end

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------
SLASH_PETBOOK1 = "/petbook"
SlashCmdList.PETBOOK = function(msg)
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	if msg == "" or msg == "show" or msg == "toggle" then
		if ns.Toggle then ns.Toggle() end
	elseif msg == "reset" then
		db.pos = nil
		if ns.ResetPosition then ns.ResetPosition() end
		Print("Window position reset.")
	elseif msg == "missing" then
		local a, at = ns.Progress("Active"); local p, pt = ns.Progress("Passive")
		Print(string.format("Abilities %d/%d ranks, Passives %d/%d ranks.", a, at, p, pt))
	elseif msg == "clearpin" then
		if C_Map and C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
	elseif msg == "minimap" then
		if ns.Minimap then ns.Minimap.Toggle() end
	else
		Print("/petbook - open or close | missing - counts | clearpin | reset - window position | minimap - show or hide the button")
	end
end

function Petbook_OnAddonCompartmentClick()
	if ns.Toggle then ns.Toggle() end
end
