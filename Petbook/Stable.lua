-- Petbook: stable slots and per-pet snapshots. One compact row under the left page; clicking a slot shows that pet's stat sheet
-- (the same LeftPage code, fed a stored snapshot). Stable API calls are guarded.
local _, ns = ...
local W = ns.W
local ST = {}
ns.Stable = ST

local issecret = issecretvalue or function() return false end
local function val(v) if issecret(v) then return nil end return v end
local function call(fn, ...)
	if type(fn) ~= "function" then return end
	local r = { pcall(fn, ...) }
	if not r[1] then return end
	return unpack(r, 2)
end

ST.view = nil -- nil = the live pet; otherwise the slot number being viewed
local ICON, GAP = 26, 4                 -- ICON is resized by ST.Layout
local EMPTY_ICON = "Interface\\Icons\\Ability_Hunter_BeastCall"
local LOCK_ICON = "Interface\\Buttons\\LockButton-Locked-Up"
local bar

local function pets()
	local c = ns.cdb
	c.pets = c.pets or {}
	c.slots = c.slots or {}
	return c.pets, c.slots
end

function ST.MaxSlots()
	local k = Constants and Constants.PetConsts and val(Constants.PetConsts.MAX_STABLE_SLOTS)
	return type(k) == "number" and k or 2
end

function ST.NumSlots()
	local n = C_StableInfo and call(C_StableInfo.GetNumStableSlots)
	if type(n) == "number" and not issecret(n) then ns.cdb.numSlots = n; return n end
	return ns.cdb.numSlots or 0
end

function ST.Info(i)
	local info = C_StableInfo and call(C_StableInfo.GetStablePetInfo, i)
	if type(info) == "table" and not issecret(info.name) then return info end
end

local function keyOf(info)
	local n = val(info.petNumber)
	if type(n) == "number" and n > 0 then return "#" .. n end
	return tostring(val(info.name)) .. "|" .. tostring(val(info.familyName))
end

-- Identity and build data that the stable API gives for any stored pet (no stats: those need the pet to be active).
local function upsert(info, key)
	local P = pets()
	local sn = P[key] or {}
	sn.n, sn.f, sn.l = val(info.name), val(info.familyName), val(info.level)
	sn.ly, sn.ln, sn.ic = val(info.loyaltyLevel), val(info.loyaltyName), val(info.icon)
	sn.d, sn.c = val(info.displayID), val(info.creatureID)
	if type(info.petAbilities) == "table" and #info.petAbilities > 0 then
		sn.a = sn.a or {}
		for k in pairs(sn.a) do sn.a[k] = nil end
		for _, id in ipairs(info.petAbilities) do
			local hit = val(id) and ns.bySpell[id]
			if hit then sn.a[hit[1].key] = math.max(sn.a[hit[1].key] or 0, hit[2]) end
		end
	end
	P[key] = sn
	return sn
end

-- Reads the stable. full = the stable window was opened/updated, so stored pets that vanished may be forgotten.
function ST.Scan(full)
	if not ns.cdb then return end
	local P, slots = pets()
	local seen, any = {}, false
	for i = 1, 1 + ST.MaxSlots() do
		local info = ST.Info(i)
		if info then
			any = true
			local key = keyOf(info)
			seen[key] = true
			slots[i] = key
			upsert(info, key)
		elseif full then slots[i] = nil end
	end
	if full and any then
		for key in pairs(P) do if not seen[key] then P[key] = nil end end
	end
	ST.NumSlots()
	ST.UpdateBar()
end

-- ---------------------------------------------------------------------------------------------------------
-- Is the pet free of outside effects? Stats with no base/buff split are only recorded when it is.
-- Clean = not in combat, no debuffs, and every buff is one of the pet's own permanent auras (whitelist by NAME; spell IDs are not
-- verified for Forever, so names are matched case-insensitively). The pet's trained passives are added from our own data.
-- ---------------------------------------------------------------------------------------------------------
ST.OWN_AURAS = { "pet aura", "pet passive", "hunter pet passive", "unleashed fury", "ferocity", "endurance training", "bestial swiftness",
	"thick hide", "bestial discipline", "spirit bond" }
