# Changelog

All notable changes to EasyFind: Notes Extension are documented in this file.

---

## [1.5.0] - 2026-12-31

### Added
- **Remove done lines**: a checklist's menu now has "Remove done lines", which takes every done line out at once after asking. A list that clears its ticks on a reset does not have it

---

## [1.4.2] - 2026-12-30

### Fixed
- **Undo**: Ctrl+Z now takes back the first edit you make after opening a note, and puts the cursor back where it was before the edit

---

## [1.4.1] - 2026-12-28

### Fixed
- **Reset to default**: "Reset to default" on the settings page now puts every setting of the page back, EasyFind's own note switches included (those need EasyFind 5.19.1 or later). Your key binding is left as it is

---

## [1.4.0] - 2026-12-25

### Added
- **Notes in the objective tracker**: right-click a note and pick Show in objective tracker, and it sits under your quests as a Notes section. A checklist shows the lines still open and how far along it is. Click its name to open the note; the fold buttons fold one note or the whole section. With Questie's tracker on, it sits under that one
- **Reagents as a checklist**: a recipe's Add to Note menu has Reagents as a checklist, for a new note with a line for each reagent and how many one craft takes (EasyFind 5.17.0 or later)
- **Quest lines**: a quest on a checklist reads as its link, in its difficulty color, and ticks itself once the quest is done
- **Links take clicks**: a link in a note acts on a click as it does in chat

### Changed
- **Auto-resize height**: a long note grows to 60% of the screen and scrolls from there

### Fixed
- **Blank checklist lines**: a quest or other line the game could not name showed blank. It now shows the name it was sent

---

## [1.3.0] - 2026-12-23

### Added
- **More checklist lines**: a currency amount, an achievement, and a mount, pet or toy collected tick themselves from what the game says. Add one from the menu that adds a line, or Shift-click it into the note

---

## [1.2.1] - 2026-12-09

### Fixed
- **Empty notes**: a note started and closed with nothing in it is removed

---

## [1.2.0] - 2026-12-02

### Changed
- **Settings page in sections**: "Show notes on" is one row of checkboxes, and the click that makes a note can be changed there (with EasyFind 5.9.0)

---

## [1.1.0] - 2026-11-23

### Added
- **EasyFind's note switches on this page**: where notes find you, notes on tooltips, names in chat and player menus, the Ctrl+right-click hint and prices sit under the window's own settings, so every notes setting is in one place (with EasyFind's next update)

### Fixed
- **Settings text**: the note color and situation chip rows use the same text size as the rest of the page

### Changed
- Marked up to date for WoW 12.1.7, so the game no longer lists it as out of date there

---

## [1.0.1] - 2026-11-22

### Fixed
- **Linked notes**: a note linked in chat names its owner in full in a session where the game gives no realm name, so a click on the link still asks the right player for it (with EasyFind 5.6.0)

---

## [1.0.0] - 2026-11-03

### Added
- **Notes as their own extension**: EasyFind's Notes, now an addon of its own; every note, checklist and setting you had carries over
- **Notes that know where they apply**: for places, activities, classes, targets and players, in tooltips, on names in chat, or opening by themselves
- **Checklists the game ticks**: item counts, quests, reputations, gold, levels, skills, lockouts and cooldowns, cleared on the reset you pick
- **Shopping lists**: items typed by name that tick once your bags hold enough, an Add item line under the list, prices and a total with the Auctionator extension, and Ctrl+click on a line to search it at the auction house
- **Windows**: each note in its own window, notes that open with the game's windows, reminders, tags, a trash with undo, and notes shared as links
