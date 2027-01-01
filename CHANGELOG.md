# Hemlock changelog

## 2.4.1

### Changed

- Minor visual improvements to both the compact and detailed layouts.
- EllesmereUI: both layouts now match its style better.

## 2.4 (2027-01-01)

### New

- WoW Forever: support for EllesmereUI and FlareUI.

### Fixed

- WoW Forever: closing the vendor with Escape could take two presses.
- Buying for another poison while one was being crafted could leave you a few vials short.

## 2.3 (2026-12-31)

### New

- Each rank of a poison has its own amount.
- An orange dot shows when you choose a lower rank than your best one.

### Changed

- Hiding a poison asks for confirmation.
- The automatic buying limit no longer applies to manual purchases.
- No more window sound when you click a poison icon in Hemlock.

### Fixed

- Flash Powder could be bought twice in a specific case.
- The tooltip of a poison said "buy" when you already had the reagents.
- The Poisons window could appear when leaving the vendor.
- Classic: the stock bars had no border.
- WoW Forever: the short tutorial did not show if ElvUI had disabled tutorials.

## 2.2 (2026-12-30)

### New

- A short tutorial to help you set your poison amounts.
- Choose the price limit for automatic buying.
- A button in the game options to reset Hemlock.

### Changed

- Clearer texts and tooltips.
- WoW Forever: Hemlock no longer buys reagents if you have the Reagent Economy perk.
- Classic Era: the Season of Discovery poisons only appear once you know their recipe.
- Classic: Hemlock finds the poisons you can make as soon as you choose a layout.
- Classic: poisons you can't make no longer appear after visiting a trainer.

## 2.1 (2026-12-28)

### New

- Automatic buying for all poisons and reagents: right-click the "Buy all" button to turn it on.
- ElvUI compatibility.
- Show or hide each poison from the game options.

### Changed

- The choice of another icon for Crippling Poison is gone.

### Fixed

- The "Buy all" button came back for a moment after crafting a poison.

## 2.0 (2026-12-28)

Hemlock now supports WoW Forever and Burning Crusade Classic, as well as Classic Era.

### New

- Two layouts. Hemlock asks which one you want the first time you visit a poison vendor.
- One button to craft everything: it buys the reagents that are missing for all your poisons, then each click crafts the next one.
- No more poison scan. Hemlock finds the poisons you can make by itself.
- The Poisons window no longer appears while you craft.
- You can choose which rank of a poison to make.
- Masque support.
- German translation.

### Removed

- The "Smart Poison Count" option.
- All slash commands, except `/hemlock`, which opens the options, and `/hemlock reset`, which erases everything Hemlock saved for your character.
- All libraries. Hemlock only uses the game's own functions.

## 1.1.4 and earlier

- Migrated to Ace3 and LibDropdown.
- Support for Classic.
- Confirmation popup before buying.
- Alternative icons for Wound Poison and Crippling Poison.
- Season of Discovery poisons.
