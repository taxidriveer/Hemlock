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

function Skin.Panel(panel)
	api.FadeRegions(panel)
	api.FadeNineSlice(panel.NineSlice)
	api.Inset(panel.Inset)
	-- The panel shows the right one
	panel.Window = CreateBackground(panel)
	panel.Plate = CreateBackground(panel, { noTopBar = true })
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

function Skin.Row(row)
	if api.ItemButton then
		api.ItemButton(row.slot)
	else
		api.SquareIcon(row.slot.icon, row.slot, true)	-- an older EllesmereUI
	end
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
