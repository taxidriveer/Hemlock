if (select(2, UnitClass("player"))) ~= "ROGUE" then return end

--[[
	The panel next to the vendor window. It is built from the game's own parts, so on Forever
	it gets the same metal border, item slots and progress bars as the Character and Skills windows.
]]--
local _, ns = ...
local Compat = ns.Compat

-- The panel grows with the longest name, some languages need more room
local MIN_WIDTH, MAX_WIDTH = 224, 300
local NAME_MARGIN = 81	-- everything on a row that is not the name: borders, icon, padding
local ROW_HEIGHT = 44
local ROW_GAP = 2
local BUTTON_HEIGHT = 22
local INSET_TOP, INSET_BOTTOM = 24, 30	-- right below the line of the title
local INSET_PADDING, INSET_PADDING_BOTTOM = 6, 4	-- looks the same, the metal is thicker at the top
local INSET_LEFT = 10	-- the metal is thicker on that side
local NOTE_MARGIN = 10	-- above and below the text that replaces the poisons
local ROW_RIGHT = 1	-- the room at the right. Left it is 4, but the gold ring around the icon takes 3 of it
local MENU_OFFSET = 11	-- from the right side of a row to just outside of the panel
local BUTTON_OFFSET = 10	-- the same place, from the button at the bottom
local COMPACT_OFFSET = 8	-- the same place, for both in the compact mode
local TITLE_OFFSET = 28	-- the same place, from the title
local MENU_TOOLTIP_OFFSET = 12	-- from a line of a menu to just outside of the menu
local GAP = 8	-- between the vendor window and the panel

-- Compact mode: a column of icons and the button, attached to the vendor window.
-- From left to right: some room, the icon (37), some room, the metal border. That one is thinner on Classic
local COMPACT_BORDER, COMPACT_PADDING = Compat.isModern and 6 or 2, 4
local ICON_SHIFT = Compat.isModern and 0 or 1	-- Classic: the border of an icon is wider at the left
-- The picture of the game's button has an empty rim: bigger by that at the sides and below, and closer to the last icon
local BUTTON_RIM, BUTTON_ROOM = 1, -1
local COMPACT_ROW_HEIGHT = 37	-- the icon
local COMPACT_TOP = Compat.isModern and 30 or 24	-- the metal lies just below the title bar of the vendor
local ICON_BUY = "coin-gold"	-- atlas
-- The part of the picture that has the hammer, without its frame and the grey shadow below the top
local HAMMER_LEFT, HAMMER_RIGHT, HAMMER_TOP, HAMMER_BOTTOM = 0.19, 0.81, 0.235, 0.855

-- The border around the compact mode is the game's own. Its pictures leave some room outside of the metal
local METAL_RIGHT = Compat.isModern and 2 or 1
local METAL_BOTTOM = Compat.isModern and 7 or 5
local METAL_CORNER = 26	-- Forever: how much of the corner picture we use, all of it is too large
local METAL_HIDDEN = 8	-- how far it goes on behind the vendor window

-- Width the game reserves for the Poisons window, and what it keeps free around the windows
local POISONS_WINDOW_WIDTH = Compat.isModern and 750 or 384
local SCREEN_MARGIN = 180

-- The slider of the right-click menu
local MAX_AMOUNT, AMOUNT_STEP = 100, 5

local panel
local rows = {}
local skin	-- the look of another addon, only for players who have one, see FindSkin
local compact = false	-- how the panel looks right now, see SetCompact

-- Masque can change the look of the icons. Only used when the player has it, see RegisterMasque
local masque

function Hemlock:RegisterMasque()
	local lib = LibStub and LibStub("Masque", true)
	if not lib then return end
	masque = lib:Group("Hemlock")
	masque:RegisterCallback(function() Hemlock:UpdatePanel() end, "Disabled")
end

--[[ The looks of other addons, each in a file of its own: ElvUI.lua, EllesmereUI.lua. To add one, make a file that adds
	a table to ns.skins. The panel doesn't know which one it has:
	IsActive()	is that addon there, and turned on for this? Asked once, at the first vendor: then they are all ready
	Panel(panel), Row(row), Slider(slider), Popup(popup)	change the look. Each of them can be left out
	row.stripe	made by Row, shown for every second row of the detailed layout
	row.box	the parts of a box around each row, filled by Row, only shown in the detailed layout
	compactTop	how much lower than the vendor the compact layout starts
	barRoom	room at the sides of Forever's stock bars, when theirs have none
	panel.Window, panel.Plate	backgrounds made by Panel, shown only in the detailed / only in the compact layout ]]
local function FindSkin()
	for _, candidate in ipairs(ns.skins) do
		if candidate.IsActive() then return candidate end
	end
end

-- They change often: if something is missing there, the player sees the error but Hemlock still works
local function ApplySkin(part, frame)
	if skin and skin[part] then xpcall(skin[part], geterrorhandler(), frame) end
end

function Hemlock:SkinPopup(popup)
	ApplySkin("Popup", popup)
end

--[[*** Stock bar ***]]--

-- The colors of the reputation bars. Red when there is none left, then orange, up to yellow when
-- only a few are missing. Green is for full
local function StockColor(percent, stocked)
	local red, orange, yellow, green = FACTION_BAR_COLORS[1], FACTION_BAR_COLORS[3], FACTION_BAR_COLORS[4], FACTION_BAR_COLORS[5]
	if stocked then return green.r, green.g, green.b end
	local from, to, position = red, orange, percent * 2
	if percent > 0.5 then from, to, position = orange, yellow, percent * 2 - 1 end
	return from.r + (to.r - from.r) * position, from.g + (to.g - from.g) * position, from.b + (to.b - from.b) * position
