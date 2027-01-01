if (select(2, UnitClass("player"))) ~= "ROGUE" then return end

--[[
Name: Hemlock
Developed by: Antiarc
Currently maintained by: Grome
Github: https://github.com/taxidriveer/Hemlock
Description: Minimalistic addon to automate poison buying and crafting
]]--
local addonName, ns = ...
local Compat, Crafting = ns.Compat, ns.Crafting

--[[*** Configuration ***]]--

-- Item IDs, using these precludes the need to hardcode icon paths or localize item names.
-- Every rank of a poison, lowest first. The first one gives the poison its name and icon.
local poisons = {
	{ 6947, 6949, 6950, 8926, 8927, 8928 },	-- Instant
	{ 2892, 2893, 8984, 8985, 20844 },	-- Deadly
	{ 3775, 3776 },				-- Crippling
	{ 10918, 10920, 10921, 10922 },		-- Wound
	{ 5237, 6951, 9186 },			-- Mind-numbing
}

-- What Burning Crusade added: more ranks, and one more poison
if Compat.isBurningCrusade then
	tinsert(poisons[1], 21927)			-- Instant VII
	tAppendAll(poisons[2], { 22053, 22054 })	-- Deadly VI and VII
	tinsert(poisons[4], 22055)			-- Wound V
	tinsert(poisons, { 21835 })			-- Anesthetic
end

-- From Season of Discovery, and Forever has their recipes too. Not every rogue can get them,
-- so their row only appears once you know the recipe
local rarePoisons = {
	{ 226374, 234444 },	-- Occult
	{ 217345 },		-- Sebacious
	{ 217346 },		-- Numbing
	{ 217347 },		-- Atrophic
}

-- Flash powder. Don't need anything else right now: the tooltip calls it "powder" (clicktobuy_reagent).
local reagents = { 5140 }

-- Reagents only get a row when we know the spell that uses them
local reagentSpells = {
	[5140] = { 1856, 1857, 26889 },	-- Vanish
}

-- A vendor who sells Deathweed is a poison vendor. Yay for locale-agnostic code!
local DEATHWEED = 5173

--[[*** End Configuration ***]]--

Hemlock = {}
Hemlock.Crafting = Crafting	-- for Hemlock Broker, which crafts away from the vendor with the Reagent Economy talent

-- Default value of each option
local defaultOptions = {
	buyConfirmation = true,
	autoBuy = false,	-- also in the menu of the button at the bottom, with its limit
	autoBuyLimit = 10 * 100 * 100,	-- automatic buying asks first above this, in copper: 10 gold
	countOldRanks = true,
	detailedMode = false,
	chatMessages = true,
}
ns.defaultOptions = defaultOptions
ns.skins = {}	-- the looks of other addons add themselves here, see Panel.lua

--[[*** Items ***
	One entry per row of the panel. The settings are saved under the item's name,
	exactly like the previous versions did, so nobody loses their amounts.
]]--
local items = {}
Hemlock.items = items

for _, ranks in ipairs(poisons) do
	tinsert(items, { id = ranks[1], ranks = ranks, isPoison = true })
end
for _, ranks in ipairs(rarePoisons) do
	tinsert(items, { id = ranks[1], ranks = ranks, isPoison = true, onlyIfKnown = true })
end
for _, itemID in ipairs(reagents) do
	tinsert(items, { id = itemID })
end

