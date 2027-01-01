if (select(2, UnitClass("player"))) ~= "ROGUE" then return end

--[[
	Everything that differs between WoW Forever (1.60, modern engine), Classic Era (1.15) and Burning Crusade
	Classic (2.5) lives here. Only the panel asks for the version itself, where the two looks need other sizes or pictures.
	Later versions are left out on purpose: rogues don't craft their poisons there.
]]--
local _, ns = ...

local Compat = {}
ns.Compat = Compat

-- Forever crafts through C_TradeSkillUI; the other two still have the old trade skill functions.
local version = select(4, GetBuildInfo())
local isModern = version >= 16000 and version < 20000
Compat.isModern = isModern
Compat.isBurningCrusade = version >= 20000 and version < 30000

local POISONS_SPELL = 2842
local POISONS_SKILL_LINE = 40

function Compat.ItemName(itemID)
	return (C_Item.GetItemInfo(itemID))
end

function Compat.ItemQuality(itemID)
	return (select(3, C_Item.GetItemInfo(itemID)))
end

function Compat.ItemCount(itemID)
	return C_Item.GetItemCount(itemID) or 0
end

function Compat.KnowsPoisons()
	return C_SpellBook.IsSpellKnown(POISONS_SPELL)
end

-- Do we know any of these ranks?
function Compat.KnowsSpell(ranks)
	for _, spellID in ipairs(ranks) do
		if C_SpellBook.IsSpellKnown(spellID) then return true end
	end
	return false
end

-- A talent of the Legacy Tree on Forever: no more reagents from vendors, for poisons or Vanish
local REAGENT_ECONOMY = 1225503

function Compat.HasReagentEconomy()
	return C_SpellBook.IsSpellKnown(REAGENT_ECONOMY)
end

function Compat.ReagentEconomyName()
	return C_Spell.GetSpellName(REAGENT_ECONOMY) or "Reagent Economy"
end

-- price, number of items that price is for
function Compat.MerchantPrice(index)
	if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
		local info = C_MerchantFrame.GetItemInfo(index)
		if info then return info.price, math.max(1, info.stackCount) end
		return 0, 1
	end
	local _, _, price, quantity = GetMerchantItemInfo(index)
	return price or 0, math.max(1, quantity or 1)
end

--[[*** Bags ***]]--

-- How many more slots are needed to carry this: { [itemID] = count }. 0 when everything fits
function Compat.MissingSlots(wanted)
	local room, general, special = {}, 0, {}
	for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
		local free, family = C_Container.GetContainerNumFreeSlots(bag)
		if (family or 0) == 0 then
			general = general + (free or 0)
		else
			tinsert(special, { free = free, family = family })
		end
		-- Room left on the stacks we already have
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and wanted[info.itemID] then
				local stack = select(8, C_Item.GetItemInfo(info.itemID)) or 1
				room[info.itemID] = (room[info.itemID] or 0) + math.max(0, stack - info.stackCount)
			end
		end
	end
	local slots = 0
	for itemID, count in pairs(wanted) do
		local stack = select(8, C_Item.GetItemInfo(itemID)) or 1
		local needed = math.ceil(math.max(0, count - (room[itemID] or 0)) / stack)
		local itemFamily = C_Item.GetItemFamily(itemID) or 0
		for _, bag in ipairs(special) do
			if needed > 0 and bit.band(itemFamily, bag.family) > 0 then
				local used = math.min(needed, bag.free)
				bag.free = bag.free - used
				needed = needed - used
			end
		end
		slots = slots + needed
	end
	return math.max(0, slots - general)
end