local ownSet
local function ownAuras()
	if ownSet then return ownSet end
	ownSet = {}
	for _, n in ipairs(ST.OWN_AURAS) do ownSet[n] = true end
	for _, ab in ipairs(ns.Data.abilities) do if ab.kind == "Passive" or ab.innate then ownSet[ab.name:lower()] = true end end
	return ownSet
end

local function auraAt(i, filter)
	if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
		local d = call(C_UnitAuras.GetAuraDataByIndex, "pet", i, filter)
		if type(d) == "table" then return true, val(d.name), val(d.spellId) end
		return false
	end
	if UnitAura then
		local name, _, _, _, _, _, _, _, _, id = call(UnitAura, "pet", i, filter)
		if name then return true, val(name), val(id) end
	end
	return false
end

function ST.IsClean()
	if call(UnitAffectingCombat, "pet") then return false end
	local own = ownAuras()
	if auraAt(1, "HARMFUL") then return false end
	for i = 1, 40 do
		local found, name, id = auraAt(i, "HELPFUL")
		if not found then break end
		local okName = type(name) == "string" and own[name:lower()]
		if not okName and not (id and ST.OWN_IDS and ST.OWN_IDS[id]) then return false end
	end
	return true
end

-- Active pet: stats, TP and trained ranks. Overwrites the stored snapshot for this pet.
function ST.CaptureActive()
	if not ns.cdb or not call(UnitExists, "pet") then return end
	local P, slots = pets()
	local p = ns.Stats.Read()
	local info = ST.Info(1)
	local key = info and keyOf(info) or (p.name and p.family and (p.name .. "|" .. p.family))
	if not key then return end
	local sn = info and upsert(info, key) or P[key] or {}
	sn.n, sn.f = sn.n or p.name, sn.f or p.family
	sn.l, sn.ly, sn.ln = p.level or sn.l, p.loyaltyLevel or sn.ly, p.loyaltyName or sn.ln
	local clean = ST.IsClean()
	sn.s = ns.Stats.SnapStats(p, sn.s, clean)
	if clean then sn.cleanAt = time and time() or 0 end
	if next(ns.petNow) then
		sn.a = sn.a or {}
		for k in pairs(sn.a) do sn.a[k] = nil end
		for k, r in pairs(ns.petNow) do sn.a[k] = r end
	end
	sn.at = time and time() or 0
	P[key] = sn
	slots[1] = key
end

-- Debounced capture for the event storm that follows a summon or level-up.
function ST.Queue()
	if ST.pending then return end
	ST.pending = true
	local function run() ST.pending = false; ST.CaptureActive(); ST.UpdateBar() end
	if C_Timer and C_Timer.After then C_Timer.After(0.5, run) else run() end
end

-- The stored pet being viewed, shaped like Stats.Read output; nil = show the live pet.
function ST.Viewed()
	if not ST.view then return nil end
	local P, slots = pets()
	local info = ST.Info(ST.view)
	local sn = P[info and keyOf(info) or slots[ST.view] or ""]
	if not sn then ST.view = nil; return nil end
	local p = ns.Stats.FromSnap(sn)
	p.snap, p.abilities, p.statsAt, p.cleanAt, p.displayID, p.creatureID = sn, sn.a or {}, sn.at, sn.cleanAt, sn.d, sn.c
	return p
end

function ST.View(slot)
	ST.view = slot
	if ns.FamUI and ns.FamUI.Back then ns.FamUI.Back() end
	if ns.UIRefresh then ns.UIRefresh() end
end

-- slot state for the bar: "filled" (info), "empty", "locked"
function ST.SlotState(i)
	local P, slots = pets()
	local unlocked = i == 1 or (i - 1) <= ST.NumSlots()
	if not unlocked then return "locked" end
	local info = ST.Info(i)
	local sn = info and P[keyOf(info)] or P[slots[i] or ""]
	if sn then return "filled", sn, info == nil end
	return "empty"
end

