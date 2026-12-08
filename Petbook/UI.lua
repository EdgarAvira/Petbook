-- Petbook: the book window (PortraitFrameTemplate). Left page = LeftPage.lua; right page = tabs, ability grid, summary strip, Sources.
-- Layout is in fractions of the native Spellbook footprint (1154 x 718). No replaced Blizzard functions, no keyboard handling.
local _, ns = ...
local W = ns.W

local COLS, ROWS = 2, 6
local PER_PAGE = COLS * ROWS
local BASE_W, BASE_H = 1154, 718                -- the native Spellbook's size (PlayerSpellsFrame: 1154 x 720)
local HDR = 24                                  -- title bar of the portrait frame
local CROP = 0.085                              -- dark band at the top of the page art, replaced by the title bar
-- Book geometry as fractions of the book (width, height). Both pages start at the same height; page rects sit inside the parchment.
local LEFT_X0, LEFT_X1, RIGHT_X0, RIGHT_X1 = 0.058, 0.488, 0.528, 0.957   -- LEFT_X0 clears the portrait
local PAGE_TOP, PAGE_BOTTOM = 0.02, 0.05                                   -- below the title bar / above the bottom edge
-- Right page rows (fractions of its height)
local R = { tabs = 0.062, title = 0.080, rule = 0.136, grid = 0.148, row = 0.064, divider = 0.544, ws = 0.552, wsBottom = 0.928, footRule = 0.938 }
local UI = {}
ns.UI = UI
local main, ws, rp
local page = 1
local current
local beastOffset, selectedBeast = 0, nil
local UpdateSelection
local missingScratch = {}

local function opts() return ns.opts end