--[[*** Crafting ***
	Open()          opens the Poisons window. It is open for the game, but not visible
	Reveal()        makes it visible again if it was hidden
	Leave()         the vendor closed: don't leave a hidden window behind. It closes once the last cast is over
	Recipes()       learned recipes of the open window, keyed by the item they make:
	                { id = the game's own handle, made = items per craft, reagents = { [itemID] = count } }
	                nil while the window is closed or still loading. Recipes(true): on Forever also those without
	                reagents, which we skip: for Hemlock Broker
	Lookup()        same as Recipes(), but asks the game directly, without any window. It may not
	                know, then the result is empty
	Craft(itemID, recipe, n)    starts crafting; on Forever this only works straight from a click
	SkipProfession()    the open window is another profession: don't read its recipes again
	Hemlock Broker, another addon, uses Open, Recipes, Craft, IsBusy and Leave: don't rename or remove them
]]--
local Crafting = {}
ns.Crafting = Crafting

local windowOpen = false
local openedAt = -10	-- when we last asked for the window
local craftedAt = -10	-- when we last started crafting
local castEndedAt = -10
local expected = {}	-- what the batch makes: itemID, and how many we have once it is all in the bags
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("TRADE_SKILL_SHOW")
watcher:RegisterEvent("TRADE_SKILL_CLOSE")
watcher:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
watcher:SetScript("OnEvent", function(_, event)
	if event == "TRADE_SKILL_SHOW" then
		windowOpen = true
	elseif event == "TRADE_SKILL_CLOSE" then
		windowOpen = false
	elseif event == "UNIT_SPELLCAST_STOP" then
		castEndedAt = GetTime()
	end
end)

local skipped = {}
local GetProfession

function Crafting.SkipProfession()
	local profession = GetProfession()
	if profession then skipped[profession] = true end
end

function Crafting.ResetSkipped()
	wipe(skipped)
end

-- The last poison only reaches the bags a moment after its cast, even after the reagents are gone from them:
-- a click in between would craft one too many. If it never comes (interrupted), go on after a second
function Crafting.IsArriving()
	return GetTime() - castEndedAt < 1 and expected.itemID ~= nil and Compat.ItemCount(expected.itemID) < expected.count
end

-- Is a batch running? The cast only starts a moment after the click
function Crafting.IsBusy()
	return UnitCastingInfo("player") ~= nil or GetTime() - craftedAt < 0.5 or Crafting.IsArriving()
		or (isModern and C_TradeSkillUI.GetRemainingRecasts() or GetTradeskillRepeatCount() - 1) > 0
end

function Crafting.Craft(itemID, recipe, count)
	craftedAt = GetTime()
	expected.itemID = itemID
	expected.count = Compat.ItemCount(itemID) + count * recipe.made
	if isModern then
		C_TradeSkillUI.CraftRecipe(recipe.id, count)
	else
		DoTradeSkill(recipe.id, count)
	end
end

function Crafting.IsOpen()
	return windowOpen
end

function Crafting.IsSkipped()
	return skipped[GetProfession() or 0] or false
end

--[[*** Hidden window ***
	The game only crafts while the Poisons window is open, but nobody has to see it. It is made transparent,
	and kept off screen because a transparent window would still catch the mouse.
	Whatever closes the window also makes it normal again, so it can never open invisible later.
	Forever and the Classic versions have different windows, but this works the same for both.
	It is silent too: it has the same sounds as the vendor, who would seem to open and close twice. They are muted
	only for that moment, so the window that a player opens can be heard. Muting is by file, the same in all versions
]]--
local OPEN_SOUND, CLOSE_SOUND = 567507, 567433	-- uCharacterSheetOpen.ogg, uCharacterSheetClose.ogg
local WINDOW = isModern and "ProfessionsFrame" or "TradeSkillFrame"
local window	-- the game only loads it when it is needed for the first time
local hideNext, hidden, hiddenSince = false, false, 0

-- The game makes room for every window that opens, and closes others when there isn't enough: the
-- vendor, the spellbook... Without an "area" it just shows the window and leaves the others alone.
-- It only looks at this while the window opens. It is never saved, the game sets it at every start
local function SetNeedsRoom(needsRoom)
	local settings = UIPanelWindows[WINDOW]
	if settings then
		SetUIPanelAttribute(window, "area", needsRoom and settings.area or nil)
	end
end

local place, clamped	-- where the window was before, and if it had to stay on the screen
local moving = false
local function MoveAway()
	moving = true
	window:SetClampedToScreen(false)
	window:ClearAllPoints()
	window:SetPoint("TOPRIGHT", UIParent, "TOPLEFT", -50, 0)
	moving = false
end

-- Addons that let the player move windows (FlareUI...) put it back on the screen when it opens. Unseen, it would lie
-- over the vendor and our panel and catch the clicks
local function StayAway()
	if (hideNext or hidden) and not moving and not InCombatLockdown() then MoveAway() end
end

-- The game does this by itself when the window opens again, but another addon may remember the position
-- until then. Without a place it gets the usual one of a first window
local function PutBack()
	if InCombatLockdown() then return end
	window:SetClampedToScreen(clamped or false)
	clamped = nil
	window:ClearAllPoints()
	if place then
		window:SetPoint(unpack(place))
	else
		window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 35, -116)
	end
	place = nil
