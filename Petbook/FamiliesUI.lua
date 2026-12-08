-- Petbook: "Pet Families" on the LEFT page. Views: home (no pet) / list of families / one family (skins + trainable abilities) / one skin
-- (model, sources, zone map). A breadcrumb row (Active Pet > Pet Families > Family > Skin) navigates back; every view but the Active Pet
-- page covers the page's footer, so the stable slots only show there. Static data (Families.lua); models use Model:SetDisplayInfo(displayID)
-- and are loaded only while their view is open.
local _, ns = ...
local W = ns.W
local F = {}
ns.FamUI = F

local LIST_ROWS = 6                 -- one full-width box per family, six to a page (three pages)
local PER_LIST = LIST_ROWS
local COLS, ROWS = 4, 3
local PER_GRID = COLS * ROWS
local MAX_ABILITY = 28
local GAP = 4
local LIST_FOOT = 32      -- room under the list rows for the pager
local STYLE_ICON_FALLBACK = "Interface\\Icons\\INV_Misc_QuestionMark"
local FLAG_TEXT = { elite = "Elite", rare = "Rare", rareelite = "Rare Elite" }
local FLAG_COLOR = { elite = "ffd4af37", rare = "ff6fb7ff", rareelite = "ffe08cff" }
local FLAG_RANK = { rareelite = 3, rare = 2, elite = 1 }
F.FLAG_TEXT = FLAG_TEXT
F.FLAG_COLOR = FLAG_COLOR
local ALL_FOODS = { "Bread", "Cheese", "Fish", "Fruit", "Fungus", "Meat" }


function F.Style(fam) return fam.style and ns.FamilyStyles and ns.FamilyStyles[fam.style] end

-- The coloured role word alone (Offense / General / Defense).
function F.RoleWord(fam)
	local st = F.Style(fam)
	return st and string.format("|cff%s%s|r", st.color:gsub("#", ""), st.label) or "Role n/a"
end

local LIST_ICON = 36        -- role icons and the Feed Pet icon in the Families list
local LIST_SLOT_GAP = 2     -- between the fixed role-icon slots
local ABILITY_START = 0.625 -- the ability column starts at this fraction of the row (about 288 px at 1280x720)
local ROW_PAD = 3                   -- least space between a row's border and its content
local LIST_ROW_H = 76       -- fixed row height: 36 px icon, its border and two diet lines, with modest padding
local DIET_W = 80           -- the diet column: the longest diet (Turtle, "Fish, Fruit, Fungus, Raw Fish") on two lines
local FEED_FRAME = LIST_ICON + 2 * 8     -- the plain quickslot border texture: 52 px
local FEED_BORDER = 8                    -- how far that border reaches past the 36 px slot the role icons use
local DIET_GAP = -4                      -- diet text starts this far above the quickslot texture's bottom edge (its outer margin)
local FEED_PET = 6991
local function FeedPetIcon()
	local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(FEED_PET)
	return tex or "Interface\\Icons\\Ability_Hunter_BeastTraining"
end

