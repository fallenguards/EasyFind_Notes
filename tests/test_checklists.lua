-- Tests for Apps/Notes/Checklist.lua: a note's checkbox lines as its list.
-- The words are the note's text; each box line carries its id in a "line"
-- decoration and its fields (item, link, count) on note.list by that id.

local H = require("Harness")

local LINK5 = "|cff1eff00|Hitem:5::|h[Thing]|h|r"

local function Load()
    local env = H.newEnv()
    env._G = env
    local w = { bags = {}, bank = {}, stored = {}, resetLeft = 3600, region = 1, money = 0 }
    env.UnitName = function() return "Tester" end
    env.GetUnitName = function() return "Tester" end
    env.GetRealmName = function() return "Realm" end
    env.C_Item = {
        GetItemCount = function(id, withBank)
            return (w.bags[id] or 0) + (withBank and (w.bank[id] or 0) or 0)
        end,
        GetItemNameByID = function(id) return "Item" .. id end,
    }
    env.GetQuestResetTime = function() return w.resetLeft end
    env.GetCurrentRegion = function() return w.region end
    env.GetMoney = function() return w.money end
    env.date = os.date
    env.time = function(t) if t then return os.time(t) end return w.now or os.time() end
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    env.GetBuildInfo = function() return "12.0.5", "1", "", 120005 end
    H.loadModule("Shared/Caps.lua", env, ns)
    ns.StoredItemCounts = function(id) return w.stored[id] end
    local notesNS = { Context = {} }
    assert(loadfile(H.ADDON_ROOT .. "/Checklist.lua", "t", env))("EasyFind_Notes", notesNS)
    return notesNS.Checklist, w, env
end

local function NewNote(CK, scope)
    local note = { id = 1, body = "", decorations = {} }
    CK.Init(note)
    note.list.scope = scope or "account"
    return note
end