end

local function SetHidden(hide)
	hidden = hide
	hiddenSince = GetTime()
	window:SetAlpha(hide and 0 or 1)
	if not hide then PutBack() end
end

-- The window didn't open after all: don't hide the one that the player opens later
local function CancelHide()
	if not hideNext then return end
	hideNext = false
	UnmuteSoundFile(OPEN_SOUND)
	SetNeedsRoom(true)
	PutBack()
end

local function OnWindowShown()
	if hideNext then
		hideNext = false
		SetNeedsRoom(true)
		SetHidden(true)
		C_Timer.After(0, function() UnmuteSoundFile(OPEN_SOUND) end)	-- Forever plays it right after this
	end
end

local function OnWindowHidden()
	if hidden then SetHidden(false) end
end

if isModern then
	EventRegistry:RegisterCallback("ProfessionsFrame.Show", OnWindowShown, Crafting)
	EventRegistry:RegisterCallback("ProfessionsFrame.Hide", OnWindowHidden, Crafting)
end

-- On Forever, Escape closes this window first and the others only with the next press. Nobody sees ours,
-- so the vendor closes together with it. It was normal again just now, in the same moment
local function CloseVendor()
	if Hemlock.atVendor and not hidden and hiddenSince == GetTime() then CloseMerchant() end
end

local function LoadWindow()
	if window then return end
	if not _G[WINDOW] then
		(isModern and ProfessionsFrame_LoadUI or TradeSkillFrame_LoadUI)()
	end
	window = _G[WINDOW]
	if not window then return end
	hooksecurefunc(window, "SetPoint", StayAway)
	hooksecurefunc(window, "SetClampedToScreen", StayAway)
	if window.CheckConfirmClose then hooksecurefunc(window, "CheckConfirmClose", CloseVendor) end
	if not isModern then
		window:HookScript("OnShow", OnWindowShown)
		window:HookScript("OnHide", OnWindowHidden)
	end
end

local function CloseWindow()
	MuteSoundFile(CLOSE_SOUND)
	HideUIPanel(window)
	UnmuteSoundFile(CLOSE_SOUND)
end

function Crafting.Reveal()
	if not hidden then return end
	SetHidden(false)
	if not InCombatLockdown() then UpdateUIPanelPositions(window) end
	window:Raise()	-- it can lie over other windows now
end

-- The player opened a profession while ours is hidden. The game repeats the event while the
-- window opens, those come right after we hid it
watcher:HookScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" and hidden and not InCombatLockdown() and not Crafting.IsBusy() then
		CloseWindow()	-- nothing is being made, and the fight only locks it a moment later
	elseif event == "PLAYER_REGEN_DISABLED" or (event == "TRADE_SKILL_SHOW" and hidden and GetTime() - hiddenSince > 1) then
		Crafting.Reveal()
	end
end)
-- We can't keep it off screen during combat, and it must not catch clicks unseen
watcher:RegisterEvent("PLAYER_REGEN_DISABLED")

-- Closing it stops the crafting, so it waits unseen until no cast came for a second. Not with IsBusy: after an
-- interrupted batch nobody knows if the game still counts it
local function CloseWhenDone()
	if not hidden or Hemlock.atVendor then return end	-- Escape closed it already, or the player is back
	if InCombatLockdown() then
		Crafting.Reveal()
	elseif UnitCastingInfo("player") or GetTime() - math.max(craftedAt, castEndedAt) < 1 then
		C_Timer.After(0.5, CloseWhenDone)
	else
		CloseWindow()
	end
end

function Crafting.Leave()
	CancelHide()
	if hidden then C_Timer.After(0, CloseWhenDone) end
end

