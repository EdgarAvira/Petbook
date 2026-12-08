-- Petbook: pet stat reading and derived calculations (no frames here; pure functions are unit-tested).
local _, ns = ...
local S = {}
ns.Stats = S

local issecret = issecretvalue or function() return false end
local function num(v) if type(v) == "number" and not issecret(v) then return v end end

-- Armor damage reduction vs a melee attacker (Classic formula; assumed unchanged in Forever): A / (A + 85*L + 400), capped at 75%.
function S.ArmorReduction(armor, attackerLevel)
	armor = num(armor) or 0
	if armor <= 0 then return 0 end
	local dr = 100 * armor / (armor + 85 * (attackerLevel or 60) + 400)
	return math.min(dr, 75)
end

-- Estimated auto-attack DPS before misses, dodges and armor: average hit / swing speed; crit adds +crit% (x2 damage).
function S.DPS(minD, maxD, speed, critPct)
	minD, maxD, speed = num(minD), num(maxD), num(speed)
	if not (minD and maxD and speed) or speed <= 0 then return nil end
	local base = (minD + maxD) / 2 / speed
	return base, base * (1 + (num(critPct) or 0) / 100)
end

-- Pets gain 2 Health per point of the hunter's Stamina. The pet's own Stamina is not converted here; the sheet shows UnitHealthMax("pet").
S.PET_HP_PER_OWNER_STAMINA = 2
function S.HealthFromOwnerStamina(ownerStamina)
	ownerStamina = num(ownerStamina)
	return ownerStamina and ownerStamina * S.PET_HP_PER_OWNER_STAMINA or nil
end

function S.EffectiveHealth(health, armorDR)
	health = num(health)
	if not health then return nil end
	return health / (1 - (num(armorDR) or 0) / 100)
end

-- Max training points = pet level x (loyalty level - 1) (Classic rule).
function S.MaxTP(petLevel, loyaltyLevel)
	petLevel, loyaltyLevel = num(petLevel), num(loyaltyLevel)
	if not (petLevel and loyaltyLevel) then return nil end
	return petLevel * math.max(0, loyaltyLevel - 1)
end

local LOYALTY = { "Rebellious", "Unruly", "Submissive", "Dependable", "Faithful", "Best Friend" }
S.LOYALTY = LOYALTY
function S.LoyaltyLevel(name)
	if type(name) ~= "string" then return nil end
	for i, n in ipairs(LOYALTY) do if name:find(n, 1, true) then return i end end
end

local HAPPY = { [1] = "Unhappy", [2] = "Content", [3] = "Happy" }
S.HAPPY = HAPPY

local function call(fn, ...)
	if type(fn) ~= "function" then return end
	local r = { pcall(fn, ...) }
	if not r[1] then return end
	return unpack(r, 2)
end