-- Same layout as the previous versions, which saved through AceDB, so nobody loses their settings
local function LoadSettings()
	HemlockDBPC = HemlockDBPC or {}
	-- Hemlock Forever was turned on too the last time: these are ours
	HemlockDBPC = HemlockDBPC.hemlockSettings or HemlockDBPC
	local saved = HemlockDBPC
	local key = saved.profileKeys and select(2, next(saved.profileKeys)) or "Default"
	saved.profiles = saved.profiles or {}
	saved.profiles[key] = saved.profiles[key] or {}
	local db = saved.profiles[key]
	for _, name in ipairs({ "poisonRequirements", "reagentRequirements", "dontUse", "ranks", "options" }) do
		db[name] = db[name] or {}
	end
	db.autoBuy = nil	-- only for the powder until 2.1. Now it is one option for everything, so the player has to choose
	db.options.alternativeWoundPoisonIcon, db.options.alternativeCripplingPoisonIcon = nil, nil	-- removed in 2.1
	db.options.smartPoisonCount = nil	-- removed in 2.0.0, the stock bar replaces it
	-- "Ignore Lower Ranks" was turned around in 2.0.0
	if db.options.ignoreLowerRankPoisons ~= nil then
		db.options.countOldRanks = not db.options.ignoreLowerRankPoisons
		db.options.ignoreLowerRankPoisons = nil
	end
	for option, default in pairs(defaultOptions) do
		if db.options[option] == nil then db.options[option] = default end
	end
	-- They answered the question about the layout before there was a tutorial, so they may not know automatic buying.
	-- With amounts it starts at that tip, see GetNextTip
	if saved.layoutAsked and saved.tutorial == nil then saved.tutorial = "amount" end
	-- [itemID] = recipe, remembered between sessions so the Poisons window is only needed to craft.
	-- A game update can change the reagents, so start over on a new build.
	local build = select(2, GetBuildInfo())
	if saved.build ~= build or not saved.recipes then
		saved.build, saved.recipes, saved.recipesOld = build, {}, nil
	end
	return db, saved.recipes
end

function Hemlock:Initialize()
	self.db, self.recipes = LoadSettings()
	self.queue = {}		-- [itemID] = how many we should end up with once the purchase arrives

	self:RegisterSettings()
	self:RegisterMasque()
	SLASH_HEMLOCK1 = "/hemlock"
	SlashCmdList["HEMLOCK"] = function(text)
		if strtrim(text):lower() == "reset" then
			StaticPopup_Show("HEMLOCK_RESET")
		else
			self:OpenSettings()
		end
	end

	for _, item in ipairs(items) do
		-- Not every version of the game has all of them. Without a name an item never gets a row
		if C_Item.GetItemInfoInstant(item.id) then
			Item:CreateFromItemID(item.id):ContinueOnItemLoad(function()
				-- Some poisons (e.g. Occult Poison I) carry their rank as part of the base item name.
				item.name = Compat.ItemName(item.id):gsub("%s+[IVX]+$", "")
				self:UpdatePanel()
			end)
		end
	end
end

-- Event name = method of Hemlock
local events = {
	MERCHANT_SHOW = "VendorOpened",
	MERCHANT_UPDATE = "CheckVendor",
	MERCHANT_CLOSED = "VendorClosed",
	BAG_UPDATE_DELAYED = "BagsChanged",
	TRADE_SKILL_SHOW = "RecipesChanged",
	[Compat.isModern and "TRADE_SKILL_LIST_UPDATE" or "TRADE_SKILL_UPDATE"] = "RecipesChanged",
	-- A better rank may have been learned: read the recipes again next time
	NEW_RECIPE_LEARNED = "DoubtRecipes",
	TRAINER_CLOSED = "DoubtRecipes",
}

-- A copy of Hemlock by someone else, with the same global names. It loads after us and replaces them
local FORK = "HemlockForever"
local ownSettings

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function(frame, event, name)
	if event == "PLAYER_LOGIN" then
		-- All addons are loaded now. With both turned on we do nothing, except for the warning
		if C_AddOns.IsAddOnLoaded(FORK) then
			-- Its settings have replaced ours, and the game saves them for both. Keep ours next to them, see LoadSettings
			if HemlockDBPC ~= ownSettings then HemlockDBPC.hemlockSettings = ownSettings end
			C_Timer.After(1, function() StaticPopup_Show("HEMLOCK_FORK") end)
		else
			for other in pairs(events) do frame:RegisterEvent(other) end
		end
	elseif event ~= "ADDON_LOADED" then
		Hemlock[events[event]](Hemlock)
	elseif name == addonName then
		frame:UnregisterEvent("ADDON_LOADED")
		Hemlock:Initialize()
		ownSettings = HemlockDBPC
	end
end)

function Hemlock:L(str, ...)
	local locale = HemlockLocalization[GetLocale()]
	local s = (locale and locale[str]) or HemlockLocalization["enUS"][str] or ("INVALID LOCALIZATION KEY: " .. str)
	for _, v in ipairs({ ... }) do
		-- "%" is special in a gsub replacement
		s = s:gsub("$S", (tostring(v):gsub("%%", "%%%%")), 1)
	end
	return s