local function OnEnter(self)
	local state, sn, cached = ST.SlotState(self.i)
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	if state == "filled" then
		GameTooltip:AddLine(sn.n or "Pet", 1, 0.82, 0)
		GameTooltip:AddLine(string.format("Level %s %s", tostring(sn.l or "?"), sn.f or ""), 1, 1, 1)
		GameTooltip:AddLine(self.i == 1 and "Current pet" or "Stabled", 0.7, 0.7, 0.7)
		if cached then GameTooltip:AddLine("As of your last visit to a Stable Master", 0.5, 0.5, 0.5) end
		GameTooltip:AddLine(self.i == 1 and "Click for the live view." or (sn.at and "Click to view its recorded stats." or "Click to view it (stats not recorded yet)."), 0.6, 0.8, 0.6)
	elseif state == "empty" then
		GameTooltip:AddLine(self.i == 1 and "No current pet" or "Empty stable slot", 0.8, 0.8, 0.8)
	else
		GameTooltip:AddLine("Locked stable slot", 0.8, 0.8, 0.8)
		GameTooltip:AddLine("Buy it from a Stable Master.", 0.6, 0.6, 0.6)
	end
	GameTooltip:Show()
end

function ST.Build(parent)
	bar = CreateFrame("Frame", nil, parent)
	ST.bar = bar
	bar:SetSize(10, ICON + 4)
	bar.label = W.Label(W.Font(bar, "GameFontNormalSmall"))
	bar.label:SetPoint("LEFT", 0, 0)
	bar.label:SetText("Stable")
	bar.slots = {}
	local n = math.min(1 + ST.MaxSlots(), 6)
	for i = 1, n do
		local b = CreateFrame("Button", nil, bar)
		b.i = i
		b:SetSize(ICON, ICON)
		b.sel = b:CreateTexture(nil, "BACKGROUND")
		b.sel:SetPoint("TOPLEFT", -2, 2); b.sel:SetPoint("BOTTOMRIGHT", 2, -2)
		b.sel:SetColorTexture(0.9, 0.7, 0.1, 0.9)
		b.tex = b:CreateTexture(nil, "ARTWORK")
		b.tex:SetAllPoints()
		b:SetScript("OnEnter", OnEnter)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		b:SetScript("OnClick", function(self)
			if self.i == 1 then ST.View(nil)
			elseif self.state == "filled" then ST.View(self.i) end
		end)
		bar.slots[i] = b
	end
	return bar
end

-- Bottom-right of the left page, as tall as the page's footer strip; slot size follows the footer height.
function ST.Layout(lp, foot)
	if not bar then return end
	ICON = math.max(16, foot - 2)
	local n = #bar.slots
	bar:ClearAllPoints()
	bar:SetPoint("BOTTOMRIGHT", lp, "BOTTOMRIGHT", 0, 0)
	bar:SetSize(44 + n * (ICON + GAP) + 10, foot)
	for i, b in ipairs(bar.slots) do
		b:SetSize(ICON, ICON)
		b:ClearAllPoints()
		b:SetPoint("LEFT", 44 + (i - 1) * (ICON + GAP) + (i > 1 and 10 or 0), 0)
	end
end

function ST.UpdateBar()
	if not bar then return end
	bar:SetShown(C_StableInfo ~= nil and (not ns.FamUI or ns.FamUI.AtActivePet()))
	for i, b in ipairs(bar.slots) do
		local state, sn = ST.SlotState(i)
		b.state = state
		if state == "filled" then
			b.tex:SetTexture(sn.ic or EMPTY_ICON); b.tex:SetDesaturated(false); b.tex:SetAlpha(1)
		elseif state == "empty" then
			b.tex:SetTexture(EMPTY_ICON); b.tex:SetDesaturated(true); b.tex:SetAlpha(0.35)
		else
			b.tex:SetTexture(LOCK_ICON); b.tex:SetDesaturated(true); b.tex:SetAlpha(0.6)
		end
		b.sel:SetShown((i == 1 and not ST.view) or i == ST.view)
	end
end