-- Reads everything the Forever client gives us for the pet. Missing values are nil (the page shows "n/a").
function S.Read()
	local p = { unit = "pet" }
	p.exists = call(UnitExists, "pet") and true or false
	p.name = call(UnitName, "pet")
	p.family = call(UnitCreatureFamily, "pet")
	p.level = num(call(UnitLevel, "pet"))
	if C_PetInfo then
		p.loyaltyName = call(C_PetInfo.GetPetLoyalty)
		p.happiness, p.happyDamage, p.loyaltyRate = call(C_PetInfo.GetPetHappiness)
		p.tpTotal, p.tpUsed = call(C_PetInfo.GetPetTrainingPoints)
	end
	p.loyaltyLevel = S.LoyaltyLevel(p.loyaltyName)
	p.xp, p.xpMax = call(GetPetExperience)
	p.health, p.healthMax = num(call(UnitHealth, "pet")), num(call(UnitHealthMax, "pet"))
	p.power, p.powerMax = num(call(UnitPower, "pet")), num(call(UnitPowerMax, "pet"))
	p.powerName = select(2, call(UnitPowerType, "pet"))
	-- Effective values, exactly what the game shows (Forever UI signatures): UnitArmor = base, effective, real, bonus;
	-- UnitStat = stat, effective, posBuff, negBuff; UnitAttackPower = base, posBuff, negBuff; UnitResistance = base, real, effective, bonus.
	-- Buff fields are NOT subtracted: they also carry permanent owner-inherited and talent bonuses. Snapshots stay clean via Stable.IsClean.
	local _, effArmor, _, bonusArmor = call(UnitArmor, "pet")
	p.armor, p.armorBonus = num(effArmor), num(bonusArmor)
	p.ownerStamina = num(select(2, call(UnitStat, "player", 3)))
	p.stats = {}
	for i = 1, 5 do local _, eff = call(UnitStat, "pet", i); p.stats[i] = num(eff) end
	local base, pos, neg = call(UnitAttackPower, "pet")
	if num(base) then
		p.apBase, p.apPos, p.apNeg = base, num(pos) or 0, num(neg) or 0
		p.ap = base + p.apPos + p.apNeg
	end
	p.minD, p.maxD = call(UnitDamage, "pet")
	p.speed = num(call(UnitAttackSpeed, "pet"))
	-- The native pet sheet reads the RUN speed (2nd return of GetUnitSpeed), not the current speed, as % of BASE_MOVEMENT_SPEED (7).
	local run = num(select(2, call(GetUnitSpeed, "pet")))
	if run then p.move = run / 7 * 100; p.runSpeed = p.move end
	local melee, spell = call(GetPetCritChance)
	p.crit, p.critSpell = num(melee), num(spell)
	p.dodge = num(call(GetPetDodgeChance))
	-- Pets inherit the owner's hit on top of their own modifiers; the sheet shows the larger of melee and spell (native logic).
	local function rating(cr) return cr and num(call(GetCombatRatingBonus, cr)) or 0 end
	local meleeHit = rating(CR_HIT_MELEE) + (num(call(GetHitModifier)) or 0) + (num(call(GetPetHitChanceModifier)) or 0)
	local spellHit = rating(CR_HIT_SPELL) + (num(call(GetSpellHitModifier)) or 0) + (num(call(GetPetSpellHitChanceModifier)) or 0)
	if GetHitModifier or GetPetHitChanceModifier then p.hit = math.max(meleeHit, spellHit) end
	p.res, p.resBonus = {}, {}
	for i = 1, 6 do
		local _, _, eff, bonus = call(UnitResistance, "pet", i)
		p.res[i], p.resBonus[i] = num(eff), num(bonus)
	end
	return p
end