end

function Hemlock:Print(text)
	if self.db.options.chatMessages then
		print("|cff33ff99Hemlock|r: " .. text)
	end
end

-- Why a click did nothing, in red at the top of the screen like the game's own errors
function Hemlock:ShowError(text)
	UIErrorsFrame:AddExternalErrorMessage(text)
end

--[[*** Amounts ***]]--

local function RequirementTable(item)
	return item.isPoison and Hemlock.db.poisonRequirements or Hemlock.db.reagentRequirements
end

-- The highest rank that we can make
local function BestRank(item)
	for rank = #item.ranks, 1, -1 do
		if Hemlock.recipes[item.ranks[rank]] then return rank end
	end
end

-- Each lower rank picked in the menu has its own amount: "Instant Poison 1" is the one of rank I.
-- Picking the best rank itself is the same as "Best rank"
local function RequirementName(item)
	local rank = Hemlock:GetRank(item)
	return rank and rank ~= BestRank(item) and item.name .. " " .. rank or item.name
end

-- Without an amount of its own, a rank uses the one of "Best rank". That is for who picked it before 2.3, or
-- when it was still the best one: Hemlock must not stop buying for them
function Hemlock:GetRequirement(item)
	local amounts = RequirementTable(item)
	return amounts[RequirementName(item)] or amounts[item.name] or 0
end

function Hemlock:SetRequirement(item, amount)
	RequirementTable(item)[RequirementName(item)] = amount
	self:UpdatePanel()
end

function Hemlock:IsExcluded(item)
	return self.db.dontUse[item.name] or false
end

-- Can we make any rank of this poison? recipes: where to look, by default the ones we remember
function Hemlock:IsLearned(item, recipes)
	recipes = recipes or self.recipes
	for _, itemID in ipairs(item.ranks) do
		if recipes[itemID] then return true end
	end
	return false
end

-- Poisons are learned at level 20
function Hemlock:CanMakePoisons()
	return next(self.recipes) ~= nil or Compat.KnowsPoisons()
end

-- Does this item get a row in the panel?
function Hemlock:IsListed(item)
	return self:IsAvailable(item) and not self:IsExcluded(item)
end

-- Can it get one, unless the player hides it? Only when we have learned to make or to use it
function Hemlock:IsAvailable(item)
	-- With Reagent Economy there is nothing to buy: the panel says so instead
	if not item.name or Compat.HasReagentEconomy() then return false end
	if not item.isPoison then
		return Compat.KnowsSpell(reagentSpells[item.id]) or self:GetRequirement(item) > 0 or self:GetInventory(item) > 0
	end
	if self:IsLearned(item) then return true end
	if not self:CanMakePoisons() then return false end
	if item.onlyIfKnown then
		-- Don't lose the row in case the game doesn't tell that we know the recipe
		return self:GetRequirement(item) > 0 or self:GetInventory(item) > 0
	end
	-- We don't know our recipes yet: show them all rather than nothing
	return not next(self.recipes)
end

function Hemlock:IsAnythingExcluded()
	for _, item in ipairs(items) do
		if item.name and self:IsExcluded(item) then return true end
	end
	return false
end

function Hemlock:SetExcluded(item, excluded)
	self.db.dontUse[item.name] = excluded or nil
	self:UpdatePanel()
end

-- What was hidden in the panel or in the options
function Hemlock:ShowAll()
	wipe(self.db.dontUse)
	self:UpdatePanel()
end

function Hemlock:GetIcon(item)
	return C_Item.GetItemIconByID(item.id)
end

local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII" }

-- The rank picked in the menu, nil for the best one. Low ranks are cheaper to make
function Hemlock:GetRank(item)
	return self.db.ranks[item.name]
end

function Hemlock:SetRank(item, rank)
	self.db.ranks[item.name] = rank
	-- Picked for the first time: 0, to show that it has an amount of its own
	local amounts, name = self.db.poisonRequirements, RequirementName(item)
	amounts[name] = amounts[name] or 0
	self:UpdatePanel()
end

-- Ranks to offer in the menu: the ones we can craft, or all of them until we have seen the recipes
function Hemlock:GetRankChoices(item)
	local choices = {}
	for rank, itemID in ipairs(item.ranks) do
		if not next(self.recipes) or self.recipes[itemID] or rank == self:GetRank(item) then
			tinsert(choices, { rank = rank, text = ROMAN[rank] })
		end
	end
	return choices
