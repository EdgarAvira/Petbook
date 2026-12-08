-- Petbook: the Build Planner, a small movable window that floats over the book (same PortraitFrameTemplate frame and framed insets).
-- Top bar: the pet's total TP as if nothing were trained, what the build costs, what is left. Left: the build as two icon rows
-- (Abilities, Passives) like the Trained block; click an icon to take it out. Right: every rank the hunter knows, A-Z, one row per rank with
-- its TP (a difference once another rank of that ability is in the build); click to put it in, replacing the other rank. Footer: Clear,
-- a dropdown of saved builds (loading one replaces the planner's build; Delete is in the same menu) and Save Build (name prompt).
-- The planner only plans: it never trains anything.
-- Built on first open, wiped on hide; the popups are registered the first time they are needed.
-- Mouse only; Escape closes it through UISpecialFrames.
local _, ns = ...
local W, P = ns.W, ns.Plan
local C = {}
ns.Calc = C

local FRAME_W, FRAME_H = 560, 450
local HDR, PAD = 24, 12
local BAR_H, FOOT_H = 44, 52
local LEFT_W = 244
local TILE, TGAP, TCOST = 30, 6, 12     -- build icon, gap, cost line under it
local ROW_H = 20
local COLS = 6
local CAP = { 12, 18 }                  -- icons held by the Abilities / Passives rows
local MAX_ROWS = 24

local frame, list, build
local offset = 0
local entries = {}

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

------------------------------------------------------------------------
-- Build (left)
------------------------------------------------------------------------
-- The build split into Abilities and Passives, highest rank first then A-Z (the Trained block's order).
local planCopy = {}
function C.BuildLists(plan)
	wipe(planCopy)
	for k, r in pairs(plan) do planCopy[k] = r end
	local t = ns.BuildTrained(planCopy, C.scratch or {})
	C.scratch = t
	return t.abilities, t.passives
end

local function tileTip(self)
	local ab, rank = self.ab, self.rankN
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local extra = {}
	local cur = P.Current(ab.key)
	if rank < cur then extra[#extra + 1] = { "Your pet already has Rank " .. cur .. ".", 1, 0.5, 0.2, true }
	elseif rank == cur then extra[#extra + 1] = { "Trained", 0.1, 1, 0.1 } end
	ns.UI.AddRankTooltip(ab, rank, {
		tpLine = (#ab.ranks > 1 and ("Rank " .. rank .. "  -  ") or "") .. P.TPOf(ab, rank) .. " Training Points",
		extra = extra,
		hint = "Click to remove",
	})
	GameTooltip:Show()
end

local function buildTile(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(TILE, TILE)
	b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints()
	b.rank = W.Font(b, "NumberFontNormalSmall", "RIGHT"); b.rank:SetPoint("BOTTOMRIGHT", -1, 1)
	b.cost = W.Font(b, "GameFontHighlightSmall", "CENTER"); b.cost:SetPoint("TOP", b, "BOTTOM", 0, -1)
	local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.2)
	b:SetScript("OnClick", function(self) if self.ab and P.Remove(self.ab) then C.Update() end end)
	b:SetScript("OnEnter", tileTip)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

local function fillSection(sec, items)
	for i, b in ipairs(sec.tiles) do
		local e = items[i]
		if e then
			b.ab, b.rankN = e.ab, e.rank
			b.tex:SetTexture(e.ab.icon)
			b.rank:SetText(#e.ab.ranks > 1 and tostring(e.rank) or "")
			b.cost:SetText(tostring(P.TPOf(e.ab, e.rank)))
			b:Show()
		else b.ab = nil; b:Hide() end
	end
end

------------------------------------------------------------------------
-- Known ranks (right)
------------------------------------------------------------------------
local function rowTip(self)
	local e = self.e
	if not e then return end
	local ab, rank = e.ab, e.rank
	local pet = P.Pet()
	local plan = P.Get(pet)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	local tp, rel = P.RowCost(ab, rank, plan)
	local extra, hint = {}, nil
	local st, need = P.RankState(ab, rank, pet)
	if st == "family" then extra[#extra + 1] = { "Your pet's family cannot learn this", 1, 0.19, 0.19, true }
	elseif st == "level" then extra[#extra + 1] = { "Your pet needs to be level " .. need, 1, 0.19, 0.19 }
	elseif plan[ab.key] == rank then hint = "Click to remove"
	else hint = "Click to add" end
	ns.UI.AddRankTooltip(ab, rank, {
		title = ab.name .. (#ab.ranks > 1 and (" (Rank " .. rank .. ")") or ""),
		tpLine = rel and string.format("%+d TP against the Rank %d in your build", tp, plan[ab.key]) or (tp .. " Training Points"),
		extra = extra,
		hint = hint,
	})
	GameTooltip:Show()
end

local function buildRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H)
	r.sel = r:CreateTexture(nil, "BACKGROUND"); r.sel:SetAllPoints(); r.sel:SetColorTexture(0.6, 0.35, 0.05, 0.45); r.sel:Hide()
	local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.1)
	r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(ROW_H - 4, ROW_H - 4); r.icon:SetPoint("LEFT", 3, 0)
	r.cost = W.Font(r, "GameFontHighlightSmall", "RIGHT"); r.cost:SetPoint("RIGHT", -8, 0); r.cost:SetWidth(54)
	r.text = W.Font(r, "GameFontHighlightSmall"); r.text:SetPoint("LEFT", r.icon, "RIGHT", 5, 0); r.text:SetPoint("RIGHT", r.cost, "LEFT", -4, 0); r.text:SetWordWrap(false)
	r:SetScript("OnClick", function(self) if self.e and P.Toggle(self.e.ab, self.e.rank) then C.Update() end end)
	r:SetScript("OnEnter", rowTip)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return r
end

local function paintRow(r, e, pet, plan)
	r.e = e
	local ab = e.ab
	local st = P.RankState(ab, e.rank, pet)
	local tp, rel = P.RowCost(ab, e.rank, plan)
	local picked = plan[ab.key] == e.rank
	r.icon:SetTexture(ab.icon)
	r.icon:SetDesaturated(st ~= "ok")
	r.text:SetText(ab.name .. (#ab.ranks > 1 and ("  |cff9d9d9dRank " .. e.rank .. "|r") or ""))
	r.cost:SetText(picked and (tp .. " TP") or (rel and string.format("%+d TP", tp) or (tp .. " TP")))
	r.sel:SetShown(picked)
	if st ~= "ok" then r.text:SetTextColor(0.5, 0.5, 0.5); r.cost:SetTextColor(0.5, 0.5, 0.5)
	else
		r.text:SetTextColor(1, 1, 1)
		if rel and tp < 0 then r.cost:SetTextColor(0.1, 1, 0.1) else r.cost:SetTextColor(1, 0.82, 0) end
	end
end

------------------------------------------------------------------------
-- Update
------------------------------------------------------------------------
function C.Update()
	if not (frame and frame:IsShown()) then return end
	local pet = P.Pet()
	local plan = pet and P.Get(pet) or {}
	local t = pet and P.Totals() or {}
	if pet then
		frame.total:SetText(t.total and tostring(t.total) or "n/a")
		frame.cost:SetText(tostring(t.cost))
		if t.remaining then
			frame.left:SetText(tostring(t.remaining))
			if t.remaining < 0 then frame.left:SetTextColor(1, 0.19, 0.19) else frame.left:SetTextColor(0.1, 1, 0.1) end
		else frame.left:SetText("n/a"); frame.left:SetTextColor(1, 1, 1) end
		list.empty:SetText("")
	else
		frame.total:SetText("-"); frame.cost:SetText("-"); frame.left:SetText("-"); frame.left:SetTextColor(1, 1, 1)
		list.empty:SetText("Summon a pet to plan its build.")
	end
	frame.petName:SetText(pet and string.format("%s  |cffb0b0b0Level %d %s|r", pet.name, pet.level, pet.family) or "")

	local a, p = C.BuildLists(plan)
	fillSection(build.sections[1], a); fillSection(build.sections[2], p)
	build.sections[1].more:SetText(#a > CAP[1] and ("+" .. (#a - CAP[1])) or "")
	build.sections[2].more:SetText(#p > CAP[2] and ("+" .. (#p - CAP[2])) or "")

	P.KnownRanks(entries)
	local vis = list.visible
	local maxOff = math.max(0, #entries - vis)
	offset = clamp(offset, 0, maxOff)
	for i, r in ipairs(list.rows) do
		local e = pet and i <= vis and entries[offset + i]
		if e then paintRow(r, e, pet, plan); r:Show() else r:Hide() end
	end
	if pet and #entries > vis then
		local h = math.max(14, list.trackH * vis / #entries)
		list.thumb:SetHeight(h); list.thumb:ClearAllPoints()
		list.thumb:SetPoint("TOPRIGHT", list, "TOPRIGHT", -3, -(list.trackTop + (list.trackH - h) * offset / maxOff))
		list.thumb:Show()
	else list.thumb:Hide() end

	frame.clear:SetEnabled(pet ~= nil and t.count ~= nil and t.count > 0)
	frame.save:SetEnabled(pet ~= nil and t.count ~= nil and t.count > 0)
	UIDropDownMenu_SetText(frame.menu, P.loaded or "Saved builds")
	if pet then UIDropDownMenu_EnableDropDown(frame.menu) else UIDropDownMenu_DisableDropDown(frame.menu) end
	if ns.LeftPage and ns.LeftPage.UpdateCalc then ns.LeftPage.UpdateCalc() end
end

function C.Scroll(delta) offset = offset - delta; C.Update() end

------------------------------------------------------------------------
-- Popups (native StaticPopup, registered on first use) and the saved-builds menu
------------------------------------------------------------------------
local popupsReady
local function EditOf(self) return self.editBox or self.EditBox end

local function DoSave(name)
	local saved = P.SaveBuild(name)
	if saved then ns.Note("Build saved as \"" .. saved .. "\".") end
	C.Update()
end

local function RegisterPopups()
	if popupsReady then return end
	popupsReady = true
	StaticPopupDialogs["PETBOOK_SAVE_BUILD"] = {
		text = "Name this build:", button1 = SAVE or "Save", button2 = CANCEL, hasEditBox = 1, maxLetters = 32,
		OnShow = function(self)
			local eb = EditOf(self)
			eb:SetText(P.loaded or ""); eb:HighlightText(); eb:SetFocus()
		end,
		OnAccept = function(self)
			local name = P.CleanName(EditOf(self):GetText())
			if name == "" then return end
			if P.FindBuild(name) then StaticPopup_Show("PETBOOK_OVERWRITE_BUILD", name, nil, name) else DoSave(name) end
		end,
		EditBoxOnEnterPressed = function(self)
			local parent = self:GetParent()
			if parent.button1 and parent.button1:IsEnabled() then parent.button1:Click() end
		end,
		EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
		timeout = 0, whileDead = 1, hideOnEscape = 1,
	}
	StaticPopupDialogs["PETBOOK_OVERWRITE_BUILD"] = {
		text = "A build named \"%s\" already exists. Replace it?", button1 = YES, button2 = NO,
		OnAccept = function(_, name) DoSave(name) end,
		timeout = 0, whileDead = 1, hideOnEscape = 1,
	}
	StaticPopupDialogs["PETBOOK_DELETE_BUILD"] = {
		text = "Delete the saved build \"%s\"?", button1 = YES, button2 = NO,
		OnAccept = function(_, name) P.DeleteBuild(name); C.Update() end,
		timeout = 0, whileDead = 1, hideOnEscape = 1,
	}
end

function C.AskSave()
	if not P.Pet() or next((P.Get())) == nil then ns.Note("Plan something first: the build is empty."); return end
	RegisterPopups()
	StaticPopup_Show("PETBOOK_SAVE_BUILD")
end

local function InitMenu(_, level, menuList)
	local builds = ns.cdb.builds
	if level == 2 and menuList == "delete" then
		for _, b in ipairs(builds) do
			local info = UIDropDownMenu_CreateInfo()
			info.text, info.notCheckable = b.name, true
			info.func = function() RegisterPopups(); StaticPopup_Show("PETBOOK_DELETE_BUILD", b.name, nil, b.name); CloseDropDownMenus() end
			UIDropDownMenu_AddButton(info, 2)
		end
		return
	end
	if #builds == 0 then
		local info = UIDropDownMenu_CreateInfo()
		info.text, info.disabled, info.notCheckable = "No saved builds", true, true
		UIDropDownMenu_AddButton(info, 1)
		return
	end
	for _, b in ipairs(builds) do
		local info = UIDropDownMenu_CreateInfo()
		info.text, info.checked = b.name, P.loaded == b.name
		info.func = function() if P.LoadBuild(b.name) then C.Update() end end
		UIDropDownMenu_AddButton(info, 1)
	end
	local info = UIDropDownMenu_CreateInfo()
	info.text, info.hasArrow, info.menuList, info.notCheckable = "Delete", true, "delete", true
	UIDropDownMenu_AddButton(info, 1)
end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------
local function SavePosition()
	local point, _, relPoint, x, y = frame:GetPoint()
	if type(x) == "number" then ns.db.planPos = { point, relPoint, math.floor(x + 0.5), math.floor(y + 0.5) } end
end

local function place()
	frame:ClearAllPoints()
	local pos = ns.db.planPos
	if pos then frame:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0); return end
	local main = ns.UI and ns.UI.main
	if main then frame:SetPoint("CENTER", main, "CENTER", -120, 0) else frame:SetPoint("CENTER") end
end

local function Create()
	local okT, f = pcall(CreateFrame, "Frame", "PetbookBuildFrame", UIParent, "PortraitFrameTemplate")
	frame = okT and f or CreateFrame("Frame", "PetbookBuildFrame", UIParent)
	C.frame = frame
	frame:SetFrameStrata("DIALOG")
	frame:SetSize(FRAME_W, FRAME_H)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	table.insert(UISpecialFrames, "PetbookBuildFrame")
	if okT then
		if frame.SetTitle then frame:SetTitle("Build Planner") end
		if frame.SetPortraitToAsset then frame:SetPortraitToAsset(ns.ICON) end
		if frame.CloseButton then frame.CloseButton:SetScript("OnClick", function() frame:Hide() end) end
	end
	-- the title bar drags the window
	local drag = CreateFrame("Frame", nil, frame)
	drag:SetPoint("TOPLEFT", frame, "TOPLEFT", 60, 0); drag:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -30, 0); drag:SetHeight(HDR)
	drag:EnableMouse(true); drag:RegisterForDrag("LeftButton")
	drag:SetScript("OnDragStart", function() frame:StartMoving() end)
	drag:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); SavePosition() end)
	frame.drag = drag
	local page = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
	page:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, -(HDR + 2)); page:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -5, 5)
	W.CropAtlas(page, "spellbook-Page-Left-C60", 0.085, 0.78, 0.68, 0.48, 1)

	-- top bar: total TP (nothing trained), what the build costs, what is left
	local bar = W.Inset(frame)
	bar:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + 6, -(HDR + 10)); bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, -(HDR + 10)); bar:SetHeight(BAR_H)
	frame.bar = bar
	frame.petName = W.Font(bar, "GameFontHighlightSmall"); frame.petName:SetPoint("LEFT", 10, 0)
	local function column(label, x)
		local l = W.Gold(W.Font(bar, "GameFontNormalSmall", "CENTER")); l:SetText(label); l:SetPoint("TOP", bar, "TOPLEFT", x, -5)
		local v = W.Font(bar, "GameFontHighlightLarge", "CENTER"); v:SetPoint("BOTTOM", bar, "BOTTOMLEFT", x, 5)
		return v
	end
	local bw = FRAME_W - 2 * PAD - 6
	frame.total = column("Training Points", bw * 0.52)
	frame.cost = column("Planned", bw * 0.72)
	frame.left = column("Remaining", bw * 0.90)

	-- left: the build
	build = W.Inset(frame)
	frame.build = build
	build:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -8)
	build:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD + 6, FOOT_H + 14)
	build:SetWidth(LEFT_W)
	build.title = W.Gold(W.Font(build, "GameFontNormalSmall")); build.title:SetText("Build"); build.title:SetPoint("TOPLEFT", 9, -7)
	build.sections = {}
	local y = 26
	for k, label in ipairs({ "Abilities", "Passives" }) do
		local sec = { tiles = {} }
		sec.label = W.Label(W.Font(build, "GameFontNormalSmall")); sec.label:SetText(label); sec.label:SetTextColor(0.85, 0.72, 0.4)
		sec.label:SetPoint("TOPLEFT", build, "TOPLEFT", 9, -y)
		sec.more = W.Font(build, "GameFontHighlightSmall", "RIGHT"); sec.more:SetPoint("TOPRIGHT", build, "TOPRIGHT", -9, -y)
		y = y + 16
		for i = 1, CAP[k] do
			local b = buildTile(build)
			local col, line = (i - 1) % COLS, math.floor((i - 1) / COLS)
			b:SetPoint("TOPLEFT", build, "TOPLEFT", 9 + col * (TILE + TGAP), -(y + line * (TILE + TCOST + 6)))
			sec.tiles[i] = b
		end
		y = y + math.ceil(CAP[k] / COLS) * (TILE + TCOST + 6) + 4
		build.sections[k] = sec
	end

	-- right: every known rank
	list = W.Inset(frame)
	frame.list = list
	list:SetPoint("TOPLEFT", build, "TOPRIGHT", 8, 0)
	list:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, FOOT_H + 14)
	list.heading = W.Gold(W.Font(list, "GameFontNormalSmall")); list.heading:SetText("Known ranks"); list.heading:SetPoint("TOPLEFT", 9, -7)
	list.empty = W.Font(list, "GameFontNormal", "CENTER"); list.empty:SetPoint("CENTER")
	list.thumb = list:CreateTexture(nil, "OVERLAY"); list.thumb:SetWidth(4); list.thumb:SetColorTexture(0.62, 0.46, 0.2, 0.9); list.thumb:Hide()
	local listH = FRAME_H - (HDR + 10) - BAR_H - 8 - FOOT_H - 14
	list.trackTop = 24
	list.visible = clamp(math.floor((listH - list.trackTop - 6) / ROW_H), 4, MAX_ROWS)
	list.trackH = list.visible * ROW_H
	list.rows = {}
	for i = 1, list.visible do
		local r = buildRow(list)
		r:SetPoint("TOPLEFT", list, "TOPLEFT", 4, -(list.trackTop + (i - 1) * ROW_H)); r:SetPoint("RIGHT", list, "RIGHT", -10, 0)
		list.rows[i] = r
	end
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, d) C.Scroll(d) end)

	-- footer: separator bar, Clear, saved builds, Save Build
	local sep = W.Inset(frame)
	sep:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD + 6, FOOT_H + 4); sep:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, FOOT_H + 4)
	sep:SetHeight(3)
	frame.clear = W.Button(frame, "Clear", 64, 24, function() P.Clear(); C.Update() end)
	frame.clear:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD + 6, 16)
	frame.menu = CreateFrame("Frame", "PetbookBuildMenu", frame, "UIDropDownMenuTemplate")
	frame.menu:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD + 66, 12)
	UIDropDownMenu_SetWidth(frame.menu, 130)
	UIDropDownMenu_Initialize(frame.menu, InitMenu)
	frame.save = W.Button(frame, "Save Build", 96, 24, function() C.AskSave() end)
	frame.save:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, 16)
	frame:SetScript("OnHide", function()
		offset = 0
		P.loaded = nil
		if CloseDropDownMenus then CloseDropDownMenus() end
		for i = #entries, 1, -1 do entries[i] = nil end
		for _, r in ipairs(list.rows) do r.e = nil end
		GameTooltip:Hide()
		if ns.LeftPage and ns.LeftPage.UpdateCalc then ns.LeftPage.UpdateCalc() end
	end)
	frame:SetScript("OnShow", function() C.Update() end)
	frame:Hide()
	return frame
end

function C.Open()
	if InCombatLockdown and InCombatLockdown() then ns.Note("The Build Planner is not available in combat."); return false end
	if not ns.UI.main or not ns.UI.main:IsShown() then ns.Show() end
	if not frame then Create(); place() end
	frame:Show()
	return true
end

function C.Close() if frame and frame:IsShown() then frame:Hide() end end
function C.Toggle() if frame and frame:IsShown() then frame:Hide() else C.Open() end end
function C.IsOpen() return frame ~= nil and frame:IsShown() end