end

-- The colors of the bars are too dark for something small: as bright as they can be
local function BrightStockColor(percent, stocked)
	local r, g, b = StockColor(percent, stocked)
	local brightest = math.max(r, g, b)
	return r / brightest, g / brightest, b / brightest
end

-- The metal border of the bars in the Skills window of the Classic versions, in three pieces like in the game's tooltips.
-- A skin has its own
local function AddBarBorder(bar)
	local function AddPiece(left, right)
		local piece = bar:CreateTexture(nil, "OVERLAY")
		piece:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder")
		piece:SetTexCoord(left, right, 0.193548, 0.774193)
		piece:SetSize(8, 19)
		return piece
	end
	local left, right, middle = AddPiece(0.007843, 0.043137), AddPiece(0.043137, 0.007843), AddPiece(0.113726, 0.14902)
	left:SetPoint("LEFT", -3, 0)
	right:SetPoint("RIGHT", 3, 0)
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
end

local function CreateStockBar(parent)
	-- Forever's own bar, the one from the Skills and Reputation windows
	if ColoredProgressBarMixin then
		local bar = CreateFrame("Frame", nil, parent, "ColoredProgressBarTemplate")
		function bar:Update(text, percent, stocked)
			self.Fill:SetVertexColor(StockColor(percent, stocked))
			self:SetFillPercent(percent)
			self:SetText(text)
		end
		return bar
	end
	-- The Classic versions don't have it
	local holder = CreateFrame("Frame", nil, parent)
	local bar = CreateFrame("StatusBar", nil, holder)
	holder.statusBar = bar
	bar:SetPoint("LEFT", 6, 0)
	bar:SetPoint("RIGHT", -6, 0)
	bar:SetHeight(13)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetMinMaxValues(0, 1)
	local background = bar:CreateTexture(nil, "BACKGROUND")
	background:SetAllPoints()
	background:SetColorTexture(0, 0, 0, 0.6)
	if not skin then AddBarBorder(bar) end
	local label = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	label:SetDrawLayer("OVERLAY", 7)	-- above the border
	label:SetPoint("CENTER")
	function holder:Update(text, percent, stocked)
		bar:SetStatusBarColor(StockColor(percent, stocked))
		bar:SetValue(percent)
		label:SetText(text)
	end
	return holder
end

--[[*** Rows ***]]--

-- The way from the side of a frame to just outside of the panel. offset: the one of the detailed mode
local function OutsideOffset(offset)
	return compact and COMPACT_OFFSET or offset
end

-- Next to the panel and going down from the top of the frame, where the right-click menu opens too
-- offset: from the right side of the frame, so that all tooltips line up
local function PlaceTooltip(frame, offset)
	GameTooltip:SetOwner(frame, "ANCHOR_NONE")
	GameTooltip:ClearAllPoints()
	GameTooltip:SetPoint("TOPLEFT", frame, "TOPRIGHT", offset, 0)
end

-- Returns false when there should be no tooltip, because a menu or a tip of the tutorial is in that place
local function AnchorTooltip(frame, offset)
	if ns.Tutorial.IsShowing() or Menu.GetManager():IsAnyMenuOpen() then return false end
	PlaceTooltip(frame, offset)
	return true
end

-- A line of a tooltip about a click. White: "Left-click:" and the number
local function GetClickLine(key, count)
	local text = Hemlock:L(key, count)
	-- The game picks the plural by the number right in front of it. With a color code in between we do it ourselves
	text = text:gsub("|4(.-):(.-);", count == 1 and "%1" or "%2"):gsub("%d+", "|cffffffff%0|r")
	local _, colon = text:find(":", 1, true)
	if not colon then _, colon = text:find("：", 1, true) end	-- the Chinese one
	if colon then text = "|cffffffff" .. text:sub(1, colon) .. "|r" .. text:sub(colon + 1) end
	return text
end

-- Are all the reagents of this poison in the bags? Between two poisons of a batch it stays that way, see GetButtonStep
local lastReady
local function IsReady(item)
	if Hemlock:GetNextStep(item) ~= "craft" and not (lastReady == item and ns.Crafting.IsBusy()) then return false end
	lastReady = item
	return true
end

-- What a left-click on this poison does: it chooses an amount, crafts, buys, or says why it does nothing.
-- Hemlock Broker, another addon, shows the same line: don't rename it
function Hemlock:GetClickText(item)
	local wanted = self:GetRequirement(item)
	local missing = wanted - self:GetInventory(item)
	if wanted == 0 then return GetClickLine("clicktochoose") end
	if missing <= 0 then return GetClickLine("clicktobuy_stocked") end
	if not item.isPoison then return GetClickLine("clicktobuy_reagent", missing) end
	return GetClickLine(IsReady(item) and "clicktocraft" or "clicktobuy", missing)
end

local function ShowTooltip(row)
	local item = row.item
	if not AnchorTooltip(row, OutsideOffset(MENU_OFFSET)) then return end
	GameTooltip:SetText(Hemlock:GetLabel(item), 1, 1, 1)
	local better = Hemlock:GetBetterLabel(item)
	if better then GameTooltip:AddLine(Hemlock:L("better_rank", better), nil, nil, nil, true) end
	-- Always a line for both buttons of the mouse
	GameTooltip:AddLine(Hemlock:GetClickText(item), nil, nil, nil, true)
	GameTooltip:AddLine(GetClickLine("clicktoset"), nil, nil, nil, true)
	GameTooltip:Show()
end

