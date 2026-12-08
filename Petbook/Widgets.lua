-- Petbook: small widget helpers shared by the pages (atlas with fallback, fonts, checkboxes, buttons, bars).
local _, ns = ...
local W = {}
ns.W = W

local GREY = { 0.5, 0.5, 0.5 }
W.GREY = GREY

function W.HasAtlas(name)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- Use a Blizzard atlas when this client has it, otherwise a flat colour. Returns true when the atlas was used.
function W.Atlas(tex, name, r, g, b, a)
	if W.HasAtlas(name) then
		tex:SetAtlas(name)
		return true
	end
	tex:SetColorTexture(r or 0.4, g or 0.3, b or 0.2, a or 0.5)
	return false
end

function W.Font(parent, template, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormal")
	fs:SetJustifyH(justify or "LEFT")
	return fs
end

-- Grid entries on the right page: the native spellbook's dark ink.
local INK = { 0.22, 0.12, 0.04 }
W.INK = INK
function W.Ink(fs)
	local c = SPELLBOOK_FONT_COLOR
	if c and c.GetRGB then fs:SetTextColor(c:GetRGB()) else fs:SetTextColor(INK[1], INK[2], INK[3]) end
	return fs
end

-- Labels on the parchment (page labels, checkbox labels, ...): Blizzard's gold with a shadow.
local LABEL = { 1, 0.82, 0 }
function W.Label(fs)
	fs:SetTextColor(LABEL[1], LABEL[2], LABEL[3])
	return fs
end

function W.Check(parent, label, onClick)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	cb.label = W.Font(cb, "GameFontHighlightSmall")
	cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
	cb.label:SetText(label)
	W.Label(cb.label)
	cb:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
	return cb
end

function W.Button(parent, text, w, h, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(w, h or 22)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

-- A flat status bar with a dark background and an optional centred label.
function W.Bar(parent, w, h, r, g, b)
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetSize(w, h)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetStatusBarColor(r, g, b)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.55)
	bar.text = W.Font(bar, "GameFontHighlightSmall", "CENTER")
	bar.text:SetPoint("CENTER")
	bar.text:SetDrawLayer("OVERLAY", 2)
	-- native skill-bar border, slightly outside the fill so the centred text stays clear
	bar.border = bar:CreateTexture(nil, "OVERLAY")
	bar.border:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder")
	bar.border:SetPoint("TOPLEFT", bar, "TOPLEFT", -4, 5)
	bar.border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 4, -5)
	function bar:Set(cur, max, text)
		if cur and max and max > 0 then
			self:SetMinMaxValues(0, max); self:SetValue(math.min(cur, max))
		else
			self:SetMinMaxValues(0, 1); self:SetValue(0)
		end
		self.text:SetText(text or "")
	end
	return bar
end

-- Shaded inset used by every framed block (stat sheet, section headers, model, trained build): dark translucent fill, a slim gold-brown
-- border and a dark outline just outside it, so the block reads as framed on the parchment. Edge(px) sizes both from the page scale.
local FILL = { 0.04, 0.03, 0.02, 0.62 }
local EDGE = { 0.62, 0.46, 0.2, 0.95 }
local OUTLINE = { 0, 0, 0, 0.7 }
W.FILL, W.EDGE = FILL, EDGE
function W.Inset(parent, noOutline)
	local f = CreateFrame("Frame", nil, parent)
	f.fill = f:CreateTexture(nil, "BACKGROUND")
	f.fill:SetAllPoints()
	f.fill:SetColorTexture(FILL[1], FILL[2], FILL[3], FILL[4])
	f.edges, f.outline = {}, {}
	for i = 1, 4 do
		local t = f:CreateTexture(nil, "BORDER")
		t:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], EDGE[4])
		f.edges[i] = t
		if not noOutline then
			local o = f:CreateTexture(nil, "BORDER")
			o:SetColorTexture(OUTLINE[1], OUTLINE[2], OUTLINE[3], OUTLINE[4])
			f.outline[i] = o
		end
	end
	function f:Edge(px)
		local e, o = self.edges, self.outline
		e[1]:ClearAllPoints(); e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(px)
		e[2]:ClearAllPoints(); e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(px)
		e[3]:ClearAllPoints(); e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(px)
		e[4]:ClearAllPoints(); e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(px)
		if o[1] then
			o[1]:ClearAllPoints(); o[1]:SetPoint("BOTTOMLEFT", self, "TOPLEFT", -px, 0); o[1]:SetPoint("BOTTOMRIGHT", self, "TOPRIGHT", px, 0); o[1]:SetHeight(px)
			o[2]:ClearAllPoints(); o[2]:SetPoint("TOPLEFT", self, "BOTTOMLEFT", -px, 0); o[2]:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", px, 0); o[2]:SetHeight(px)
			o[3]:ClearAllPoints(); o[3]:SetPoint("TOPRIGHT", self, "TOPLEFT", 0, 0); o[3]:SetPoint("BOTTOMRIGHT", self, "BOTTOMLEFT", 0, 0); o[3]:SetWidth(px)
			o[4]:ClearAllPoints(); o[4]:SetPoint("TOPLEFT", self, "TOPRIGHT", 0, 0); o[4]:SetPoint("BOTTOMLEFT", self, "BOTTOMRIGHT", 0, 0); o[4]:SetWidth(px)
		end
	end
	f:Edge(1)
	return f