end

-- Name of the item, with the rank that a click crafts: the picked one, or else the best one we know.
-- No rank is shown for a poison that we can't make yet
function Hemlock:GetLabel(item, rank)
	if not item.isPoison or #item.ranks == 1 then return item.name end
	rank = rank or self:GetRank(item) or BestRank(item)
	return rank and (item.name .. " (" .. ROMAN[rank] .. ")") or item.name
end

-- Name of the best rank, when the player picked a lower one
function Hemlock:GetBetterLabel(item)
	local rank = self:GetRank(item)
	local best = rank and BestRank(item)
	if best and best > rank then return self:GetLabel(item, best) end
end

-- What a click crafts: item ID and recipe of the picked rank, or else of the best one we know.
-- nil when we don't know the recipe (or haven't seen it yet)
function Hemlock:GetRecipe(item)
	local itemID = item.ranks[self:GetRank(item) or BestRank(item) or 0]
	local recipe = self.recipes[itemID or 0]
	if recipe then return itemID, recipe end
end

function Hemlock:GetInventory(item)
	if not item.isPoison then
		return Compat.ItemCount(item.id)
	end
	local ranks = item.ranks
	-- With a picked rank, the other ones in the bags don't replace it
	local picked = ranks[self:GetRank(item) or 0]
	if picked then return Compat.ItemCount(picked) end
	if not self.db.options.countOldRanks then
		local best = self:GetRecipe(item)
		if best then return Compat.ItemCount(best) end
		-- Until the Poisons window has been opened once, the highest rank in the bags is our best guess
		for i = #ranks, 1, -1 do
			local count = Compat.ItemCount(ranks[i])
			if count > 0 then return count end
		end
		return 0
	end
	local total = 0
	for _, rank in ipairs(ranks) do total = total + Compat.ItemCount(rank) end
	return total
end

--[[*** Vendor ***]]--

function Hemlock:VendorOpened()
	self.atVendor = true
	-- We clean the previous buy queue to be safe...
	wipe(self.queue)
	self.waitingFor = nil
	self.autoBuyPending = true
	self:CheckVendor()
end

-- Did the game send everything this vendor sells?
local function IsVendorLoaded()
	local count = GetMerchantNumItems()
	for i = 1, count do
		if not GetMerchantItemID(i) then return false end
	end
	return count > 0
end

-- The first click on the button at the bottom, done by itself once per visit. An option, off by default
function Hemlock:AutoBuy()
	if not self.autoBuyPending or not IsVendorLoaded() then return end
	self.autoBuyPending = false
	-- Only at a poison vendor: many others sell vials
	if not self.db.options.autoBuy or not self:FindVendorItem(DEATHWEED) then return end
	local step, data = self:GetNextStep()
	if step == "buy" then
		-- Nobody clicked, so nothing to say about what isn't sold here
		local _, sold = self:GetPrice(data.missing)
		self:Purchase(sold, true, true)
	end
end

-- Called when the mouse button goes down on the panel, and by the buttons of the question about the layout.
-- For the recipes, when we don't know them or not for sure, and for crafting. Nobody sees the hidden window, so open
-- it already: the click only comes when the button is released, by then the recipes are there and it can craft.
-- The game doesn't let us open it any earlier, like when the vendor opens. A window that the player has open is left alone
function Hemlock:PrepareWindow()
	if self.atVendor and not Crafting.IsOpen() and (HemlockDBPC.recipesOld or not next(self.recipes) or self:IsAnythingShort(true)) then
		Crafting.Open()
	end
end

-- Also runs on MERCHANT_UPDATE, as the vendor's items can arrive after the window opened
function Hemlock:CheckVendor()
	if not self.atVendor then return end
	if self:FindVendorItem(DEATHWEED) then
		self:FindRecipes()
		self:ShowPanel()
	else
		self:HidePanel()
	end
	self:AutoBuy()
end

function Hemlock:VendorClosed()
	self.atVendor = false
	self.waitingFor = nil
	wipe(self.queue)
	StaticPopup_Hide("HEMLOCK_CONFIRMATION")
	StaticPopup_Hide("HEMLOCK_AUTO_BUY")
	StaticPopup_Hide("HEMLOCK_LAYOUT")
	StaticPopup_Hide("HEMLOCK_HIDE")
	self:HidePanel()
	Crafting.Leave()