-- The menus reuse their frames, so a slider keeps track of the setting it belongs to right now:
-- min, max, step, value, text(value) for the label, changed(value)
local function InitSlider(frame, setting)
	local slider = frame.Slider
	if not slider.hooked then
		slider.hooked = true
		ApplySkin("Slider", slider)
		slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
			local current = slider.setting
			if not current then return end
			value = math.floor(value + 0.5)
			slider.Label:SetText(current.text(value))
			if value ~= current.value then
				current.value = value
				current.changed(value)
			end
		end, slider)
	end
	slider.setting = nil	-- moving it to the current value is not a change
	slider:Init(setting.value, setting.min, setting.max, (setting.max - setting.min) / setting.step)
	slider.Label:SetText(setting.text(setting.value))
	slider.setting = setting
	slider:SetEnabled(not setting.disabled)
	slider.Label:SetAlpha(setting.disabled and 0.5 or 1)
end

local function InitAmountSlider(frame, item)
	InitSlider(frame, {
		min = 0, max = MAX_AMOUNT, step = AMOUNT_STEP,
		value = Hemlock:GetRequirement(item),
		text = function(amount) return Hemlock:L("menu_amount") .. "|cffffd200  " .. amount .. "|r" end,
		changed = function(amount) Hemlock:SetRequirement(item, amount) end,
	})
end

-- The tooltip of a line of a menu, for its SetTooltip
local function MenuTooltip(title, text)
	return function(tooltip)
		PlaceTooltip(tooltip:GetOwner(), MENU_TOOLTIP_OFFSET)	-- the game puts it above the line
		tooltip:SetText(title, 1, 1, 1)
		tooltip:AddLine(text, nil, nil, nil, true)
	end
end

-- Automatic buying asks above this
local function InitLimitSlider(frame)
	local options = Hemlock.db.options
	InitSlider(frame, {
		min = ns.autoBuyLimits.min, max = ns.autoBuyLimits.max, step = ns.autoBuyLimits.step,
		value = options.autoBuyLimit,
		text = function(limit)
			return Hemlock:L("autobuy_limit") .. "|cffffd200  " .. C_CurrencyInfo.GetCoinTextureString(limit) .. "|r"
		end,
		changed = function(limit) Hemlock:SetOption("autoBuyLimit", limit) end,
		disabled = not options.autoBuy,
	})
end

-- The menus of the Classic versions only show the check, and nothing at all while it is off.
-- Same size as the check, so that the row doesn't grow
local function AddCheckboxSquare(frame)
	local check = frame.leftTexture1
	if not check then return end
	local square = frame:AttachTexture()
	square:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
	square:SetAllPoints(check)
	local layer, level = check:GetDrawLayer()
	square:SetDrawLayer(layer, level - 1)
end

-- A menu opens at the mouse, over the bars. Put it next to the panel instead, level with what was clicked
local function PlaceMenu(menu, frame, offset)
	if not menu then return end
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", frame, "TOPRIGHT", OutsideOffset(offset), 0)
end

local function OpenMenu(row)
	local item = row.item
	GameTooltip:Hide()
	local menu = MenuUtil.CreateContextMenu(row, function(_, root)
		root:CreateTitle(item.name)

		root:CreateTemplate("HemlockSliderTemplate"):AddInitializer(function(frame)
			InitAmountSlider(frame, item)
		end)

		if item.isPoison and #item.ranks > 1 then
			local ranks = root:CreateButton(Hemlock:L("menu_rank"))
			local function IsPicked(rank) return (Hemlock:GetRank(item) or 0) == rank end
			local function Pick(rank) Hemlock:SetRank(item, rank > 0 and rank or nil) end
			-- The menu stays open: the slider shows the amount of the new rank
			local function AddRank(text, rank)
				ranks:CreateRadio(text, IsPicked, Pick, rank):SetResponse(MenuResponse.Refresh)
			end
			AddRank(Hemlock:L("menu_rank_best"), 0)
			for _, choice in ipairs(Hemlock:GetRankChoices(item)) do
				AddRank(choice.text, choice.rank)
			end
		end

		root:CreateDivider()
		root:CreateButton(Hemlock:L("dont_include"), function() Hemlock:AskHide(item) end)
	end)
	PlaceMenu(menu, row, MENU_OFFSET)
	if menu then ns.Tutorial.MenuOpened(menu) end
end

-- The menu of the button at the bottom
local function OpenButtonMenu(button)
	GameTooltip:Hide()
	local menu = MenuUtil.CreateContextMenu(button, function(_, root)
		root:CreateTitle("Hemlock")
		local options = Hemlock.db.options
		local checkbox = root:CreateCheckbox(Hemlock:L("autobuy"),
			function() return options.autoBuy end,
			function() Hemlock:SetOption("autoBuy", not options.autoBuy) end)
		if not Compat.isModern then checkbox:AddInitializer(AddCheckboxSquare) end
		checkbox:SetTooltip(MenuTooltip(Hemlock:L("autobuy"), Hemlock:L("option_autoBuy_desc")))
		local limit = root:CreateTemplate("HemlockSliderTemplate")
		limit:AddInitializer(InitLimitSlider)
		limit:SetTooltip(MenuTooltip(Hemlock:L("autobuy_limit"), Hemlock:L("option_autoBuyLimit_desc")))
	end)
	PlaceMenu(menu, button, BUTTON_OFFSET)
	if menu then ns.Tutorial.MenuOpened(menu, true) end
end

