-- Petbook: LEFT page of the book. Header and rule; the pet model with its happiness icon and the XP / loyalty / TP bars on the left; the
-- stat sheet on the right (same sections, stats and order as the native Forever pet sheet) in a framed, shaded inset with framed section
-- headers; under the left column's bars the framed "Trained" block (Abilities, Passives) with the column's own x and width; the Pet
-- Families button and stable slots along the bottom. The space under the stat sheet is left free.
-- Everything is placed by LP.Layout(width, height) from fractions of the page, so the page scales with the book.
local _, ns = ...
local W = ns.W
local LP = {}
ns.LeftPage = LP

local MAX_ROWS = 18
local COLS = 8                                 -- icons per line in the Trained block
local CAP = { 16, 8 }                          -- Abilities: two lines, Passives: one line; more ends in a "+N" cell
-- Header, body and strip proportions (fractions of the page height / width)
local RULE_AT, BODY_AT = 0.085, 0.10
local MODEL_W, STAT_X = 0.47, 0.49
local BTN_W = 180                            -- both buttons of the Build Planner block
local btKnown, btMoving = false, false         -- Beast Training: known to the character; the window is being dragged
local BEAST_TRAINING = 5149                  -- the hunter's Beast Training spell
local SHEET_FRAC = 0.80                        -- stat sheet height as a share of the body; the rest is free space
local UNITS = { header = 1.25, stat = 1, res = 1.2 }

-- Happiness: Forever draws it from the atlases UI-PetMad (1), UI-PetNeutral (2), UI-PetHappiness (3) (Blizzard_FrameXML/PetHappiness.lua).
-- Classic's UI-PetHappiness texture, used only when the atlases are missing, holds Happy, Content, Unhappy left to right.
LP.HAPPY_ATLAS = { [1] = "UI-PetMad", [2] = "UI-PetNeutral", [3] = "UI-PetHappiness" }
LP.HAPPY_COORDS = { [1] = { 0.375, 0.5625, 0, 0.359375 }, [2] = { 0.1875, 0.375, 0, 0.359375 }, [3] = { 0, 0.1875, 0, 0.359375 } }
local HAPPY_TEXTURE = "Interface\\PetPaperDollFrame\\UI-PetHappiness"

local page
local sheetScratch, trainedScratch = {}, {}

local function G(name, default) local v = _G[name]; if type(v) == "string" then return v end return default end

local function rowOnEnter(self)
	local p = LP.last
	if not (p and self.id) then return end
	local tip = ns.Stats.Tip(p, self.id)
	if not tip then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(tip.title, 1, 1, 1)
	for _, l in ipairs(tip.lines) do
		if l.double then
			GameTooltip:AddDoubleLine(l[1], l[2], 1, 0.82, 0, l.grey and 0.62 or 1, l.grey and 0.62 or 0.82, l.grey and 0.62 or 0)
		else
			GameTooltip:AddLine(type(l[1]) == "string" and l[1]:gsub("%%%%", "%%") or l[1], l[2], l[3], l[4], l[5])
		end
	end
	GameTooltip:Show()
end

local function buildRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.label = W.Font(r, "GameFontNormal")
	r.value = W.Font(r, "GameFontHighlight", "RIGHT")
	r.value:SetPoint("RIGHT", -8, 0)
	r.hdr = W.Inset(r, true)                       -- framed section header
	r.hdr:SetAllPoints()
	r.hdr.fill:SetColorTexture(0.42, 0.3, 0.08, 0.6)
	r.hdr:Hide()
	r.title = W.Gold(W.Font(r.hdr, "GameFontNormal", "CENTER"))
	r.title:SetAllPoints()
	r:SetScript("OnEnter", rowOnEnter)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return r
end