end

function Hemlock:FindVendorItem(itemID)
	for i = 1, GetMerchantNumItems() do
		if GetMerchantItemID(i) == itemID then return i end
	end
end

-- Returns false when this vendor doesn't sell the item
function Hemlock:BuyVendorItem(itemID, count)
	local index = self.atVendor and self:FindVendorItem(itemID)
	if not index then return false end
	self.queue[itemID] = (self.queue[itemID] or Compat.ItemCount(itemID)) + count
	local maxStack = math.max(1, GetMerchantItemMaxStack(index) or 1)
	while count > 0 do
		local amount = math.min(count, maxStack)
		BuyMerchantItem(index, amount)
		count = count - amount
	end
	-- failsafe if the reagents never arrive (full bags, not enough money...)
	if self.queueTimer then self.queueTimer:Cancel() end
	self.queueTimer = C_Timer.NewTimer(10, function()
		wipe(self.queue)
		self:UpdatePanel()
	end)
	self:UpdatePanel()
	return true
end

function Hemlock:BagsChanged()
	for itemID, expected in pairs(self.queue) do
		if Compat.ItemCount(itemID) >= expected then self.queue[itemID] = nil end
	end
	self:UpdatePanel()
end

-- True while a purchase is on its way to the bags
function Hemlock:IsBuying()
	return next(self.queue) ~= nil
end

--[[*** Restocking ***]]--

-- The game only knows the name and the stack size of an item once it has loaded it, which may not be the case
-- for what is on another page of the vendor. missing: { [itemID] = count }
local function WhenLoaded(missing, callback)
	for itemID in pairs(missing) do
		if not Compat.ItemName(itemID) then
			Item:CreateFromItemID(itemID):ContinueOnItemLoad(function() WhenLoaded(missing, callback) end)
			return
		end
	end
	callback()
end

-- Is there anything left to buy or to craft?
function Hemlock:IsAnythingShort(poisonsOnly)
	for _, item in ipairs(items) do
		if (item.isPoison or not poisonsOnly) and self:IsListed(item) and self:GetRequirement(item) > self:GetInventory(item) then return true end
	end
	return false
end

-- Are the reagents for this many crafts in the bags? claimed: what is there, but for another poison
local function HasReagents(recipe, crafts, claimed)
	for reagentID, count in pairs(recipe.reagents) do
		if Compat.ItemCount(reagentID) - (claimed[reagentID] or 0) < count * crafts then return false end
	end
	return true
end

-- What the other poisons are going to use: they have all their reagents, because their batch is running or because
-- the player bought for them first. Most poisons share the same vials. { [itemID] = count }
local function GetClaimedReagents(only)
	local claimed = {}
	for _, item in ipairs(items) do
		if item.isPoison and item ~= only and Hemlock:IsListed(item) then
			local lacking = Hemlock:GetRequirement(item) - Hemlock:GetInventory(item)
			local _, recipe = Hemlock:GetRecipe(item)
			local crafts = recipe and math.ceil(lacking / recipe.made) or 0
			if crafts > 0 and HasReagents(recipe, crafts, claimed) then
				for reagentID, count in pairs(recipe.reagents) do
					claimed[reagentID] = (claimed[reagentID] or 0) + count * crafts
				end
			end
		end
	end
	return claimed
end