local function LayoutRow(row, index)
	local height = compact and COMPACT_ROW_HEIGHT or ROW_HEIGHT
	local y = -((compact and COMPACT_PADDING or INSET_PADDING) + (index - 1) * (height + ROW_GAP))
	row:SetHeight(height)
	local compactLeft = COMPACT_PADDING - 4	-- the icon is 4 further
	row:SetPoint("TOPLEFT", compact and compactLeft + ICON_SHIFT or 4, y)
	row:SetPoint("TOPRIGHT", compact and -(COMPACT_BORDER + compactLeft) or -ROW_RIGHT, y)
	row.name:SetShown(not compact)
	row.bar:SetShown(not compact)
	row.count:SetShown(compact)
	-- The compact mode lights up the icon instead of the whole row
	row.hover:SetAlpha(compact and 0 or 1)
	row.slot:UnlockHighlight()
	if row.stripe then row.stripe:SetShown(not compact and index % 2 == 0) end
	for _, part in ipairs(row.box) do part:SetShown(not compact) end
end

-- The box next to the icon, like the one behind the names of the vendor's items. That picture is made for a shorter box:
-- its two ends keep their width, only the middle gets longer
local BOX_LEFT, BOX_END = 46, 12
local BOX_COORDS = { 0, BOX_END / 128, 101 / 128, 113 / 128 }	-- the ends of its parts. The rest of the picture is empty
local BOX_BOTTOM = 51 / 78

local function AddBox(row, layer, brightness, blendMode)
	local box = {}
	for i = 1, 3 do
		local part = row:CreateTexture(nil, layer)
		part:SetTexture("Interface\\MerchantFrame\\UI-Merchant-LabelSlots")
		part:SetTexCoord(BOX_COORDS[i], BOX_COORDS[i + 1], 0, BOX_BOTTOM)
		part:SetVertexColor(brightness, brightness, brightness)
		part:SetBlendMode(blendMode)
		box[i] = part
		tinsert(row.box, part)
	end
	box[1]:SetPoint("TOPLEFT", BOX_LEFT, 0)
	box[1]:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", BOX_LEFT + BOX_END, 0)
	box[2]:SetPoint("TOPLEFT", BOX_LEFT + BOX_END, 0)
	box[2]:SetPoint("BOTTOMRIGHT", -BOX_END, 0)
	box[3]:SetPoint("TOPLEFT", row, "TOPRIGHT", -BOX_END, 0)
	box[3]:SetPoint("BOTTOMRIGHT")
end

-- A small dot in the corner of the icon: the player chose a lower rank, the tooltip says what the best one is.
-- The orange of the amounts, with a black edge that gets softer outside, like the outline of the numbers.
-- Only whole pixels, or they are not centered. In its own frame, so that it lies above the border of the icon,
-- also the one of a skin
local function CreateDot(slot)
	local dot = CreateFrame("Frame", nil, slot)
	dot:SetSize(12, 12)
	dot:SetPoint("TOPLEFT", 3, -3)	-- inside the border of the icon, where the game marks better items in the bags
	local function AddCircle(layer, inset, alpha, r, g, b)
		local circle, mask = dot:CreateTexture(nil, layer), dot:CreateMaskTexture()
		circle:SetPoint("TOPLEFT", inset, -inset)
		circle:SetPoint("BOTTOMRIGHT", -inset, inset)
		circle:SetTexture("Interface\\Buttons\\WHITE8X8")
		circle:SetVertexColor(r, g, b, alpha)
		mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(circle)
		circle:AddMaskTexture(mask)
	end
	AddCircle("BACKGROUND", 0, 0.5, 0, 0, 0)
	AddCircle("BORDER", 1, 1, 0, 0, 0)
	AddCircle("ARTWORK", 2, 1, BrightStockColor(0.5))
	return dot
end

local function CreateRow(parent)
	local row = CreateFrame("Button", nil, parent)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	-- Barely visible white, like the rows of the Skills and Reputation windows
	hover:SetColorTexture(1, 1, 1, 0.1)
	row.hover = hover

	-- Same slot and button as the vendor's own items. The row handles the mouse
	local slot = CreateFrame("ItemButton", nil, row)
	slot:SetPoint("LEFT", 4, 0)
	slot:EnableMouse(false)
	local slotArt = row:CreateTexture(nil, "BACKGROUND")
	slotArt:SetTexture("Interface\\Buttons\\UI-EmptySlot")
	slotArt:SetSize(64, 64)
	slotArt:SetPoint("CENTER", slot, "CENTER", 0, 0)
	row.slot, row.slotArt = slot, slotArt
	if masque then masque:AddButton(slot, nil, "Item") end

	local name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	name:SetPoint("TOPLEFT", 51, -4)
	name:SetPoint("TOPRIGHT", -6, -4)
	name:SetHeight(14)
	name:SetJustifyH("LEFT")
	name:SetWordWrap(false)
	row.name = name

	local bar = CreateStockBar(row)
	bar:SetHeight(29)
	-- The game's bar on Forever has some room inside
	local room = skin and not bar.statusBar and skin.barRoom or 0
	bar:SetPoint("LEFT", slot, "RIGHT", 4 + room, -8)
	bar:SetPoint("RIGHT", -2 - room, -8)
	row.bar = bar

	-- Compact mode: the amounts are on the icon, in the font of the item counts
	local count = slot:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	count:SetDrawLayer("OVERLAY", 7)
	count:SetPoint("BOTTOMRIGHT", -1, 2)
	row.count = count
	row.box = {}
	if not skin then
		AddBox(row, "BACKGROUND", 0.5, "BLEND")	-- as dark as the vendor's
		-- Only the box lights up, with its own picture: so the light has the same round corners
		AddBox(row, "HIGHLIGHT", 0.75, "ADD")
		hover:Hide()
	end
	ApplySkin("Row", row)
	row.dot = CreateDot(slot)

	row:SetScript("OnEnter", function(self)
		if compact then self.slot:LockHighlight() end
		ShowTooltip(self)
	end)
	row:SetScript("OnLeave", function(self)
		self.slot:UnlockHighlight()
		GameTooltip:Hide()
	end)
	row:SetScript("OnMouseDown", function(self, button)
		if not self:IsEnabled() then return end
		self.slot:SetPoint("LEFT", 5, -1)
		-- Any click will do to read the recipes again after a trainer
		if HemlockDBPC.recipesOld or button == "LeftButton" and self.item.isPoison then Hemlock:PrepareWindow() end
	end)
	row:SetScript("OnMouseUp", function(self) self.slot:SetPoint("LEFT", 4, 0) end)
	row:SetScript("OnClick", function(self, button)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		-- No amount chosen yet: there is nothing to buy, so let the player choose one
		if button == "RightButton" or Hemlock:GetRequirement(self.item) == 0 then
			OpenMenu(self)
		else
			Hemlock:Restock(self.item, true)
		end
	end)
	return row