-- "All" when the family eats every standard food, otherwise its food types, comma separated ("Fish, Meat").
function F.DietText(fam)
	local foods, have = {}, {}
	for food in (fam.diet or ""):gmatch("[^%-]+") do
		food = food:gsub("^%s+", ""):gsub("%s+$", "")
		foods[#foods + 1] = food; have[food] = true
	end
	local n = 0
	for _, food in ipairs(ALL_FOODS) do if have[food] then n = n + 1 end end
	if n == #ALL_FOODS then return "All" end
	return #foods > 0 and table.concat(foods, ", ") or "?"
end


-- A skin's source qualifier: nothing when it has no rare or elite creature; the flag alone when EVERY source has one; "<flag> source" only
-- when plain and rare/elite sources both exist.
function F.SkinFlagText(skin)
	local best, flagged = nil, 0
	for _, c in ipairs(skin.creatures) do
		if c.flag then
			flagged = flagged + 1
			if not best or (FLAG_RANK[c.flag] or 0) > (FLAG_RANK[best] or 0) then best = c.flag end
		end
	end
	if not best then return nil end
	local all = flagged == #skin.creatures
	return "|c" .. FLAG_COLOR[best] .. FLAG_TEXT[best] .. (all and "" or " source") .. "|r"
end

-- "Name, [Family], (levels), Zone" with the name coloured for rare / elite sources.

local function abilityIcon(name)
	local ab = ns.byName and ns.byName[name:lower()]
	return ab and ab.icon or STYLE_ICON_FALLBACK
end

local fp, view, curFam, curSkin, listPage, gridPage, selCreature
F.size = { w = 480, h = 600 }

function F.View() return view end
-- The Active Pet page (stat sheet, or the no-pet home): the only place the Pet Families button and the stable slots live.
function F.AtActivePet() return F.shown == nil or F.shown == "home" end

local function Rotate(self, dt)
	for _, m in ipairs(self.models) do
		if m:IsShown() and m.SetFacing and not m.dragX then
			m.facing = ((m.facing or 0) + dt * 0.8) % (2 * math.pi)
			m:SetFacing(m.facing)
		end
	end
end

-- Models. One rule: a model frame is cleared before anything is set on it, and the only thing ever set is the skin's own display id. A skin
-- with no known display shows nothing (the owner puts a "?" up), never another creature's model. The display is applied again when the
-- frame is shown, when it gets a size and one frame later, because a model set while its frame is hidden or still unsized can stay blank.
local function apply(m)
	if m.ClearModel then m:ClearModel() end
	local id = m.skin and m.skin.displayID
	local loaded = false
	if id and m.SetDisplayInfo then loaded = pcall(m.SetDisplayInfo, m, id) end
	if m.SetFacing then m:SetFacing(m.facing or 0) end
	return loaded
end

local function unload(m)
	m.skin = nil
	if m.ClearModel then m:ClearModel() end
end

local function onModelSize(m, w, h) if m.skin and w and h and w > 0 and h > 0 then apply(m) end end

-- Hooks every model frame this file creates.
local function prepareModel(m)
	m:SetScript("OnHide", unload)
	m:SetScript("OnShow", function(self) if self.skin then apply(self) end end)
	m:SetScript("OnSizeChanged", onModelSize)
end

-- One shared timer applies every model set this frame again one frame later: no closure per call, no timer per model.
local pending, flushing = {}, false
local function flush()
	flushing = false
	for i = #pending, 1, -1 do
		local m = pending[i]
		pending[i] = nil
		local skin = m.pending
		m.pending = nil
		if skin and m.skin == skin and m:IsShown() then apply(m) end
	end
end

-- Shows a skin on a model frame (nil empties it). Returns true when the skin has a display id to show.
local function setModel(m, skin)
	m.skin = skin
	m.facing = 0
	local loaded = apply(m)
	if skin and skin.displayID and C_Timer and C_Timer.After then
		if not m.pending then pending[#pending + 1] = m end
		m.pending = skin
		if not flushing then flushing = true; C_Timer.After(0, flush) end
	end
	return skin ~= nil and skin.displayID ~= nil and loaded
end

-- Boxes stay neutral; only the role text carries the role colour.
local function tint(box) box:SetTint(0.7, 0.6, 0.4) end

-- The same prev/next art the right-hand page (and the Spellbook) uses, with a "Page n / N" label so it is obvious the list continues.
local function pageArrow(parent, dir, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(28, 28)
	local base = "Interface\\Buttons\\UI-SpellbookIcon-" .. dir .. "Page-"
	b:SetNormalTexture(base .. "Up"); b:SetPushedTexture(base .. "Down"); b:SetDisabledTexture(base .. "Disabled")
	b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	b:SetScript("OnClick", onClick)
	return b
end

local function pager(parent, onPrev, onNext)
	local p = CreateFrame("Frame", nil, parent)
	p:SetSize(168, 28)
	p.prev = pageArrow(p, "Prev", onPrev); p.prev:SetPoint("LEFT", 0, 0)
	p.next = pageArrow(p, "Next", onNext); p.next:SetPoint("RIGHT", 0, 0)
	p.text = W.Label(W.Font(p, "GameFontHighlight", "CENTER"))
	p.text:SetPoint("LEFT", p.prev, "RIGHT", 2, 0); p.text:SetPoint("RIGHT", p.next, "LEFT", -2, 0)
	function p:Set(page, pages)
		self:SetShown(pages > 1)
		self.text:SetText(string.format("Page %d / %d", page, pages))
		self.prev:SetEnabled(page > 1); self.next:SetEnabled(page < pages)
	end
	return p
end

------------------------------------------------------------------------ breadcrumb
local function Go(v) return function() view = v; F.Update() end end

local function BuildCrumb()
	local c = CreateFrame("Frame", nil, fp)
	fp.crumb = c
	c:SetHeight(24)
	c.bg = W.Under(W.Inset(c)); c.bg:Edge(1)
	c.bg:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0); c.bg:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
	c.parts, c.seps = {}, {}
	for i = 1, 4 do
		local b = CreateFrame("Button", nil, c)
		-- the label is a sibling, not a child: the button is sized from it, and anchoring a frame to its own child is a circular anchor
		b.label = W.Font(c, "GameFontNormal")
		b.label:SetPoint("LEFT", 0, 0)
		b:SetPoint("TOPLEFT", b.label, "TOPLEFT", -2, 2); b:SetPoint("BOTTOMRIGHT", b.label, "BOTTOMRIGHT", 2, -2)
		b:SetScript("OnEnter", function(self) if self.go then self.label:SetTextColor(1, 1, 1) end end)
		b:SetScript("OnLeave", function(self) if self.go then self.label:SetTextColor(0.85, 0.7, 0.35) end end)
		b:SetScript("OnClick", function(self) if self.go then self.go() end end)
		c.parts[i] = b
		if i > 1 then
			local s = W.Font(c, "GameFontNormal"); s:SetText(">"); s:SetTextColor(0.6, 0.5, 0.35)
			c.seps[i] = s
		end
	end
	c.parts[1].label:SetPoint("LEFT", c, "LEFT", 10, 0)
end

-- segments: { { text, go|nil }, ... }; the last one is the page you are on.
local function SetCrumb(segments)
	local c = fp.crumb
	local prev
	for i, b in ipairs(c.parts) do
		local seg = segments[i]
		if seg then
			b.label:SetText(seg[1]); b.go = seg[2]
			if seg[2] then b.label:SetTextColor(0.85, 0.7, 0.35) else b.label:SetTextColor(1, 1, 1) end
			b:SetEnabled(seg[2] ~= nil)
			b:Show(); b.label:Show()
			if i > 1 then
				c.seps[i]:ClearAllPoints(); c.seps[i]:SetPoint("LEFT", prev, "RIGHT", 6, 0); c.seps[i]:Show()
				b.label:ClearAllPoints(); b.label:SetPoint("LEFT", c.seps[i], "RIGHT", 6, 0)
			end
			prev = b.label
		else
			b:Hide(); b.label:Hide(); if c.seps[i] then c.seps[i]:Hide() end
		end
	end
	c.n = #segments
	F.SizeCrumb()
end
F.SetCrumb = SetCrumb

local CRUMB_PAD, CRUMB_SEP = 10, 6
local function sw(fs) local v = fs.GetStringWidth and fs:GetStringWidth(); return type(v) == "number" and v or 0 end

-- The backdrop hugs the visible crumbs, separators and padding; it stops before the page arrows. When the trail would overflow,
-- the last crumb is shortened with an ellipsis.
function F.SizeCrumb()
	local c = fp.crumb
	if not c or not c.n then return end
	local maxW = c:GetWidth()
	if type(maxW) ~= "number" or maxW <= 0 then maxW = 300 end
	local last = c.parts[c.n].label
	-- sized to its own text first (a fixed width of 0 would clip it)
	last:SetWidth(math.max(1, sw(last)))
	local total = CRUMB_PAD * 2
	for i = 1, c.n do
		total = total + sw(c.parts[i].label)
		if i > 1 then total = total + sw(c.seps[i]) + CRUMB_SEP * 2 end
	end
	if total > maxW then
		local room = math.max(12, sw(last) - (total - maxW))
		W.FitText(last, last:GetText(), room)
		total = maxW
	end
	c.bg:SetWidth(math.ceil(total))
end

------------------------------------------------------------------------ list view: one column of framed family boxes, six to a page
local function BuildList()
	local l = CreateFrame("Frame", nil, fp)
	fp.list = l
	l:SetAllPoints()
	l.boxes = {}
	for i = 1, PER_LIST do
		local b = CreateFrame("Button", nil, l)
		b.box = W.SoftBox(b); b.box:SetAllPoints()
		b.name = W.Gold(W.Font(b, "GameFontNormalLarge")); b.name:SetPoint("TOPLEFT", 10, -5)
		b.role = W.Font(b, "GameFontNormal"); b.role:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2); b.role:SetWordWrap(false)
		-- lower line of the left half: three fixed role-icon slots, then the diet column (Feed Pet icon, food types under it) against the ability column
		b.stats = W.RoleIcons(b, LIST_ICON)   -- placed in the layout
		b.stats.gap = LIST_SLOT_GAP
		local d = CreateFrame("Frame", nil, b)
		b.dietBox = d
		-- the box starts at the top of the quickslot border; the icon is sized to sit inside the border's ring, centred on it
		d:SetSize(DIET_W, FEED_FRAME + DIET_GAP + 33)
		d.border = d:CreateTexture(nil, "OVERLAY")
		d.border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
		d.border:SetPoint("TOP", d, "TOP", 0, 0)
		d.icon = d:CreateTexture(nil, "ARTWORK")
		W.QuickslotBorder(d.border, d.icon, FEED_FRAME)
		d.icon:SetTexture(FeedPetIcon())
		d.text = W.Font(d, "GameFontHighlightSmall", "CENTER"); d.text:SetTextColor(0.85, 0.85, 0.85)
		d.text:SetWordWrap(true); d.text:SetMaxLines(3)
		d.text:SetWidth(DIET_W)
		d.text:SetPoint("TOP", d.border, "BOTTOM", 0, -DIET_GAP)
		-- the unique ability sits in the right half at a fixed x, so it lines up down the list
		b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(26, 26)
		b.ability = W.Gold(W.Font(b, "GameFontNormal"))
		b.summary = W.Font(b, "GameFontHighlightSmall"); b.summary:SetWordWrap(true); b.summary:SetMaxLines(3); b.summary:SetJustifyV("TOP")
		local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3); hl:SetColorTexture(1, 1, 1, 0.08)
		b:SetScript("OnClick", function(self) if self.fam then F.OpenFamily(self.fam) end end)
		b:SetScript("OnEnter", function(self)
			local fam = self.fam
			if not fam then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(fam.name, 1, 0.82, 0)
			GameTooltip:AddLine(fam.ability, 1, 1, 1)
			GameTooltip:AddLine(fam.summary, 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		l.boxes[i] = b
	end
	l.sortCheck = W.Check(l, "Sort by role", function(v) ns.opts.familyRole = v and true or false; listPage = 1; F.Update() end)
	l.sortCheck:SetPoint("BOTTOMLEFT", l, "BOTTOMLEFT", 0, 0)
	l:EnableMouseWheel(true)
	l:SetScript("OnMouseWheel", function(_, delta) listPage = listPage - delta; F.Update() end)
	l.pager = pager(fp, function() listPage = listPage - 1; F.Update() end, function() listPage = listPage + 1; F.Update() end)
end

local ROLE_ORDER = { ferocity = 1, cunning = 2, tenacity = 3 }   -- Offense > General > Defense
local sorted = {}
local function byName(a, b) return a.name < b.name end
local function byRoleThenName(a, b)
	local ra, rb = ROLE_ORDER[a.style] or 9, ROLE_ORDER[b.style] or 9
	if ra ~= rb then return ra < rb end
	return a.name < b.name
end
-- Families A-Z, or grouped Offense > General > Defense (A-Z inside each role).
function F.SortedFamilies(byRole)
	for i = #sorted, 1, -1 do sorted[i] = nil end
	for i, fam in ipairs(ns.Families or {}) do sorted[i] = fam end
	table.sort(sorted, byRole and byRoleThenName or byName)
	return sorted
end

-- The unique-ability name and its description are one text block, centred on the row's vertical centre from the block's own
-- height (one to three description lines). The ability icon stays centred on the row.
-- Height of a (possibly wrapped) font string, from the client's GetStringHeight. Fallback (tests): the unbounded text width
-- over the string's width. Never changes the string's wrap setting.
local function textHeight(fs)
	local h = fs.GetStringHeight and fs:GetStringHeight()
	if type(h) == "number" and h > 0 then return h end
	local _, size = fs:GetFont()
	size = type(size) == "number" and size or 10
	local boxW = fs:GetWidth() or 0
	local textW = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()
	if type(textW) ~= "number" then textW = fs.GetStringWidth and fs:GetStringWidth() end
	local lines = 1
	if boxW > 0 and type(textW) == "number" then
		lines = math.max(1, math.ceil(textW / boxW - 0.01))
	end
	local maxLines = fs.GetMaxLines and fs:GetMaxLines()
	if type(maxLines) == "number" and maxLines > 0 then lines = math.min(lines, maxLines) end
	return lines * size * 1.2
end

-- Diet text under the Feed Pet border: up to three lines, never cut with an ellipsis. When the wrapped text is taller than
-- the room down to the row's bottom padding, only the diet font shrinks (in 0.5 pt steps, down to DIET_MIN_FONT).
local DIET_MIN_FONT = 7
-- Fits when the text is no taller than the room and, where the client reports it, is not cut by the three-line limit.
local function DietFits(fs, room)
	if textHeight(fs) > room then return false end
	local n = fs.GetNumLines and fs:GetNumLines()
	return not (type(n) == "number" and n > 3)
end

local function FitDietText(b)
	local fs = b.dietBox.text
	local path, size, flags = fs:GetFont()
	b.dietBox.font = b.dietBox.font or { path, size, flags }
	local base = b.dietBox.font
	if type(base[1]) ~= "string" or type(base[2]) ~= "number" then return end
	fs:SetFont(base[1], base[2], base[3])
	local bh = b:GetHeight() or LIST_ROW_H
	local textTop = ROW_PAD + FEED_FRAME + DIET_GAP
	local room = bh - ROW_PAD - textTop
	local sz = base[2]
	local guard = 0
	while sz - 0.5 >= DIET_MIN_FONT and guard < 20 and not DietFits(fs, room) do
		sz = sz - 0.5
		guard = guard + 1
		fs:SetFont(base[1], sz, base[3])
	end
end

local ABILITY_TEXT_X = 7    -- ability icon to ability text
local ABILITY_TEXT_RIGHT = 10   -- ability text to the button's right inner edge
local function CenterAbilityText(b)
	-- fixed text width: from the ability icon's right edge (+7) to the button's right inner edge (-10)
	local textW = math.max(20, (b:GetWidth() or 0) - (b.icon._listX or math.floor((b:GetWidth() or 0) * ABILITY_START + 0.5)) - (b.icon:GetWidth() or 26) - ABILITY_TEXT_X - ABILITY_TEXT_RIGHT)
	b.ability:SetWidth(textW)
	b.summary:SetWidth(textW)
	b.summary:SetWordWrap(true)
	b.summary:SetMaxLines(3)
	local block = textHeight(b.ability) + 2 + textHeight(b.summary)
	-- the icon is centred on the row, so offset the block's top from the icon's top by half the height difference
	b.ability:ClearAllPoints()
	b.ability:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", ABILITY_TEXT_X, (block - (b.icon:GetHeight() or 26)) / 2)
	b.summary:ClearAllPoints()
	b.summary:SetPoint("TOPLEFT", b.ability, "BOTTOMLEFT", 0, -2)
end

local function UpdateList()
	local fams = F.SortedFamilies(ns.opts.familyRole)
	fp.list.sortCheck:SetChecked(ns.opts.familyRole and true or false)
	local pages = math.max(1, math.ceil(#fams / PER_LIST))
	listPage = math.min(math.max(listPage, 1), pages)
	for i = 1, PER_LIST do
		local b = fp.list.boxes[i]
		local fam = fams[(listPage - 1) * PER_LIST + i]
		b.fam = fam
		if fam then
			tint(b.box)
			b.name:SetText(fam.name)
			b.role:SetText(F.RoleWord(fam))
			W.SetRoleIcons(b.stats, fam, true)
			b.dietBox.text:SetText(F.DietText(fam))
			FitDietText(b)
			b.icon:SetTexture(abilityIcon(fam.ability))
			b.ability:SetText(fam.ability)
			b.summary:SetText(fam.summary)
			CenterAbilityText(b)
			b:Show()
		else b:Hide() end
	end
	fp.list.pager:Set(listPage, pages)
	SetCrumb({ { "Active Pet", Go(nil) }, { "Pet Families" } })
end

------------------------------------------------------------------------ one family: skins and its trainable abilities
-- Lowest level a skin can be had at, and whether every source is Rare and/or Elite (those skins sort last).
local function skinOrder(skin)
	local lo, loAny, flaggedOnly = nil, nil, true
	for _, c in ipairs(skin.creatures) do
		local m = c.min or 0
		if not c.flag then flaggedOnly = false; if not lo or m < lo then lo = m end end
		if not loAny or m < loAny then loAny = m end
	end
	return flaggedOnly, lo or loAny or 0
end
local flatCache = setmetatable({}, { __mode = "k" })
local function flatSkins(fam)
	local out = flatCache[fam]
	if out then return out end
	out = {}
	for _, m in ipairs(fam.models or {}) do
		for _, s in ipairs(m.skins) do
			local last, lvl = skinOrder(s)
			out[#out + 1] = { skin = s, model = m.name, last = last, level = lvl }
		end
	end
	table.sort(out, function(a, b)
		if a.last ~= b.last then return b.last end
		if a.level ~= b.level then return a.level < b.level end
		return a.skin.name < b.skin.name
	end)
	flatCache[fam] = out
	return out
end
F.FlatSkins = flatSkins

-- The active abilities a family can be trained in (no passives), in data order.
function F.FamilyAbilities(fam)
	local out = {}
	for _, ab in ipairs(ns.Data.abilities) do
		if ab.kind == "Active" and ns.CanLearn(ab, fam.name) then out[#out + 1] = ab end
	end
	return out
end

-- The family's trainable abilities: icon + name, grey when not learned, click to open it in the book. Used on the family page and on every skin page.
local function BuildAbilities(parent)
	local a = W.SoftBox(parent, 0.7, 0.6, 0.4)
	a.title = W.Gold(W.Font(a, "GameFontNormal")); a.title:SetPoint("TOPLEFT", 9, -7); a.title:SetText("Abilities")
	a.items = {}
	for i = 1, MAX_ABILITY do
		local b = CreateFrame("Button", nil, a)
		b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(18, 18); b.icon:SetPoint("LEFT", 0, 0)
		b.name = W.Font(b, "GameFontHighlightSmall"); b.name:SetPoint("LEFT", b.icon, "RIGHT", 5, 0); b.name:SetPoint("RIGHT", b, "RIGHT", 0, 0); b.name:SetWordWrap(false)
		local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.1)
		b:SetScript("OnClick", function(self) if self.ab then ns.UI.JumpToAbility(self.ab) end end)
		b:SetScript("OnEnter", function(self)
			local ab = self.ab
			if not ab then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(ab.name, 1, 1, 1)
			local hi = ns.HighestKnown(ab.key)
			if hi then GameTooltip:AddLine(#ab.ranks > 1 and ("Rank " .. hi .. " of " .. #ab.ranks .. " learned") or "Learned", 0.1, 1, 0.1)
			else GameTooltip:AddLine("Not learned", 1, 0.19, 0.19) end
			GameTooltip:AddLine("Click to open it in the book", 0.5, 0.8, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		a.items[i] = b
	end
	return a
end

-- One font size for the whole box: the base size, or smaller (down to ABILITY_MIN_FONT) when the longest entry would not fit its column.
local ABILITY_MIN_FONT = 8
local function FitAbilities(a)
	local first = a.items[1]
	if not (first and first.name.GetFont and first.name.GetStringWidth) then return end
	local path, size, flags = first.name:GetFont()
	a.baseFont = a.baseFont or { path, size, flags }
	local base = a.baseFont
	if type(base[1]) ~= "string" or type(base[2]) ~= "number" then return end
	local room = (first:GetWidth() or 0) - (first.icon:GetWidth() + 5) - 2
	if room <= 0 then return end
	-- measure at the base size, then scale down only as far as needed
	for _, b in ipairs(a.items) do b.name:SetFont(base[1], base[2], base[3]) end
	local need = 0
	for _, b in ipairs(a.items) do
		if b:IsShown() then need = math.max(need, b.name:GetStringWidth()) end
	end
	if need > room then
		local fit = math.max(ABILITY_MIN_FONT, math.floor(base[2] * room / need * 2) / 2)
		for _, b in ipairs(a.items) do b.name:SetFont(base[1], fit, base[3]) end
	end
end

local function FillAbilities(a, fam)
	local list = F.FamilyAbilities(fam)
	for i = 1, MAX_ABILITY do
		local b, ab = a.items[i], list[i]
		b.ab = ab
		if ab then
			local known = ns.HighestKnown(ab.key) ~= nil
			b.icon:SetTexture(ab.icon); b.icon:SetDesaturated(not known); b.icon:SetAlpha(known and 1 or 0.55)
			local text = ab.name
			if #ab.ranks > 1 then text = string.format("%s  |cff9d9d9d(%d/%d Ranks Known)|r", ab.name, ns.HighestKnown(ab.key) or 0, #ab.ranks) end
			b.name:SetText(text)
			if known then b.name:SetTextColor(1, 1, 1) else b.name:SetTextColor(0.5, 0.5, 0.5) end
			b:Show()
		else b:Hide() end
	end
	FitAbilities(a)
end

-- Bottom of the page, full width, two columns.
local function LayoutAbilities(a, w, height)
	a:ClearAllPoints(); a:SetPoint("BOTTOMLEFT", fp, "BOTTOMLEFT", 0, 0); a:SetPoint("BOTTOMRIGHT", fp, "BOTTOMRIGHT", 0, 0); a:SetHeight(height)
	local acols, aw = 2, (w - 18) / 2
	local arows = math.max(1, math.floor((height - 30) / 22))
	for i, b in ipairs(a.items) do
		local col, row = math.floor((i - 1) / arows), (i - 1) % arows
		b:SetSize(aw - 6, 20)
		b:ClearAllPoints(); b:SetPoint("TOPLEFT", a, "TOPLEFT", 9 + math.min(col, acols - 1) * aw, -(26 + row * 22))
	end
	FitAbilities(a)
end

local function BuildGrid()
	local g = CreateFrame("Frame", nil, fp)
	fp.grid = g
	g:SetAllPoints()
	g.cells, g.models = {}, {}
	for i = 1, PER_GRID do
		local c = CreateFrame("Button", nil, g)
		c.box = W.SoftBox(c); c.box:SetAllPoints()
		c.model = CreateFrame("PlayerModel", nil, c)
		prepareModel(c.model)
		c.model:SetPoint("TOPLEFT", 6, -6); c.model:SetPoint("BOTTOMRIGHT", -6, 30)
		c.fallback = c:CreateTexture(nil, "ARTWORK"); c.fallback:SetSize(40, 40); c.fallback:SetPoint("CENTER", 0, 10); c.fallback:Hide()
		c.label = W.Font(c, "GameFontHighlightSmall", "CENTER"); c.label:SetPoint("BOTTOMLEFT", 4, 16); c.label:SetPoint("BOTTOMRIGHT", -4, 16); c.label:SetWordWrap(false)
		c.flagText = W.Font(c, "GameFontNormalSmall", "CENTER"); c.flagText:SetPoint("BOTTOMLEFT", 4, 5); c.flagText:SetPoint("BOTTOMRIGHT", -4, 5)
		local hl = c:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3); hl:SetColorTexture(1, 1, 1, 0.08)
		c:SetScript("OnClick", function(self) if self.skin then F.OpenSkin(self.skin) end end)
		c:SetScript("OnEnter", function(self)
			if not self.skin then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(self.skin.name, 1, 0.82, 0)
			if self.skin.faction then GameTooltip:AddLine(self.skin.faction .. " hunters only", 1, 0.5, 0.2) end
			GameTooltip:Show()
		end)
		c:SetScript("OnLeave", function() GameTooltip:Hide() end)
		g.cells[i] = c
		g.models[i] = c.model
	end
	g.rot = CreateFrame("Frame", nil, g)
	g.rot.models = g.models
	g.rot:SetScript("OnUpdate", Rotate)
	g.head = W.SoftBox(g)
	g.head.text = W.Font(g.head, "GameFontNormal"); g.head.text:SetPoint("LEFT", 9, 0)
	g.head.stats = W.RoleIcons(g.head); g.head.stats:SetPoint("LEFT", g.head.text, "RIGHT", 12, 0)
	g.pager = pager(fp, function() gridPage = gridPage - 1; F.Update() end, function() gridPage = gridPage + 1; F.Update() end)
	-- Mouse wheel over the skin grid pages it like the arrows (wheel up = previous). The wheel is taken here, also on a
	-- one-page grid, so the book's own wheel paging never fires while the cursor is over the grid. `g.wheel` lies under the
	-- cells and covers the gaps between them; the cells take the wheel themselves. The model frames have mouse input off, so
	-- they cannot take the wheel or be zoomed with it.
	local function wheelPage(_, delta)
		if g.pages and g.pages > 1 then gridPage = gridPage - delta; F.Update() end
	end
	g.wheel = CreateFrame("Frame", nil, g)
	g.wheel:SetFrameLevel(g:GetFrameLevel())
	g.wheel:EnableMouseWheel(true)
	g.wheel:SetScript("OnMouseWheel", wheelPage)
	for _, m in ipairs(g.models) do m:EnableMouse(false); m:EnableMouseWheel(false) end
	for _, c in ipairs(g.cells) do c:EnableMouseWheel(true); c:SetScript("OnMouseWheel", wheelPage) end

	g.abilities = BuildAbilities(g)
end

local function UpdateGrid()
	local g, fam = fp.grid, curFam
	local flat = flatSkins(fam)
	local pages = math.max(1, math.ceil(#flat / PER_GRID))
	gridPage = math.min(math.max(gridPage, 1), pages)
	tint(g.head)
	g.head.text:SetText(F.RoleWord(fam))
	W.SetRoleIcons(g.head.stats, fam)
	for i = 1, PER_GRID do
		local c = g.cells[i]
		local e = flat[(gridPage - 1) * PER_GRID + i]
		if e then
			c.skin, c.modelName = e.skin, e.model
			local ok1 = setModel(c.model, e.skin)
			c.model:SetShown(ok1 and true or false)
			c.fallback:SetShown(not ok1)
			if not ok1 then c.fallback:SetTexture(STYLE_ICON_FALLBACK) end
			c.label:SetText(e.skin.name)
			c.flagText:SetText(F.SkinFlagText(e.skin) or "")
			tint(c.box)
			c:Show()
		else c.skin = nil; c:Hide() end
	end
	g.pages = pages
	g.pager:Set(gridPage, pages)
	FillAbilities(g.abilities, fam)
	SetCrumb({ { "Active Pet", Go(nil) }, { "Pet Families", Go("list") }, { fam.name } })
end

------------------------------------------------------------------------ one skin: model, zone map, sources
local function sourceList() return curSkin and curSkin.creatures or {} end

local function ShowMap(c)
	local s = fp.skin
	c = c or {}
	local map, x, y = ns.PinLocation(c)
	if ns.IsBattleground(c) then map = nil end   -- battleground sources offer no map pin, like dungeons
	local shown = map and s.map:ShowPin(map, x, y)
	if not shown then s.map:Clear() end
	local zone = c.mapZone or c.zone or ""
	if ns.IsDungeon(c) or ns.IsBattleground(c) then
		s.mapNote:SetText(ns.ZoneText(c) .. "   " .. ns.CoordText(c))
	else
		if shown then zone = zone .. "   (" .. string.format("%.1f, %.1f", x, y) .. ")" end
		s.mapNote:SetText(shown and zone or ((c and map == nil) and "No map position recorded" or ""))
	end
	s.pin:SetEnabled(map ~= nil)
end

local function UpdateSources()
	local s = fp.skin
	local list = sourceList()
	if s.visible then s.src.visible = s.visible end
	s.src.offset = s.scroll or 0
	s.src:SetData(list, selCreature, {
		family = curFam and curFam.name,
		hint = "Click: show on the map",
	})
	s.scroll = s.src.offset
	s.visible = s.src.visible
end

local function BuildSkin()
	local s = CreateFrame("Frame", nil, fp)
	fp.skin = s
	s:SetAllPoints()
	s.head = W.SoftBox(s)
	s.head.text = W.Font(s.head, "GameFontNormal"); s.head.text:SetPoint("LEFT", 9, 0)
	s.head.stats = W.RoleIcons(s.head); s.head.stats:SetPoint("LEFT", s.head.text, "RIGHT", 12, 0)
	s.head.faction = W.Font(s.head, "GameFontNormalSmall"); s.head.faction:SetPoint("LEFT", s.head.stats, "RIGHT", 14, 0); s.head.faction:SetTextColor(1, 0.5, 0.2)
	s.modelBox = W.Inset(s)
	s.model = CreateFrame("PlayerModel", nil, s.modelBox)
	prepareModel(s.model)
	s.model:SetPoint("TOPLEFT", 1, -1); s.model:SetPoint("BOTTOMRIGHT", -1, 1)
	s.noModel = W.Font(s.modelBox, "GameFontNormalHuge", "CENTER"); s.noModel:SetPoint("CENTER"); s.noModel:SetText("?"); s.noModel:Hide()
	W.Rotatable(s.model)
	s.rot = CreateFrame("Frame", nil, s); s.rot.models = { s.model }; s.rot:SetScript("OnUpdate", Rotate)
	s.map = W.ZoneMap(s)
	s.mapNote = W.Label(W.Font(s, "GameFontNormalSmall"))
	s.pin = W.Button(s, "Set Map Pin", 110, 22, function() if selCreature then ns.SetPin(selCreature) end end)

	-- sources: the same table as the right page; left-click selects the creature on the map
	s.src = W.SourceTable(s, function(_, c) F.SelectSource(c) end, { coords = true })
	s.heading, s.bar, s.rows, s.scroll = s.src.heading, s.src.bar, s.src.rows, 0
	s.abilities = BuildAbilities(s)
end

local function UpdateSkin()
	local s, skin = fp.skin, curSkin
	tint(s.head)
	s.head.text:SetText(F.RoleWord(curFam))
	W.SetRoleIcons(s.head.stats, curFam)
	s.head.faction:SetText(skin.faction and (skin.faction .. " only") or "")
	local ok1 = setModel(s.model, skin)
	s.model:SetShown(ok1 and true or false)
	s.noModel:SetShown(not ok1)
	FillAbilities(s.abilities, curFam)
	UpdateSources()
	ShowMap(selCreature)
	SetCrumb({ { "Active Pet", Go(nil) }, { "Pet Families", Go("list") }, { curFam.name, Go("grid") }, { skin.name } })
end

-- Left-click an entry: select it and show where it is.
function F.SelectSource(c)
	if not c or view ~= "skin" then return end
	selCreature = c
	UpdateSources()
	ShowMap(c)
end

------------------------------------------------------------------------ home (no pet)
local function BuildHome()
	local h = CreateFrame("Frame", nil, fp)
	fp.home = h
	h:SetAllPoints()
	-- no-pet group: heading, body line and button stacked and centred in the page
	h.group = CreateFrame("Frame", nil, h)
	h.group:SetPoint("CENTER", h, "CENTER", 0, 0)
	local g = h.group
	h.title = W.Font(g, "GameFontNormalHuge", "CENTER"); h.title:SetPoint("TOP", g, "TOP", 0, 0); h.title:SetText("No pet summoned")
	h.text = W.Font(g, "GameFontHighlight", "CENTER"); h.text:SetPoint("TOP", h.title, "BOTTOM", 0, -10); h.text:SetWordWrap(true)
	h.text:SetText("Call your pet to see its full stat sheet here.")
	h.fam = W.Button(g, "Pet Families", 160, 28, function() view = "list"; F.Update() end)
	h.fam:SetPoint("TOP", h.text, "BOTTOM", 0, -16)
end

-- Sizes the centred no-pet group from its content.
function F.LayoutHome(w)
	local h = fp and fp.home
	if not h then return end
	local gw = math.max(200, math.min(w - 40, 360))
	h.text:SetWidth(gw)
	local th = h.title.GetStringHeight and h.title:GetStringHeight()
	local bh = h.text.GetStringHeight and h.text:GetStringHeight()
	if type(th) ~= "number" then th = 24 end
	if type(bh) ~= "number" then bh = 14 end
	h.group:SetSize(gw, th + 10 + bh + 16 + 28)
end


function F.Build(parent, leftPage)
	fp = CreateFrame("Frame", nil, parent)
	F.frame = fp
	fp:Hide()
	listPage, gridPage = 1, 1
	BuildHome(); BuildList(); BuildGrid(); BuildSkin(); BuildCrumb()
	if leftPage then
		F.btn = W.Button(leftPage, "Pet Families", 140, 24, function() view = "list"; F.Update() end)
	end
	return fp
end

------------------------------------------------------------------------ layout
-- Everything is placed from the left page's size. The home view keeps the page footer (stable slots); the others use the full height.
-- Left block of a list row, left to right: the name/role column (as wide as the longest family name, measured once at
-- the base font), the three fixed role-icon slots, and the diet column right-aligned against the ability column. The split
-- before the unique-ability column is where the left block ends. The icon+percentage block, the icon+diet block and the
-- name/role pair are vertically centred in the row, and the role and Feed Pet icons are level with each other.
local listNameW   -- longest family name at the base font

local function MeasureNameColumn(b)
	local path, size, flags = b.name:GetFont()
	b.nameFont = b.nameFont or { path, size, flags }
	local base = b.nameFont
	if type(base[1]) == "string" and type(base[2]) == "number" then b.name:SetFont(base[1], base[2], base[3]) end
	if not listNameW then
		local saved = b.name:GetText()
		local widest = 0
		for _, fam in ipairs(ns.Families or {}) do
			b.name:SetText(fam.name)
			widest = math.max(widest, b.name:GetStringWidth() or 0)
		end
		b.name:SetText(saved)
		listNameW = widest
	end
	return listNameW, base
end

local ROLE_SLOTS_W = 3 * LIST_ICON + 2 * LIST_SLOT_GAP
-- Families list, left block. The ability column starts at a fixed fraction of the row (about 288 px at 1280x720), the same on
-- every row. The role-icon slots and the diet column are placed from that split with fixed gaps, so they never move. The
-- name/role column starts NAME_LEFT px in from the button's left edge and uses its base font; only if the longest name would
-- reach the role-icon slots is the name font reduced, and never below the role word's font.
local SIDE_GAP = 4                  -- role-icon slots to diet column, and diet column to the ability column
local NAME_LEFT = 12                -- name/role column inset from the button's left edge
local NAME_GAP = 2                  -- least space between the longest name and the role-icon slots

local function PlaceListColumns(b, w)
	local nameW, base = MeasureNameColumn(b)
	local split = math.floor(w * ABILITY_START + 0.5)
	local dietRight = split - SIDE_GAP
	local statsX = dietRight - DIET_W - SIDE_GAP - ROLE_SLOTS_W
	local baseSize = type(base[2]) == "number" and base[2] or 16
	local _, rSize = b.role:GetFont()
	rSize = type(rSize) == "number" and rSize or 12
	local room = statsX - NAME_GAP - NAME_LEFT
	local size = baseSize
	if nameW > room and nameW > 0 and room > 0 then
		size = math.max(math.min(rSize, baseSize), math.floor(baseSize * room / nameW * 2) / 2)
		nameW = nameW * size / baseSize
	end
	if type(base[1]) == "string" then
		for _, box in ipairs(fp.list.boxes) do box.name:SetFont(base[1], size, base[3]) end
	end
	b.name:ClearAllPoints()
	b.name:SetWidth(math.max(nameW, 1))
	b.name:SetJustifyH("LEFT")
	b.name:SetWordWrap(false)
	-- the name/role pair: its middle on the row centre
	local pairShift = (2 + rSize) / 2
	b.name:SetPoint("LEFT", b, "LEFT", NAME_LEFT, pairShift)
	-- The icon+percentage block sits as high as the Feed Pet border allows (the border reaches FEED_BORDER above its slot and
	-- keeps ROW_PAD from the button's top edge), which leaves the room under the border for up to three diet lines.
	local blockTop = FEED_BORDER + ROW_PAD
	b.stats:ClearAllPoints(); b.stats:SetPoint("TOPLEFT", b, "TOPLEFT", statsX, -blockTop)
	-- Feed Pet icon level with the role icons; the diet column ends one gap before the split
	b.dietBox:ClearAllPoints(); b.dietBox:SetPoint("TOPRIGHT", b, "TOPLEFT", dietRight, -(blockTop - FEED_BORDER))
	return split
end

local function Relayout()
	local size = ns.LeftPage.size
	if not (fp and size) then return end
	local atHome = F.AtActivePet()
	local w, h = size.w, size.h - (atHome and ((F.foot or 0) + 4) or 0)
	F.size.w, F.size.h = w, h
	F.LayoutHome(w)
	fp:ClearAllPoints()
	fp:SetPoint("TOPLEFT", ns.LeftPage.page, "TOPLEFT", 0, 0)
	fp:SetPoint("BOTTOMRIGHT", ns.LeftPage.page, "BOTTOMRIGHT", 0, atHome and ((F.foot or 0) + 4) or 0)
	local function at(f, x, y, fw, fh)
		f:ClearAllPoints(); f:SetPoint("TOPLEFT", fp, "TOPLEFT", x, -y)
		if fw then f:SetSize(fw, fh) end
	end
	local top = 30
	fp.crumb:ClearAllPoints(); fp.crumb:SetPoint("TOPLEFT", fp, "TOPLEFT", 0, -2); fp.crumb:SetPoint("TOPRIGHT", fp, "TOPRIGHT", -176, -2)
	F.SizeCrumb()
	fp.grid.pager:ClearAllPoints(); fp.grid.pager:SetPoint("TOPRIGHT", fp, "TOPRIGHT", 0, 0)
	-- list: the pager sits at the bottom centre, in the space under the centred rows
	fp.list.pager:ClearAllPoints(); fp.list.pager:SetPoint("BOTTOM", fp, "BOTTOM", 0, 0)

	-- list: one column x 6 rows, centred between the breadcrumb and the pager
	local band = h - top - LIST_FOOT
	local bh = LIST_ROW_H
	local y0 = top + math.floor((band - (LIST_ROWS * bh + (LIST_ROWS - 1) * GAP)) / 2)
	for i, b in ipairs(fp.list.boxes) do
		at(b, 0, y0 + (i - 1) * (bh + GAP), w, bh)
		local split = PlaceListColumns(b, w)
		b.icon:ClearAllPoints(); b.icon:SetPoint("LEFT", b, "LEFT", split, 0)
		b.icon._listX = split
		CenterAbilityText(b)
	end

	-- family page: role strip, skin grid, abilities box
	local headH = W.ROLE_HEIGHT + 6   -- the role icons with their percentages underneath
	local gTop = top + headH + GAP
	at(fp.grid.head, 0, top, w, headH)
	local abilitiesH = math.floor(h * 0.18)   -- three rows of two active abilities
	local cw = (w - (COLS - 1) * GAP) / COLS
	local ch = math.floor((h - gTop - abilitiesH - ROWS * GAP) / ROWS)
	for i, c in ipairs(fp.grid.cells) do
		local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
		at(c, col * (cw + GAP), gTop + row * (ch + GAP), cw, ch)
	end
	-- the wheel area covers the skin cells and the gaps between them, not the role strip or the abilities box
	at(fp.grid.wheel, 0, gTop, w, ROWS * ch + (ROWS - 1) * GAP)
	LayoutAbilities(fp.grid.abilities, w, abilitiesH)

	-- skin page: model | map, then sources
	local s = fp.skin
	at(s.head, 0, top, w, headH)
	local tb = math.floor(h * 0.34)
	local mw = math.floor(w * 0.36)
	at(s.modelBox, 0, gTop, mw, tb)
	at(s.map, mw + GAP, gTop, w - mw - GAP, tb - 26)
	s.mapNote:ClearAllPoints(); s.mapNote:SetPoint("TOPLEFT", s.map, "BOTTOMLEFT", 2, -6); s.mapNote:SetWidth(w - mw - 120)
	s.pin:ClearAllPoints(); s.pin:SetPoint("TOPRIGHT", s.map, "BOTTOMRIGHT", 0, -3)
	-- sources between the map and the abilities box (the same box, size and place as on the family page)
	local sy = gTop + tb + GAP
	LayoutAbilities(s.abilities, w, abilitiesH)
	s.src:ClearAllPoints(); s.src:SetPoint("TOPLEFT", fp, "TOPLEFT", 0, -sy); s.src:SetPoint("BOTTOMRIGHT", fp, "BOTTOMRIGHT", 0, abilitiesH + GAP)
	local srcH = h - sy - abilitiesH - GAP
	s.src:Layout(w, srcH)
	s.visible, s.rows, s.bar, s.heading = s.src.visible, s.src.rows, s.src.bar, s.src.heading
end

-- Covers the left page. foot = height of the page's footer strip (Pet Families button, stable slots), kept only on the Active Pet page.
function F.Layout(lp, foot)
	if not fp then return end
	F.foot = foot
	if F.btn then
		local size = ns.LeftPage.size
		F.btn:ClearAllPoints()
		F.btn:SetPoint("BOTTOMLEFT", lp, "BOTTOMLEFT", 0, 0)
		F.btn:SetSize(size and math.floor(size.w * 0.32) or 140, math.max(20, foot - 2))
	end
	Relayout()
	if fp:IsShown() then F.Update() end
end

function F.OpenFamily(fam) curFam = fam; gridPage = 1; view = "grid"; F.Update() end
function F.OpenSkin(skin)
	curSkin = skin; view = "skin"
	selCreature = skin.creatures[1]
	for _, c in ipairs(skin.creatures) do if ns.PinLocation(c) and not ns.IsBattleground(c) then selCreature = c; break end end
	if fp then fp.skin.scroll = 0 end
	F.Update()
end
function F.ScrollSources(delta)
	if view ~= "skin" or not fp then return end
	fp.skin.src:Scroll(-delta)
	fp.skin.scroll = fp.skin.src.offset
end
function F.Back() view = nil; F.Update() end
-- Shows a source creature's entry in the family catalog (its skin, with the creature selected). false when the catalog has no such NPC.
function F.OpenCreature(npc, zone)
	local hit = ns.FamilyEntryFor(npc, zone)
	if not hit then return false end
	curFam, gridPage = hit.family, 1
	F.OpenSkin(hit.skin)
	selCreature = hit.creature
	F.Update()
	return true
end

-- Shows the right sub-view and hides the stat sheet when needed. hasPet = a pet is summoned.
function F.Update()
	if not fp then return end
	local v = view
	if v == nil and not F.hasPet then v = "home" end
	local before = F.AtActivePet()
	F.shown = v
	if before ~= F.AtActivePet() then Relayout() end
	fp:SetShown(v ~= nil)
	if ns.LeftPage.page then ns.LeftPage.page:SetShown(v == nil) end
	fp.home:SetShown(v == "home"); fp.list:SetShown(v == "list"); fp.grid:SetShown(v == "grid"); fp.skin:SetShown(v == "skin")
	fp.crumb:SetShown(v == "list" or v == "grid" or v == "skin")
	fp.list.pager:SetShown(v == "list"); fp.grid.pager:SetShown(v == "grid")
	if v == "list" then UpdateList() elseif v == "grid" then UpdateGrid() elseif v == "skin" then UpdateSkin() end
	if ns.Stable and ns.Stable.UpdateBar then ns.Stable.UpdateBar() end
end

function F.Sync(p)
	if not fp then return end
	F.hasPet = p and p.exists and true or false
	F.Update()
end
