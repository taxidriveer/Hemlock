if (select(2, UnitClass("player"))) ~= "ROGUE" then return end

--[[
	The look of EllesmereUI, for the players who have it. Only for Forever, it doesn't exist on the Classic versions.
	It offers this to other addons, see its SKINNING_API.md, and follows the colors chosen there. It already takes care
	of the menus, the tooltips and the popups. Each player can turn it off for Hemlock in its options.
	Without EllesmereUI nothing in this file does anything.
]]--
local _, ns = ...

local Skin = { compactTop = 26 }	-- just below the title bar of the vendor, its upper corner is round
tinsert(ns.skins, Skin)	-- see Panel.lua
local api	-- what EllesmereUI gives us when the player logs in, unless its look is turned off

if EllesmereUI and EllesmereUI.RegisterSkin then
	EllesmereUI.RegisterSkin("Hemlock", function(S) api = S end)
end

function Skin.IsActive()
	return api ~= nil and api.IsEnabled()
end

local TITLE_HEIGHT = 25	-- of the dark bar behind the title

-- The window of EllesmereUI, behind everything else of the panel
local function CreateBackground(panel, options)
	local background = CreateFrame("Frame", nil, panel)
	background:SetAllPoints()
	background:SetFrameLevel(panel:GetFrameLevel())
	api.Shell(background, options)
	return background
end

-- It leaves the windows of other addons square. This gives ours the round corners that the player chose for the vendor.
-- RoundCorners is not in its guide: if it is gone or changes one day, the corners are square again
-- corners: 1 top left, 2 top right, 4 bottom left, 8 bottom right
local function RoundCorners(background, corners)
	local radius = EllesmereUIDB and tonumber(EllesmereUIDB.blizzWinCornerRadius) or 0
	if radius <= 0 or not EllesmereUI.RoundCorners then return end
	local textures = { background:GetRegions() }
	for _, child in ipairs({ background:GetChildren() }) do tAppendAll(textures, { child:GetRegions() }) end
	pcall(EllesmereUI.RoundCorners, background, radius, { textures = textures, roots = {}, corners = corners })
end

function Skin.Panel(panel)
	api.FadeRegions(panel)
	api.FadeNineSlice(panel.NineSlice)
	api.Inset(panel.Inset)
	-- The panel shows the right one
	panel.Window = CreateBackground(panel)
	panel.Plate = CreateBackground(panel, { noTopBar = true })
	RoundCorners(panel.Window, 1 + 2 + 4 + 8)
	RoundCorners(panel.Plate, 2 + 8)	-- its left side touches the vendor
	-- The line below the title, like the one of the vendor
	local line = panel.Window:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(1, 1, 1, 0.2)
	line:SetPoint("TOPLEFT", 0, -TITLE_HEIGHT)
	line:SetPoint("TOPRIGHT", 0, -TITLE_HEIGHT)
	PixelUtil.SetHeight(line, 1, 1)
	api.Font(panel.TitleContainer.TitleText, 1, 1, 1)
	api.Font(panel.Note, 1, 1, 1)
	local restock = panel.Restock
	api.Button(restock, { "coin", "hammer" })
	-- A button sets the font of its text again each time it turns grey or back
	local font, outline = api.GetFont()
	local object = CreateFont("HemlockEllesmereFont")
	object:SetFont(font, 12, outline)
	restock:SetNormalFontObject(object)
	restock:SetHighlightFontObject(object)
	restock:SetDisabledFontObject(object)
	api.StateButtonLabel(restock)
end

-- A bit lighter than the line of its buttons, which is too faint around an icon. The white of the vendor's icons is too much
-- where the icons are so close together. It is drawn on the edge of the icon, because there is no room next to it in the
-- compact layout. The player can choose another style for the borders of the windows. That function is not in its guide
-- either: without it, this stays a thin line
local ICON_BORDER = { r = 0.25, g = 0.25, b = 0.25 }

local function AddIconBorder(slot)
	local border = CreateFrame("Frame", nil, slot)
	border:SetAllPoints(slot.icon)
	EllesmereUI.PP.CreateBorder(border, ICON_BORDER.r, ICON_BORDER.g, ICON_BORDER.b, 1, 1, "OVERLAY", 7)
	local style, draw = EllesmereUIDB and EllesmereUIDB.blizzWinBorderTexture, EllesmereUI._applyBlizzardConfiguredBorder
	if style and draw then pcall(draw, border, "blizzWin", 1, ICON_BORDER, 1, nil, style:find("^pixels") ~= nil) end
end

function Skin.Row(row)
	local slot = row.slot
	slot:GetNormalTexture():SetAlpha(0)
	slot.IconBorder:SetAlpha(0)
	api.SquareIcon(slot.icon)
	AddIconBorder(slot)
	-- The same stripes as the vendor's list, without a gap between them
	local stripe = row:CreateTexture(nil, "BACKGROUND")
	stripe:SetColorTexture(1, 1, 1, 0.03)
	stripe:SetPoint("TOPLEFT", 0, 1)
	stripe:SetPoint("BOTTOMRIGHT", 0, -1)
	row.stripe = stripe
	api.Font(row.name, 1, 1, 1)
	row.count:ClearAllPoints()
	row.count:SetPoint("BOTTOM", 1, 2)
	-- It has nothing for this kind of bar: the same steps as for the bars of the Reputation window
	local bar = row.bar
	if bar.statusBar then return end
	bar:GetRegions():SetAlpha(0)	-- the rounded background
	bar.Fill:RemoveMaskTexture(bar.Mask)
	bar.Fill:SetTexture("Interface\\Buttons\\WHITE8X8")
	local track = CreateFrame("Frame", nil, bar)
	track:SetPoint("LEFT", bar.FillArea, -1, 0)
	track:SetPoint("RIGHT", bar.FillArea, 1, 0)
	track:SetHeight(bar.Fill:GetHeight() + 2)
	track:SetFrameLevel(bar:GetFrameLevel())
	api.Panel(track, { inset = true })
	api.Font(bar.Text, 1, 1, 1)
end