end

local function UpdateCount(count, text, percent, stocked)
	count:SetTextColor(BrightStockColor(percent, stocked))
	count:SetTextScale(1)
	count:SetText(text)
	-- "100/100" is wider than the icon
	local room = skin and 33 or 39
	local width = count:GetUnboundedStringWidth()
	if width > room then count:SetTextScale(room / width) end
end

local function UpdateRow(row, item)
	row.item = item
	SetItemButtonTexture(row.slot, Hemlock:GetIcon(item))
	SetItemButtonQuality(row.slot, Compat.ItemQuality(item.id), item.id)
	row.name:SetText(Hemlock:GetLabel(item))
	row.dot:SetShown(Hemlock:GetBetterLabel(item) ~= nil)

	local wanted, have = Hemlock:GetRequirement(item), Hemlock:GetInventory(item)
	-- Nothing asked for counts as stocked: full bar
	local stocked = have >= wanted
	local percent = stocked and 1 or have / wanted
	if compact then
		UpdateCount(row.count, have .. "/" .. wanted, percent, stocked)
	else
		row.bar:Update(have .. " / " .. wanted, percent, stocked)
	end

	local buying = Hemlock:IsBuying()
	row:SetEnabled(not buying)
	SetItemButtonDesaturated(row.slot, buying)
	-- The skin comes with its own slot, and the compact mode has no room for it
	row.slotArt:SetShown(not compact and not skin and (not masque or masque.db.Disabled))
	-- The number that is missing changes while the mouse is still on the row
	if GameTooltip:IsOwned(row) then ShowTooltip(row) end
end

--[[*** Panel ***]]--

-- The game puts the Poisons window right next to the vendor. Ask for the panel's width to be left
-- free, but only when everything fits: otherwise the game would close the vendor to make room.
local function ReserveSpace(shown)
	local extra = 0
	if shown then
		extra = GAP + panel:GetWidth()
		local needed = MerchantFrame:GetWidth() + extra + POISONS_WINDOW_WIDTH
		if needed > UIParent:GetWidth() - SCREEN_MARGIN then extra = 0 end
	end
	SetUIPanelAttribute(MerchantFrame, "extraWidth", extra)
end

-- Shows a part of one of the game's pictures. left, right, top, bottom: from 0 to 1
local function SetAtlasPart(texture, info, left, right, top, bottom)
	local width, height = info.rightTexCoord - info.leftTexCoord, info.bottomTexCoord - info.topTexCoord
	texture:SetTexture(info.file or info.filename)
	texture:SetTexCoord(info.leftTexCoord + left * width, info.leftTexCoord + right * width,
		info.topTexCoord + top * height, info.topTexCoord + bottom * height)
end

-- Classic has templates for the pieces of a border. They fill the whole frame until their points are cleared
local function CreatePiece(frame, template)
	local piece = frame:CreateTexture(nil, "BORDER", template)
	piece:ClearAllPoints()
	return piece
end

-- The pieces of the border: upper and lower corner, upper and lower edge, right edge.
-- The game has no plain upper ones, they are the lower ones upside down
local function CreateMetal(art)
	if not Compat.isModern then
		local function Piece(template) return CreatePiece(art, template) end
		local topEdge = Piece("_UI-Frame-Bot")
		local left, top, _, bottom, right = topEdge:GetTexCoord()
		topEdge:SetTexCoord(left, right, bottom, top)
		return Piece("UI-Frame-TopCornerRightSimple"), Piece("UI-Frame-BotCornerRight"),
			topEdge, Piece("_UI-Frame-Bot"), Piece("!UI-Frame-RightTile")
	end
	local function Edge(atlas, flipped)
		local edge = art:CreateTexture(nil, "BORDER")
		edge:SetTexCoord(0, 1, flipped and 1 or 0, flipped and 0 or 1)	-- before the atlas, like the game does
		local info = C_Texture.GetAtlasInfo(atlas)
		edge:SetHorizTile(info.tilesHorizontally)
		edge:SetVertTile(info.tilesVertically)
		edge:SetAtlas(atlas, true)
		return edge
	end
	local function Corner(flipped)
		local corner = art:CreateTexture(nil, "BORDER")
		local info = C_Texture.GetAtlasInfo("UI-Frame-Metal-CornerBottomRight")
		local width, height = math.min(METAL_CORNER, info.width), math.min(METAL_CORNER, info.height)
		local top, bottom = 1 - height / info.height, 1
		if flipped then top, bottom = bottom, top end
		SetAtlasPart(corner, info, 1 - width / info.width, 1, top, bottom)
		corner:SetSize(width, height)
		return corner
	end
	return Corner(true), Corner(false),
		Edge("_UI-Frame-Metal-EdgeBottom", true), Edge("_UI-Frame-Metal-EdgeBottom"), Edge("!UI-Frame-Metal-EdgeRight")