--[[ What a click does next, for one row or for all of them (the button at the bottom).
	The text of the button uses this too, so it always agrees with the click
	"buy"      something is missing and sold here: missing
	"craft"    all reagents are there for this poison: item, itemID, recipe, crafts
	"learn"    we don't know our recipes yet, or there may be a better rank by now
	"unsold"   this vendor doesn't have what is missing: missing
	"unknown"  no recipe for the rank that was picked: item
	nil        everything is stocked
]]--
function Hemlock:GetNextStep(only)
	local needed, toCraft, unknown = {}, {}, nil
	for _, item in ipairs(only and { only } or items) do
		local lacking = self:IsListed(item) and self:GetRequirement(item) - self:GetInventory(item) or 0
		if lacking > 0 and item.isPoison then
			if HemlockDBPC.recipesOld then return "learn" end
			local itemID, recipe = self:GetRecipe(item)
			if recipe then
				local crafts = math.ceil(lacking / recipe.made)
				tinsert(toCraft, { item = item, itemID = itemID, recipe = recipe, crafts = crafts })
				for reagentID, count in pairs(recipe.reagents) do
					needed[reagentID] = (needed[reagentID] or 0) + count * crafts
				end
			elseif not next(self.recipes) then
				return "learn"
			else
				unknown = unknown or item
			end
		elseif lacking > 0 then
			needed[item.id] = self:GetRequirement(item)
		end
	end

	-- For all rows, needed already has everything. Away from the vendor there is nothing to buy instead
	local claimed = self.atVendor and only and only.isPoison and GetClaimedReagents(only) or {}
	local missing = {}
	for itemID, count in pairs(needed) do
		local toBuy = count + (claimed[itemID] or 0) - Compat.ItemCount(itemID)
		if toBuy > 0 then missing[itemID] = toBuy end
	end
	local _, sold = self:GetPrice(missing)
	if next(sold) then return "buy", { missing = missing } end

	-- What is still missing isn't sold here: craft the poisons that don't need it
	for _, craft in ipairs(toCraft) do
		if HasReagents(craft.recipe, craft.crafts, {}) then return "craft", craft end
	end
	if next(missing) then return "unsold", { missing = missing } end
	if unknown then return "unknown", { item = unknown } end
end

-- Buys what is missing. When there is nothing left to buy, each click crafts the next poison we are
-- short of: the game only starts one batch per click.
-- only: the row that was clicked, nil for all of them.
-- fromClick: the game only lets us craft as the direct result of a click
function Hemlock:Restock(only, fromClick)
	if self:IsBuying() then return end
	local open = Crafting.Recipes()
	local isOpen = self:IsPoisonsOpen(open)
	if isOpen then self:SaveRecipes(open) end

	local step, data = self:GetNextStep(only)
	-- A single row can still buy during a batch, but not between the reagents that left and the poison that arrives
	if Crafting.IsBusy() and (not only or step == "craft" or Crafting.IsArriving()) then return end
	if step == "buy" then
		self:Purchase(data.missing, only and not only.isPoison)
	elseif step == "craft" and isOpen then
		if fromClick then Crafting.Craft(data.itemID, data.recipe, data.crafts) end
	elseif step == "craft" or (step == "learn" and not isOpen) then
		self.waitingFor = only or "all"
		Crafting.Open()
	elseif step == "unsold" then
		WhenLoaded(data.missing, function()
			for itemID, count in pairs(data.missing) do
				self:ShowError(self:L("unableToBuy", Compat.ItemName(itemID), count))
			end
		end)
	elseif step == "unknown" then
		self:ShowError(self:L("no_recipe", self:GetLabel(data.item)))
	end
end

-- First time at a poison vendor: ask the game which poisons we can make.
-- When it doesn't tell, the first click on a poison opens the Poisons window to read them
function Hemlock:FindRecipes()
	if next(self.recipes) and not HemlockDBPC.recipesOld then return end
	local recipes = Crafting.Lookup()
	if next(recipes) then self:SaveRecipes(recipes) end
end

function Hemlock:SaveRecipes(recipes)
	self.recipes = recipes
	HemlockDBPC.recipes = recipes
	HemlockDBPC.recipesOld = nil
end

-- They are still good enough for the panel, but nothing is bought before they are read again
function Hemlock:DoubtRecipes()
	HemlockDBPC.recipesOld = next(self.recipes) ~= nil or nil
	Crafting.ResetSkipped()
end

-- The game can send a burst of these while the window loads or while crafting: read the list once
function Hemlock:RecipesChanged()
	if self.recipesPending then return end
	self.recipesPending = true
	C_Timer.After(0.1, function() self:ReadRecipes() end)
end

function Hemlock:ReadRecipes()
	self.recipesPending = false
	local recipes = Crafting.Recipes()
	-- Another profession is open, or the list is still empty: keep waiting for our recipes
	if not self:IsPoisonsOpen(recipes) then
		if recipes and next(recipes) then Crafting.SkipProfession() end
		if Crafting.IsSkipped() then Crafting.Reveal() end
		return
	end
	self:SaveRecipes(recipes)
	self:UpdatePanel()
	local waiting = self.waitingFor
	if waiting then
		self.waitingFor = nil
		self:Restock(waiting ~= "all" and waiting or nil)
	end