-- The body's line marks: "id@start" each, in order.
local function Marks(note)
    local out = {}
    for _, d in ipairs(note.decorations) do
        if d.kind == "line" then out[#out + 1] = d.id .. "@" .. d.startByte end
    end
    return table.concat(out, " ")
end

local function IDs(note)
    local out = {}
    for i, line in ipairs(note.list.lines) do out[i] = line.id end
    return table.concat(out, " ")
end

local tests = {}

-- The model's box glyphs are the editor's.
function tests.theBoxGlyphsAreTheEditors()
    local CK = Load()
    local f = assert(io.open(H.ADDON_ROOT .. "/Notes.lua", "rb"))
    local src = f:read("*a")
    f:close()
    local empty = assert(load("return " .. src:match("\nlocal CHECK_EMPTY_PREFIX = ([^\n]+)")))()
    local filled = assert(load("return " .. src:match("\nlocal CHECK_FILLED_PREFIX = ([^\n]+)")))()
    H.assertEq(CK.EMPTY, empty)
    H.assertEq(CK.FILLED, filled)
    H.assertEq(#CK.EMPTY, #CK.FILLED, "the same bytes long: a migration moves nothing")
end

function tests.handTicks_followTheListScope()
    local CK = Load()
    local note = NewNote(CK, "character")
    local line = CK.AppendLine(note, { text = "Repair" })
    CK.SetTicked(note, line, "A-Realm", true)
    H.assertTrue(CK.Ticked(note, line, "A-Realm"))
    H.assertFalse(CK.Ticked(note, line, "B-Realm"), "per character")
    note.list.scope = "account"
    CK.SetTicked(note, line, "A-Realm", true)
    H.assertTrue(CK.Ticked(note, line, "B-Realm"), "account wide")
end

function tests.itemLine_countsBagsBankAndOtherCharacters()
    local CK, w = Load()
    local note = NewNote(CK, "account")
    note.list.shopping = true
    local line = CK.AppendLine(note, { link = "item", item = 13468, target = 10 })
    w.bags[13468], w.bank[13468] = 4, 2
    w.stored[13468] = { ["Alt-Realm"] = { bags = 3, bank = 0 }, ["Tester-Realm"] = { bags = 4, bank = 2 } }
    local done, progress, detail = CK.LineState(note, line)
    H.assertFalse(done)
    H.assertEq(progress, "9/10")
    H.assertTrue(detail:find("Alt 3", 1, true) ~= nil, detail)
    w.bags[13468] = 5
    H.assertTrue((CK.LineState(note, line)))
end

function tests.itemLine_perCharacterListCountsOnlyThisCharacter()
    local CK, w = Load()
    local note = NewNote(CK, "character")
    note.list.shopping = true
    local line = CK.AppendLine(note, { link = "item", item = 1, target = 5 })
    w.bags[1] = 2
    w.stored[1] = { ["Alt-Realm"] = { bags = 9, bank = 0 } }
    local _, progress = CK.LineState(note, line)
    H.assertEq(progress, "2/5")
end

function tests.dailyReset_clearsTicksOnceAfterItPasses()
    local CK, w = Load()
    local note = NewNote(CK)
    note.list.reset.every = "daily"
    local line = CK.AppendLine(note, { text = "Daily quest" })
    local now = 1800000000
    w.resetLeft = 3600
    CK.SetTicked(note, line, "A-Realm", true)
    note.list.resetAt.account = now - 100
    H.assertFalse(CK.ApplyReset(note, now), "ticked after the last reset")
    H.assertTrue(CK.Ticked(note, line, "A-Realm"))
    -- An hour later the reset went by.
    w.resetLeft = 86400
    H.assertTrue(CK.ApplyReset(note, now + 3600))
    H.assertFalse(CK.Ticked(note, line, "A-Realm"))
end

function tests.weeklyReset_landsOnTheRegionWeekday()
    local CK, w = Load()
    local now = os.time({ year = 2026, month = 10, day = 15, hour = 12 })
    w.resetLeft = 3 * 3600
    w.region = 1
    local at = CK.LastReset({ every = "weekly" }, now)
    H.assertEq(os.date("!*t", at).wday, 3, "US: Tuesday")
    w.region = 3
    H.assertEq(os.date("!*t", CK.LastReset({ every = "weekly" }, now)).wday, 4, "EU: Wednesday")
end

function tests.chosenDays_lastPassedDayAndTime()
    local CK = Load()
    local now = os.time({ year = 2026, month = 10, day = 14, hour = 10 })
    local at = CK.LastReset({ every = "days", days = { [2] = true }, hour = 6, min = 0 }, now)
    local t = os.date("*t", at)
    H.assertEq(t.wday, 2)
    H.assertEq(t.hour, 6)
    H.assertTrue(at <= now)
end

function tests.board_listsEveryCharacterThatReadTheList()
    local CK, w = Load()
    local note = NewNote(CK, "character")
    note.list.shopping = true
    local line = CK.AppendLine(note, { link = "item", item = 1, target = 1 })
    w.bags[1] = 1
    CK.LineState(note, line)
    note.list.seen["Alt-Realm"] = { [line.id] = { p = "0/1" } }
    local chars = CK.Board(note)
    H.assertEq(#chars, 2)
    local done, progress = CK.BoardCell(note, line, "Alt-Realm")
    H.assertFalse(done)
    H.assertEq(progress, "0/1")
    H.assertTrue((CK.BoardCell(note, line, "Tester-Realm")))
end

function tests.linksBecomeLines()
    local CK = Load()
    local item = CK.LineFromLink("|cff1eff00|Hitem:13468::::|h[Black Lotus]|h|r")
    H.assertEq(item.item, 13468)
    H.assertNil(item.link, "ticked by hand: it came from the bags it would count")
    H.assertEq(CK.LineFromLink("|Hquest:4321:60|h[Quest]|h").quest, 4321)
    H.assertEq(CK.LineFromLink("|Hspell:18560:0|h[Mooncloth]|h").link, "cooldown")
    H.assertNil(CK.LineFromLink("plain words"))
end

function tests.goldLine_accountSumsTheLedger()
    local CK, w, env = Load()
    local note = NewNote(CK, "account")
    local line = CK.AppendLine(note, { link = "gold", target = 100 * 10000 })
    w.money = 40 * 10000
    env.EasyFindDB = { charGold = { ["Alt-Realm"] = 70 * 10000, ["Tester-Realm"] = 40 * 10000 } }
    local done, progress = CK.LineState(note, line)
    H.assertTrue(done)
    H.assertEq(progress, "110g/100g")
end

-- The words are the note: a line appended writes "box words" under the
-- last, marked with its id; the mark finds the line again.
function tests.appendLine_writesTheWordsAndMarksTheLine()
    local CK = Load()
    local note = NewNote(CK)
    local a = CK.AppendLine(note, { text = "Repair" })
    local b = CK.AppendLine(note, { link = "item", item = 7, target = 2 })
    H.assertEq(note.body, CK.EMPTY .. "Repair\n" .. CK.EMPTY .. "Item7 x2")
    H.assertEq(Marks(note), "1@1 2@" .. (#CK.EMPTY + #"Repair" + 2))
    H.assertEq(CK.LineAt(note, 1), a)
    H.assertEq(CK.LineAt(note, CK.LineStart(note, b.id)), b)
    H.assertEq(b.link, "item")
    H.assertEq(b.target, 2, "the count read back from the words")
    H.assertTrue(CK.Is(note))
    H.assertTrue(CK.IsList(note), "every line a box line")
    H.assertEq(CK.Preview(note), "CHECK_PREVIEW_FMT", "the list's own preview (its words, on the harness)")
    note.body = "Shopping\n" .. note.body
    for _, d in ipairs(note.decorations) do d.startByte, d.endByte = d.startByte + 9, d.endByte + 9 end
    CK.Reconcile(note)
    H.assertFalse(CK.IsList(note), "words above the lines: a note with a list in it")
end

-- Typing around the lines keeps their ids: the marks move with the words
-- as the editor shifts them; a line typed in between is new.
function tests.reconcile_keepsIdsThroughEdits()
    local CK = Load()
    local note = NewNote(CK)
    CK.AppendLine(note, { text = "A" })
    CK.AppendLine(note, { text = "B" })
    H.assertEq(IDs(note), "1 2")
    local bStart = CK.LineStart(note, 2)
    -- A new box line typed between A and B: B's mark moved past it.
    local inserted = CK.EMPTY .. "New\n"
    note.body = note.body:sub(1, bStart - 1) .. inserted .. note.body:sub(bStart)
    for _, d in ipairs(note.decorations) do
        if d.startByte >= bStart then d.startByte, d.endByte = d.startByte + #inserted, d.endByte + #inserted end
    end
    H.assertTrue(CK.Reconcile(note))
    H.assertEq(IDs(note), "1 3 2", "A and B keep their ids, the new line takes the next")
    H.assertEq(note.list.lines[2].text, "New")
    H.assertFalse(CK.Reconcile(note), "nothing changed: nothing to tell")
    -- Words added to B.
    note.body = note.body .. " done"
    H.assertTrue(CK.Reconcile(note))
    H.assertEq(note.list.lines[3].text, "B done")
end

function tests.reconcile_aLineGoneTakesItsTicks_aBoxMovedOffALineStartIsNoLine()
    local CK = Load()
    local note = NewNote(CK)
    local a = CK.AppendLine(note, { text = "A" })
    local b = CK.AppendLine(note, { text = "B" })
    CK.SetTicked(note, b, "X-Realm", true)
    -- B's line deleted from the body, its mark with it.
    local bStart = CK.LineStart(note, b.id)
    note.body = note.body:sub(1, bStart - 2)
    for i = #note.decorations, 1, -1 do
        if note.decorations[i].startByte >= bStart then table.remove(note.decorations, i) end
    end
    CK.Reconcile(note)
    H.assertEq(IDs(note), "1")
    H.assertNil(note.list.ticks.account[b.id], "its tick went with it")
    -- The newline before A's box gone: the box sits inside a line now.
    note.body = "Words " .. note.body
    for _, d in ipairs(note.decorations) do d.startByte, d.endByte = d.startByte + 6, d.endByte + 6 end
    CK.Reconcile(note)
    H.assertEq(IDs(note), "", "no box at a line's start: no line")
    H.assertEq(Marks(note), "", "its mark gone too")
    H.assertFalse(CK.Is(note))
    H.assertTrue(a ~= nil)
end

-- What the words say a line is.
function tests.readContent_linksCountsAndNames()
    local CK, _, env = Load()
    local note = NewNote(CK)
    note.body = CK.EMPTY .. LINK5 .. " x20\n" .. CK.EMPTY .. "Repair 2\n" .. CK.EMPTY .. "|Hquest:4321:60|h[Quest]|h\n"
        .. CK.EMPTY .. "|Hspell:18560:0|h[Mooncloth]|h"
    CK.Reconcile(note)
    local lines = note.list.lines
    H.assertEq(lines[1].item, 5)
    -- A checklist (a reminder, a list for someone) keeps a count as words,
    -- ticked by hand (2026-11-03).
    H.assertNil(lines[1].link, "a checklist's count stays words")
    H.assertNil(lines[1].target)
    H.assertNil(lines[1].text)
    H.assertEq(lines[2].text, "Repair 2", "plain words stay as typed, number and all")
    H.assertNil(lines[2].target)
    H.assertEq(lines[3].link, "quest")
    H.assertEq(lines[3].quest, 4321)
    H.assertNil(lines[4].link, "a spell's link is words; a cooldown is tracked on purpose")
    -- A shopping list counts toward it.
    note.list.shopping = true
    CK.Reconcile(note)
    H.assertEq(lines[1].link, "item", "a count after a link: counted toward it")
    H.assertEq(lines[1].target, 20)
    -- The link's count changed in the words.
    note.body = note.body:gsub("x20", "x7")
    CK.Reconcile(note)
    H.assertEq(lines[1].target, 7)
    -- The link taken out, the item's plain name left: still the item.
    local plain = CK.EMPTY .. "Item5 x3"
    local firstLen = note.body:find("\n", 1, true) - 1
    note.body = plain .. note.body:sub(firstLen + 1)
    local shift = #plain - firstLen
    for _, d in ipairs(note.decorations) do
        if d.startByte > 1 then d.startByte, d.endByte = d.startByte + shift, d.endByte + shift end
    end
    CK.Reconcile(note)
    H.assertEq(lines[1].item, 5, "its own name typed plain keeps the item")
    H.assertEq(lines[1].target, 3)
    H.assertTrue(env ~= nil)
end

function tests.readContent_aListOfItemsLooksNamesUpOnceSettled()
    local CK, _, env = Load()
    local ids = { ["Linen Cloak"] = 2589, ["Net-o-Matic 5000"] = 4 }
    env.C_Item.GetItemInfoInstant = function(name) return ids[name] end
    local note = NewNote(CK)
    note.list.source = { ext = "Shop", key = "k" }
    env.EasyFind._ns.ChecklistLinks = { Shop = { items = true } }
    note.body = CK.EMPTY .. "Linen Cloak x20\n" .. CK.EMPTY .. "Net-o-Matic 5000\n" .. CK.EMPTY .. "Mystery 3"
    CK.Reconcile(note)
    local lines = note.list.lines
    H.assertEq(lines[1].text, "Linen Cloak", "while typing: words and a count")
    H.assertEq(lines[1].target, 20)
    CK.Reconcile(note, true)
    H.assertEq(lines[1].item, 2589, "settled: the item named")
    H.assertEq(lines[1].link, "item")
    H.assertEq(lines[1].target, 20)
    H.assertEq(lines[2].item, 4, "a name ending in a number is the item")
    H.assertNil(lines[2].target)
    H.assertEq(lines[3].text, "Mystery", "an unknown name keeps its count")
    H.assertEq(lines[3].target, 3)
end

function tests.readContent_aTrackedLineKeepsItsLink_theWordsRenameIt()
    local CK = Load()
    local note = NewNote(CK)
    local q = CK.AppendLine(note, { link = "quest", quest = 9, text = "Quest" })
    H.assertEq(note.body, CK.EMPTY .. "|cffffff00|Hquest:9:0|h[Quest]|h|r", "written as the game links a quest")
    H.assertEq(q.text, "Quest", "its name read back out of the link")
    note.body = CK.EMPTY .. "Quest, the hard part"
    CK.Reconcile(note)
    H.assertEq(q.link, "quest")
    H.assertEq(q.quest, 9)
    H.assertEq(q.text, "Quest, the hard part")
    H.assertEq(CK.LineName(q), "Quest, the hard part")
end

function tests.lineLabel_drawsItemsAndSpellsAsTheirLinks()
    local CK, _, env = Load()
    env.EasyFind._ns.Utils.HexColorNames = function(s) return (s:gsub("|cnIQ4:", "|cffa335ee")) end
    env.C_Item.GetItemInfo = function(id) if id == 7 then return "Item7", "|cnIQ4:|Hitem:7::|h[Item7]|h|r" end end
    env.C_Spell = { GetSpellLink = function(id) return "|cff71d5ff|Hspell:" .. id .. "|h[Spell]|h|r" end }
    H.assertEq(CK.LineLabel({ item = 7 }), "|cffa335ee|Hitem:7::|h[Item7]|h|r", "an item as its link, quality in hex")
    H.assertEq(CK.LineLabel({ link = "cooldown", spell = 3 }), "|cff71d5ff|Hspell:3|h[Spell]|h|r")
    H.assertEq(CK.LineLabel({ item = 8 }), "Item8", "not in the cache yet: its name")
    H.assertEq(CK.LineLabel({ item = 7, text = "Mine" }), "Mine", "a renamed line keeps its words")
end

-- Every way a count is written after or before the words (2026-10-26).
function tests.splitCount_readsEveryForm()
    local CK = Load()
    for _, typed in ipairs({ "Linen Cloak x20", "Linen Cloak X20", "Linen Cloak x 20", "Linen Cloak*20", "Linen Cloak * 20",
        "Linen Cloak 20", "20x Linen Cloak", "20 x Linen Cloak", "20* Linen Cloak", "20 Linen Cloak", "Linen Cloak \195\15120" }) do
        local words, n = CK.SplitCount(typed)
        H.assertEq(words, "Linen Cloak", typed)
        H.assertEq(n, 20, typed)
    end
    for _, typed in ipairs({ LINK5 .. "x20", LINK5 .. " x20", LINK5 .. " 20", LINK5 .. "*20", "20x" .. LINK5, "20 " .. LINK5 }) do
        local words, n = CK.SplitCount(typed)
        H.assertEq(words, LINK5, typed)
        H.assertEq(n, 20, typed)
    end
    H.assertEq(select(2, CK.SplitCount("Onyx x3")), 3)
    H.assertEq((CK.SplitCount("Onyx x3")), "Onyx", "a name ending in x keeps it")
    H.assertEq(select(2, CK.SplitCount("Linen Cloak")), nil)
    H.assertEq(select(2, CK.SplitCount("20")), nil, "a number alone is the words")
    H.assertEq(select(2, CK.SplitCount("Bandage 0")), nil, "no count of 0")
end

function tests.setCount_givesOrTakesTheCount_pickedTextIsTheItemsLink()
    local CK = Load()
    local line = { item = 1 }
    CK.SetCount(line, 4)
    H.assertEq(line.link, "item")
    H.assertEq(line.target, 4)
    H.assertEq(CK.EditText(line), "Item1 x4", "typed as its name and count")
    CK.SetCount(line, 0)
    H.assertEq(line.link, nil)
    H.assertEq(line.target, nil)
    H.assertFalse(CK.HasCount({ link = "gold", target = 100 }), "gold keeps its own menu")
    H.assertEq(CK.PickedText("lin x3", 9), "Item9 x3", "the pick's words, the count kept")
end

-- A note linked to an extension's list (an Auctionator shopping list,
-- 2026-10-26): the list's entries in, matched by ref, ticks kept; the
-- body is then the lines.
function tests.linked_entriesComeInByRef()
    local CK = Load()
    local note = NewNote(CK, "account")
    note.list.shopping = true
    local changed = CK.SyncLinked(note, {
        { ref = "\"Linen Cloth\";;;;;;;;;;;;;;20", line = { link = "item", item = 2589, target = 20 } },
        { ref = "Dust", line = { text = "Dust" } },
    })
    H.assertTrue(changed)
    local lines = note.list.lines
    H.assertEq(#lines, 2)
    H.assertEq(lines[1].target, 20, "the entry's amount is the line's target")
    H.assertEq(lines[2].text, "Dust")
    H.assertEq(note.body, CK.EMPTY .. "Item2589 x20\n" .. CK.EMPTY .. "Dust", "the body is the lines")
    H.assertEq(Marks(note), "1@1 2@" .. (#CK.EMPTY + #"Item2589 x20" + 2))
    -- Ticked by hand, then the list again unchanged: nothing moves.
    CK.SetTicked(note, lines[2], "A-Realm", true)
    local dustID = lines[2].id
    H.assertFalse(CK.SyncLinked(note, {
        { ref = "\"Linen Cloth\";;;;;;;;;;;;;;20", line = { link = "item", item = 2589, target = 20 } },
        { ref = "Dust", line = { text = "Dust" } },
    }), "the same list changes nothing")
    H.assertTrue(CK.Ticked(note, note.list.lines[2], "A-Realm"), "the tick stays")
    H.assertEq(note.list.lines[2].id, dustID)
end

function tests.linked_aChangedListMovesAddsAndDrops()
    local CK = Load()
    local note = NewNote(CK, "account")
    CK.SyncLinked(note, { { ref = "A", line = { text = "A" } }, { ref = "B", line = { text = "B" } } })
    local b = note.list.lines[2]
    CK.SetTicked(note, note.list.lines[1], "A-Realm", true)
    local aID = note.list.lines[1].id
    -- Typed here, not in the list yet: it stays, after the list's lines.
    CK.AppendLine(note, { text = "Mine" })
    CK.SyncLinked(note, { { ref = "B", line = { text = "B", target = 5 } }, { ref = "C", line = { text = "C" } } })
    local names = {}
    for i, line in ipairs(note.list.lines) do names[i] = line.text end
    H.assertEq(table.concat(names, " "), "B C Mine", "B first, C new, A gone, the pending line kept")
    H.assertTrue(note.list.lines[1] == b, "B keeps its line")
    H.assertEq(b.target, 5, "and takes the entry's fields")
    H.assertNil((note.list.ticks.account or {})[aID], "a dropped line's tick goes with it")
    H.assertEq(note.body, CK.EMPTY .. "B x5\n" .. CK.EMPTY .. "C\n" .. CK.EMPTY .. "Mine", "the body is the lines, a count in the words")
end

-- Notes of the old checklist kind become text, their lines as box lines
-- with their ids and ticks; a box ticked in the words opens, its tick on
-- the list.
function tests.migrate_theOldKindAndTickedBoxes()
    local CK = Load()
    local old = { id = 1, kind = "checklist", body = "Item7\nRepair",
        list = { scope = "account", lines = { { id = 4, link = "item", item = 7, target = 2 }, { id = 9, text = "Repair" } },
                 ticks = { account = { [9] = true } }, seen = {}, resetAt = {}, nextLine = 10, reset = { every = "never" } } }
    H.assertTrue(CK.Migrate(old, "Me-Realm"))
    H.assertNil(old.kind)
    H.assertEq(old.body, CK.EMPTY .. "Item7 x2\n" .. CK.EMPTY .. "Repair")
    H.assertEq(IDs(old), "4 9", "the ids stay")
    H.assertTrue(CK.Ticked(old, old.list.lines[2], "Me-Realm"), "the tick stays")
    H.assertFalse(CK.Migrate(old, "Me-Realm"), "done once")
    local ticked = { id = 2, body = CK.FILLED .. "Done\n" .. CK.EMPTY .. "Open\nwords " .. CK.FILLED .. "not a box",
        decorations = { { kind = "strike", startByte = 5, endByte = 9 } } }
    H.assertTrue(CK.Migrate(ticked, "Me-Realm"))
    H.assertEq(ticked.body, CK.EMPTY .. "Done\n" .. CK.EMPTY .. "Open\nwords " .. CK.EMPTY .. "not a box", "every ticked glyph opens")
    H.assertEq(IDs(ticked), "1 2", "two lines; the glyph inside words is none")
    H.assertTrue(CK.Ticked(ticked, ticked.list.lines[1], "Me-Realm"), "the first was ticked")
    H.assertFalse(CK.Ticked(ticked, ticked.list.lines[2], "Me-Realm"))
    H.assertEq(#ticked.decorations, 2, "the tick's strike went; two line marks stand")
end

-- Undo brought a list's line marks back without their ids (Era, 2026-11-02):
-- every line read as one with no id, and each repaint threw "table index is
-- nil" writing its seen state. A mark with no id takes a new one; a line
-- with none is dropped for the line its mark now names.
function tests.reconcile_givesAMarkWithoutAnIdANewOne()
    local CK = Load()
    local note = NewNote(CK)
    note.list.shopping = true
    note.body = CK.EMPTY .. LINK5 .. " x3\n" .. CK.EMPTY .. "Repair"
    CK.Reconcile(note)
    H.assertEq(IDs(note), "1 2")
    for _, d in ipairs(note.decorations) do d.id = nil end
    note.list.lines[1].id = nil
    H.assertNil(CK.LineAt(note, 1), "a mark with no id names no line")
    H.assertTrue(CK.Reconcile(note), "the marks were mended")
    H.assertEq(Marks(note), "3@1 4@" .. (#CK.EMPTY + #LINK5 + #" x3\n" + 1), "new ids, in order")
    H.assertEq(IDs(note), "3 4")
    local line = CK.LineAt(note, 1)
    H.assertEq(line.item, 5, "the line reads its words again")
    H.assertEq(line.target, 3)
    CK.LineState(note, line)
end

-- A copy of a note's decorations keeps every field, a line mark's id with it.
function tests.notesCopiesOfDecorationsKeepEveryField()
    local f = assert(io.open(H.ADDON_ROOT .. "/Notes.lua", "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    H.assertNil(src:find("{ kind = d.kind, startByte = d.startByte", 1, true), "a copy that names its fields drops the id")
    local s = assert(src:find("function Fmt.CopyDecorations(src, into)", 1, true))
    local e = select(2, assert(src:find("\nend\n", s, true)))
    local Fmt = {}
    assert(load(src:sub(s, e), "=CopyDecorations", "t", setmetatable({ Fmt = Fmt }, { __index = _G })))()
    local from = { { kind = "line", id = 7, startByte = 1, endByte = 4 }, { kind = "color", startByte = 5, endByte = 9, r = 1, g = 0, b = 0 } }
    local copy = Fmt.CopyDecorations(from, {})
    H.assertEq(copy[1].id, 7)
    H.assertEq(copy[2].r, 1)
    H.assertTrue(copy[1] ~= from[1], "its own tables")
    H.assertTrue(src:find("Fmt.CopyDecorations(state.decos, decos)", 1, true) ~= nil, "undo and redo restore whole marks")
end

-- What a line is called as typed, for an item the client cannot name yet
-- (Hearthstone, known to the catalog only, left the Auctionator list,
-- 2026-11-03): the words, a link's bracketed name, never its count.
function tests.lineWords_asTyped_aLinksName_noCount()
    local CK = Load()
    local note = NewNote(CK)
    note.body = CK.EMPTY .. "Hearthstone\n" .. CK.EMPTY .. LINK5 .. " x2\n" .. CK.EMPTY
    CK.Reconcile(note)
    local lines = note.list.lines
    H.assertEq(#lines, 3)
    H.assertEq(CK.LineWords(note, lines[1]), "Hearthstone")
    H.assertEq(CK.LineWords(note, lines[2]), "Thing", "a link's name")
    H.assertNil(CK.LineWords(note, lines[3]), "an empty line has none")
    local src = assert(io.open(H.ADDON_ROOT .. "/Notes.lua", "rb")):read("*a")
    H.assertTrue(src:find("local name = line.item and (C_Item.GetItemNameByID(line.item) or CK.LineWords(note, line))", 1, true) ~= nil,
        "an extension hears the name: the client's, else as typed")
end

-- A collection, a currency or an achievement: what the game says, by link or name.
local function Collections(env)
    local w = { currency = { [1792] = { name = "Honor", quantity = 1200, iconFileID = 1 } },
                earned = { [6] = true }, criteria = { [7] = { true, false, true } },
                mounts = { [1] = { "Swift Steed", 458, true }, [2] = { "Sky Golem", 134359, false } },
                pets = { [39] = { "Mechanical Squirrel", 1, 3 } }, toys = { [44430] = true, [1973] = false } }
    env.C_CurrencyInfo = { GetCurrencyInfo = function(id) return w.currency[id] end }
    env.GetAchievementInfo = function(a, b)
        if b then return nil end
        return a, "Achievement " .. a, 10, w.earned[a] == true, nil, nil, nil, nil, nil, 100 + a
    end
    env.GetAchievementNumCriteria = function(id) return w.criteria[id] and #w.criteria[id] or 0 end
    env.GetAchievementCriteriaInfo = function(id, i) return "c", 0, w.criteria[id][i] end
    env.GetCategoryList = function() return { 92 } end
    env.GetCategoryNumAchievements = function() return 0 end
    env.C_MountJournal = {
        GetMountInfoByID = function(id)
            local m = w.mounts[id]
            if not m then return nil end
            return m[1], m[2], 5, false, true, 0, false, false, nil, false, m[3]
        end,
        GetMountIDs = function() return { 1, 2 } end,
        GetMountFromSpell = function(spell) return spell == 458 and 1 or nil end,
    }
    env.C_PetJournal = {
        GetPetInfoBySpeciesID = function(id) return w.pets[id] and w.pets[id][1], 9 end,
        GetNumCollectedInfo = function(id) local p = w.pets[id] return p and p[2] or 0, p and p[3] or 3 end,
        FindPetIDByName = function(name) return name == "Mechanical Squirrel" and 39 or nil end,
    }
    w.toyNames = {}
    env.C_ToyBox = { GetToyInfo = function(id) if w.toys[id] ~= nil then return id, w.toyNames[id] end end }
    env.PlayerHasToy = function(id) return w.toys[id] == true end
    return w
end

function tests.newLinks_fromTheirGameLinks()
    local CK, _, env = Load()
    Collections(env)
    H.assertEq(CK.LineFromLink("|Hachievement:6:0000|h[Level 10]|h").achievement, 6)
    H.assertEq(CK.LineFromLink("|Hcurrency:1792:0|h[Honor]|h").currency, 1792)
    H.assertEq(CK.LineFromLink("|Hbattlepet:39:1:0:0|h[Squirrel]|h").pet, 39)
    local mount = CK.LineFromLink("|Hspell:458:0|h[Swift Steed]|h")
    H.assertEq(mount.link, "mount", "the mount journal's spell is the mount")
    H.assertEq(mount.mount, 1)
    H.assertEq(CK.LineFromLink("|Hspell:18560:0|h[Mooncloth]|h").link, "cooldown", "any other spell a cooldown")
end

function tests.newLinks_theirStates()
    local CK, _, env = Load()
    local w = Collections(env)
    local note = NewNote(CK, "character")
    local cur = CK.AppendLine(note, { link = "currency", currency = 1792, target = 1500 })
    local done, progress = CK.LineState(note, cur)
    H.assertFalse(done)
    H.assertEq(progress, "1200/1500")
    w.currency[1792].quantity = 1500
    H.assertTrue((CK.LineState(note, cur)))
    H.assertTrue((CK.LineState(note, CK.AppendLine(note, { link = "achievement", achievement = 6 }))))
    local partial = CK.AppendLine(note, { link = "achievement", achievement = 7 })
    done, progress = CK.LineState(note, partial)
    H.assertFalse(done)
    H.assertEq(progress, "2/3", "criteria met so far")
    H.assertTrue((CK.LineState(note, CK.AppendLine(note, { link = "mount", mount = 1 }))))
    H.assertFalse((CK.LineState(note, CK.AppendLine(note, { link = "mount", mount = 2 }))))
    done, progress = CK.LineState(note, CK.AppendLine(note, { link = "pet", pet = 39 }))
    H.assertTrue(done)
    H.assertEq(progress, "1/3", "a pet one can hold several of")
    H.assertTrue((CK.LineState(note, CK.AppendLine(note, { link = "toy", toy = 44430 }))))
    H.assertFalse((CK.LineState(note, CK.AppendLine(note, { link = "toy", toy = 1973 }))))
    H.assertEq(CK.LineName(cur), "Honor")
end

function tests.toyLine_namedByTheToyBox_anUnloadedItemAskedFor()
    local CK, _, env = Load()
    local w = Collections(env)
    local asked = {}
    env.C_Item.GetItemNameByID = function() return nil end
    env.C_Item.RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end
    w.toyNames[44430] = "Toy Train Set"
    H.assertEq(CK.LineName({ link = "toy", toy = 44430 }), "Toy Train Set", "the toy box's name")
    H.assertEq(#asked, 0, "nothing to load")
    H.assertEq(CK.LineName({ link = "toy", toy = 1973 }), "item:1973", "a stand-in while it loads")
    H.assertEq(asked[1], 1973, "and asked for, to draw again when it comes")
end

function tests.newLinks_keptThroughEdits_aToyInAChecklistOnly()
    local CK, _, env = Load()
    Collections(env)
    local note = NewNote(CK)
    note.body = CK.EMPTY .. "|Hachievement:6:0000|h[Level 10]|h\n" .. CK.EMPTY .. "|cffffffff|Hitem:44430::|h[Toy]|h|r"
    CK.Reconcile(note)
    local lines = note.list.lines
    H.assertEq(lines[1].link, "achievement")
    H.assertEq(lines[1].achievement, 6, "the id survives the words")
    H.assertEq(lines[2].link, "toy", "a toy in a checklist ticks once collected")
    H.assertEq(lines[2].toy, 44430)
    note.list.shopping = true
    note.body = CK.EMPTY .. "|cffffffff|Hitem:44430::|h[Toy]|h|r x1"
    CK.Reconcile(note)
    H.assertEq(note.list.lines[1].item, 44430, "a shopping list buys the toy: an item")
end

function tests.collectByName_mountPetToy()
    local CK, _, env = Load()
    Collections(env)
    env.C_Item.GetItemInfoInstant = function(name) return name == "Toy Train Set" and 44430 or nil end
    H.assertEq(CK.CollectByName("swift steed").mount, 1, "a mount, any case")
    H.assertEq(CK.CollectByName("Mechanical Squirrel").pet, 39)
    H.assertEq(CK.CollectByName("Toy Train Set").toy, 44430)
    H.assertNil(CK.CollectByName("Nothing Like It"))
    H.assertEq(CK.AchievementByName("6"), 6, "an id")
end

-- An extension's list may hold the kinds the game ticks: a mount line
-- keeps its mount through a sync, and an item line still syncs beside it.
function tests.aLinkedList_carriesGameTickedKinds()
    local CK = Load()
    local note = NewNote(CK)
    CK.SyncLinked(note, {
        { ref = "mountID:77", line = { link = "mount", mount = 77 } },
        { ref = "achievementID:9", line = { link = "achievement", achievement = 9 } },
        { ref = "itemID:5", line = { link = "item", item = 5, target = 2 } },
    })
    local lines = note.list.lines
    H.assertEq(#lines, 3)
    H.assertEq(lines[1].link, "mount")
    H.assertEq(lines[1].mount, 77, "the mount rides along")
    H.assertEq(lines[2].achievement, 9)
    H.assertEq(lines[3].item, 5)
    CK.SyncLinked(note, { { ref = "achievementID:9", line = { link = "achievement", achievement = 9 } } })
    H.assertEq(#note.list.lines, 1, "what left the list leaves the note")
    H.assertEq(note.list.lines[1].achievement, 9)
end

-- A quest outside the log: the game answers an empty title, so the line
-- shows the name it was given (a list from another extension).
function tests.aQuestTheGameCannotName_showsTheNameItWasGiven()
    local CK, _, env = Load()
    env.C_QuestLog = { GetTitleForQuestID = function(id) return id == 5 and "Known Quest" or "" end }
    local named = CK.LINKS.quest.Name
    H.assertEq(named({ quest = 5 }), "Known Quest", "the game's own title")
    H.assertEq(named({ quest = 6, text = "Hidden Enemies" }), "Hidden Enemies", "an empty title is no title")
    H.assertEq(named({ quest = 6 }), "quest:6", "a stand-in with neither")
    local note = NewNote(CK)
    CK.SyncLinked(note, { { ref = "questID:6", line = { link = "quest", quest = 6, text = "Hidden Enemies" } } })
    H.assertTrue(note.body:find("Hidden Enemies", 1, true) ~= nil, "the note's words hold the name: " .. note.body)
end

-- A quest line draws as the game links a quest: in brackets, in its
-- difficulty's color where its level is known, and reads back whole.
function tests.aQuestLine_isItsGameLink_coloredByDifficulty()
    local CK, _, env = Load()
    env.GetQuestDifficultyColor = function(level)
        if level >= 40 then return { r = 1, g = 0.1, b = 0.1 } end
        return { r = 0.25, g = 0.75, b = 0.25 }
    end
    H.assertEq(CK.LineLabel({ link = "quest", quest = 910, text = "Down at the Docks", level = 10 }),
        "|cff40bf40|Hquest:910:10|h[Down at the Docks]|h|r", "an easy quest in green")
    H.assertEq(CK.LineLabel({ link = "quest", quest = 911, text = "Hard One", level = 45 }),
        "|cffff1a1a|Hquest:911:45|h[Hard One]|h|r")
    H.assertEq(CK.LineLabel({ link = "quest", quest = 912, text = "No Level" }),
        "|cffffff00|Hquest:912:0|h[No Level]|h|r", "no level known: the game's yellow")
    env.C_QuestLog = { GetQuestDifficultyLevel = function() return 12 end, GetTitleForQuestID = function() return "" end }
    H.assertEq(CK.LineLabel({ link = "quest", quest = 913, text = "The Game's Level" }),
        "|cff40bf40|Hquest:913:12|h[The Game's Level]|h|r", "the game's level where the line has none")
    local note = NewNote(CK)
    CK.SyncLinked(note, { { ref = "q", line = { link = "quest", quest = 910, text = "Down at the Docks", level = 10 } } })
    H.assertEq(note.body, CK.EMPTY .. "|cff40bf40|Hquest:910:10|h[Down at the Docks]|h|r")
    CK.Reconcile(note)
    local line = note.list.lines[1]
    H.assertEq(line.quest, 910)
    H.assertEq(line.level, 10, "the level read back from the link")
    H.assertEq(line.text, "Down at the Docks", "and the name")
    H.assertEq(CK.LineName(line), "Down at the Docks", "a plain name for what reads one")
end

-- WoW Forever's quest links carry level 0: the line keeps its own level
-- through a read, so its color stays.
function tests.aQuestLine_onForever_linksLevelZero_keepsItsLevel()
    local CK, _, env = Load()
    env.EasyFind._ns.Caps.forever = true
    env.GetQuestDifficultyColor = function() return { r = 0.25, g = 0.75, b = 0.25 } end
    local note = NewNote(CK)
    CK.SyncLinked(note, { { ref = "q", line = { link = "quest", quest = 910, text = "Down at the Docks", level = 10 } } })
    H.assertEq(note.body, CK.EMPTY .. "|cff40bf40|Hquest:910:0|h[Down at the Docks]|h|r", "level 0 in the link, the color kept")
    CK.Reconcile(note)
    H.assertEq(note.list.lines[1].level, 10, "the line's own level stays")
    H.assertEq(CK.LineLabel(note.list.lines[1]), "|cff40bf40|Hquest:910:0|h[Down at the Docks]|h|r")
end

-- Whatever shape of line an extension's list sends, and whatever the game
-- then knows of it, the note's words for the line are never empty: a row of
-- bare checkboxes says nothing.
function tests.aLinkedList_neverWritesABlankLine()
    for _, answer in ipairs({ "nothing", "empty" }) do
        local CK, _, env = Load()
        local function Game() if answer == "empty" then return "" end end
        local function Second() if answer == "empty" then return 1, "" end end
        env.C_Item.GetItemNameByID = Game
        env.C_Item.RequestLoadItemDataByID = function() end
        env.C_QuestLog = { GetTitleForQuestID = Game }
        env.GetAchievementInfo = Second
        env.C_MountJournal = { GetMountInfoByID = Game }
        env.C_PetJournal = { GetPetInfoBySpeciesID = Game }
        env.C_ToyBox = { GetToyInfo = Second }
        local note = NewNote(CK)
        local sent = {
            { ref = "a", line = { text = "A plain line" } },
            { ref = "b", line = { link = "item", item = 9001, target = 3 } },
            { ref = "c", line = { link = "item", item = 9002 } },
            { ref = "d", line = { link = "quest", quest = 9003, text = "Hidden Enemies" } },
            { ref = "e", line = { link = "quest", quest = 9004 } },
            { ref = "f", line = { link = "achievement", achievement = 9005 } },
            { ref = "g", line = { link = "mount", mount = 9006 } },
            { ref = "h", line = { link = "pet", pet = 9007 } },
            { ref = "i", line = { link = "toy", toy = 9008 } },
        }
        CK.SyncLinked(note, sent)
        local n = 0
        for words in (note.body .. "\n"):gmatch("(.-)\n") do
            n = n + 1
            local rest = words:sub(#CK.EMPTY + 1)
            H.assertTrue(rest:gsub("%s", "") ~= "", "line " .. n .. " has no words with the game answering " .. answer
                .. ": [" .. words .. "]")
        end
        H.assertEq(n, #sent, "a line each")
        CK.Reconcile(note)
        H.assertEq(#note.list.lines, #sent, "still a line each once read back")
        for i, line in ipairs(note.list.lines) do
            H.assertTrue(CK.LineName(line) ~= "", "line " .. i .. " reads back with a name")
        end
        H.assertEq(CK.LineName(note.list.lines[4]), "Hidden Enemies", "the name an extension sent stands")
    end
end

-- No kind of line is ever blank: with the game answering nothing, and
-- with it answering an empty name, each kind still says something.
function tests.everyKind_namesALineTheGameCannotName()
    local LINES = {
        item = { link = "item", item = 9001, target = 2 }, quest = { link = "quest", quest = 9002 },
        rep = { link = "rep", faction = 9003 }, gold = { link = "gold", target = 100 },
        level = { link = "level", target = 40 }, skill = { link = "skill" }, lockout = { link = "lockout" },
        cooldown = { link = "cooldown", spell = 9004 }, currency = { link = "currency", currency = 9005 },
        achievement = { link = "achievement", achievement = 9006 }, mount = { link = "mount", mount = 9007 },
        pet = { link = "pet", pet = 9008 }, toy = { link = "toy", toy = 9009 },
    }
    for _, answer in ipairs({ "nothing", "empty" }) do
        local CK, _, env = Load()
        local function Game() if answer == "empty" then return "" end end
        local function Second() if answer == "empty" then return 1, "" end end
        env.C_Item.GetItemNameByID = Game
        env.C_Item.RequestLoadItemDataByID = function() end
        env.C_QuestLog = { GetTitleForQuestID = Game }
        env.C_Spell = { GetSpellName = Game }
        env.C_CurrencyInfo = { GetCurrencyInfo = function() return answer == "empty" and { name = "" } or nil end }
        env.GetAchievementInfo = Second
        env.C_MountJournal = { GetMountInfoByID = Game }
        env.C_PetJournal = { GetPetInfoBySpeciesID = Game }
        env.C_ToyBox = { GetToyInfo = Second }
        local seen = 0
        for _, kind in ipairs(CK.LINK_ORDER) do
            local line = LINES[kind]
            H.assertTrue(line ~= nil, "a kind this test has no line for: " .. kind)
            local ok, name = pcall(CK.LINKS[kind].Name, line)
            H.assertTrue(ok and type(name) == "string" and name ~= "",
                kind .. " with the game answering " .. answer .. ": " .. tostring(name))
            H.assertTrue(CK.LineName(line) ~= "", kind .. " as the line draws it")
            seen = seen + 1
        end
        H.assertEq(seen, #CK.LINK_ORDER)
    end
end

local pass, fail, failures = H.runSuite("Checklists", tests)
return { pass = pass, fail = fail, failures = failures }