end

-- The block around the compact mode, like the game's own side tabs. The metal lies just above and below the
-- panel. It is behind the vendor window, so that it seems to come out of it
local function CreateArt()
	local art = CreateFrame("Frame", nil, panel)
	local topCorner, bottomCorner, topEdge, bottomEdge, rightEdge = CreateMetal(art)
	for _, piece in ipairs({ topCorner, bottomCorner, topEdge, bottomEdge, rightEdge }) do
		-- As sharp as the border of the vendor
		piece:SetTexelSnappingBias(0)
		piece:SetSnapToPixelGrid(false)
	end
	local outside = COMPACT_BORDER + METAL_BOTTOM
	topCorner:SetPoint("TOPRIGHT", panel, METAL_RIGHT, outside)
	bottomCorner:SetPoint("BOTTOMRIGHT", panel, METAL_RIGHT, -outside)
	topEdge:SetPoint("TOPLEFT", panel, -METAL_HIDDEN, outside)
	topEdge:SetPoint("TOPRIGHT", topCorner, "TOPLEFT")
	bottomEdge:SetPoint("BOTTOMLEFT", panel, -METAL_HIDDEN, -outside)
	bottomEdge:SetPoint("BOTTOMRIGHT", bottomCorner, "BOTTOMLEFT")
	local shift = Compat.isModern and 0 or 1	-- the game does this too on Classic
	rightEdge:SetPoint("TOPRIGHT", topCorner, "BOTTOMRIGHT", shift, 0)
	rightEdge:SetPoint("BOTTOMRIGHT", bottomCorner, "TOPRIGHT", shift, 0)
	-- Up to the middle of the metal
	local stone = art:CreateTexture(nil, "BACKGROUND", nil, -8)
	stone:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
	stone:SetHorizTile(true)
	stone:SetVertTile(true)
	stone:SetPoint("TOPLEFT", panel, -METAL_HIDDEN, COMPACT_BORDER / 2)
	stone:SetPoint("BOTTOMRIGHT", panel, -COMPACT_BORDER / 2, -COMPACT_BORDER / 2)
	-- Inside the metal: dark with a fine edge, like behind the rows of the detailed layout
	local inset = CreateFrame("Frame", nil, art, "InsetFrameTemplate")
	inset:SetPoint("TOPLEFT", panel)
	inset:SetPoint("BOTTOMRIGHT", panel, -COMPACT_BORDER, 0)

	function art:Update(height)
		self:SetFrameStrata(MerchantFrame:GetFrameStrata())
		self:SetFrameLevel(math.max(0, MerchantFrame:GetFrameLevel() - 1))
		-- Higher when there are many poisons, so that the bottom still has the vendor next to it
		local room = MerchantFrame:GetHeight() - height - COMPACT_BORDER * 2
		local y = math.max(COMPACT_BORDER, math.min(COMPACT_TOP, room))
		panel:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 0, -y)
	end
	return art
end

-- The game's symbol for crafting orders. Its background is black: adding it to the red of the button
-- leaves only the hammer
local function CreateHammer(button)
	local hammer = button:CreateTexture(nil, "OVERLAY")
	hammer:SetSize(16, 16)
	hammer:SetPoint("CENTER")
	local info = C_Texture.GetAtlasInfo("UI-CraftingOrderIcon-Up")
	if info then
		SetAtlasPart(hammer, info, HAMMER_LEFT, HAMMER_RIGHT, HAMMER_TOP, HAMMER_BOTTOM)
		hammer:SetPoint("CENTER", 0, -1)	-- the hammer is a bit above the middle of that part
		hammer:SetBlendMode("ADD")
	else
		hammer:SetAtlas("worldquest-icon-blacksmithing")	-- no crafting orders on Classic
	end
	return hammer
end

-- Same panel, two looks: the compact one has its own border and background
local function SetCompact(enabled)
	compact = enabled
	for _, part in ipairs({ "NineSlice", "Bg", "TopTileStreaks", "TitleContainer" }) do
		if panel[part] then panel[part]:SetShown(not compact) end
	end
	local inset, restock = panel.Inset, panel.Restock
	for _, part in ipairs({ "NineSlice", "Bg" }) do
		if inset[part] then inset[part]:SetShown(not compact) end
	end
	if panel.Art then panel.Art:SetShown(compact) end
	if panel.Window then panel.Window:SetShown(not compact) end
	if panel.Plate then panel.Plate:SetShown(compact) end
	inset:ClearAllPoints()
	restock:ClearAllPoints()
	if compact then
		inset:SetAllPoints()
		local room = COMPACT_PADDING - BUTTON_RIM
		restock:SetPoint("BOTTOMLEFT", room, room)
		restock:SetPoint("BOTTOMRIGHT", -(COMPACT_BORDER + room), room)
		-- A skin: the two borders on top of each other. Otherwise it depends on the metal, see CreateArt
		if skin then panel:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", -1, -(skin.compactTop or 0)) end
	else
		panel:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", GAP, 0)
		inset:SetPoint("TOPLEFT", INSET_LEFT, -INSET_TOP)
		inset:SetPoint("BOTTOMRIGHT", -6, INSET_BOTTOM)
		restock:SetPoint("BOTTOMLEFT", INSET_LEFT, 6)
		restock:SetPoint("BOTTOMRIGHT", -6, 6)
	end
	for index, row in ipairs(rows) do LayoutRow(row, index) end
