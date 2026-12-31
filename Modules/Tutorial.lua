if (select(2, UnitClass("player"))) ~= "ROGUE" then return end

--[[
	Two tips for new players, with the yellow boxes of the game's own tutorials:
	"amount"   on the first poison, about the menu to set the amount
	"button"   after that, on the button at the bottom, about automatic buying
	"Got it" or opening the menu that a tip is about goes on to the next one.
	It starts with the question about the layout (AskLayout), or right away for players who answered it in an older
	version (LoadSettings). HemlockDBPC.tutorial is the tip that is still to come, false after the last one.
	They don't go through HelpTip:Show, where ElvUI closes every tip right away (its default on Forever). So we make
	the box the way that function does, and no setting has to change.
]]--
local _, ns = ...

local Tutorial = {}
ns.Tutorial = Tutorial

local parent	-- the panel
local current	-- the tip on the screen, nil without one
local menuOpen = false

local function HasAmounts()
	for _, amounts in ipairs({ Hemlock.db.poisonRequirements, Hemlock.db.reagentRequirements }) do
		for _, amount in pairs(amounts) do
			if amount > 0 then return true end
		end
	end
	return false
end

local function Finish(tip)
	if HemlockDBPC.tutorial == tip then HemlockDBPC.tutorial = tip == "amount" and "button" or false end
end

local function GetNextTip()
	if HasAmounts() then Finish("amount") end	-- they used Hemlock before the tutorial existed
	if Hemlock.db.options.autoBuy then Finish("button") end
	return HemlockDBPC.tutorial
end

local function HideTip()
	if current then HelpTip:HideAll(parent) end
	current = nil
end

local function ShowTip(tip, region, offset)
	local frame = HelpTip.framePool:Acquire()
	frame.width = HelpTip.width
	frame:SetWidth(frame.width)
	frame:Init(parent, {
		text = Hemlock:L("tutorial_" .. tip),
		buttonStyle = HelpTip.ButtonStyle.GotIt,
		targetPoint = HelpTip.Point.RightEdgeCenter,
		offsetX = offset,
		onHideCallback = function() current = nil end,	-- also when the panel closes. It comes back the next time
		onAcknowledgeCallback = function()
			Finish(tip)
			Hemlock:UpdatePanel()
		end,
	}, region)
	frame:Show()
	current = tip .. offset
	GameTooltip:Hide()	-- it can be open already, in the same place
end

-- The panel changed. row: the first poison, nil when there is nothing to explain.
-- The offsets go from each of them to just outside of the panel, they are different in the two layouts
function Tutorial.Update(panel, row, rowOffset, button, buttonOffset)
	if not HemlockDBPC.tutorial or not HelpTip or not HelpTip.framePool then return end
	parent = panel
	-- The panel can still change its size while the player tries the layouts
	local tip = row and not menuOpen and not StaticPopup_Visible("HEMLOCK_LAYOUT") and GetNextTip()
	local region, offset = row, rowOffset
	if tip == "button" then region, offset = button, buttonOffset end
	if current and current == (tip and tip .. offset) then return end
	HideTip()
	if tip then ShowTip(tip, region, offset) end
end

-- A menu of the panel opened, in the place of the tip
function Tutorial.MenuOpened(menu, isButton)
	if not HemlockDBPC.tutorial then return end
	Finish(isButton and "button" or "amount")
	menuOpen = true
	HideTip()
	menu:SetClosedCallback(function()
		menuOpen = false
		C_Timer.After(0, function() Hemlock:UpdatePanel() end)
	end)
end

-- Our tooltips would open in the same place, and say almost the same
function Tutorial.IsShowing()
	return current ~= nil
end