-- Happiness icon tooltip, as the native indicator shows it: state, damage percentage, loyalty trend, diet.
local function happyOnEnter(self)
	local p = LP.last
	if not (p and p.happiness) then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(G("PET_HAPPINESS" .. p.happiness, ns.Stats.HAPPY[p.happiness] or ""), 1, 1, 1)
	if p.happyDamage then GameTooltip:AddLine(string.format(G("PET_DAMAGE_PERCENTAGE", "Damage: %d%%"), p.happyDamage), 1, 0.82, 0) end
	if (p.loyaltyRate or 0) < 0 then GameTooltip:AddLine(G("LOSING_LOYALTY", "Losing loyalty"), 1, 0.82, 0)
	elseif (p.loyaltyRate or 0) > 0 then GameTooltip:AddLine(G("GAINING_LOYALTY", "Gaining loyalty"), 1, 0.82, 0) end
	local diet = C_PetInfo and C_PetInfo.GetPetFoodTypes and C_PetInfo.GetPetFoodTypes()
	if type(diet) == "table" and #diet > 0 then
		GameTooltip:AddLine(string.format(G("PET_DIET_TEMPLATE", "Diet: %s"), table.concat(diet, G("PET_FOOD_DELIMIT", ", "))), 1, 0.82, 0, true)
	end
	GameTooltip:Show()
end

function LP.SetHappiness(tex, level)
	if not LP.HAPPY_ATLAS[level] then return false end
	if W.HasAtlas(LP.HAPPY_ATLAS[level]) then
		tex:SetAtlas(LP.HAPPY_ATLAS[level])
		tex:SetTexCoord(0, 1, 0, 1)
	else
		local c = LP.HAPPY_COORDS[level]
		tex:SetTexture(HAPPY_TEXTURE)
		tex:SetTexCoord(c[1], c[2], c[3], c[4])
	end
	return true
end

