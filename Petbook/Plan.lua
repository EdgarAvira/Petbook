-- Petbook: Build Planner rules (Calc.lua draws it). A planning aid only: it never buys or trains anything.
-- TP model:
--   * The planner treats the pet as a blank slate: the build's cost is the full TP of every chosen rank, against the pet's TOTAL points
--     (C_PetInfo.GetPetTrainingPoints: total, used).
--   * Within the build, picking a higher rank of an ability replaces the lower one, so a list row costs tp(rank) - tp(rank already planned).
--   * A lower rank the pet already has is refunded when a higher one is trained, so a planned upgrade costs tp(target) - tp(current).
--     Ranks may be skipped. Growl costs nothing.
--   * A rank needs the pet at or above its level, a family that learns the ability, and the hunter knowing the rank. Nothing is ever
--     untrained: a pet's lower or extra trained ranks stay as they are.
local _, ns = ...
local P = {}
ns.Plan = P

local plans = {}   -- the build of the pet being edited: [key] = rank

------------------------------------------------------------------------
-- Pet and points
------------------------------------------------------------------------
local function call(fn, ...)
	if type(fn) ~= "function" then return end
	local r = { pcall(fn, ...) }
	if not r[1] then return end
	return unpack(r, 2)
end

-- The pet at your side: name, family, level. nil without one (only a summoned pet can be trained).
function P.Pet()
	if not (UnitExists and UnitExists("pet")) then return nil end
	local name, fam = call(UnitName, "pet"), call(UnitCreatureFamily, "pet")
	if type(name) ~= "string" or type(fam) ~= "string" then return nil end
	return { name = name, family = ns.CanonFamily(fam), level = tonumber(call(UnitLevel, "pet")) or 0 }
end

function P.PetKey(pet) return pet and (pet.name .. "|" .. pet.family) or nil end

-- Available training points of the pet (total - used), nil when the client does not say.
function P.Points()
	local total, used = call(C_PetInfo and C_PetInfo.GetPetTrainingPoints)
	if type(total) ~= "number" or type(used) ~= "number" then return nil end
	return total - used, total
end

------------------------------------------------------------------------
-- Rank rules
------------------------------------------------------------------------
function P.Current(key) return ns.petNow[key] or 0 end

local function tpOf(ab, rank)
	local rd = ns.RankData(ab, rank)
	return rd and rd.tp or 0
end
P.TPOf = tpOf

-- Net TP of buying a rank on the pet as it is now: the rank's cost minus the refund of the rank the pet has (Apply's purchases).

-- Can this rank go into the pet's build? "ok", "family" (its family cannot learn the ability), "level" (pet below the rank's level;
-- second value = level needed).
function P.RankState(ab, rank, pet)
	if pet and not ns.CanLearn(ab, pet.family) then return "family" end
	local rd = ns.RankData(ab, rank)
	if pet and rd and rd.level and pet.level < rd.level then return "level", rd.level end
	return "ok"
end