end

-- Classic: the title bar of the game has an empty socket for a close button, which the panel doesn't have.
-- Replaced with a plain corner, and the bar goes on up to it
local function CloseTitleBar()
	local metal = panel.NineSlice
	local socket = metal and metal.TopRightCorner
	if Compat.isModern or not socket then return end
	socket:Hide()
	local function Piece(template) return CreatePiece(metal, template) end
	local corner = Piece("UI-Frame-TopCornerRightSimple")	-- 11 x 11
	corner:SetPoint("TOPRIGHT", socket, -1, 4)	-- in line with the metal of the bar and of the right side
	local bar = Piece("_UI-Frame-TitleTile")	-- 28 high
	bar:SetPoint("TOPLEFT", socket)
	bar:SetPoint("TOPRIGHT", corner, "TOPLEFT", 0, -4)
	-- Below the corner there is only the lower line of the bar
	local line = Piece("_UI-Frame-TitleTile")
	local left, top, _, bottom, right = line:GetTexCoord()
	line:SetTexCoord(left, right, bottom - (bottom - top) * 10 / 28, bottom)
	line:SetHeight(10)
	line:SetTexelSnappingBias(0)	-- or it gets thinner than the bar
	line:SetSnapToPixelGrid(false)
	line:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT")
	line:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 8, 0)
	local side = Piece("!UI-Frame-RightTile")
	side:SetPoint("TOPRIGHT", corner, "BOTTOMRIGHT", 1, 0)
	side:SetPoint("BOTTOMRIGHT", socket)
	local background = panel.TitleContainer.TitleBg
	if background then background:SetPoint("TOPRIGHT", 20, -3) end
end

local function CreatePanel()
	skin = FindSkin()
	if skin then
		-- Its borders are thin lines, and it has its own look for the icons
		COMPACT_BORDER, INSET_LEFT, BUTTON_RIM, BUTTON_ROOM = 0, 6, 0, 2
		ROW_RIGHT, MENU_OFFSET, ICON_SHIFT = 4, 14, 0	-- no ring
		INSET_TOP, INSET_PADDING_BOTTOM = 26, INSET_PADDING
		masque = nil
	end
	panel = CreateFrame("Frame", "HemlockFrame", MerchantFrame, "DefaultPanelTemplate")
	panel:SetWidth(MIN_WIDTH)
	-- Next to thin lines one pixel more on one side can be seen
	if skin then COMPACT_PADDING = PixelUtil.GetNearestPixelSize(COMPACT_PADDING, panel:GetEffectiveScale()) end
	-- Stay clickable when the Poisons window ends up underneath
	panel:SetFrameStrata("HIGH")
	panel:EnableMouse(true)
	panel.TitleContainer.TitleText:SetText("Hemlock")
	if not skin then CloseTitleBar() end

	-- Right-click on the title: options
	local title = CreateFrame("Button", nil, panel.TitleContainer)
	title:SetAllPoints()
	title:RegisterForClicks("RightButtonUp")
	title:SetScript("OnEnter", function()
		if not AnchorTooltip(title, TITLE_OFFSET) then return end
		GameTooltip:SetText("Hemlock", 1, 1, 1)
		GameTooltip:AddLine(GetClickLine("title_options"), nil, nil, nil, true)
		GameTooltip:Show()
	end)
	title:SetScript("OnLeave", function() GameTooltip:Hide() end)
	title:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		GameTooltip:Hide()
		Hemlock:OpenSettings()
	end)
	panel.Title = title

	local inset = CreateFrame("Frame", nil, panel, "InsetFrameTemplate")
	panel.Inset = inset

	-- Why there are no poisons to show
	local note = inset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	note:SetWidth(MIN_WIDTH - 40)
	note:SetSpacing(2)
	panel.Note = note

	local restock = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	restock:SetHeight(BUTTON_HEIGHT)
	restock:SetText(Hemlock:L("restock_all"))
	-- Compact mode: a picture instead of the text
	restock.coin = restock:CreateTexture(nil, "OVERLAY")
	restock.coin:SetAtlas(ICON_BUY)
	restock.coin:SetSize(16, 16)
	restock.coin:SetPoint("CENTER")
	restock.hammer = CreateHammer(restock)
	-- A text that is too long ends with "...", the tooltip has all of it
	local label = restock:GetFontString()
	label:ClearAllPoints()
	label:SetPoint("LEFT", 8, 0)
	label:SetPoint("RIGHT", -8, 0)
	label:SetWordWrap(false)
	restock:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if panel.allHidden then
			Hemlock:ShowAll()
		else
			Hemlock:Restock(nil, true)
		end
	end)
	restock:HookScript("OnMouseDown", function(self, button)
		if HemlockDBPC.recipesOld or self:IsEnabled() and button ~= "RightButton" then Hemlock:PrepareWindow() end
	end)
	-- Not a click: those don't work while everything is stocked and the button is grey. The tooltip neither
	restock:HookScript("OnMouseUp", function(self, button)
		if button == "RightButton" and self:IsMouseOver() then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			OpenButtonMenu(self)
		end
	end)
	restock:SetMotionScriptsWhileDisabled(true)
	function restock:ShowTooltip()
		if not AnchorTooltip(self, OutsideOffset(BUTTON_OFFSET)) then return end
		GameTooltip:SetText(self.title, 1, 1, 1)
		local text = Hemlock:L("restock_all_desc")
		if panel.allHidden then
			text = Hemlock:L("show_all_desc")
		elseif self.nextPoison then
			text = Hemlock:L("craft_all_desc", self.nextPoison)
		end
		GameTooltip:AddLine(text, nil, nil, nil, true)
		GameTooltip:AddLine(" ")
		local status = Hemlock.db.options.autoBuy and Hemlock:L("autobuy_on") or Hemlock:L("autobuy_off")
		GameTooltip:AddLine(Hemlock:L("autobuy_status", status), nil, nil, nil, true)
		GameTooltip:Show()
	end
	restock:SetScript("OnEnter", restock.ShowTooltip)
	restock:SetScript("OnLeave", function() GameTooltip:Hide() end)
	panel.Restock = restock

	if not skin then panel.Art = CreateArt() end
	ApplySkin("Panel", panel)
	SetCompact(false)
	panel:SetScript("OnShow", function() ReserveSpace(true) end)
	panel:SetScript("OnHide", function() ReserveSpace(false) end)
	panel:Hide()