-- Minimal per-pet snapshot: the pet's effective stats (hunter-inherited bonuses and talents included) recorded only while the pet is clean
-- (Stable.IsClean: no combat, no debuffs, no outside buffs). When it is not clean the previous values stay.
-- Identity, level, loyalty, XP and TP are always refreshed. Overwritten in place, no history.
local ALWAYS = { "level", "loyaltyLevel", "loyaltyName", "happiness", "happyDamage", "tpTotal", "tpUsed", "xp", "xpMax", "powerName" }
local CLEAN_ONLY = { "healthMax", "powerMax", "armor", "ap", "ownerStamina", "minD", "maxD", "speed", "crit", "dodge", "hit", "move" }
local SNAP_KEYS = {}
for _, k in ipairs(ALWAYS) do SNAP_KEYS[#SNAP_KEYS + 1] = k end
for _, k in ipairs(CLEAN_ONLY) do SNAP_KEYS[#SNAP_KEYS + 1] = k end
function S.SnapStats(p, out, clean)
	out = out or {}
	for _, k in ipairs(ALWAYS) do out[k] = p[k] end
	out.stats, out.res = out.stats or {}, out.res or {}
	if clean then
		for _, k in ipairs(CLEAN_ONLY) do out[k] = p[k] end
		for i = 1, 5 do out.stats[i] = p.stats and p.stats[i] end
		for i = 1, 6 do out.res[i] = p.res and p.res[i] end
	end
	return out
end
-- Rebuilds the table S.Read returns, so the left page draws a stored pet with the same code as the live one.
function S.FromSnap(sn)
	local p = { exists = true, stable = true, name = sn.n, family = sn.f, level = sn.l, loyaltyLevel = sn.ly, loyaltyName = sn.ln, stats = {}, res = {} }
	local s = sn.s
	if s then
		for _, k in ipairs(SNAP_KEYS) do if s[k] ~= nil then p[k] = s[k] end end
		for i = 1, 5 do p.stats[i] = s.stats and s.stats[i] end
		for i = 1, 6 do p.res[i] = s.res and s.res[i] end
		p.level = s.level or sn.l
	end
	p.loyaltyName = p.loyaltyName or sn.ln
	p.loyaltyLevel = p.loyaltyLevel or sn.ly
	return p
end

S.RES_NAMES = { "Holy", "Fire", "Nature", "Frost", "Shadow", "Arcane" }   -- index = damage class, as UnitResistance expects

-- Native pet sheet order (Forever CharacterStatsPanePet): General, Combat, Resistances; schools Arcane, Fire, Frost, Nature, Shadow.
local RES_ORDER = { 6, 2, 4, 3, 5 }
local RES_ATLAS = { [6] = "Arcane", [2] = "Fire", [4] = "Frost", [3] = "Nature", [5] = "Shadow" }
S.RES_ORDER = RES_ORDER

local function G(name, default) local v = _G[name]; if type(v) == "string" then return v end return default end
local function fmt(f, ...) local ok1, r = pcall(string.format, f, ...); return ok1 and r or f end
-- Thousands separators like the native sheet (BreakUpLargeNumbers), with a plain fallback.
local function big(v)
	if v == nil then return "n/a" end
	v = math.floor(v + 0.5)
	if BreakUpLargeNumbers then local ok1, r = pcall(BreakUpLargeNumbers, v); if ok1 and type(r) == "string" then return r end end
	local s2 = tostring(v)
	local out = s2:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return out
end
S.Big = big
local function pc(v) return v and string.format("%.1f%%", v) or "n/a" end
local function f1(v) return v and string.format("%.1f", v) or "n/a" end
local GREEN = "|cff19ff19" -- the native green (GREEN_FONT_COLOR); the sheet sits on a dark inset

local function up(text, isUp) if isUp and text ~= "n/a" then return GREEN .. text .. "|r" end return text end
local function damageText(p)
	if not (num(p.minD) and num(p.maxD)) then return nil end
	return big(math.max(math.floor(p.minD), 1)) .. "-" .. big(math.max(math.ceil(p.maxD), 1))
end

-- Ordered rows for the left page: { header = "General" } or { id, label, value, icon (atlas), odd }.
-- Same stat set and order as the native pet sheet; AP, hit and dodge are hidden at exactly 0 like the native list.
function S.Sheet(p, out)
	out = out or {}
	local n = 0
	local function row(id, label, value, extra)
		n = n + 1
		local r = out[n]
		if not r then r = {}; out[n] = r end
		r.header, r.id, r.label, r.value, r.icon, r.odd = nil, id, label, value, extra and extra.icon, extra and extra.odd
		return r
	end
	local function header(text) n = n + 1; local r = out[n] or {}; out[n] = r; r.header, r.id, r.label, r.value, r.icon, r.odd = text, nil, nil, nil, nil, nil end
	local idx
	local function stat(id, label, value, isUp, hideAt, extra)
		if hideAt ~= nil and p[hideAt.key] == hideAt.at then return end
		idx = idx + 1
		extra = extra or {}
		extra.odd = idx % 2 == 1
		row(id, label, up(value, isUp), extra)
	end
	header(G("STAT_CATEGORY_GENERAL", "General")); idx = 0
	stat("health", G("HEALTH", "Health"), big(p.healthMax))
	stat("move", G("STAT_MOVEMENT_SPEED", "Movement Speed"), p.move and (math.floor(p.move + 0.5) .. "%") or "n/a")
	header(G("STAT_CATEGORY_COMBAT", "Combat")); idx = 0
	stat("armor", G("STAT_ARMOR", "Armor"), big(p.armor), (p.armorBonus or 0) > 0)
	stat("damage", G("DAMAGE", "Damage"), damageText(p) or "n/a")
	stat("speed", G("WEAPON_SPEED", "Attack Speed"), p.speed and string.format("%.2f", p.speed) or "n/a")
	stat("ap", G("STAT_ATTACK_POWER", "Attack Power"), big(p.ap), (p.apPos or 0) > 0, { key = "ap", at = 0 })
	stat("hit", G("STAT_HIT_CHANCE", "Hit Chance"), pc(p.hit), false, { key = "hit", at = 0 })
	stat("crit", G("STAT_CRITICAL_STRIKE", "Critical Strike"), pc(p.crit))
	stat("dodge", G("DODGE_CHANCE", "Dodge Chance"), pc(p.dodge))
	header(G("STAT_CATEGORY_RESISTANCES", "Resistances")); idx = 0
	for _, dc in ipairs(RES_ORDER) do
		local r = p.res and p.res[dc]
		stat("res" .. dc, G("RESISTANCE" .. dc .. "_NAME", S.RES_NAMES[dc]), big(r), ((p.resBonus and p.resBonus[dc]) or 0) > 0, nil, { icon = "UI-Character-Info-Resistance-" .. RES_ATLAS[dc] })
	end
	for i = #out, n + 1, -1 do out[i] = nil end
	return out, n
end

-- Native-style tooltip for a sheet row: { title = "Armor 5,519", lines = { { text, r, g, b, wrap } ... } }. Built on hover only.
-- Strings come from the Forever globals (STAT_*, RESISTANCE_*, CR_*) and native helpers where the client has them.
local GOLD = { 1, 0.82, 0 }
local GREY = { 0.62, 0.62, 0.62 }
function S.Tip(p, id)
	local lines = {}
	-- Collapse leftover '%%' from format strings that were added as literal text (AddLine is not string.format).
local function plain(s)
	if type(s) ~= "string" then return s end
	return (s:gsub("%%%%", "%%"))
end
local function add(text, color, wrap)
	if text and text ~= "" then
		text = plain(text)
		lines[#lines + 1] = { text, (color or GOLD)[1], (color or GOLD)[2], (color or GOLD)[3], wrap ~= false }
	end
end
	local function title(label, value) return plain(fmt(G("PAPERDOLLFRAME_TOOLTIP_FORMAT", "%s"), label) .. " " .. value) end
	local level = p.level or 60
	local t
	if id == "health" then
		t = title(G("HEALTH", "Health"), big(p.healthMax))
		add(G("STAT_HEALTH_PET_TOOLTIP", ""))
		local hfs = S.HealthFromOwnerStamina(p.ownerStamina)
		if hfs then add("Derived: " .. big(hfs) .. " of this comes from your Stamina (2 per point).", GREY) end
		local ehp = S.EffectiveHealth(p.healthMax, p.armor and S.ArmorReduction(p.armor, 60))
		if ehp then add("Derived: about " .. big(ehp) .. " effective health against level 60 melee.", GREY) end
	elseif id == "move" then
		t = title(G("STAT_MOVEMENT_SPEED", "Movement Speed"), (p.move and math.floor(p.move + 0.5) or 0) .. "%")
		if p.runSpeed then add(fmt(G("STAT_MOVEMENT_GROUND_TOOLTIP", "Run speed: %d%%"), math.floor(p.runSpeed + 0.5)), nil, false) end
	elseif id == "armor" then
		t = title(G("ARMOR", "Armor"), big(p.armor))
		local red
		if PaperDollFrame_GetArmorReduction and p.armor then
			local ok1, r = pcall(PaperDollFrame_GetArmorReduction, p.armor, level)
			if ok1 and type(r) == "number" then red = r end
		end
		red = red or (p.armor and S.ArmorReduction(p.armor, level))
		local mult
		if ComputePetBonus then local ok1, r = pcall(ComputePetBonus, "PET_BONUS_ARMOR", 100.0); if ok1 then mult = r end end
		if red and mult and _G.STAT_ARMOR_PET_TOOLTIP then add(fmt(_G.STAT_ARMOR_PET_TOOLTIP, red, mult))
		elseif red then add(fmt(G("STAT_ARMOR_TOOLTIP", "Reduces physical damage taken by %.2f%%"), red)) end
		add(G("ARMOR_MAX_EFFECTIVENESS_TOOLTIP", ""))
	elseif id == "speed" then
		t = title(G("WEAPON_SPEED", "Attack Speed"), p.speed and string.format("%.2f", p.speed) or "n/a")
		if p.speed then lines[#lines + 1] = { plain(fmt(G("STAT_FORMAT", "%s:"), G("ATTACK_SPEED_SECONDS", "Attack Speed (seconds)"))), string.format("%.2f", p.speed), double = true } end
	elseif id == "damage" then
		t = G("INVTYPE_WEAPONMAINHAND_PET", "Attack")
		if p.speed then lines[#lines + 1] = { fmt(G("STAT_FORMAT", "%s:"), G("ATTACK_SPEED_SECONDS", "Attack Speed (seconds)")), string.format("%.2f", p.speed), double = true } end
		lines[#lines + 1] = { plain(fmt(G("STAT_FORMAT", "%s:"), G("DAMAGE", "Damage"))), (damageText(p) and damageText(p):gsub("%-", " - ")) or "n/a", double = true }
		local dps = S.DPS(p.minD, p.maxD, p.speed, 0)
		if dps then lines[#lines + 1] = { plain(fmt(G("STAT_FORMAT", "%s:"), G("STAT_DPS_SHORT", "DPS"))), f1(dps) .. " (estimate)", double = true, grey = true } end
	elseif id == "ap" then
		t = title(G("MELEE_ATTACK_POWER", "Melee Attack Power"), big(p.ap))
		local class = UnitClass and select(2, UnitClass("player"))
		local tip = class and _G["MELEE_ATTACK_POWER_PET_" .. class .. "_TOOLTIP"]
		local extra
		if ComputePetBonus then local ok1, r = pcall(ComputePetBonus, "PET_BONUS_AP_CONVERSION", 100.0); if ok1 then extra = r end end
		if type(tip) == "string" and p.ap then add(fmt(tip, big(math.max(p.ap, 0) / (_G.ATTACK_POWER_MAGIC_NUMBER or 14)), extra or 0)) end
		if (p.apPos or 0) > 0 then add("Includes " .. big(p.apPos) .. " from buffs.", GREY) end
	elseif id == "hit" then
		t = title(G("STAT_HIT_CHANCE", "Hit Chance"), pc(p.hit))
		add(G("STAT_PET_HIT_TOOLTIP", ""))
	elseif id == "crit" then
		t = title(G("STAT_CRITICAL_STRIKE", "Critical Strike"), pc(p.crit))
		if p.crit then add(fmt(G("STAT_CRIT_MELEE", "Melee: %.2f%%"), p.crit), nil, false) end
		if p.critSpell then add(fmt(G("STAT_CRIT_SPELL", "Spell: %.2f%%"), p.critSpell), nil, false) end
		local class = UnitClass and select(2, UnitClass("player"))
		add(G("STAT_" .. tostring(class) .. "_PET_CRIT_BONUS", G("STAT_CRIT_BONUS", "")))
	elseif id == "dodge" then
		t = fmt(G("PAPERDOLLFRAME_TOOLTIP_FORMAT", "%s"), G("DODGE_CHANCE", "Dodge Chance")) .. " " .. pc(p.dodge)
		if p.dodge then add(fmt(G("CR_PET_DODGE_BASE_STAT_TOOLTIP", "Chance to dodge melee attacks: %.2f%%"), p.dodge)) end
	else
		local dc = tonumber(tostring(id):match("^res(%d)$"))
		if not dc then return nil end
		local r = p.res and p.res[dc]
		-- Exactly the PetPaperDoll resistance tooltip: Blizzard's own PaperDollFrame_SetResistanceTooltips builds "<school> <resistance>"
		-- and the RESISTANCE_TOOLTIP_SUBTEXT paragraph. Without that function, the same globals and formula are used.
		local native = {}
		local setRes = _G.PaperDollFrame_SetResistanceTooltips
		if type(setRes) == "function" and pcall(setRes, native, G("DAMAGE_SCHOOL" .. dc, S.RES_NAMES[dc]), r or 0, "pet", dc) and type(native.tooltip) == "string" then
			t = native.tooltip
			add(native.tooltip2)
		else
			t = G("DAMAGE_SCHOOL" .. dc, G("RESISTANCE" .. dc .. "_NAME", S.RES_NAMES[dc])) .. " " .. big(r)
			if r then
				local exp = ExpectedSpellResistance and select(2, pcall(ExpectedSpellResistance, level, r))
				if type(exp) ~= "number" then exp = 0.75 * r / (level * 5) end
				add(fmt(G("RESISTANCE_TOOLTIP_SUBTEXT", "Improves resistance to %s-based attacks, spells, and abilities.\n\nAverage resistance versus a level %d enemy: %d%%"), G("RESISTANCE_TYPE" .. dc, S.RES_NAMES[dc]:lower()), level, math.floor(exp * 100)))
			end
		end
	end
	return { title = t, lines = lines }
end