-- Everything the hunter knows, A-Z, one entry per learned rank: { ab, rank }. Family specials every pet of the family has are left out.
function P.KnownRanks(out)
	out = out or {}
	for i = #out, 1, -1 do out[i] = nil end
	for _, ab in ipairs(ns.SortedAbilities("All")) do
		if not ab.innate then
			for _, r in ipairs(ab.ranks) do
				if ns.IsKnown(ab.key, r.r) then out[#out + 1] = { ab = ab, rank = r.r } end
			end
		end
	end
	return out
end

-- What a list row costs against the build as it stands: the rank's TP, or the difference to the rank of the same ability already in the plan.
-- Returns tp, relative (true when it is a difference).
function P.RowCost(ab, rank, plan)
	local picked = plan[ab.key]
	if picked and picked ~= rank then return tpOf(ab, rank) - tpOf(ab, picked), true end
	return tpOf(ab, rank), false
end

------------------------------------------------------------------------
-- Saved plan: "key:rank,key:rank" per pet in the character's SavedVariables
------------------------------------------------------------------------
function P.Encode(plan)
	local keys = {}
	for k in pairs(plan) do keys[#keys + 1] = k end
	table.sort(keys)
	for i, k in ipairs(keys) do keys[i] = k .. ":" .. plan[k] end
	return table.concat(keys, ",")
end

function P.Decode(text)
	local plan = {}
	for key, rank in (text or ""):gmatch("([%w_%-]+):(%d+)") do
		local ab = ns.byKey[key]
		rank = tonumber(rank)
		if ab and ab.ranks[rank] then plan[key] = rank end
	end
	return plan
end

local loadedFor
local function save(pk)
	if pk then ns.cdb.plans[pk] = P.Encode(plans) end
end

-- The build of the pet at your side. With nothing saved it starts as the pet's trained set; later it is whatever was last planned.
function P.Get(pet)
	pet = pet or P.Pet()
	local pk = P.PetKey(pet)
	local text = pk and ns.cdb.plans[pk]
	if text then
		if loadedFor ~= pk then loadedFor = pk; plans = P.Decode(text) end
	else
		-- nothing saved yet: mirror what the pet has trained, until the first edit saves a build
		loadedFor = nil
		for key in pairs(plans) do plans[key] = nil end
		if pet then
			for key, rank in pairs(ns.petNow) do
				local ab = ns.byKey[key]
				if ab and not ab.innate and ab.ranks[rank] then plans[key] = rank end
			end
		end
	end
	if pet then
		local dropped
		for key in pairs(plans) do
			local ab = ns.byKey[key]
			if not ab or not ns.CanLearn(ab, pet.family) then plans[key] = nil; dropped = true end
		end
		if dropped then save(pk) end
	end
	return plans, pk
end

-- Put a rank in the build, replacing any other rank of the same ability; the same rank again takes it out. Returns true when it changed.
function P.Toggle(ab, rank)
	local pet = P.Pet()
	if not pet then return false end
	local plan, pk = P.Get(pet)
	if plan[ab.key] == rank then plan[ab.key] = nil
	elseif P.RankState(ab, rank, pet) == "ok" and ns.IsKnown(ab.key, rank) then plan[ab.key] = rank
	else return false end
	save(pk)
	P.Edited()
	return true
end

function P.Remove(ab)
	local plan, pk = P.Get()
	if not plan[ab.key] then return false end
	plan[ab.key] = nil
	save(pk)
	P.Edited()
	return true
end

function P.Clear()
	local _, pk = P.Get()
	for k in pairs(plans) do plans[k] = nil end
	save(pk)
	P.Edited()
end

------------------------------------------------------------------------
-- Saved builds: named, per character, usable on any pet ("name" + the same "key:rank" text). A build keeps every rank it was saved with;
-- loading it onto a pet drops what the pet's family cannot learn.
------------------------------------------------------------------------
P.loaded = nil          -- name of the saved build the planner holds unchanged

function P.Edited() P.loaded = nil end

function P.CleanName(text)
	text = (text or ""):gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")
	return text:sub(1, 32)
end

function P.FindBuild(name)
	local lower = (name or ""):lower()
	for i, b in ipairs(ns.cdb.builds) do if b.name:lower() == lower then return b, i end end
end

-- Saves the planner's build under a name (replacing a build of that name). Returns the stored name, nil for an empty name or build.
function P.SaveBuild(name)
	name = P.CleanName(name)
	local plan = P.Get()
	if name == "" or next(plan) == nil then return nil end
	local text = P.Encode(plan)
	local b = P.FindBuild(name)
	if b then b.name, b.plan = name, text
	else
		table.insert(ns.cdb.builds, { name = name, plan = text })
		table.sort(ns.cdb.builds, function(x, y) return x.name:lower() < y.name:lower() end)
	end
	P.loaded = name
	return name
end

-- Replaces the planner's build with a saved one. False without a pet or a build of that name.
function P.LoadBuild(name)
	local b = P.FindBuild(name)
	local pet = P.Pet()
	if not (b and pet) then return false end
	local plan, pk = P.Get(pet)
	for k in pairs(plan) do plan[k] = nil end
	for k, r in pairs(P.Decode(b.plan)) do plan[k] = r end
	save(pk)
	P.Get(pet)               -- drops what this family cannot learn
	P.Edited()
	P.loaded = b.name
	return true
end

function P.DeleteBuild(name)
	local b, i = P.FindBuild(name)
	if not b then return false end
	table.remove(ns.cdb.builds, i)
	if P.loaded == b.name then P.loaded = nil end
	return true
end

-- The build as a blank slate: the pet's total TP, what the build costs in full, what would be left.
function P.Totals()
	local plan = P.Get()
	local _, total = P.Points()
	local cost, count = 0, 0
	for _, ab in ipairs(ns.Data.abilities) do
		local rank = plan[ab.key]
		if rank then
			cost = cost + tpOf(ab, rank); count = count + 1
		end
	end
	return { total = total, cost = cost, count = count, remaining = total and (total - cost) or nil,
		over = total ~= nil and cost > total }
end