end

-- An atlas with a fraction of its top rows left out (the spellbook page art carries a dark header band that the title bar replaces).
-- Falls back to the whole atlas, then to a flat colour, when the client's atlas info has no texture coordinates.
function W.CropAtlas(tex, name, top, r, g, b, a)
	local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)
	local file = info and (info.file or info.filename)
	if file and info.topTexCoord and info.bottomTexCoord then
		tex:SetTexture(file)
		tex:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord + (info.bottomTexCoord - info.topTexCoord) * top, info.bottomTexCoord)
		return true
	end
	return W.Atlas(tex, name, r, g, b, a)
end

-- Native gold for text sitting on an inset.
function W.Gold(fs) fs:SetTextColor(1, 0.82, 0); return fs end

-- Click-drag rotation like the native model frames (ModelFrameMixin: left button held, horizontal cursor movement x 0.010 rad, wrapped to 0..2pi).
-- Mouse only; the OnUpdate runs only while the button is held. m.facing is the current rotation.
local DRAG, TWO_PI = 0.010, 2 * math.pi
function W.Rotatable(m)
	m:EnableMouse(true)
	local function stop(self) self.dragX = nil; self:SetScript("OnUpdate", nil) end
	m:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		self.dragX = GetCursorPosition()
		self:SetScript("OnUpdate", function(s)
			local x = GetCursorPosition()
			s.facing = ((s.facing or 0) + (x - s.dragX) * DRAG) % TWO_PI
			s.dragX = x
			if s.SetFacing then s:SetFacing(s.facing) end
		end)
	end)
	m:SetScript("OnMouseUp", stop)
	m:HookScript("OnHide", stop)
	return m
end


-- Puts a backdrop frame BEHIND the regions (text, icons) its parent draws: a child frame draws above its parent's own textures and font
-- strings. One level below the parent draws it first.
function W.Under(f)
	local parent = f:GetParent()
	local level = parent and parent.GetFrameLevel and parent:GetFrameLevel()
	if type(level) == "number" then f:SetFrameLevel(math.max(0, level - 1)) end
	return f
end

-- A soft-cornered frame: the stock tooltip background and border (rounded corners), shaded, with an optional border colour.
-- Falls back to the plain inset when the client has no backdrop support.
function W.SoftBox(parent, r, g, b)
	local ok, f = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
	if not (ok and f and f.SetBackdrop) then
		f = W.Under(W.Inset(parent))
		f.SetTint = function() end
		return f
	end
	W.Under(f)
	f:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	function f:SetTint(tr, tg, tb)
		self:SetBackdropColor(tr * 0.35, tg * 0.35, tb * 0.35, 0.78)
		self:SetBackdropBorderColor(tr, tg, tb, 1)
	end
	f:SetTint(r or 0.7, g or 0.6, b or 0.4)
	return f
end

