if (select(2, UnitClass("player"))) ~= "ROGUE" then return end

-- The options page, made with the game's own settings controls.
local _, ns = ...
local category

local order = {
	"autoBuy",
	"buyConfirmation",
	"countOldRanks",
	"detailedMode",
	"chatMessages",
}

-- In copper: from 50 silver to 15 gold. Low level rogues don't have much
ns.autoBuyLimits = { min = 5000, max = 150000, step = 5000 }

local function Variable(option)
	return "HEMLOCK_" .. option
end

--[[*** Visible buttons row ***
	Everything that can be in the panel. What is hidden is grey, a click hides it or shows it again.
	The template is in Options.xml
]]--
HemlockVisibleButtonsMixin = {}

local ICON_SIZE, ICON_GAP = 28, 6
local visibleRow	-- while the options page shows it

function HemlockVisibleButtonsMixin:OnLoad()
	SettingsListElementMixin.OnLoad(self)
	self.buttons = {}
end

function HemlockVisibleButtonsMixin:Init(initializer)
	SettingsListElementMixin.Init(self, initializer)
	visibleRow = self
	self:Refresh()
	-- The version behind the title of the page, in grey. The game writes the title each time, just before the rows. As the
	-- name of the category it would also be in the list on the left
	local header = SettingsPanel:GetSettingsList().Header
	header.Title:SetText(
		"Hemlock |cff808080v" .. C_AddOns.GetAddOnMetadata("Hemlock", "Version") .. "|r")
	-- One wrong click there resets the whole interface. We have our own button, see RegisterSettings. Release brings it back.
	-- After a search the game shows it again just after the rows, so once more a moment later
	local function HideDefaults()
		if visibleRow then header.DefaultsButton:Hide() end
	end
	HideDefaults()
	C_Timer.After(0, HideDefaults)
end

function HemlockVisibleButtonsMixin:Release()
	SettingsListElementMixin.Release(self)
	if visibleRow ~= self then return end
	visibleRow = nil
	SettingsPanel:GetSettingsList().Header.DefaultsButton:Show()	-- all pages share it
end

local function ShowIconTooltip(button)
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip:SetText(button.item.name, 1, 1, 1)
	GameTooltip:AddLine(Hemlock:L(Hemlock:IsExcluded(button.item) and "clicktoshow" or "clicktohide"))
	GameTooltip:Show()
end

local function CreateIcon(row, index)
	local button = CreateFrame("Button", nil, row)
	button:SetSize(ICON_SIZE, ICON_SIZE)
	-- Lined up with the checkboxes of the other options
	button:SetPoint("LEFT", row, "CENTER", -78 + (index - 1) * (ICON_SIZE + ICON_GAP), 0)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetAllPoints()
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:SetScript("OnEnter", ShowIconTooltip)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	button:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Hemlock:SetExcluded(self.item, not Hemlock:IsExcluded(self.item))
	end)
	return button
end

function HemlockVisibleButtonsMixin:Refresh()
	local count = 0
	for _, item in ipairs(Hemlock.items) do
		if Hemlock:IsAvailable(item) then
			count = count + 1
			local button = self.buttons[count]
			if not button then
				button = CreateIcon(self, count)
				self.buttons[count] = button
			end
			button.item = item
			button.icon:SetTexture(Hemlock:GetIcon(item))
			local hidden = Hemlock:IsExcluded(item)
			button.icon:SetDesaturated(hidden)
			button.icon:SetAlpha(hidden and 0.5 or 1)
			button:Show()
			if GameTooltip:IsOwned(button) then ShowIconTooltip(button) end
		end
	end
	for i = count + 1, #self.buttons do self.buttons[i]:Hide() end
end

function Hemlock:UpdateVisibleButtons()
	if visibleRow then visibleRow:Refresh() end
end

-- The slider under automatic buying
function Hemlock:RegisterLimit()
	local options, limits = self.db.options, ns.autoBuyLimits
	local setting = Settings.RegisterProxySetting(category, Variable("autoBuyLimit"), Settings.VarType.Number,
		self:L("option_autoBuyLimit"), ns.defaultOptions.autoBuyLimit,
		function() return options.autoBuyLimit end,
		function(value) options.autoBuyLimit = math.floor(value + 0.5) end)
	local slider = Settings.CreateSliderOptions(limits.min, limits.max, limits.step)
	slider:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
		return C_CurrencyInfo.GetCoinTextureString(math.floor(value + 0.5))
	end)
	local row = Settings.CreateSlider(category, setting, slider, self:L("option_autoBuyLimit_desc"))
	-- Grey while automatic buying is off. Not with SetParentInitializer: the search of the options reads that, and then
	-- the game blocks it. AddEvaluateStateCVar works for any setting despite its name
	row:AddModifyPredicate(function() return options.autoBuy end)
	row:AddEvaluateStateCVar(Variable("autoBuy"))
	row:Indent()
end

function Hemlock:RegisterSettings()
	local layout
	category, layout = Settings.RegisterVerticalLayoutCategory("Hemlock")
	local options = self.db.options

	for _, option in ipairs(order) do
		local default = ns.defaultOptions[option]
		local setting = Settings.RegisterProxySetting(category, Variable(option), Settings.VarType.Boolean,
			self:L("option_" .. option), default,
			function() return options[option] end,
			function(value)
				options[option] = value
				self:UpdatePanel()
			end)
		Settings.CreateCheckbox(category, setting, self:L("option_" .. option .. "_desc"))
		if option == "autoBuy" then self:RegisterLimit() end
	end

	-- Made with CreateElementInitializer, a row has no search words, so it is not in the search of the options. What we
	-- store in a row ourselves (like search words) blocks the protected parts of the game's own options when the
	-- search reads it. The same goes for AddShownPredicate, the search runs it for every row
	layout:AddInitializer(Settings.CreateElementInitializer("HemlockVisibleButtonsTemplate",
		{ name = self:L("option_visible"), tooltip = self:L("option_visible_desc") }))

	-- Instead of the "Defaults" button of the game, which can also reset everything else and leaves our amounts alone
	layout:AddInitializer(CreateSettingsButtonInitializer(self:L("option_reset"), self:L("option_reset_button"),
		function() StaticPopup_Show("HEMLOCK_RESET") end, self:L("option_reset_desc"), false))	-- false: no search words

	Settings.RegisterAddOnCategory(category)
end

-- For the popups and the menu: also refreshes the options page if it is open
function Hemlock:SetOption(option, value)
	self.db.options[option] = value
	Settings.NotifyUpdate(Variable(option))
	self:UpdatePanel()
end

function Hemlock:OpenSettings()
	Settings.OpenToCategory(category:GetID())
end