-- Asks the game to open the window. Only works straight from the mouse
local function AskForWindow()
	if isModern then
		-- Without a click nothing opens, even though this returns true
		C_TradeSkillUI.OpenTradeSkill(POISONS_SKILL_LINE)
	else
		CastSpellByName(C_Spell.GetSpellName(POISONS_SPELL))
	end
end

function Crafting.Open()
	-- Still loading, or on its way: asking again could close it
	if (windowOpen or not isModern) and GetTime() - openedAt < 1 then return end
	openedAt = GetTime()
	LoadWindow()
	-- A window that is already open belongs to the player
	if window and not window:IsShown() and not InCombatLockdown() then
		hideNext = true
		MuteSoundFile(OPEN_SOUND)
		SetNeedsRoom(false)
		if not place and window:GetNumPoints() > 0 then place = { window:GetPoint(1) } end
		if clamped == nil then clamped = window:IsClampedToScreen() end
		MoveAway()
		C_Timer.After(1, CancelHide)
	end
	AskForWindow()
end

if isModern then
	function GetProfession()
		local info = C_TradeSkillUI.GetBaseProfessionInfo()
		local id = info and info.professionID
		if id and id ~= 0 and id ~= POISONS_SKILL_LINE then return id end
	end

	local REAGENT_BASIC = Enum.CraftingReagentType.Basic

	local function AddRecipe(recipes, recipeID, withoutReagents)
		local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
		if not schematic or not schematic.outputItemID then return end
		local reagents = {}
		for _, slot in ipairs(schematic.reagentSlotSchematics) do
			local reagent = slot.reagents[1]
			if slot.reagentType == REAGENT_BASIC and reagent and reagent.itemID then
				reagents[reagent.itemID] = (reagents[reagent.itemID] or 0) + slot.quantityRequired
			end
		end
		-- A recipe without reagents means that the game has not loaded it
		if next(reagents) or withoutReagents then
			recipes[schematic.outputItemID] = {
				id = recipeID,
				made = math.max(1, schematic.quantityMin),
				reagents = reagents,
			}
		end
	end

	local function IsLearned(recipeID)
		local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
		return info and info.learned
	end

	function Crafting.Recipes(withoutReagents)
		if not windowOpen or not C_TradeSkillUI.IsTradeSkillReady() then return end
		if skipped[GetProfession() or 0] then return end
		local recipes = {}
		for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs()) do
			if IsLearned(recipeID) then AddRecipe(recipes, recipeID, withoutReagents) end
		end
		return recipes
	end

	-- Spells that make each rank of every poison: add new poisons here too, not only their items
	local RECIPES = {
		8681, 8687, 8691, 11341, 11342, 11343,	-- Instant
		2835, 2837, 11357, 11358, 25347,	-- Deadly
		3420, 3421,				-- Crippling
		13220, 13228, 13229, 13230,		-- Wound
		5763, 8694, 11400,			-- Mind-numbing
		458822, 1214168,			-- Occult
		439500, 439505, 439503,			-- Sebacious, Numbing, Atrophic
	}

	function Crafting.Lookup()
		local recipes = {}
		for _, recipeID in ipairs(RECIPES) do
			if C_SpellBook.IsSpellKnown(recipeID) or IsLearned(recipeID) then AddRecipe(recipes, recipeID) end
		end
		return recipes
	end
else
	function GetProfession()
		return (GetTradeSkillLine())
	end

	local function IDFromLink(link)
		return link and tonumber(link:match("item:(%d+)"))
	end

	function Crafting.Recipes()
		if not windowOpen or skipped[GetProfession() or 0] then return end
		local recipes = {}
		for i = 1, GetNumTradeSkills() do
			local _, kind = GetTradeSkillInfo(i)
			local itemID = kind ~= "header" and IDFromLink(GetTradeSkillItemLink(i))
			if itemID then
				local reagents = {}
				for r = 1, GetTradeSkillNumReagents(i) do
					local reagentID = IDFromLink(GetTradeSkillReagentItemLink(i, r))
					local _, _, count = GetTradeSkillReagentInfo(i, r)
					if reagentID then reagents[reagentID] = count end
				end
				recipes[itemID] = { id = i, made = math.max(1, (GetTradeSkillNumMade(i))), reagents = reagents }
			end
		end
		return recipes
	end

	-- Only possible on Forever
	function Crafting.Lookup()
		return {}
	end
end