end

-- openRecipes: what Crafting.Recipes() returned
function Hemlock:IsPoisonsOpen(openRecipes)
	if not openRecipes then return false end
	for _, item in ipairs(items) do
		if item.isPoison and self:IsLearned(item, openRecipes) then return true end
	end
	return false
end

--[[*** Buying ***]]--

-- What this costs here, and the part of it this vendor sells
function Hemlock:GetPrice(missing)
	local price, sold = 0, {}
	for itemID, count in pairs(missing) do
		local index = self:FindVendorItem(itemID)
		if index then
			local cost, quantity = Compat.MerchantPrice(index)
			price = price + math.ceil(cost * count / quantity)
			sold[itemID] = count
		end
	end
	return price, sold
end

-- Says why and returns false when the money or the bags can't take it
function Hemlock:CanBuy(missing)
	local price, sold = self:GetPrice(missing)
	if price > GetMoney() then
		self:ShowError(self:L("not_enough_money", C_CurrencyInfo.GetCoinTextureString(price)))
		return false
	end
	local slots = Compat.MissingSlots(sold)
	if slots > 0 then
		self:ShowError(self:L("bags_full", slots))
		return false
	end
	return true
end

-- missing: { [itemID] = count }. buyOnly: don't open the Poisons window after it, because it is only powder or
-- because nobody clicked. automatic: nobody clicked, so the limit decides if we ask, not "Confirmation Popup"
function Hemlock:Purchase(missing, buyOnly, automatic)
	self.nextPurchase = missing
	WhenLoaded(missing, function()
		-- The vendor closed, or there was another click in the meantime
		if not self.atVendor or self.nextPurchase ~= missing then return end
		self.nextPurchase = nil
		self:PurchaseLoaded(missing, buyOnly, automatic)
	end)
end

function Hemlock:PurchaseLoaded(missing, buyOnly, automatic)
	-- A click while the question is still open replaces it, or both could buy the same
	StaticPopup_Hide("HEMLOCK_CONFIRMATION")
	StaticPopup_Hide("HEMLOCK_AUTO_BUY")
	if not self:CanBuy(missing) then return end
	local ask
	if automatic then
		ask = self:GetPrice(missing) > self.db.options.autoBuyLimit
	else
		ask = self.db.options.buyConfirmation and not buyOnly
	end
	if ask then
		self:ConfirmPurchase(missing, automatic)
	else
		self:BuyMissing(missing, buyOnly)
	end
end

function Hemlock:BuyMissing(missing, buyOnly)
	local price = self:GetPrice(missing)
	local boughtAll = true
	for itemID, count in pairs(missing) do
		if not self:BuyVendorItem(itemID, count) then
			boughtAll = false
			self:ShowError(self:L("unableToBuy", Compat.ItemName(itemID), count))
		end
	end
	if price > 0 then
		self:Print(self:L("total_price", C_CurrencyInfo.GetCoinTextureString(price)))
	end
	if boughtAll and not buyOnly and self:IsAnythingShort(true) then
		-- Have the window ready, so that the next click crafts
		if not self:IsPoisonsOpen(Crafting.Recipes()) then Crafting.Open() end
	end
end

--[[*** Confirmation popup ***]]--