------------------------------------------------------------------------
-- Text helpers
------------------------------------------------------------------------
-- Status colours as the native UI uses them: green learned, red unlearned, yellow when the family has not been checked yet.
UI.STATUS = {
	learned = { "Learned", { 0.1, 1, 0.1 } },
	unlearned = { "Unlearned", { 1, 0.19, 0.19 } },
	unknown = { "Unknown", { 1, 0.82, 0 } },
}
local RED = "|cffff3030"
local function BeastLabel(b)
	local t = { b.name }
	if b.family then t[#t + 1] = "[" .. b.family .. "]" end
	t[#t + 1] = "(" .. ns.LevelText(b) .. ")"
	t[#t + 1] = ns.ZoneText(b)
	return table.concat(t, ", ")
end
UI.BeastLabel = BeastLabel

-- Range / cast / cooldown / Focus pieces of a rank, for the left and right columns of the tooltip lines.
function UI.TipParts(rd)
	if not rd then return {} end
	return {
		focus = rd.focus and (rd.focus .. " Focus") or nil, range = rd.range,
		cast = rd.cast, cd = rd.cd and (rd.cd .. " cooldown") or nil,
	}
end

-- Effect text with the damage range appended.
function UI.EffectText(ab, rd)
	local text = (rd and (rd.effect or rd.text)) or ab.text or ""
	if rd and rd.dmin and rd.dmax and not text:find(tostring(rd.dmin), 1, true) then text = text .. string.format(" Damage: %d - %d.", rd.dmin, rd.dmax) end
	return text
end

-- Structured rank details shared by the details pane and GameTooltip (Build Planner, etc.), so the two never disagree.
function UI.RankInfo(ab, rank)
	local rd = ns.RankData(ab, rank)
	local parts = UI.TipParts(rd)
	local st = UI.STATUS[ns.StatusOf(ab, rank)]
	local cost
	if ab.innate then cost = "Free"
	else cost = (rd and rd.tp or "?") .. " Training Points"
	end
	return {
		ab = ab, rank = rank, rd = rd, parts = parts,
		name = ab.name,
		kind = ab.kind == "Passive" and "Passive" or "Ability",
		rankText = #ab.ranks > 1 and string.format("Rank %d of %d", rank, #ab.ranks) or (ab.innate and "Family special" or ""),
		status = st[1], statusColor = st[2],
		focus = parts.focus, range = parts.range, cast = parts.cast, cd = parts.cd,
		cost = cost,
		petLevel = rd and rd.level and ("Requires pet level " .. rd.level) or nil,
		playerReq = ns.RequiresLevel(ab, rank),
		desc = UI.EffectText(ab, rd),
		icon = ab.icon,
	}
end

-- Appends the shared rank body to an already-owned GameTooltip (does not Show).
-- opts.tpLine replaces the default cost line; opts.extra is { { text, r, g, b, wrap }, ... }; opts.hint is a short blue click line.
function UI.AddRankTooltip(ab, rank, cfg)
	cfg = cfg or {}
	local info = UI.RankInfo(ab, rank)
	GameTooltip:AddLine(cfg.title or info.name, 1, 1, 1)
	if cfg.tpLine then GameTooltip:AddLine(cfg.tpLine, 1, 0.82, 0)
	elseif info.cost then GameTooltip:AddLine(info.cost, 1, 0.82, 0) end
	if info.focus then GameTooltip:AddLine(info.focus, 1, 1, 1) end
	if info.range then GameTooltip:AddLine(info.range, 1, 1, 1) end
	if info.cast then GameTooltip:AddLine(info.cast, 1, 1, 1) end
	if info.cd then GameTooltip:AddLine(info.cd, 1, 1, 1) end
	if info.petLevel then GameTooltip:AddLine(info.petLevel, 1, 1, 1) end
	if info.desc and info.desc ~= "" then GameTooltip:AddLine(info.desc, 1, 0.82, 0, true) end
	for _, line in ipairs(cfg.extra or {}) do
		GameTooltip:AddLine(line[1], line[2], line[3], line[4], line[5])
	end
	if cfg.hint then GameTooltip:AddLine(cfg.hint, 0.5, 0.8, 1) end
end

------------------------------------------------------------------------
-- Details pane: a native-style tooltip block, then the framed Sources list
------------------------------------------------------------------------

local function sourceList()
	if not current then return nil end
	return ns.BeastsFor(ns.RankData(current.ab, current.rank))
end

local function UpdateRows()
	if not ws or not current then return end
	local list = sourceList()
	local n = list and #list or 0
	local rd = ns.RankData(current.ab, current.rank)
	local note = n == 0 and (rd and rd.src == "trainer" and "Buy it from any Pet Trainer." or "No creature known to teach this rank.") or ""
	ws.src.offset = beastOffset or 0
	ws.src:SetData(list, selectedBeast, {
		note = note,
		hint = "Click: view its model, variants and map in Pet Families, where you can set the map pin.",
	})
	beastOffset = ws.src.offset
end
UI.UpdateRows = UpdateRows

local STRIP_GAP = 10
local STRIP_MIN_FONT = 8
-- The name keeps its size when it fits between the icon and Cost; otherwise it shrinks (down to STRIP_MIN_FONT) so it is never cut off.
function UI.FitStripName()
	local st = ws and ws.strip
	if not (st and st.stripW and st.name.GetFont and st.name.GetStringWidth) then return end
	local path, size, flags = st.name:GetFont()
	st.nameFont = st.nameFont or { path, size, flags }
	local base = st.nameFont
	if type(base[1]) ~= "string" or type(base[2]) ~= "number" then return end
	st.name:SetFont(base[1], base[2], base[3])
	local room = st.stripW - 10 - st.status:GetStringWidth() - STRIP_GAP * 2 - st.level:GetStringWidth() - STRIP_GAP * 2 - st.cost:GetStringWidth() - STRIP_GAP - st.nameX
	local need = st.name:GetStringWidth()
	if room > 0 and need > room then
		st.name:SetFont(base[1], math.max(STRIP_MIN_FONT, math.floor(base[2] * room / need * 2) / 2), base[3])
	end
end


-- Summary strip: icon, "Name  Rank N", TP cost, minimum pet level, and a short status.
local function UpdateWorkspace()
	if not ws then return end
	if not current then
		ws.empty:Show(); ws.info:Hide()
		return
	end
	ws.empty:Hide(); ws.info:Show()
	local ab, rank = current.ab, current.rank
	local rd = ns.RankData(ab, rank)
	local st = ws.strip
	st.icon:SetTexture(ab.icon)
	W.FrameIcon(st.border, st.icon, ab.kind == "Passive" and "circle" or "square", ns.IsKnown(ab.key, rank))
	st.name:SetText(#ab.ranks > 1 and string.format("%s  |cffd8d8d8Rank %d|r", ab.name, rank) or ab.name)
	local tp = ab.innate and "Free" or ((rd and rd.tp or "?") .. " TP")
	st.cost:SetText("|cffffd100Cost|r  " .. tp)
	st.level:SetText("|cffffd100Pet level|r  " .. (rd and rd.level or "?"))
	-- Only whether the player knows this rank; whether the active pet can train it is the red X on the icon and its tooltip.
	local known = ns.IsKnown(ab.key, rank)
	st.status:SetText(known and "Learned" or "Not Learned")
	local color = UI.STATUS[known and "learned" or "unlearned"][2]
	st.status:SetTextColor(color[1], color[2], color[3])
	UI.FitStripName()
	UpdateRows()
	UpdateSelection()
end
UI.UpdateWorkspace = UpdateWorkspace

function UI.ShowDetails(ab, rank)
	if not main then UI.Create() end
	if not current or current.ab ~= ab or current.rank ~= rank then beastOffset, selectedBeast = 0, nil end
	current = current or {}
	current.ab, current.rank = ab, rank
	local list = ns.BeastsFor(ns.RankData(ab, rank))
	if list and #list == 1 then selectedBeast = list[1] end
	UpdateWorkspace()
	UpdateSelection()
end



-- Click an entry: select it and open that creature's skin page on the left page (model, variants, zone map, Set Map Pin). A creature the
-- catalog does not have opens its family's page instead, with one chat line.
function UI.ClickSource(index)
	local row = ws and ws.src.rows[index]
	local b = row and row.beast
	if not b then return false end
	selectedBeast = b
	UpdateRows()
	if ns.FamUI.OpenCreature(b.npc, b.zone) then return true end
	local fam = b.family and ns.CanonFamily(b.family)
	for _, f in ipairs(ns.Families or {}) do
		if f.name == fam then ns.FamUI.OpenFamily(f); break end
	end
	ns.Note(b.name .. " is not in the family catalog.")
	return false
end

-- Opens an ability on the right page: its details at the rank ns.TargetRank picks, on a tab and page where it is listed.
function UI.JumpToAbility(ab)
	if not main then UI.Create() end
	local rank = ns.TargetRank(ab)
	local o = opts()
	local function find()
		local list, n = ns.BuildEntries(o.tab, o.separate, o.showMissing)
		for i = 1, n do
			local e = list[i]
			if e.ab == ab and (not o.separate or e.rank == rank) then return i end
		end
	end
	local idx = find()
	if not idx then o.tab = "All"; idx = find() end
	page = idx and math.ceil(idx / PER_PAGE) or 1
	UI.ShowDetails(ab, rank)
	UI.Refresh()
	return rank
end

function UI.ScrollSources(delta)
	if not (ws and ws.src and ws.src.Scroll) then return end
	ws.src:Scroll(delta)
	beastOffset = ws.src.offset
end

local function BuildWorkspace(parent)
	ws = CreateFrame("Frame", nil, parent)
	UI.ws, UI.details = ws, ws
	ws.empty = W.Label(W.Font(ws, "GameFontNormal", "CENTER"))
	ws.empty:SetPoint("CENTER")
	ws.empty:SetText("Select an ability to see its details.")

	local info = CreateFrame("Frame", nil, ws)
	info:SetAllPoints()
	ws.info = info

	-- summary strip: one compact framed row
	local st = W.SoftBox(info)
	ws.strip = st
	st.icon = st:CreateTexture(nil, "ARTWORK"); W.CropIcon(st.icon)
	st.border = st:CreateTexture(nil, "OVERLAY")
	st.name = W.Gold(W.Font(st, "GameFontNormalLarge")); st.name:SetWordWrap(false)
	st.cost = W.Font(st, "GameFontHighlight"); st.cost:SetWordWrap(false)
	st.level = W.Font(st, "GameFontHighlight"); st.level:SetWordWrap(false)
	st.status = W.Font(st, "GameFontHighlight", "RIGHT"); st.status:SetWordWrap(false)

	ws.src = W.SourceTable(info, function(index) UI.ClickSource(index) end)
	info:Hide()
end

------------------------------------------------------------------------
-- Right page grid
------------------------------------------------------------------------
local function SlotOnEnter(self)
	local e = self.entry
	if not e then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local rd = ns.RankData(e.ab, e.rank)
	local okTip = false
	if rd and rd.spell and GameTooltip.SetSpellByID then okTip = pcall(GameTooltip.SetSpellByID, GameTooltip, rd.spell) end
	if not okTip then
		GameTooltip:AddLine(e.ab.name .. " (Rank " .. e.rank .. ")", 1, 0.82, 0)
		if rd and rd.text then GameTooltip:AddLine(rd.text, 1, 1, 1, true) end
	end
	GameTooltip:AddLine(" ")
	if e.condensed then
		GameTooltip:AddLine(e.known and ("Highest known: Rank " .. e.rank) or "No rank known", 1, 1, 1)
		if e.missing and e.missing > 0 then GameTooltip:AddLine(e.missing .. " rank(s) missing", 1, 0.4, 0.4) end
	else
		local st = UI.STATUS[ns.StatusOf(e.ab, e.rank)]
		GameTooltip:AddLine(st[1], st[2][1], st[2][2], st[2][3])
	end
	if self.warn:IsShown() then GameTooltip:AddLine(ns.UnknownText(e.ab), 1, 0.82, 0.1, true) end
	if opts().tab == "Family" and e.ab.families then
		GameTooltip:AddLine("Learned by: " .. table.concat(e.ab.families, ", "), 0.8, 0.8, 0.8, true)
	end
	if e.learn == false then GameTooltip:AddLine("Your " .. (ns.ActiveFamily() or "pet") .. " cannot learn this", 1, 0.1, 0.1, true) end
	GameTooltip:AddLine(e.condensed and "Click: details" or "Click: details   Right-click: mark known / unknown", 0.5, 0.8, 1)
	GameTooltip:Show()
end

local function SlotOnClick(self, button)
	local e = self.entry
	if not e then return end
	if button == "RightButton" then
		if not e.condensed then ns.ToggleManual(e.ab.key, e.rank); ns.Refresh() end
		return
	end
	local rank = e.rank
	if e.condensed and e.missing and e.missing > 0 and opts().showMissing then
		local m = ns.MissingRanks(e.ab.key, missingScratch)
		rank = m[1] or rank
	end
	UI.ShowDetails(e.ab, rank)
end

-- Entry art follows the Forever spellbook item: square framed icons for abilities, round ones for passives.
local ART = {
	square = { mask = "spellbook-item-spellicon-mask", active = "spellbook-item-iconframe", inactive = "spellbook-item-iconframe-inactive" },
	circle = { mask = "talents-node-circle-mask", active = "talents-node-circle-gray", inactive = "spellbook-item-iconframe-passive-inactive" },
}

local function ApplyBorder(slot, set, learned)
	local atlas = learned and set.active or set.inactive
	if slot.borderKey == atlas then return end
	slot.borderKey = atlas
	W.FrameIcon(slot.border, slot.icon, set == ART.circle and "circle" or "square", learned)
end

local function ApplySet(slot, set)
	slot.set = set
	slot.borderKey = nil
	if slot.mask and W.HasAtlas(set.mask) then slot.mask:SetAtlas(set.mask) end
	-- row highlight stays a quiet band (the icon hover atlas would stretch across the name)
	slot.shadow:SetShown(set == ART.square and W.HasAtlas("spellbook-item-iconframe-shadow"))
end

local function RankText(ab, rank)
	if #ab.ranks > 1 then return "Rank " .. rank end
	if ab.kind == "Passive" then return "Passive" end
	return ab.innate and "Family special" or "Ability"
end

local function UpdateSlot(slot, e)
	slot.entry = e
	if not e then slot:Hide(); return end
	slot:Show()
	local set = e.ab.kind == "Passive" and ART.circle or ART.square
	if slot.set ~= set then ApplySet(slot, set) end
	local dim = not e.known   -- unlearned (the red cannot-learn marker is separate, see slot.noLearn)
	slot.icon:SetTexture(e.ab.icon)
	slot.icon:SetDesaturated(dim)
	if dim then
		local c = SPELLBOOK_UNLEARNED_TINT_COLOR
		if c and c.GetRGB then slot.icon:SetVertexColor(c:GetRGB()) else slot.icon:SetVertexColor(0.8, 0.8, 0.8) end
	else
		slot.icon:SetVertexColor(1, 1, 1)
	end
	slot.icon:SetAlpha(dim and 0.6 or 1)
	ApplyBorder(slot, set, not dim)
	slot.name:SetText(e.ab.name)
	local rank = RankText(e.ab, e.rank)
	local suffix
	local req = (not e.known) and ns.RequiresLevel(e.ab, e.rank)
	if req then suffix = RED .. "Requires Level " .. req .. "|r"
	elseif not e.known then
		suffix = (e.condensed and e.missing and e.missing > 1 and opts().showMissing) and (e.missing .. " ranks missing") or "Not learned"
	end
	if opts().tab == "Family" then
		local fam = e.ab.families and e.ab.families[1]
		if fam and fam ~= "ALL" then
			suffix = suffix and (fam .. "  -  " .. suffix) or fam
		end
	end
	slot.sub:SetText(suffix and (rank .. "  -  " .. suffix) or rank)
	if slot.extra then slot.extra:SetText(""); slot.extra:Hide() end
	local a = dim and 0.6 or 1
	slot.name:SetAlpha(a); slot.sub:SetAlpha(req and 1 or a)
	slot.warn:SetShown((not e.known and ns.UnknownState(e.ab)) and true or false)
	slot.noLearn:SetShown(e.learn == false and e.learn ~= nil)
	local on = false
	if current and e.ab == current.ab then
		on = e.condensed or e.rank == current.rank
	end
	if slot.checked then slot.checked:SetShown(on) end
	if slot.band then slot.band:SetShown(on) end
end

local function slotSelected(e)
	if not (current and e and e.ab == current.ab) then return false end
	if e.condensed then return true end
	return e.rank == current.rank
end

UpdateSelection = function()
	if not rp then return end
	for _, s in ipairs(rp.slots) do
		local on = s:IsShown() and slotSelected(s.entry)
		if s.checked then s.checked:SetShown(on) end
		if s.band then s.band:SetShown(on) end
	end
end

local TAB_LABEL = { All = "All", Active = "Abilities", Passive = "Passives", Family = "Family-Specific" }
-- Tabs are framed boxes: the active one is lit gold with a bright border, the others sit dark and quiet.
local TAB_ON = { fill = { 0.42, 0.28, 0.05, 0.95 }, edge = { 1, 0.82, 0.1, 1 } }
local TAB_OFF = { fill = { 0.08, 0.06, 0.04, 0.82 }, edge = { 0.42, 0.32, 0.15, 1 } }
local function StyleTab(t, selected)
	local s = selected and TAB_ON or TAB_OFF
	t.selected = selected
	t.box.fill:SetColorTexture(s.fill[1], s.fill[2], s.fill[3], s.fill[4])
	for _, e in ipairs(t.box.edges) do e:SetColorTexture(s.edge[1], s.edge[2], s.edge[3], s.edge[4]) end
	t.label:SetFontObject(selected and "GameFontHighlight" or "GameFontNormal")
	if selected then t.label:SetTextColor(1, 1, 1) else t.label:SetTextColor(0.85, 0.68, 0.25) end
end

-- Counts for what the selected tab holds: both groups on All, otherwise just that tab's set.
function UI.ProgressText(tab)
	local function part(label, kind)
		local have, total = ns.Progress(kind)
		return string.format("%s %d/%d", label, have, total)
	end
	if tab == "Active" then return part("Abilities", "Active") end
	if tab == "Passive" then return part("Passives", "Passive") end
	if tab == "Family" then return part("Family-Specific", "Family") end
	return part("Abilities", "Active") .. "   " .. part("Passives", "Passive")
end

function UI.Refresh()
	if not main or not main:IsShown() then return end
	local o = opts()
	local list, n = ns.BuildEntries(o.tab, o.separate, o.showMissing)
	local pages = math.max(1, math.ceil(n / PER_PAGE))
	if page > pages then page = pages end
	if page < 1 then page = 1 end
	for i = 1, PER_PAGE do UpdateSlot(rp.slots[i], list[(page - 1) * PER_PAGE + i]) end
	rp.pageText:SetText(string.format(PAGE_NUMBER_WITH_MAX or "Page %d/%d", page, pages))
	rp.prev:SetEnabled(page > 1)
	rp.next:SetEnabled(page < pages)
	rp.title:SetText(TAB_LABEL[o.tab] or "")
	rp.progress:SetText(UI.ProgressText(o.tab))
	for kind, t in pairs(main.tabs) do StyleTab(t, o.tab == kind) end
	rp.sep:SetChecked(o.separate and true or false)
	rp.miss:SetChecked(o.showMissing and true or false)
	rp.miss:SetEnabled(o.tab ~= "Family") -- the Family-Specific tab always lists every ability
	ns.Stable.UpdateBar()
	if ns.LeftPage.page then ns.LeftPage.Update() end
	ns.Calc.Update()
	if current then UpdateWorkspace() end
	UI.count = n
	return n
end
ns.UIRefresh = UI.Refresh

function UI.SetTab(kind) opts().tab = kind; page = 1; UI.Refresh() end
function UI.SetPage(p) page = p; UI.Refresh() end
UI.TAB_LABEL = TAB_LABEL

------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------
-- The native Spellbook footprint, shrunk proportionally only when the screen cannot hold it.
function UI.BookSize()
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local k = math.min(1, sw * 0.94 / BASE_W, sh * 0.92 / BASE_H)
	return math.floor(BASE_W * k + 0.5), math.floor(BASE_H * k + 0.5)
end

local function at(frame, point, rel, relPoint, x, y)
	frame:ClearAllPoints()
	frame:SetPoint(point, rel, relPoint, x, y)
end

function UI.Layout()
	if not main then return end
	local W_, H = UI.BookSize()
	main:SetSize(W_, H)
	local top, bottom = HDR + PAGE_TOP * H, PAGE_BOTTOM * H
	-- page art under the title bar, dark band cropped
	at(main.left, "TOPLEFT", main, "TOPLEFT", 5, -(HDR + 2)); main.left:SetPoint("BOTTOMRIGHT", main, "BOTTOM", 0, 5)
	at(main.right, "TOPLEFT", main, "TOP", 0, -(HDR + 2)); main.right:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -5, 5)
	local lx0, lx1 = LEFT_X0 * W_, LEFT_X1 * W_
	local lp = ns.LeftPage.page
	at(lp, "TOPLEFT", main, "TOPLEFT", lx0, -top)
	lp:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", lx1, bottom)
	local lw, lh = lx1 - lx0, H - top - bottom
	local foot = ns.LeftPage.Layout(lw, lh) or 0
	ns.FamUI.Layout(lp, foot)
	ns.Stable.Layout(lp, foot, lw)

	local rx0, rx1 = RIGHT_X0 * W_, RIGHT_X1 * W_
	at(rp, "TOPLEFT", main, "TOPLEFT", rx0, -top)
	rp:SetPoint("BOTTOMRIGHT", main, "BOTTOMLEFT", rx1, bottom)
	local w, h = rx1 - rx0, H - top - bottom
	local px = math.max(1, math.floor(h / 540 + 0.5))

	-- tabs: four equal boxes with a small gap
	local gap = math.max(3, 4 * px)
	local tw, th = (w - gap * (#ns.TABS - 1)) / #ns.TABS, math.floor(R.tabs * h + 0.5)
	for i, kind in ipairs(ns.TABS) do
		local t = main.tabs[kind]
		t:SetSize(tw, th)
		at(t, "TOPLEFT", rp, "TOPLEFT", (i - 1) * (tw + gap), 0)
		t.box:Edge(px)
	end

	at(rp.title, "TOPLEFT", rp, "TOPLEFT", 4, -R.title * h)
	at(rp.progress, "BOTTOMRIGHT", rp, "TOPRIGHT", 0, -R.rule * h + 6)
	local function rule(tex, y)
		at(tex, "TOPLEFT", rp, "TOPLEFT", 0, -y * h); tex:SetPoint("TOPRIGHT", rp, "TOPRIGHT", 0, -y * h)
		tex:SetHeight(tex.flat and px or math.max(6, math.floor(0.014 * h + 0.5)))
	end
	rule(rp.rule, R.rule)
	rule(rp.divider, R.divider)

	-- grid: two columns, six rows; each slot is the full cell so the name is clickable and the selection band can sit behind it
	local rowH = R.row * h
	local colW = w / COLS
	local icon = math.floor(rowH * 0.78)
	local textW = colW - icon - 26
	for i, s in ipairs(rp.slots) do
		local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
		s:SetSize(colW - 6, rowH - 2)
		at(s, "TOPLEFT", rp, "TOPLEFT", 4 + col * colW, -(R.grid * h + row * rowH))
		s.icon:ClearAllPoints(); s.icon:SetSize(icon - 4, icon - 4); s.icon:SetPoint("LEFT", 6, 0)
		if s.back then s.back:ClearAllPoints(); s.back:SetPoint("TOPLEFT", s.icon, "TOPLEFT", -4, 4); s.back:SetPoint("BOTTOMRIGHT", s.icon, "BOTTOMRIGHT", 4, -4) end
		if s.shadow then s.shadow:ClearAllPoints(); s.shadow:SetPoint("TOPLEFT", s.icon, "TOPLEFT", -12, 3); s.shadow:SetPoint("BOTTOMRIGHT", s.icon, "BOTTOMRIGHT", 2, -8) end
		if s.checked then s.checked:ClearAllPoints(); s.checked:SetPoint("TOPLEFT", s.icon, "TOPLEFT", -4, 4); s.checked:SetPoint("BOTTOMRIGHT", s.icon, "BOTTOMRIGHT", 4, -4) end
		s.name:ClearAllPoints(); s.name:SetPoint("BOTTOMLEFT", s.icon, "RIGHT", 10, 1); s.name:SetPoint("RIGHT", s, "RIGHT", -8, 0); s.name:SetWidth(textW)
		s.sub:ClearAllPoints(); s.sub:SetPoint("TOPLEFT", s.name, "BOTTOMLEFT", 0, -1); s.sub:SetPoint("RIGHT", s, "RIGHT", -8, 0); s.sub:SetWidth(textW)
		if s.warn then s.warn:ClearAllPoints(); s.warn:SetPoint("BOTTOMRIGHT", s.icon, "BOTTOMRIGHT", 5, -5) end
	end

	-- details: a compact summary strip, then the Sources table with all the remaining height
	at(ws, "TOPLEFT", rp, "TOPLEFT", 0, -R.ws * h)
	ws:SetPoint("BOTTOMRIGHT", rp, "TOPRIGHT", 0, -R.wsBottom * h)
	local wh = (R.wsBottom - R.ws) * h
	local gapY = math.max(4, 6 * px)
	local stripH = math.max(36, math.floor(40 * (h / 650) + 0.5))
	local st = ws.strip
	st:ClearAllPoints()
	st:SetPoint("TOPLEFT", ws.info, "TOPLEFT", 0, 0)
	st:SetPoint("TOPRIGHT", ws.info, "TOPRIGHT", 0, 0)
	st:SetHeight(stripH)
	local sIcon = stripH - 14
	st.icon:ClearAllPoints(); st.icon:SetSize(sIcon, sIcon); st.icon:SetPoint("LEFT", st, "LEFT", 14, 0)
	st.name:ClearAllPoints(); st.name:SetPoint("LEFT", st.icon, "RIGHT", 14, 0)
	-- Cost, Pet level and the status pack against the right edge, each a fixed gap from the next. The name takes what is
	-- left on one line and shrinks only when it would otherwise run into Cost.
	st.status:ClearAllPoints(); st.status:SetPoint("RIGHT", st, "RIGHT", -10, 0)
	st.level:ClearAllPoints(); st.level:SetPoint("RIGHT", st.status, "LEFT", -STRIP_GAP * 2, 0)
	st.cost:ClearAllPoints(); st.cost:SetPoint("RIGHT", st.level, "LEFT", -STRIP_GAP * 2, 0)
	st.stripW = w
	st.name:SetPoint("RIGHT", st.cost, "LEFT", -STRIP_GAP, 0)
	st.nameX = 14 + sIcon + 14
	local src = ws.src
	src:ClearAllPoints()
	src:SetPoint("TOPLEFT", ws.info, "TOPLEFT", 0, -(stripH + gapY))
	src:SetPoint("BOTTOMRIGHT", ws.info, "BOTTOMRIGHT", 0, 0)
	src:Edge(px)
	src:Layout(w, wh - stripH - gapY)
	if current then UpdateWorkspace() end

	-- footer: a framed bar separates the details from the toggles and paging
	rp.footRule:ClearAllPoints()
	rp.footRule:SetPoint("TOPLEFT", rp, "TOPLEFT", 0, -R.footRule * h); rp.footRule:SetPoint("TOPRIGHT", rp, "TOPRIGHT", 0, -R.footRule * h)
	rp.footRule:SetHeight(math.max(3, 3 * px)); rp.footRule:Edge(px)

	-- bottom row
	at(rp.sep, "BOTTOMLEFT", rp, "BOTTOMLEFT", 0, 0)
	at(rp.miss, "LEFT", rp.sep.label, "RIGHT", 16, 0)
	UI.size = { w = W_, h = H }
end

local function SavePosition()
	local point, _, rel, x, y = main:GetPoint()
	ns.db.pos = { point, rel, x, y }
end

-- Another default window opening closes Petbook. The panel manager announces every ShowUIPanel (character, map, spellbook, ...) with this
-- EventRegistry event; nothing is hooked or registered as a panel, so there is no taint.
local watcher = {}
-- The Beast Training window (ClassTrainerFrame) is opened from Petbook's own button, so it leaves Petbook open beside it.
local KEEP_OPEN = { ClassTrainerFrame = true }
local function OnPanelShown(_, frame)
	if not (main and main:IsShown()) or frame == main then return end
	local name = frame and frame.GetName and frame:GetName()
	if name and KEEP_OPEN[name] then return end
	main:Hide()
end
function UI.WatchPanels(on)
	if not EventRegistry then return end
	if on then EventRegistry:RegisterCallback("UIParentPanelManager.ShowUIPanel", OnPanelShown, watcher)
	else EventRegistry:UnregisterCallback("UIParentPanelManager.ShowUIPanel", watcher) end
end
UI.OnPanelShown = OnPanelShown

-- One section failing must not leave the whole book blank: the error goes to the normal error handler and the rest still builds.
local function guard(name, fn)
	local okRun, err = xpcall(fn, geterrorhandler())
	if not okRun then UI.failed = (UI.failed or "") .. name .. " " end
	return okRun, err
end

function UI.Create()
	if main then return main end
	local okT, f = pcall(CreateFrame, "Frame", "PetbookFrame", UIParent, "PortraitFrameTemplate")
	main = okT and f or CreateFrame("Frame", "PetbookFrame", UIParent)
	UI.main = main
	main:SetFrameStrata("HIGH")
	-- Escape closes Petbook through Blizzard's own special-frames list (no keyboard handling of ours)
	table.insert(UISpecialFrames, "PetbookFrame")
	main:SetClampedToScreen(true)
	main:SetMovable(true)
	main:EnableMouse(true)
	main:RegisterForDrag("LeftButton")
	main:SetScript("OnDragStart", function(self) self:StartMoving() end)
	main:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePosition() end)
	local pos = ns.db.pos
	if pos then main:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0) else main:SetPoint("CENTER", UIParent, "CENTER", 0, 0) end
	main:SetScale(ns.opts.scale or 1)
	main:SetSize(UI.BookSize())

	-- title bar: portrait with the addon icon, gold centred title, red close button (the Spellbook's header)
	if okT then
		if main.SetTitle then main:SetTitle("Petbook") end
		if main.SetPortraitToAsset then main:SetPortraitToAsset(ns.ICON) end
		if main.CloseButton then main.CloseButton:SetScript("OnClick", function() main:Hide() end) end
	else
		main.title = W.Gold(W.Font(main, "GameFontNormal", "CENTER")); main.title:SetPoint("TOP", 0, -6); main.title:SetText("Petbook")
		local close = CreateFrame("Button", nil, main, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", -2, -2)
		close:SetScript("OnClick", function() main:Hide() end)
	end

	main.left = main:CreateTexture(nil, "BACKGROUND", nil, 1)
	W.CropAtlas(main.left, "spellbook-Page-Left-C60", CROP, 0.78, 0.68, 0.48, 1)
	main.right = main:CreateTexture(nil, "BACKGROUND", nil, 1)
	W.CropAtlas(main.right, "spellbook-Page-Right-C60", CROP, 0.8, 0.7, 0.5, 1)

	guard("left page", function() ns.LeftPage.Build(main) end)
	guard("families", function() ns.FamUI.Build(main, ns.LeftPage.page) end)
	guard("stable", function() ns.Stable.Build(main) end)

	rp = CreateFrame("Frame", nil, main)
	UI.rp = rp

	-- category tabs: framed boxes, the active one lit
	main.tabs = {}
	for _, kind in ipairs(ns.TABS) do
		local t = CreateFrame("Button", nil, rp)
		t.box = W.Inset(t)
		t.box:SetAllPoints()
		t.hl = t:CreateTexture(nil, "HIGHLIGHT"); t.hl:SetAllPoints(); t.hl:SetColorTexture(1, 0.9, 0.6, 0.14)
		t.label = W.Font(t.box, "GameFontNormal", "CENTER"); t.label:SetAllPoints(); t.label:SetText(TAB_LABEL[kind])
		t:SetScript("OnClick", function() UI.SetTab(kind) end)
		main.tabs[kind] = t
	end

	rp.title = W.Label(W.Font(rp, "GameFontNormalHuge"))
	rp.progress = W.Label(W.Font(rp, "GameFontNormalSmall", "RIGHT"))
	rp.rule = rp:CreateTexture(nil, "ARTWORK")
	rp.rule.flat = not W.Atlas(rp.rule, "spellbook-divider", 0.35, 0.22, 0.1, 0.8)
	rp.divider = rp:CreateTexture(nil, "ARTWORK")
	rp.divider.flat = not W.Atlas(rp.divider, "spellbook-divider", 0.35, 0.22, 0.1, 0.8)

	rp.footRule = W.Inset(rp)
	rp.slots = {}
	local useMask = W.HasAtlas("spellbook-item-spellicon-mask")
	for i = 1, PER_PAGE do
		local s = CreateFrame("Button", nil, rp)
		s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		s.icon = s:CreateTexture(nil, "ARTWORK", nil, -1)
		W.CropIcon(s.icon)
		s.icon:SetPoint("LEFT", 6, 0)
		s.back = s:CreateTexture(nil, "BACKGROUND")
		s.back:SetPoint("TOPLEFT", s.icon, "TOPLEFT", -4, 4); s.back:SetPoint("BOTTOMRIGHT", s.icon, "BOTTOMRIGHT", 4, -4)
		W.Atlas(s.back, "spellbook-item-backplate", 0.3, 0.2, 0.1, 0.25)
		s.shadow = s:CreateTexture(nil, "ARTWORK", nil, 1)
		s.shadow:SetPoint("TOPLEFT", s.icon, "TOPLEFT", -12, 3); s.shadow:SetPoint("BOTTOMRIGHT", s.icon, "BOTTOMRIGHT", 2, -8)
		if W.HasAtlas("spellbook-item-iconframe-shadow") then s.shadow:SetAtlas("spellbook-item-iconframe-shadow") end
		if useMask and s.CreateMaskTexture then
			s.mask = s:CreateMaskTexture()
			s.mask:SetAllPoints(s.icon)
			s.icon:AddMaskTexture(s.mask)
		end
		s.border = s:CreateTexture(nil, "OVERLAY", nil, 1)
		s.checked = s:CreateTexture(nil, "OVERLAY", nil, 2)
		s.checked:SetTexture("Interface\\Buttons\\CheckButtonHilight")
		s.checked:SetBlendMode("ADD")
		s.checked:SetPoint("TOPLEFT", s.icon, "TOPLEFT", -4, 4)
		s.checked:SetPoint("BOTTOMRIGHT", s.icon, "BOTTOMRIGHT", 4, -4)
		s.checked:Hide()
		s.hl = s:CreateTexture(nil, "HIGHLIGHT")
		s.hl:SetAllPoints(); s.hl:SetColorTexture(1, 1, 1, 0.08)
		s.warn = s:CreateTexture(nil, "OVERLAY", nil, 3)  -- low-key "unknown" marker for abilities not every family learns (see ns.UnknownState)
		s.warn:SetSize(14, 14); s.warn:SetPoint("BOTTOMRIGHT", s.icon, "BOTTOMRIGHT", 5, -5); s.warn:SetAlpha(0.85)
		s.warn:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
		s.warn:Hide()
		s.noLearn = s:CreateTexture(nil, "OVERLAY", nil, 4)  -- red "cannot learn" marker: the native Not Ready X, top-left of the icon
		s.noLearn:SetSize(14, 14); s.noLearn:SetPoint("TOPLEFT", s.icon, "TOPLEFT", -4, 4)
		s.noLearn:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
		s.noLearn:Hide()
		s.name = W.Ink(W.Font(s, "SystemFont_Med3"))
		s.name:SetPoint("BOTTOMLEFT", s.icon, "RIGHT", 10, 1); s.name:SetWordWrap(false)
		s.sub = W.Ink(W.Font(s, "SystemFont_Med1"))
		s.sub:SetPoint("TOPLEFT", s.name, "BOTTOMLEFT", 0, -1); s.sub:SetWordWrap(false)
		s.band = s:CreateTexture(nil, "BACKGROUND")
		s.band:SetColorTexture(0.72, 0.52, 0.12, 0.32)
		s.band:SetPoint("TOPLEFT", s.name, "TOPLEFT", -6, 3)
		s.band:SetPoint("BOTTOMLEFT", s.sub, "BOTTOMLEFT", -6, -3)
		s.band:SetPoint("RIGHT", s, "RIGHT", -4, 0)
		s.band:Hide()
		s.extra = W.Ink(W.Font(s, "SystemFont_Med1")); s.extra:Hide()
		s:SetScript("OnEnter", SlotOnEnter)
		s:SetScript("OnLeave", function() GameTooltip:Hide() end)
		s:SetScript("OnClick", SlotOnClick)
		rp.slots[i] = s
	end
	main:EnableMouseWheel(true)
	main:SetScript("OnMouseWheel", function(_, delta) page = page - delta; UI.Refresh() end)

	BuildWorkspace(rp)

	-- bottom row: the two persistent toggles on the left, paging on the right
	rp.sep = W.Check(rp, "Every rank", function(v) opts().separate = v; page = 1; UI.Refresh() end)
	rp.miss = W.Check(rp, "Show unlearned", function(v) opts().showMissing = v; page = 1; UI.Refresh() end)
	local function arrow(dir, delta)
		local b = CreateFrame("Button", nil, rp)
		b:SetSize(28, 28)
		local base = "Interface\\Buttons\\UI-SpellbookIcon-" .. dir .. "Page-"
		b:SetNormalTexture(base .. "Up"); b:SetPushedTexture(base .. "Down"); b:SetDisabledTexture(base .. "Disabled")
		b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
		b:SetScript("OnClick", function() page = page + delta; UI.Refresh() end)
		return b
	end
	rp.next = arrow("Next", 1)
	rp.next:SetPoint("BOTTOMRIGHT", 0, -2)
	rp.prev = arrow("Prev", -1)
	rp.prev:SetPoint("RIGHT", rp.next, "LEFT", -4, 0)
	rp.pageText = W.Label(W.Font(rp, "GameFontHighlight", "RIGHT"))
	rp.pageText:SetPoint("RIGHT", rp.prev, "LEFT", -6, 0)
	rp.pageText:SetWidth(80)

	UI.Layout()
	main:SetScript("OnShow", function(self)
		self:RegisterEvent("UI_SCALE_CHANGED"); self:RegisterEvent("DISPLAY_SIZE_CHANGED")
		UI.WatchPanels(true)
		UI.Layout(); UI.Refresh()
	end)
	main:SetScript("OnEvent", function() UI.Layout() end)
	main:SetScript("OnHide", function(self)
		self:UnregisterEvent("UI_SCALE_CHANGED"); self:UnregisterEvent("DISPLAY_SIZE_CHANGED")
		UI.WatchPanels(false)
		ns.Calc.Close()
	end)
	main:Hide()
	return main
end

function ns.Toggle()
	UI.Create()
	if main:IsShown() then main:Hide() else main:Show() end
end
function ns.Show() UI.Create(); main:Show() end
function ns.ResetPosition()
	if not main then return end
	main:ClearAllPoints()
	main:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
end