end

function Hemlock:ShowPanel()
	if not panel then CreatePanel() end
	panel:Show()
	self:UpdatePanel()
end

function Hemlock:HidePanel()
	if panel then panel:Hide() end
end

-- What the button at the bottom does next. While a batch runs a click does nothing, so it keeps showing the step it had:
-- after each cast the reagents are gone before the poison arrives, and it would offer to buy them again for a moment
local function GetButtonStep()
	local step, data = Hemlock:GetNextStep()
	if step and step ~= "craft" and panel.step and ns.Crafting.IsBusy() then
		-- Nothing tells us when the poison doesn't come after all
		if not panel.checkAgain then
			panel.checkAgain = true
			C_Timer.After(1, function()
				panel.checkAgain = nil
				Hemlock:UpdatePanel()
			end)
		end
		return panel.step, panel.stepData
	end
	panel.step, panel.stepData = step, data
	return step, data
end

function Hemlock:UpdatePanel()
	self:UpdateVisibleButtons()	-- the options can be open too
	if not panel or not panel:IsShown() then return end
	local listed = {}
	for _, item in ipairs(self.items) do
		if self:IsListed(item) then tinsert(listed, item) end
	end
	local shown = #listed
	-- Nothing left to click: the button shows it all again
	local economy = Compat.HasReagentEconomy()
	panel.allHidden = shown == 0 and self:IsAnythingExcluded() and self:CanMakePoisons() and not economy
	local note = not self:CanMakePoisons() and "note_no_poisons" or economy and "note_no_reagents" or panel.allHidden and "note_all_hidden"

	if shown > 0 and not note then self:AskLayout() end
	-- There is no room for a message in the compact mode
	local wantsCompact = not self.db.options.detailedMode and not note and shown > 0
	if wantsCompact ~= compact then SetCompact(wantsCompact) end

	local width = compact and COMPACT_ROW_HEIGHT + 2 * COMPACT_PADDING + COMPACT_BORDER or MIN_WIDTH
	for index, item in ipairs(listed) do
		local row = rows[index]
		if not row then
			row = CreateRow(panel.Inset)
			LayoutRow(row, index)
			rows[index] = row
		end
		UpdateRow(row, item)
		row:Show()
		if not compact then
			width = math.max(width, math.ceil(row.name:GetUnboundedStringWidth()) + NAME_MARGIN)
		end
	end
	for i = shown + 1, #rows do rows[i]:Hide() end

	local restock = panel.Restock
	local step, data = GetButtonStep()
	if panel.allHidden then
		restock.title = self:L("show_all")
	elseif step == "buy" then
		restock.title = self:L("buy_all")
	elseif step == "craft" then
		restock.title = self:L("craft_all")
	else
		restock.title = self:L("restock_all")
	end
	restock:SetText(compact and "" or restock.title)
	restock.nextPoison = step == "craft" and data.item.name or nil
	-- The next poison changes while the mouse is still on the button
	if GameTooltip:IsOwned(restock) then restock:ShowTooltip() end
	local enabled = panel.allHidden or self:IsAnythingShort() and not self:IsBuying()
	restock:SetEnabled(enabled)
	restock.coin:SetShown(compact and step ~= "craft")
	restock.coin:SetDesaturated(not enabled)
	restock.hammer:SetShown(compact and step == "craft")
	restock.hammer:SetDesaturated(not enabled)

	width = math.min(width, MAX_WIDTH)
	if width ~= math.floor(panel:GetWidth() + 0.5) then
		panel:SetWidth(width)
		ReserveSpace(true)
	end

	local first = not note and listed[1] and listed[1].isPoison and rows[1] or nil
	ns.Tutorial.Update(panel, first, OutsideOffset(MENU_OFFSET), restock, OutsideOffset(BUTTON_OFFSET))

	if compact then
		local height = shown * (COMPACT_ROW_HEIGHT + ROW_GAP) + BUTTON_ROOM + BUTTON_HEIGHT + 2 * COMPACT_PADDING
		panel:SetHeight(height)
		if panel.Art then panel.Art:Update(height) end
		panel.Note:Hide()
		return
	end
	local content = shown * (ROW_HEIGHT + ROW_GAP) - ROW_GAP
	panel.Note:SetShown(note and true or false)
	if note then
		panel.Note:SetText(self:L(note, note == "note_no_reagents" and Compat.ReagentEconomyName() or nil))
		panel.Note:SetPoint("TOP", 0, -(INSET_PADDING + content + NOTE_MARGIN))
		content = content + panel.Note:GetStringHeight() + NOTE_MARGIN * 2
	end
	panel:SetHeight(INSET_TOP + INSET_BOTTOM + INSET_PADDING + INSET_PADDING_BOTTOM + content)
end