StaticPopupDialogs["HEMLOCK_CONFIRMATION"] = {
	text = "|cff55ff55Hemlock|r\n%s",
	button1 = Hemlock:L("popup_buy"),
	button2 = Hemlock:L("popup_always"),
	button3 = CANCEL,
	-- Each button has its own action. There must be no OnCancel here: the game would run it for
	-- the second button as well as for Escape, which only closes the popup now
	selectCallbackByIndex = true,
	hasMoneyFrame = 1,
	OnShow = function(dialog, data)
		MoneyFrame_Update(dialog.MoneyFrame, data.price)
	end,
	OnButton1 = function(_, data)
		Hemlock:BuyMissing(data.missing)
	end,
	-- Buy, and don't ask anymore
	OnButton2 = function(_, data)
		Hemlock:SetOption("buyConfirmation", false)
		Hemlock:Print(Hemlock:L("always_message"))
		Hemlock:BuyMissing(data.missing)
	end,
	OnButton3 = function() end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

-- For automatic buying above the limit: without "Always buy", because expensive purchases always ask
StaticPopupDialogs["HEMLOCK_AUTO_BUY"] = {
	text = "|cff55ff55Hemlock|r\n%s",
	button1 = Hemlock:L("popup_buy"),
	button2 = CANCEL,
	selectCallbackByIndex = true,
	hasMoneyFrame = 1,
	OnShow = StaticPopupDialogs["HEMLOCK_CONFIRMATION"].OnShow,
	OnButton1 = function(_, data)
		Hemlock:BuyMissing(data.missing, true)
	end,
	OnButton2 = function() end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	showAlert = true,
}

function Hemlock:ConfirmPurchase(missing, automatic)
	local lines = {}
	for itemID, count in pairs(missing) do
		tinsert(lines, Compat.ItemName(itemID) .. "|cffffd200 x " .. count .. "|r")
	end
	table.sort(lines)
	local text = "\n" .. table.concat(lines, "\n")
	if automatic then
		-- Why it asks, although the player turned on automatic buying
		text = "\n" .. self:L("auto_buy_threshold", C_CurrencyInfo.GetCoinTextureString(self.db.options.autoBuyLimit)) .. "\n" .. text
	end
	StaticPopup_Show(automatic and "HEMLOCK_AUTO_BUY" or "HEMLOCK_CONFIRMATION", text, nil,
		{ missing = missing, price = (self:GetPrice(missing)) })
end

--[[*** Which layout? ***
	Asked once, the first time there are poisons to show. The question stays open while the player
	tries both: the panel next to the vendor changes right away
]]--
local function TryLayout(detailed)
	return function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)	-- popups only make a sound when they open or close
		Hemlock:SetOption("detailedMode", detailed)
		Hemlock:PrepareWindow()
		return true	-- keeps the popup open
	end
end

StaticPopupDialogs["HEMLOCK_LAYOUT"] = {
	text = "|cff55ff55Hemlock|r\n\n" .. Hemlock:L("layout_question"),
	button1 = Hemlock:L("layout_compact"),
	button2 = Hemlock:L("layout_detailed"),
	extraButton = OKAY,	-- on its own line, below the other two
	selectCallbackByIndex = true,
	OnButton1 = TryLayout(false),
	OnButton2 = TryLayout(true),
	OnExtraButton = function() Hemlock:PrepareWindow() end,
	-- The tutorial waits for this. The popup still counts as open right now
	OnHide = function()
		C_Timer.After(0, function() Hemlock:UpdatePanel() end)
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

function Hemlock:AskLayout()
	if HemlockDBPC.layoutAsked then return end
	local popup = StaticPopup_Show("HEMLOCK_LAYOUT")
	if not popup then return end
	HemlockDBPC.layoutAsked = true
	HemlockDBPC.tutorial = "amount"	-- the first tip, once the popup is closed
	self:SkinPopup(popup)
end

-- "Hide" in the menu of a row. The options don't ask, a second click there shows it again
StaticPopupDialogs["HEMLOCK_HIDE"] = {
	text = "|cff55ff55Hemlock|r\n\n%s",
	button1 = Hemlock:L("dont_include"),
	button2 = CANCEL,
	OnAccept = function(_, item)
		Hemlock:SetExcluded(item, true)
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

function Hemlock:AskHide(item)
	StaticPopup_Show("HEMLOCK_HIDE", self:L("exclude_question", item.name), nil, item)
end

-- Hemlock Forever is turned on too. We only say it: which one to turn off is up to the player
StaticPopupDialogs["HEMLOCK_FORK"] = {
	text = "|cff55ff55Hemlock|r\n\n" .. Hemlock:L("fork_warning"),
	button1 = OKAY,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	showAlert = true,
}

--[[*** /hemlock reset ***
	Forgets everything that was saved for this character, as if Hemlock had just been installed
]]--
StaticPopupDialogs["HEMLOCK_RESET"] = {
	text = "|cff55ff55Hemlock|r\n\n" .. Hemlock:L("reset_question"),
	button1 = YES,
	button2 = NO,
	OnAccept = function()
		HemlockDBPC = nil
		ReloadUI()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	showAlert = true,
}
