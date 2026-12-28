if (select(2, UnitClass("player"))) ~= "ROGUE" then return end

-- The options page, made with the game's own settings controls.
local _, ns = ...
local category

local order = {
	"buyConfirmation",
	"countOldRanks",
	"detailedMode",
	"chatMessages",
	"alternativeWoundPoisonIcon",
	"alternativeCripplingPoisonIcon",
}

-- The options that choose between two icons: [option] = { icon when off, icon when on }
local iconChoices = {}
for itemID, alternative in pairs(ns.alternativeIcons) do
	iconChoices[alternative.option] = { C_Item.GetItemIconByID(itemID), alternative.icon }
end

local function Variable(option)
	return "HEMLOCK_" .. option
end

--[[*** Icon choice row ***
	Both icons side by side, the one in use is lit. The template is in Options.xml
]]--
HemlockIconChoiceMixin = {}

local ICON_SIZE, ICON_GAP = 28, 10

function HemlockIconChoiceMixin:OnLoad()
	SettingsListElementMixin.OnLoad(self)
	self.buttons = {}
	for i = 1, 2 do
		local button = CreateFrame("Button", nil, self)
		button:SetSize(ICON_SIZE, ICON_SIZE)
		-- Lined up with the checkboxes of the other options
		button:SetPoint("LEFT", self, "CENTER", -78 + (i - 1) * (ICON_SIZE + ICON_GAP), 0)
		button.icon = button:CreateTexture(nil, "ARTWORK")
		button.icon:SetAllPoints()
		button.selected = button:CreateTexture(nil, "OVERLAY")
		button.selected:SetAllPoints()
		button.selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
		button.selected:SetBlendMode("ADD")
		button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		button:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			self.data.setting:SetValue(i == 2)
		end)
		self.buttons[i] = button
	end
end

function HemlockIconChoiceMixin:Init(initializer)
	SettingsListElementMixin.Init(self, initializer)
	for i, button in ipairs(self.buttons) do
		button.icon:SetTexture(self.data.options[i])
	end
	-- Also follows the "Defaults" button
	self.cbrHandles:SetOnValueChangedCallback(self.data.setting:GetVariable(), self.Refresh, self)
	self:Refresh()
end

function HemlockIconChoiceMixin:Refresh()
	local current = self.data.setting:GetValue() and 2 or 1
	for i, button in ipairs(self.buttons) do
		button.selected:SetShown(i == current)
		button.icon:SetDesaturated(i ~= current)
		button.icon:SetAlpha(i == current and 1 or 0.5)
	end
end

-- An icon choice needs two different icons to choose from
local function IsUseful(option)
	if not option:find("^alternative") then return true end
	local icons = iconChoices[option]
	return icons ~= nil and icons[1] ~= icons[2]
end

function Hemlock:RegisterSettings()
	local layout
	category, layout = Settings.RegisterVerticalLayoutCategory("Hemlock")
	local options = self.db.options

	for _, option in ipairs(order) do if IsUseful(option) then
		local default = ns.defaultOptions[option]
		local setting = Settings.RegisterProxySetting(category, Variable(option), Settings.VarType.Boolean,
			self:L("option_" .. option), default,
			function() return options[option] end,
			function(value)
				options[option] = value
				self:UpdatePanel()
			end)
		local tooltip = self:L("option_" .. option .. "_desc")
		if iconChoices[option] then
			layout:AddInitializer(Settings.CreateControlInitializer("HemlockIconChoiceTemplate", setting, iconChoices[option], tooltip))
		else
			Settings.CreateCheckbox(category, setting, tooltip)
		end
	end end

	-- Not in the search of the options: its search words would be stored by us instead of by the game, and
	-- reading them blocks the protected parts of the game's own options that are found together with it
	local searchable = false
	layout:AddInitializer(CreateSettingsButtonInitializer(self:L("option_reset_tooltip_title"), self:L("option_reset_button"),
		function() self:Reset() end, self:L("option_reset_tooltip_desc"), searchable))

	Settings.RegisterAddOnCategory(category)
end

-- For the popup: also refreshes the options page if it is open
function Hemlock:SetOption(option, value)
	self.db.options[option] = value
	Settings.NotifyUpdate(Variable(option))
	self:UpdatePanel()
end

function Hemlock:OpenSettings()
	Settings.OpenToCategory(category:GetID())
end
