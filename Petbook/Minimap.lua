-- Petbook: the minimap button. No library: a small native button with the standard tracking border, dragged around the
-- minimap's edge, its angle kept in PetbookDB. Left-click opens or closes the book. /petbook minimap hides or shows it.
-- Built the first time it is shown, released only by hiding (one 32-pixel button).
local _, ns = ...
local M = {}
ns.Minimap = M

-- Geometry copied from Blizzard's own tracking button (WorldMapTrackingPinButtonTemplate): 32 button, 54 border at the corner, 20 icon at (7,-6).
local SIZE, ICON_SIZE, BG_SIZE, BORDER, DEFAULT_ANGLE = 32, 20, 25, 54, 220
local button

local function angleOf()
	local a = ns.db and ns.db.minimapAngle
	return type(a) == "number" and a or DEFAULT_ANGLE
end

-- Place the button on the minimap's edge at the saved angle (0 = east, 90 = north). A square minimap clamps to its box.
function M.Place()
	if not (button and Minimap) then return end
	local w = Minimap.GetWidth and Minimap:GetWidth()
	local radius = (type(w) == "number" and w / 2 or 70) + 5
	local rad = math.rad(angleOf())
	local x, y = math.cos(rad), math.sin(rad)
	if GetMinimapShape and GetMinimapShape() == "SQUARE" then
		local h = math.max(math.abs(x), math.abs(y))
		if h > 0 then x, y = x / h, y / h end
	end
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", x * radius, y * radius)
end

local function cursorAngle()
	if not (Minimap and Minimap.GetCenter and GetCursorPosition) then return end
	local mx, my = Minimap:GetCenter()
	local px, py = GetCursorPosition()
	local scale = Minimap.GetEffectiveScale and Minimap:GetEffectiveScale()
	if type(scale) == "number" and scale > 0 then px, py = px / scale, py / scale end
	if type(mx) ~= "number" or type(my) ~= "number" or type(px) ~= "number" or type(py) ~= "number" then return end
	return math.deg(math.atan2(py - my, px - mx))
end

local function dragUpdate()
	local a = cursorAngle()
	if not a or not ns.db then return end
	ns.db.minimapAngle = a
	M.Place()
end

local function Create()
	if button or not Minimap then return end
	button = CreateFrame("Button", "PetbookMinimapButton", Minimap)
	M.button = button
	button:SetSize(SIZE, SIZE)
	button:SetFrameStrata("MEDIUM")
	if Minimap.GetFrameLevel then button:SetFrameLevel((Minimap:GetFrameLevel() or 8) + 1) end
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	button:RegisterForClicks("LeftButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetMovable(true)
	button:SetDontSavePosition(true)

	local bg = button:CreateTexture(nil, "BACKGROUND")
	bg:SetSize(BG_SIZE, BG_SIZE)
	bg:SetPoint("TOPLEFT", 3, -4)
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetSize(ICON_SIZE, ICON_SIZE)
	icon:SetPoint("TOPLEFT", 7, -6)
	icon:SetTexture(ns.ICON)
	icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
	button.icon = icon

	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(BORDER, BORDER)
	border:SetPoint("TOPLEFT", 0, 0)
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

	button:SetScript("OnClick", function() if ns.Toggle then ns.Toggle() end end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("Petbook", 1, 1, 1)
		GameTooltip:AddLine("Click to open or close.", 0.8, 0.8, 0.8)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button:SetScript("OnDragStart", function(self)
		self:LockHighlight()
		self:SetScript("OnUpdate", dragUpdate)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
		self:UnlockHighlight()
		dragUpdate()
	end)
end

-- Show or hide to match the saved setting. The button is created the first time it is shown.
function M.Sync()
	if not ns.db then return end
	if ns.db.minimapHide then
		if button then button:Hide() end
		return
	end
	if not button then Create() end
	if button then M.Place(); button:Show() end
end

function M.Toggle()
	if not ns.db then return end
	ns.db.minimapHide = not ns.db.minimapHide
	M.Sync()
	if ns.Print then ns.Print(ns.db.minimapHide and "Minimap button hidden." or "Minimap button shown.") end
end

function M.IsShown() return button ~= nil and button:IsShown() end
