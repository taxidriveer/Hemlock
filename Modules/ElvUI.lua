if (select(2, UnitClass("player"))) ~= "ROGUE" then return end

--[[
	The look of ElvUI, for the players who have it: flat and dark, like its vendor window.
	Everything is drawn by ElvUI itself, so it follows the colors chosen there. It already takes care of
	the menus, the tooltips and the options. Without ElvUI nothing in this file does anything.
]]--
local _, ns = ...

local Skin = { barRoom = 7 }	-- its bars have no room at the sides, the ones of the game do
tinsert(ns.skins, Skin)	-- see Panel.lua
local skins	-- the part of ElvUI that changes the look of windows

-- Only when ElvUI changes the vendor window too, otherwise the two would not match
function Skin.IsActive()
	local elvUI = ElvUI and ElvUI[1]
	local enabled = elvUI and elvUI.private and elvUI.private.skins and elvUI.private.skins.blizzard
	if not (enabled and enabled.enable and enabled.merchant) then return false end
	skins = elvUI:GetModule("Skins")
	return true
end

function Skin.Panel(panel)
	skins:HandlePortraitFrame(panel)
	panel.TitleContainer:StripTextures()
	skins:HandleButton(panel.Restock)
end

-- The same steps as for the items of the vendor
function Skin.Row(row)
	local slot = row.slot
	slot:StripTextures()
	slot:StyleButton()
	slot:SetTemplate(nil, true)
	slot.icon:SetTexCoords()
	slot.icon:SetInside(slot, 1, 1)
	skins:HandleItemButtonCrop(slot)
	skins:HandleIconBorder(slot.IconBorder)
	row:CreateBackdrop("Transparent")
	row.backdrop:ClearAllPoints()
	row.backdrop:SetAllPoints()
	row.box[1] = row.backdrop
	-- In the middle: its font is wider, and would cover the border on the left
	row.count:ClearAllPoints()
	row.count:SetPoint("BOTTOM", 1, 2)
	if row.bar.statusBar then
		skins:HandleStatusBar(row.bar.statusBar)
	else
		skins:HandleColoredProgressBar(row.bar)
		row.bar.Text:FontTemplate(nil, nil, "SHADOW")	-- like the names, not the thick outline
	end
end

-- The slider of the right-click menu. It is lower than the ones ElvUI knows
function Skin.Slider(slider)
	skins:HandleStepSlider(slider)
	local background = slider.Slider.backdrop
	background:SetPoint("TOPLEFT", 10, -5)
	background:SetPoint("BOTTOMRIGHT", -10, 5)
end

-- ElvUI leaves out the lowest button of the game's popups
function Skin.Popup(popup)
	if popup.ExtraButton then skins:HandleButton(popup.ExtraButton) end
end