-- Native-looking vertical scroll bar (the Minimal scroll bar's track and thumb atlases, flat colours without them). Shown only when the
-- list is longer than its window. bar:Update(total, visible, offset); onScroll(newOffset) when the thumb is dragged or the track clicked.
-- The mouse wheel stays with the owner of the list. OnUpdate runs only while the thumb is held.
function W.ScrollBar(parent, onScroll)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetWidth(8)
	bar:EnableMouse(true)
	local track = bar:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	W.Atlas(track, "!minimal-scrollbar-track-middle", 0.05, 0.04, 0.02, 0.6)
	local thumb = CreateFrame("Button", nil, bar)
	thumb:SetWidth(8)
	local top, mid, bot = thumb:CreateTexture(nil, "ARTWORK"), thumb:CreateTexture(nil, "ARTWORK"), thumb:CreateTexture(nil, "ARTWORK")
	local atlas = W.HasAtlas("minimal-scrollbar-small-thumb-top")
	if atlas then
		top:SetAtlas("minimal-scrollbar-small-thumb-top", true); bot:SetAtlas("minimal-scrollbar-small-thumb-bottom", true)
		mid:SetAtlas("minimal-scrollbar-small-thumb-middle")
		top:SetPoint("TOPLEFT"); bot:SetPoint("BOTTOMLEFT")
		mid:SetPoint("TOPLEFT", top, "BOTTOMLEFT"); mid:SetPoint("BOTTOMRIGHT", bot, "TOPRIGHT")
	else
		mid:SetAllPoints(); mid:SetColorTexture(0.62, 0.46, 0.2, 0.9)
	end
	bar.thumb = thumb
	bar.total, bar.visible, bar.offset = 0, 0, 0

	local function maxOffset() return math.max(0, bar.total - bar.visible) end
	local function thumbRange() return math.max(1, bar:GetHeight() - thumb:GetHeight()) end
	local function place()
		local range = maxOffset()
		thumb:ClearAllPoints()
		thumb:SetPoint("TOP", bar, "TOP", 0, -(range > 0 and thumbRange() * bar.offset / range or 0))
	end
	function bar:Update(total, visible, offset)
		self.total, self.visible, self.offset = total, visible, offset
		if total <= visible then self:Hide(); return end
		self:Show()
		thumb:SetHeight(math.max(23, math.floor(self:GetHeight() * visible / total)))
		place()
	end
	local function cursorOffset()
		local _, y = GetCursorPosition()
		local scale, top0 = bar:GetEffectiveScale(), bar:GetTop()
		if type(y) ~= "number" or type(scale) ~= "number" or type(top0) ~= "number" or scale <= 0 then return end
		local frac = ((top0 - y / scale) - (bar.grab or 0)) / thumbRange()
		return math.floor(math.max(0, math.min(1, frac)) * maxOffset() + 0.5)
	end
	thumb:SetScript("OnMouseDown", function()
		local _, y = GetCursorPosition()
		local scale = bar:GetEffectiveScale()
		local th = thumb:GetTop()
		bar.grab = (type(th) == "number" and type(y) == "number" and type(scale) == "number" and scale > 0) and (th - y / scale) or 0
		bar:SetScript("OnUpdate", function() local o = cursorOffset(); if o and o ~= bar.offset then onScroll(o) end end)
	end)
	thumb:SetScript("OnMouseUp", function() bar:SetScript("OnUpdate", nil) end)
	thumb:SetScript("OnHide", function() bar:SetScript("OnUpdate", nil) end)
	-- a click on the track pages toward the cursor
	bar:SetScript("OnMouseDown", function()
		local _, y = GetCursorPosition()
		local scale, th = bar:GetEffectiveScale(), thumb:GetTop()
		if type(y) == "number" and type(scale) == "number" and type(th) == "number" and scale > 0 then
			onScroll(bar.offset + (y / scale > th and -bar.visible or bar.visible))
		end
	end)
	bar:Hide()
	return bar
end

-- Scaled-down zone map: the world map's own art tiles for a uiMapID in a clipped canvas, with a marker at a pin (percent coordinates).
-- Tiles are loaded when a pin is set and released by Clear (the owner calls it when its view closes). Returns the frame; Show(map, x, y)
-- is false when the client has no art for that map.
function W.ZoneMap(parent)
	local m = W.Inset(parent)
	m.canvas = CreateFrame("Frame", nil, m)
	m.canvas:SetClipsChildren(true)
	m.tiles = {}
	m.marker = m.canvas:CreateTexture(nil, "OVERLAY", nil, 7)
	m.marker:SetSize(16, 16)
	if not W.Atlas(m.marker, "Waypoint-MapPin-Tracked") then m.marker:SetColorTexture(1, 0.2, 0.1, 1); m.marker:SetSize(7, 7) end

	function m:Clear()
		for _, t in ipairs(self.tiles) do t:SetTexture(nil); t:Hide() end
		self.marker:Hide(); self.canvas:Hide()
		self.mapID = nil
	end

	function m:ShowPin(mapID, x, y)
		local get, getTex = C_Map and C_Map.GetMapArtLayers, C_Map and C_Map.GetMapArtLayerTextures
		if not (get and getTex) then self:Clear(); return false end
		local okL, layers = pcall(get, mapID)
		local layer = okL and type(layers) == "table" and layers[1]
		local okT, textures = pcall(getTex, mapID, 1)
		if not (layer and okT and type(textures) == "table" and layer.layerWidth and layer.tileWidth and layer.layerWidth > 0) then self:Clear(); return false end
		local bw, bh = self:GetWidth(), self:GetHeight()
		local scale = math.min((bw - 4) / layer.layerWidth, (bh - 4) / layer.layerHeight)
		local cw, ch = layer.layerWidth * scale, layer.layerHeight * scale
		local cols, rows = math.ceil(layer.layerWidth / layer.tileWidth), math.ceil(layer.layerHeight / layer.tileHeight)
		local tw, th = layer.tileWidth * scale, layer.tileHeight * scale
		self.canvas:ClearAllPoints(); self.canvas:SetPoint("CENTER"); self.canvas:SetSize(cw, ch); self.canvas:Show()
		local n = 0
		for row = 1, rows do for col = 1, cols do
			n = n + 1
			local t = self.tiles[n]
			if not t then t = self.canvas:CreateTexture(nil, "BACKGROUND"); self.tiles[n] = t end
			t:ClearAllPoints(); t:SetSize(tw, th)
			t:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", (col - 1) * tw, -(row - 1) * th)
			t:SetTexture(textures[(row - 1) * cols + col], nil, nil, "TRILINEAR")
			t:Show()
		end end
		for i = n + 1, #self.tiles do self.tiles[i]:SetTexture(nil); self.tiles[i]:Hide() end
		self.marker:ClearAllPoints()
		self.marker:SetPoint("CENTER", self.canvas, "TOPLEFT", x / 100 * cw, -y / 100 * ch)
		self.marker:Show()
		self.mapID = mapID
		return true
	end
	m:SetScript("OnHide", m.Clear)
	return m
end

-- Ellipsis only when the text is wider than the cell.
-- Sets text, shortened with "..." only when it cannot fit in `width`. The fontstring keeps its column width either way, so a
-- later call never measures against a stale (zero or truncated) width.
function W.FitText(fs, text, width)
	text = text or ""
	fs:SetText(text)
	if not (width and width > 0) then return end
	fs:SetWidth(width)
	if not fs.GetStringWidth then return end
	local sw = fs:GetStringWidth()
	if type(sw) ~= "number" or sw <= width then return end
	local lo, hi, best = 1, #text, "..."
	while lo <= hi do
		local mid = math.floor((lo + hi) / 2)
		local cand = text:sub(1, mid) .. "..."
		fs:SetText(cand)
		sw = fs:GetStringWidth()
		if type(sw) == "number" and sw <= width then best = cand; lo = mid + 1 else hi = mid - 1 end
	end
	fs:SetText(best)
end

-- Who / guild roster column tab: left-middle-right slices of WhoFrame-ColumnTabs, label centred.
function W.ColumnHeader(parent, title)
	local h = CreateFrame("Frame", nil, parent)
	h:SetHeight(22)
	local function slice(l, r)
		local t = h:CreateTexture(nil, "BACKGROUND")
		t:SetTexture("Interface\\FriendsFrame\\WhoFrame-ColumnTabs")
		t:SetTexCoord(l, r, 0, 0.75)
		return t
	end
	h.left = slice(0, 0.078125); h.left:SetSize(5, 22); h.left:SetPoint("TOPLEFT")
	h.right = slice(0.90625, 0.96875); h.right:SetSize(4, 22); h.right:SetPoint("TOPRIGHT")
	h.mid = slice(0.078125, 0.90625)
	h.mid:SetPoint("TOPLEFT", h.left, "TOPRIGHT"); h.mid:SetPoint("BOTTOMRIGHT", h.right, "BOTTOMLEFT")
	h.label = W.Font(h, "GameFontHighlightSmall", "CENTER")
	h.label:SetPoint("LEFT", 4, 0); h.label:SetPoint("RIGHT", -4, 0)
	h.label:SetText(title)
	return h
end

local SRC_TITLES = { name = "Name", family = "Family", level = "Level", coords = "Coordinates", zone = "Zone" }
-- Share of the flexible space (what the content-sized columns leave) that goes to Name; Zone gets the rest.
local SRC_NAME_SHARE = 0.5
local SRC_CELL_PAD = 12   -- breathing room on both sides of a content-sized column
-- Widths per column: Family, Level and Coordinates take what their widest content (or header) needs; Name and Zone share the rest,
-- Name getting SRC_NAME_SHARE. Measured with a scratch fontstring in the cells' font.
local function measure(t, text)
	local m = t.measure
	if not m then
		m = t:CreateFontString(nil, "OVERLAY")
		if t.rows[1].name.GetFont then
			local path, size, flags = t.rows[1].name:GetFont()
			if type(path) == "string" then m:SetFont(path, size, flags) end
		end
		m:Hide()
		t.measure = m
	end
	m:SetText(text or "")
	local w = m.GetStringWidth and m:GetStringWidth()
	return type(w) == "number" and w or 0
end

local function columnWidths(t, inner)
	local cols = t.cols
	local want = {}
	for _, key in ipairs(cols) do want[key] = measure(t, SRC_TITLES[key]) + 8 end
	local family = t.info and t.info.family
	for _, b in ipairs(t.list or {}) do
		want.name = math.max(want.name, measure(t, b.name))
		want.family = math.max(want.family, measure(t, b.family or family))
		want.level = math.max(want.level, measure(t, ns.LevelText(b)))
		if want.coords then want.coords = math.max(want.coords, measure(t, ns.CoordText(b))) end
		want.zone = math.max(want.zone, measure(t, ns.ZoneText(b)))
	end
	local out, fixed = {}, 0
	for _, key in ipairs(cols) do
		if key ~= "name" and key ~= "zone" then out[key] = math.ceil(want[key] + SRC_CELL_PAD); fixed = fixed + out[key] end
	end
	local flex = math.max(40, inner - fixed)
	local nameWant, zoneWant = want.name + SRC_CELL_PAD, want.zone + SRC_CELL_PAD
	local name
	if nameWant + zoneWant <= flex then
		-- both fit: share the spare space evenly
		local spare = (flex - nameWant - zoneWant) / 2
		name = nameWant + spare
	else
		name = flex * SRC_NAME_SHARE
		-- give a column that already fits only what it needs
		if nameWant < name and zoneWant > flex - name then name = nameWant
		elseif zoneWant < flex - name and nameWant > name then name = flex - zoneWant end
	end
	out.name = math.floor(name)
	out.zone = math.floor(flex - out.name)
	return out
end

-- A framed Sources table: Name, Family, Level, Zone. Used on the right page and the skin page.
-- Centre-aligned cells, no brackets or parentheses, a slim divider between columns, and the same odd-row
-- stripe as the Resistances sheet (white at 0.07). bar shows only when the list is longer than the window.
-- t:SetData(list, selected, info) where info.family is the fallback family name and info.note the empty text.
-- t:Layout(w, h) sizes headers and rows. t:Scroll(delta) moves the window. Each row has .beast / .c / .above.
local SRC_COLS = { "name", "family", "level", "zone" }
local SRC_COLS_COORDS = { "name", "family", "level", "coords", "zone" }
local SRC_MAX, SRC_HEADER, SRC_ROW = 16, 20, 18

-- opts.coords adds a Coordinates column between Level and Zone (the left-page skin Sources table only).
function W.SourceTable(parent, onClick, opts)
	local t = W.Inset(parent)
	local cols = (opts and opts.coords) and SRC_COLS_COORDS or SRC_COLS
	t.cols = cols
	t.heading = W.Gold(W.Font(t, "GameFontNormal"))
	t.note = W.Font(t, "GameFontHighlight"); t.note:SetWordWrap(true)
	t.headers, t.rows, t.dividers = {}, {}, {}
	t.offset, t.visible, t.list = 0, 4, {}
	for _, key in ipairs(cols) do
		t.headers[key] = W.ColumnHeader(t, SRC_TITLES[key])
	end
	for i = 1, #cols - 1 do
		local d = t:CreateTexture(nil, "ARTWORK")
		d:SetWidth(1)
		d:SetColorTexture(0.62, 0.46, 0.2, 0.35)
		t.dividers[i] = d
	end
	for i = 1, SRC_MAX do
		local row = CreateFrame("Button", nil, t)
		row.bg = row:CreateTexture(nil, "BACKGROUND")
		row.bg:SetAllPoints()
		row.bg:SetColorTexture(1, 1, 1, 0.07)
		row.sel = row:CreateTexture(nil, "BACKGROUND")
		row.sel:SetAllPoints(); row.sel:SetColorTexture(0.6, 0.35, 0.05, 0.4); row.sel:Hide()
		local hl = row:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.1)
		for _, key in ipairs(cols) do
			local fs = W.Font(row, "GameFontHighlight", "CENTER")
			fs:SetWordWrap(false)
			row[key] = fs
		end
		row.text = row.name   -- older tests may still read the name cell this way
		row.index = i
		row:SetScript("OnClick", function(self)
			if self.beast and onClick then onClick(self.index, self.beast) end
		end)
		row:SetScript("OnEnter", function(self)
			local b = self.beast
			if not b then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(b.name, 1, 1, 1)
			local flag = b.flag and ns.FamUI and ns.FamUI.FLAG_TEXT and ns.FamUI.FLAG_TEXT[b.flag]
			GameTooltip:AddLine(string.format("%s, level %s%s", b.family or (t.info and t.info.family) or "?", ns.LevelText(b), flag and (" " .. flag) or ""), 1, 0.82, 0)
			GameTooltip:AddLine((ns.ZoneText(b) or "?"), 1, 1, 1, true)
			if self.above then GameTooltip:AddLine("Above your level: you may not be able to tame it yet.", 1, 0.4, 0.4, true) end
			if t.info and t.info.hint then GameTooltip:AddLine(t.info.hint, 0.5, 0.8, 1, true) end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		t.rows[i] = row
	end
	t.bar = W.ScrollBar(t, function(offset) t.offset = offset; t:Fill() end)
	t:EnableMouseWheel(true)
	t:SetScript("OnMouseWheel", function(_, delta) t:Scroll(delta) end)

	function t:Fill()
		local list, vis = self.list or {}, self.visible or 1
		local n = #list
		local maxOff = math.max(0, n - vis)
		self.offset = math.max(0, math.min(self.offset or 0, maxOff))
		local level, family = ns.PlayerLevel(), self.info and self.info.family
		local colors = ns.FamUI and ns.FamUI.FLAG_COLOR
		local function rgb(hex)
			if type(hex) ~= "string" or #hex < 6 then return 1, 1, 1 end
			hex = hex:sub(-6)
			return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
		end
		for i = 1, SRC_MAX do
			local row = self.rows[i]
			local b = i <= vis and list[self.offset + i]
			row.beast, row.c = b, b
			if b then
				local above = ns.AboveLevel(b, level)
				row.above = above
				local cw = self.colW or {}
				W.FitText(row.name, b.name or "", cw.name)
				W.FitText(row.family, b.family or family or "", cw.family)
				W.FitText(row.level, ns.LevelText(b), cw.level)
				local zone = ns.ZoneText(b) or ""
				W.FitText(row.zone, zone, cw.zone)
				if row.coords then W.FitText(row.coords, ns.CoordText(b), cw.coords) end
				local wr, wg, wb = 1, 1, 1
				if above then wr, wg, wb = 0.5, 0.5, 0.5
				elseif b.flag and colors and colors[b.flag] then wr, wg, wb = rgb(colors[b.flag]) end
				row.name:SetTextColor(wr, wg, wb)
				local cr, cg, cb = above and 0.5 or 1, above and 0.5 or 1, above and 0.5 or 1
				row.family:SetTextColor(cr, cg, cb); row.level:SetTextColor(cr, cg, cb); row.zone:SetTextColor(cr, cg, cb)
				if row.coords then row.coords:SetTextColor(cr, cg, cb) end
				row.sel:SetShown(b == self.selected)
				-- odd/even in the full list, so the stripe stays put while scrolling
				row.bg:SetShown(((self.offset + i) % 2) == 1)
				row:Show()
			else
				row.beast, row.c, row.above = nil, nil, nil
				row:Hide()
			end
		end
		self.heading:SetText(n > 0 and string.format("Sources (%d)", n) or "Sources")
		self.note:SetText((n == 0 and self.info and self.info.note) or "")
		for _, key in ipairs(self.cols) do self.headers[key]:SetShown(n > 0) end
		for _, d in ipairs(self.dividers) do d:SetShown(n > 0) end
		if self.bar then self.bar:Update(n, vis, self.offset) end
	end

	function t:SetData(list, selected, info)
		local changed = list ~= self.list
		self.list, self.selected, self.info = list or {}, selected, info or self.info or {}
		if changed and self.inner then self:PlaceColumns() end
		self:Fill()
	end

	-- Re-places headers, cells and dividers for the current data (column widths follow the content).
	function t:PlaceColumns()
		local widths = columnWidths(self, self.inner)
		self.colW = widths
		local x = 6
		local edges = {}
		for i, key in ipairs(self.cols) do
			local hdr = self.headers[key]
			hdr:ClearAllPoints(); hdr:SetPoint("TOPLEFT", self, "TOPLEFT", x, self.hdrY or -22)
			hdr:SetSize(widths[key], SRC_HEADER)
			edges[i] = x
			x = x + widths[key]
		end
		for _, row in ipairs(self.rows) do
			local cx = 0
			for _, key in ipairs(self.cols) do
				local cell = row[key]
				cell:ClearAllPoints(); cell:SetPoint("LEFT", row, "LEFT", cx, 0); cell:SetWidth(widths[key])
				cx = cx + widths[key]
			end
		end
		for i, d in ipairs(self.dividers) do
			d:ClearAllPoints(); d:SetPoint("TOPLEFT", self, "TOPLEFT", edges[i + 1], self.bodyY or -43)
			d:SetHeight((self.visible or 1) * SRC_ROW)
		end
	end

	function t:Scroll(delta)
		self.offset = (self.offset or 0) - delta
		self:Fill()
	end

	function t:Layout(w, h)
		w = w or self:GetWidth() or 400
		h = h or self:GetHeight() or 120
		local pad, head = 6, 20
		self.heading:ClearAllPoints(); self.heading:SetPoint("TOPLEFT", self, "TOPLEFT", 8, -5)
		self.note:ClearAllPoints(); self.note:SetPoint("TOPLEFT", self, "TOPLEFT", 8, -(head + SRC_HEADER + 2)); self.note:SetPoint("RIGHT", self, "RIGHT", -8, 0)
		local y = head + 2
		local barW = 8
		local inner = math.max(40, w - pad * 2 - barW - 4)
		self.inner, self.hdrY = inner, -y
		y = y + SRC_HEADER + 1
		self.visible = math.max(1, math.min(SRC_MAX, math.floor((h - y - 4) / SRC_ROW)))
		for i, row in ipairs(self.rows) do
			row:SetHeight(SRC_ROW)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", self, "TOPLEFT", pad, -(y + (i - 1) * SRC_ROW))
			row:SetPoint("RIGHT", self, "RIGHT", -(pad + barW + 4), 0)
		end
		self.bodyY = -y
		self:PlaceColumns()
		self.bar:ClearAllPoints()
		self.bar:SetPoint("TOPRIGHT", self, "TOPRIGHT", -4, -y)
		self.bar:SetHeight(self.visible * SRC_ROW)
		self:Fill()
	end

	return t
end

------------------------------------------------------------------------
-- Icon + spellbook border (one helper for every framed ability icon)
------------------------------------------------------------------------
-- The native spellbook draws its 40x40 button's border around a 36x36 icon: active TL (-11, 1) BR (1, -7), inactive TL (-10, 1)
-- BR (2, -5) from the button, i.e. from the icon TL (-13, 3) BR (3, -9) and TL (-12, 3) BR (4, -7). Scaled with the icon.
local BORDER = {
	square = { active = "spellbook-item-iconframe", inactive = "spellbook-item-iconframe-inactive",
		activeAt = { -13, 3, 3, -9 }, inactiveAt = { -12, 3, 4, -7 } },
	circle = { active = "talents-node-circle-gray", inactive = "spellbook-item-iconframe-passive-inactive",
		activeAt = { 0, 0, 0, 0 }, inactiveAt = { 0, 0, 0, 0 } },
}
W.ICON_CROP = 0.07
-- The plain quickslot border (UI-Quickslot2): Blizzard draws this 64 px texture centred on a 36-37 px button, so its ring sits
-- just outside the icon. `frame` is the border texture's size; the icon inside it gets the matching 36/64 share.
W.QUICKSLOT_RATIO = 36 / 64
function W.QuickslotIcon(frame) return frame * W.QUICKSLOT_RATIO end

-- Sizes `border` (the UI-Quickslot2 texture) to `frame` px and puts `icon` inside its ring, both centred on the same point.
-- The icon is cropped like the other framed icons. The caller anchors the border.
function W.QuickslotBorder(border, icon, frame)
	border:SetSize(frame, frame)
	local inner = W.QuickslotIcon(frame)
	icon:SetSize(inner, inner)
	icon:ClearAllPoints(); icon:SetPoint("CENTER", border, "CENTER", 0, 0)
	W.CropIcon(icon)
end

function W.CropIcon(icon) icon:SetTexCoord(W.ICON_CROP, 1 - W.ICON_CROP, W.ICON_CROP, 1 - W.ICON_CROP) end

-- Places `border` around `icon` (both textures) for a square or round spellbook frame.
function W.FrameIcon(border, icon, shape, learned)
	local set = BORDER[shape or "square"]
	local atlas = learned and set.active or set.inactive
	local a = learned and set.activeAt or set.inactiveAt
	local k = (icon:GetWidth() or 36) / 36
	border:ClearAllPoints()
	border:SetPoint("TOPLEFT", icon, "TOPLEFT", a[1] * k, a[2] * k)
	border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", a[3] * k, a[4] * k)
	if W.HasAtlas(atlas) then border:SetAtlas(atlas); border:Show() else border:Hide() end
end

------------------------------------------------------------------------
-- Family stats as role icons: DPS = damage, Tank = armor, Healer = health. A 0% stat has no icon; the rest pack left.
------------------------------------------------------------------------
local STATS = {
	{ key = "dmg", atlas = "UI-LFG-RoleIcon-DPS", fallback = "Interface\\LFGFrame\\LFGRole", l = 0.25, r = 0.5, t = 0, b = 0.25, label = "Damage" },
	{ key = "armor", atlas = "UI-LFG-RoleIcon-Tank", fallback = "Interface\\LFGFrame\\LFGRole", l = 0, r = 0.25, t = 0.25, b = 0.5, label = "Armor" },
	{ key = "health", atlas = "UI-LFG-RoleIcon-Healer", fallback = "Interface\\LFGFrame\\LFGRole", l = 0.25, r = 0.5, t = 0.25, b = 0.5, label = "Health" },
}
-- Each role is an icon with its percentage underneath, both on one vertical axis.
local ROLE_SIZE, ROLE_GAP, ROLE_PCT = 32, 4, 12
W.ROLE_HEIGHT = ROLE_SIZE + ROLE_PCT
local function RoleIconTip(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:AddLine(string.format("%s %s%d%%", self.label, self.value > 0 and "+" or "", self.value), 1, 1, 1)
	GameTooltip:Show()
end
-- size: icon edge in px (default ROLE_SIZE); the percentage keeps its font underneath.
function W.RoleIcons(parent, iconSize)
	iconSize = iconSize or ROLE_SIZE
	local r = CreateFrame("Frame", nil, parent)
	r.iconSize, r.gap = iconSize, ROLE_GAP
	r:SetHeight(iconSize + ROLE_PCT)
	r.items = {}
	for i, st in ipairs(STATS) do
		local it = CreateFrame("Frame", nil, r)
		it:SetSize(iconSize, iconSize + ROLE_PCT)
		it.icon = it:CreateTexture(nil, "ARTWORK"); it.icon:SetSize(iconSize, iconSize); it.icon:SetPoint("TOP", it, "TOP", 0, 0)
		if W.HasAtlas(st.atlas) then it.icon:SetAtlas(st.atlas)
		else it.icon:SetTexture(st.fallback); it.icon:SetTexCoord(st.l, st.r, st.t, st.b) end
		it.pct = W.Font(it, "GameFontNormalSmall", "CENTER")
		local path, size = it.pct:GetFont()
		if path then it.pct:SetFont(path, size, "OUTLINE") end
		it.pct:SetPoint("TOP", it.icon, "BOTTOM", 0, 0)
		it.label = st.label
		it:EnableMouse(true)
		it:SetScript("OnEnter", RoleIconTip)
		it:SetScript("OnLeave", function() GameTooltip:Hide() end)
		r.items[i] = it
	end
	return r
end
-- fam.dmg / fam.armor / fam.health are percentages. Returns the width used.
-- fixed: three slots in DPS, Tank, Healer order; a neutral stat keeps its (empty) slot, so the icons line up across rows.
function W.SetRoleIcons(r, fam, fixed)
	local x, step = 0, (r.iconSize or ROLE_SIZE) + (r.gap or ROLE_GAP)
	for i, st in ipairs(STATS) do
		local it = r.items[i]
		local v = fam and fam[st.key]
		if v and v ~= 0 then
			it.value = v
			it.pct:SetText(string.format("%s%d%%", v > 0 and "+" or "", v))
			if v > 0 then it.pct:SetTextColor(0.12, 1, 0) else it.pct:SetTextColor(1, 0.19, 0.19) end
			it:ClearAllPoints(); it:SetPoint("LEFT", r, "LEFT", x, 0)
			it:Show()
			x = x + step
		else
			it:Hide()
			if fixed then
				it:ClearAllPoints(); it:SetPoint("LEFT", r, "LEFT", x, 0)
				x = x + step
			end
		end
	end
	r:SetWidth(math.max(1, x - (r.gap or ROLE_GAP)))
	return x
end