local function slotTip(self)
	if not self.ab then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:AddLine(#self.ab.ranks > 1 and (self.ab.name .. " (Rank " .. self.r .. ")") or self.ab.name, 1, 0.82, 0)
	GameTooltip:AddLine(self.ab.kind == "Passive" and "Passive" or "Ability", 1, 1, 1)
	GameTooltip:Show()
end

local function moreTip(self)
	local list = self.hidden
	if not list then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	for _, e in ipairs(list) do GameTooltip:AddLine(#e.ab.ranks > 1 and (e.ab.name .. " (Rank " .. e.rank .. ")") or e.ab.name, 1, 1, 1) end
	GameTooltip:Show()
end

function LP.Build(parent)
	page = CreateFrame("Frame", nil, parent)
	LP.page = page

	-- pet identity: family icon + name and level, centred in the band above the divider (not the window title bar)
	page.famIcon = page:CreateTexture(nil, "ARTWORK")
	page.famBorder = page:CreateTexture(nil, "OVERLAY")
	page.famBorder:SetTexture("Interface\\Buttons\\UI-Quickslot2")
	page.name = W.Gold(W.Font(page, "GameFontNormalHuge"))
	page.name:SetWordWrap(false)
	page.sub = W.Font(page, "GameFontHighlight")
	page.rule = page:CreateTexture(nil, "ARTWORK")
	if not W.Atlas(page.rule, "spellbook-divider", 0.35, 0.22, 0.1, 0.8) then page.ruleFlat = true end

	-- model frame; the model itself is built on first show
	page.modelBox = W.Inset(page)

	local function bar(label, r, g, b)
		local fs = W.Label(W.Font(page, "GameFontNormalSmall"))
		fs:SetText(label)
		local bb = W.Bar(page, 10, 14, r, g, b)
		bb.caption = fs
		return bb
	end
	page.xp = bar("Experience", 0.58, 0.0, 0.55)
	page.loy = bar("Loyalty", 0.2, 0.7, 0.3)
	page.tp = bar("Training points (remaining / max)", 0.9, 0.7, 0.1)

	-- stat sheet inset with pooled rows
	page.sheet = W.Inset(page)
	page.rows = {}
	for i = 1, MAX_ROWS do page.rows[i] = buildRow(page.sheet) end

	-- Build Planner block: under the stat sheet, beside the Trained block
	page.calc = W.Inset(page)
	page.calc.title = W.Gold(W.Font(page.calc, "GameFontNormalSmall")); page.calc.title:SetText("Build Planner")
	page.calc.summary = W.Font(page.calc, "GameFontHighlight"); page.calc.summary:SetJustifyV("TOP"); page.calc.summary:SetWordWrap(true)
	page.calc.button = W.Button(page.calc, "Open Planner", BTN_W, 24, function() ns.Calc.Toggle() end)
	-- Beast Training: a secure button that casts the hunter's Beast Training spell. A protected frame cannot be hidden in combat, and neither
	-- can its parent, so it lives on UIParent (not inside the window) and is only placed over this slot. Petbook's window therefore
	-- stays a plain frame that opens and closes freely in combat; the button follows it out of combat and is hidden in combat.
	page.calc.btSlot = CreateFrame("Frame", nil, page.calc)
	page.calc.btSlot:SetSize(BTN_W, 24)
	-- follow the window and the planner block (hooks only: nothing replaces their scripts)
	parent:HookScript("OnShow", LP.SyncBeastTraining)
	parent:HookScript("OnHide", LP.SyncBeastTraining)
	parent:HookScript("OnDragStart", function() btMoving = true; LP.SyncBeastTraining() end)
	parent:HookScript("OnDragStop", function() btMoving = false; LP.SyncBeastTraining() end)
	page.calc:HookScript("OnShow", LP.SyncBeastTraining)
	page.calc:HookScript("OnHide", LP.SyncBeastTraining)
	local ev = CreateFrame("Frame")
	ev:RegisterEvent("PLAYER_REGEN_ENABLED")
	ev:SetScript("OnEvent", function() LP.SetupBeastTraining() end)   -- builds the button too, if the window was first opened in combat
	LP.SetupBeastTraining()

	-- Trained block: its own frame under the left column's bars
	page.strip = W.Inset(page)
	page.strip.title = W.Gold(W.Font(page.strip, "GameFontNormalSmall"))
	page.strip.title:SetText("Trained")
	page.strip.rows = {}
	for k, label in ipairs({ "Abilities", "Passives" }) do
		local row = { icons = {} }
		row.label = W.Label(W.Font(page.strip, "GameFontNormalSmall"))
		row.label:SetText(label)
		row.label:SetTextColor(0.85, 0.72, 0.4)
		for i = 1, CAP[k] do
			local b = CreateFrame("Button", nil, page.strip)
			b.tex = b:CreateTexture(nil, "ARTWORK")
			b.tex:SetAllPoints()
			b.rank = W.Font(b, "NumberFontNormalSmall", "RIGHT")
			b.rank:SetPoint("BOTTOMRIGHT", -1, 1)
			b.more = W.Font(b, "GameFontHighlight", "CENTER"); b.more:SetAllPoints()
			b:SetScript("OnEnter", function(self) if self.hidden then moreTip(self) else slotTip(self) end end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			b:SetScript("OnClick", function(self) if self.ab and ns.UI.ShowDetails then ns.UI.ShowDetails(self.ab, self.r) end end)
			row.icons[i] = b
		end
		page.strip.rows[k] = row
	end
	return page
end

-- Trained rows: highest rank first, then alphabetical (ns.BuildTrained). A section longer than its capacity ends in a "+N" cell that lists the rest.
local function fillStrip(map)
	local t = ns.BuildTrained(map, trainedScratch)
	local total = 0
	for k, list in ipairs({ t.abilities, t.passives }) do
		local row = page.strip.rows[k]
		local cap = CAP[k]
		local over = #list > cap
		local shown = over and cap - 1 or #list
		for i = 1, cap do
			local b = row.icons[i]
			local e = i <= shown and list[i]
			b.hidden = nil
			if e then
				b.ab, b.r = e.ab, e.rank
				b.tex:SetTexture(e.ab.icon); b.tex:Show()
				b.rank:SetText(#e.ab.ranks > 1 and e.rank or "")
				b.more:SetText("")
				b:Show()
			elseif over and i == cap then
				b.ab, b.r = nil, nil
				b.tex:Hide(); b.rank:SetText("")
				b.hidden = { unpack(list, cap) }
				b.more:SetText("+" .. (#list - cap + 1))
				b:Show()
			else
				b.ab = nil; b:Hide()
			end
		end
		total = total + #list
	end
	return total
end

-- The pet's 3D model with the happiness icon. Created the first time a pet is shown; emptied (and unloaded) whenever it is hidden.
local function ShowModel(p)
	if not page.model then
		local m = CreateFrame("PlayerModel", nil, page.modelBox)
		m:SetPoint("TOPLEFT", 1, -1); m:SetPoint("BOTTOMRIGHT", -1, 1)
		m:SetScript("OnHide", function(self) self.shownKey = nil; if self.ClearModel then self:ClearModel() end end)
		W.Rotatable(m)
		m.cover = CreateFrame("Frame", nil, m)
		m.cover:SetPoint("BOTTOMLEFT"); m.cover:SetPoint("BOTTOMRIGHT"); m.cover:SetHeight(34)
		m.cover.bg = m.cover:CreateTexture(nil, "BACKGROUND"); m.cover.bg:SetAllPoints(); m.cover.bg:SetColorTexture(0.45, 0.05, 0.02, 0.85)
		m.cover.text = W.Font(m.cover, "GameFontHighlightSmall", "CENTER")
		m.cover.text:SetAllPoints()
		m.happy = CreateFrame("Button", nil, m)
		m.happy.tex = m.happy:CreateTexture(nil, "ARTWORK"); m.happy.tex:SetAllPoints()
		m.happy:SetScript("OnEnter", happyOnEnter)
		m.happy:SetScript("OnLeave", function() GameTooltip:Hide() end)
		page.model = m
		LP.LayoutModel()
	end
	local m = page.model
	m:Show()
	-- a different pet starts facing front again; refreshes of the same pet keep the rotation you set
	local key = p.stable and ("s" .. tostring(p.displayID or p.creatureID or p.name)) or ("l" .. tostring(p.name))
	if m.shownKey ~= key then
		m.shownKey = key
		m.facing = 0
		if p.stable then
			local ok1 = p.displayID and m.SetDisplayInfo and pcall(m.SetDisplayInfo, m, p.displayID)
			if not ok1 and p.creatureID and m.SetCreature then pcall(m.SetCreature, m, p.creatureID) end
		elseif m.SetUnit then
			pcall(m.SetUnit, m, "pet")
		end
		if m.SetFacing then m:SetFacing(0) end
	end
	m.cover:SetShown(p.stable and true or false)
	if p.stable then m.cover.text:SetText("Stabled\nLast Seen: " .. ((p.statsAt and date) and date("%b %d, %Y %H:%M", p.statsAt) or "not recorded")) end
	local show = (not p.stable) and p.happiness and LP.SetHappiness(m.happy.tex, p.happiness)
	m.happy:SetShown(show and true or false)
end

local function layoutSheet(p)
	local list, n = ns.Stats.Sheet(p, sheetScratch)
	local unit = LP.unit or 18
	local y = LP.pad or 6
	for i = 1, MAX_ROWS do
		local r = page.rows[i]
		local e = i <= n and list[i]
		if not e then
			r:Hide()
		else
			local h = math.floor(unit * (e.header and UNITS.header or (e.icon and UNITS.res or UNITS.stat)) + 0.5)
			r:SetHeight(h)
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", page.sheet, "TOPLEFT", LP.pad or 6, -y)
			r:SetPoint("TOPRIGHT", page.sheet, "TOPRIGHT", -(LP.pad or 6), -y)
			r.id = e.id
			if e.header then
				r.bg:Hide()
				r.hdr:Show(); r.hdr:Edge(LP.px or 1)
				r.title:SetText(e.header)
				r.label:SetText(""); r.value:SetText(""); r.icon:Hide()
			else
				r.hdr:Hide()
				r.bg:SetColorTexture(1, 1, 1, 0.07)
				r.bg:SetShown(e.odd and true or false)
				r.title:SetText("")
				r.label:SetText(e.label .. ":")
				r.label:SetTextColor(1, 0.82, 0)
				r.value:SetText(e.value)
				r.label:ClearAllPoints()
				if e.icon and W.HasAtlas(e.icon) then
					r.icon:SetSize(h - 2, h - 2); r.icon:ClearAllPoints(); r.icon:SetPoint("LEFT", 4, 0)
					r.icon:SetAtlas(e.icon); r.icon:Show()
					r.label:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
				else
					r.icon:Hide()
					r.label:SetPoint("LEFT", 8, 0)
				end
			end
			r:Show()
			y = y + h
		end
	end
	return n
end

function LP.LayoutModel()
	local m = page.model
	if not m then return end
	local s = LP.s or 24
	m.happy:ClearAllPoints(); m.happy:SetPoint("TOPLEFT", 6, -6)
	m.happy:SetSize(s, s)
end

-- Places every block from the page size. foot = height of the bottom strip (Pet Families button, stable slots).
function LP.Layout(w, h)
	if not page then return end
	local px = math.max(1, math.floor(h / 540 + 0.5))      -- hairline thickness follows the page
	local pad = math.max(4, math.floor(h * 0.012 + 0.5))
	LP.pad = pad
	local foot = math.floor(h * 0.05 + 0.5)
	local gap = math.floor(h * 0.014 + 0.5)
	LP.pad, LP.s, LP.px = pad, math.floor(h * 0.04 + 0.5), px

	-- header rule; the pet name sits in the parchment band above it, not against the top edge
	local ruleY = math.floor(h * RULE_AT + 0.5)
	page.rule:ClearAllPoints()
	page.rule:SetPoint("TOPLEFT", 0, -ruleY); page.rule:SetPoint("TOPRIGHT", 0, -ruleY)
	page.rule:SetHeight(page.ruleFlat and px or math.max(6, math.floor(h * 0.014 + 0.5)))
	-- the quickslot border keeps its size (the 36 px slot plus 8 px on each side); the icon is sized to sit inside its ring.
	-- Both are centred on the same point, and the icon is cropped like the other framed icons.
	local slot = math.max(28, math.min(40, ruleY - 8))
	local frame = slot + 16
	W.QuickslotBorder(page.famBorder, page.famIcon, frame)
	page.famBorder:ClearAllPoints(); page.famBorder:SetPoint("CENTER", page, "TOPLEFT", slot / 2, -ruleY / 2)
	page.name:ClearAllPoints()
	page.name:SetPoint("BOTTOMLEFT", page.famBorder, "RIGHT", 0, 1)
	page.name:SetPoint("RIGHT", page, "RIGHT", 0, 0)
	page.sub:ClearAllPoints()
	page.sub:SetPoint("TOPLEFT", page.name, "BOTTOMLEFT", 0, -1)

	local top = math.floor(h * BODY_AT + 0.5)
	local bodyBottom = h - foot - gap
	local bodyH = bodyBottom - top
	local modelW = math.floor(w * MODEL_W)
	local statX = math.floor(w * STAT_X)

	-- stat sheet: rows share the inset height by units; the space below the sheet stays free
	local sheet = page.sheet
	local sheetH = math.floor(bodyH * SHEET_FRAC)
	sheet:ClearAllPoints()
	sheet:SetPoint("TOPLEFT", page, "TOPLEFT", statX, -top)
	sheet:SetSize(w - statX, sheetH)
	sheet:Edge(px)
	LP.unit = (sheetH - 2 * pad) / (3 * UNITS.header + 9 * UNITS.stat + 5 * UNITS.res)

	-- Build Planner block: the space under the stat sheet, to the right of the Trained block
	local calc = page.calc
	local cy = top + sheetH + gap
	calc:ClearAllPoints()
	calc:SetPoint("TOPLEFT", page, "TOPLEFT", statX, -cy)
	calc:SetSize(w - statX, math.max(40, bodyBottom - cy))
	calc:Edge(px)
	calc.title:ClearAllPoints(); calc.title:SetPoint("TOPLEFT", calc, "TOPLEFT", pad, -pad)
	calc.btSlot:ClearAllPoints(); calc.btSlot:SetPoint("BOTTOMRIGHT", calc, "BOTTOMRIGHT", -pad, pad)
	LP.PlaceButtons()
	calc.summary:ClearAllPoints()
	calc.summary:SetPoint("TOPLEFT", calc, "TOPLEFT", pad, -(pad + 16)); calc.summary:SetPoint("RIGHT", calc, "RIGHT", -pad, 0)

	-- Trained block: bottom of the left column, same x and width as the model and the bars
	local igap = math.max(2, math.floor(w * 0.006 + 0.5))
	local cell = math.floor((modelW - 2 * pad - (COLS - 1) * igap) / COLS)
	local lblH, titleH = 12, 14
	local secH = { lblH + 2 + 2 * cell + igap, lblH + 2 + cell }
	local stripH = pad + titleH + pad + secH[1] + pad + secH[2] + pad
	local strip = page.strip
	strip:ClearAllPoints()
	strip:SetPoint("BOTTOMLEFT", page, "TOPLEFT", 0, -bodyBottom)
	strip:SetSize(modelW, stripH)
	strip:Edge(px)
	strip.title:ClearAllPoints(); strip.title:SetPoint("TOPLEFT", strip, "TOPLEFT", pad, -pad)
	local y = pad + titleH + pad
	for k, row in ipairs(strip.rows) do
		row.label:ClearAllPoints(); row.label:SetPoint("TOPLEFT", strip, "TOPLEFT", pad, -y)
		for i, b in ipairs(row.icons) do
			local col, line = (i - 1) % COLS, math.floor((i - 1) / COLS)
			b:SetSize(cell, cell)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", strip, "TOPLEFT", pad + col * (cell + igap), -(y + lblH + 2 + line * (cell + igap)))
		end
		y = y + secH[k] + pad
	end

	-- bars under the model, then the Trained block; the model takes what is left of the column
	local barH = math.max(10, math.floor(LP.unit * 0.8))
	local bgap = math.max(3, math.floor(LP.unit * 0.3))
	local block = 3 * (lblH + barH + bgap)
	local mh = bodyH - block - stripH - 2 * gap
	page.modelBox:ClearAllPoints()
	page.modelBox:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -top)
	page.modelBox:SetSize(modelW, mh)
	page.modelBox:Edge(px)
	for i, b in ipairs({ page.xp, page.loy, page.tp }) do
		local by = top + mh + gap + (i - 1) * (lblH + barH + bgap)
		b.caption:ClearAllPoints(); b.caption:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -by)
		b:ClearAllPoints(); b:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -(by + lblH))
		b:SetSize(modelW, barH)
	end
	LP.LayoutModel()
	LP.size = { w = w, h = h, foot = foot, top = top, bodyBottom = bodyBottom, modelW = modelW, statX = statX }
	if LP.last then layoutSheet(LP.last) end
	LP.SyncBeastTraining()
	return foot
end

function ns.SpellName(id)
	if C_Spell and C_Spell.GetSpellInfo then local info = C_Spell.GetSpellInfo(id); return info and info.name end
	if GetSpellInfo then return (GetSpellInfo(id)) end
end

-- The secure button, made out of combat only (a protected frame can't be set up in combat).
local function makeBeastTraining(calc)
	local bt = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate,SecureActionButtonTemplate")
	bt:SetSize(BTN_W, 24)
	bt:SetText("Beast Training")
	bt:Hide()
	calc.beastTraining = bt
	-- Secure clicks follow the ActionButtonUseKeyDown CVar: listen for both press and release.
	bt:RegisterForClicks("AnyUp", "AnyDown")
	-- the restricted environment hides it when combat starts ("keep" is no action: out of combat Petbook decides)
	RegisterStateDriver(bt, "visibility", "[combat] hide; keep")
	bt:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(BEAST_TRAINING)
		else GameTooltip:AddLine(ns.SpellName(BEAST_TRAINING) or "Beast Training", 1, 1, 1) end
		GameTooltip:Show()
	end)
	bt:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- Toggle: while the Beast Training window is open, the click closes it instead of casting. PreClick runs before the
	-- secure action reads "type", so clearing it here stops the cast. Only the phase that acts (down or up, per the
	-- ActionButtonUseKeyDown CVar) decides; the button is hidden in combat, and nothing protected is touched in combat.
	bt:SetScript("PreClick", function(self, _, down)
		if InCombatLockdown and InCombatLockdown() then return end
		local shouldUseDown = _G.SecureActionButton_ShouldUseOnKeyDown
		local useDown = shouldUseDown and shouldUseDown(self)
		if useDown == nil then useDown = _G.GetCVarBool and _G.GetCVarBool("ActionButtonUseKeyDown") end
		if (not not down) ~= (not not useDown) then return end
		local trainer = _G.ClassTrainerFrame
		if trainer and trainer:IsShown() then
			self:SetAttribute("type", nil)
			if _G.HideUIPanel then _G.HideUIPanel(trainer) else trainer:Hide() end
		else
			self:SetAttribute("type", "spell")
			self:SetAttribute("spell", BEAST_TRAINING)
		end
	end)
	return bt
end

-- Whether the button belongs on screen right now, and where: over its slot in the planner block. Never touches the frame in combat
-- (it is protected); combat itself hides it, and PLAYER_REGEN_ENABLED brings it back if the window is still open.
function LP.SyncBeastTraining()
	local calc = page and page.calc
	local bt = calc and calc.beastTraining
	if not bt or (InCombatLockdown and InCombatLockdown()) then return end
	local main = ns.UI and ns.UI.main
	local slot = calc.btSlot
	local right, bottom = slot:GetRight(), slot:GetBottom()
	local scale, uiScale = slot:GetEffectiveScale(), UIParent:GetEffectiveScale()
	if not (btKnown and not btMoving and main and main:IsShown() and calc:IsVisible() and type(right) == "number" and type(bottom) == "number"
		and type(scale) == "number" and type(uiScale) == "number" and uiScale > 0) then
		bt:Hide()
		return
	end
	bt:SetScale(scale / uiScale)
	bt:ClearAllPoints(); bt:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", right, bottom)
	bt:SetFrameStrata(main:GetFrameStrata()); bt:SetFrameLevel(main:GetFrameLevel() + 60)
	bt:Show()
end

-- Sets the cast on the Beast Training button and records whether the character knows the spell. Waits if in combat.
function LP.SetupBeastTraining()
	local calc = page and page.calc
	if not calc or (InCombatLockdown and InCombatLockdown()) then return end   -- PLAYER_REGEN_ENABLED and SPELLS_CHANGED set up again
	local bt = calc.beastTraining or makeBeastTraining(calc)
	-- By spell ID, so the secure cast can't resolve to another spell named "Beast Training" (5300, a learn spell).
	bt:SetAttribute("type", "spell")
	bt:SetAttribute("spell", BEAST_TRAINING)
	btKnown = true
	if C_SpellBook and C_SpellBook.IsSpellKnown then btKnown = C_SpellBook.IsSpellKnown(BEAST_TRAINING) and true or false end
	LP.PlaceButtons()
	LP.SyncBeastTraining()
end

-- Beast Training sits at the bottom of the planner block, the Planner button directly above it (or at the bottom without it).
function LP.PlaceButtons()
	local calc = page and page.calc
	if not (calc and calc.button) then return end
	local pad = LP.pad or 8
	local lift = btKnown and (24 + 4) or 0
	calc.button:ClearAllPoints(); calc.button:SetPoint("BOTTOMRIGHT", calc, "BOTTOMRIGHT", -pad, pad + lift)
end

-- The Build Planner block: what the saved plan costs, and the open/close button.
function LP.UpdateCalc()
	if not (page and page.calc) then return end
	local c = page.calc
	local pet = ns.Plan.Pet()
	if not pet then
		c.summary:SetText("Summon a pet to plan its build.")
	else
		local t = ns.Plan.Totals()
		c.summary:SetText(t.total and string.format("%d of %d TP planned, %s%d left|r", t.cost, t.total, t.remaining < 0 and "|cffff3030" or "|cff19ff19", t.remaining) or "Plan a build before you train.")
	end
	c.button:SetText(ns.Calc.IsOpen() and "Close Planner" or "Open Planner")
	c.button:SetEnabled(pet ~= nil or ns.Calc.IsOpen())
end

function LP.Update()
	if not page then return end
	local S = ns.Stats
	local p = ns.Stable.Viewed() or S.Read()
	LP.last = p
	if p.exists then ShowModel(p) elseif page.model then page.model:Hide() end
	page.name:SetText(p.exists and (p.name or "Pet") or "No pet summoned")
	if p.exists then
		page.sub:SetText(string.format("Level %s %s%s", p.level or "?", p.family or "", p.loyaltyName and (" (" .. p.loyaltyName .. ")") or ""))
		local icon = ns.FamilyIcon(p.family)
		if icon then page.famIcon:SetTexture(icon); page.famIcon:Show(); page.famBorder:Show()
		else page.famIcon:Hide(); page.famBorder:Hide() end
	else
		page.sub:SetText("")
		page.famIcon:Hide(); page.famBorder:Hide()
	end
	local xp, xpMax = p.xp, p.xpMax
	page.xp:Set(xp, xpMax, (xp and xpMax) and (S.Big(xp) .. " / " .. S.Big(xpMax)) or "n/a")
	-- Forever exposes the loyalty LEVEL (name) only; there is no loyalty progress value, so the bar shows level / 6.
	page.loy:Set(p.loyaltyLevel, 6, p.loyaltyLevel and (p.loyaltyLevel .. " / 6") or "n/a")
	local total, used = p.tpTotal, p.tpUsed
	local max = total or S.MaxTP(p.level, p.loyaltyLevel)
	if max and used then
		page.tp:Set(max - used, max, string.format("%d / %d", max - used, max))
	else
		page.tp:Set(nil, nil, "n/a")
	end
	local n = layoutSheet(p)
	LP.trained = fillStrip(p.stable and p.abilities or ns.petNow)
	LP.UpdateCalc()
	if ns.FamUI then ns.FamUI.Sync(p) end
	return n
end
