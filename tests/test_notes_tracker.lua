-- Tracker.lua: the notes a player put with the tracked quests. What the
-- block says for each note, the switch, and the block's frame coming and
-- going with them.
local H = require("Harness")

local function FakeFrame(env, kind)
    local f = { shown = true, kind = kind, points = {}, scripts = {}, events = {}, kids = {} }
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    function f:SetHeight(h) self.h = h end
    function f:GetHeight() return self.h or 0 end
    function f:SetWidth(w) self.w = w end
    function f:GetWidth() return self.w or 0 end
    function f:ClearAllPoints() self.points = {} end
    function f:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:SetClampedToScreen() end
    function f:SetAllPoints(to) self.allPoints = to end
    function f:SetShown(on) self.shown = on and true or false end
    function f:EnableMouse() end
    function f:SetSize(wide, tall) self.w, self.h = wide, tall end
    function f:SetHighlightTexture(tex) self.highlight = tex end
    function f:SetNormalTexture(tex) self.normalTex = tex end
    function f:SetPushedTexture(tex) self.pushedTex = tex end
    function f:SetNormalAtlas(atlas) self.normalAtlas = atlas end
    function f:SetPushedAtlas(atlas) self.pushedAtlas = atlas end
    function f:SetHighlightAtlas(atlas) self.highlightAtlas = atlas end
    function f:CreateTexture()
        local t = FakeFrame(env, "Texture")
        function t:SetTexture(tex) self.tex, self.atlas = tex, nil end
        function t:SetAtlas(atlas) self.atlas, self.tex = atlas, nil end
        function t:SetTexCoord() end
        return t
    end
    function f:IsMouseEnabled() return self.mouse == true end
    function f:IsMouseOver() return self.over == true end
    function f:SetAlpha(a) self.alpha = a end
    function f:GetAlpha() return self.alpha or 1 end
    function f:GetParent() return self.parent end
    function f:HookScript(name, fn)
        self.hooks = self.hooks or {}
        self.hooks[name] = fn
    end
    function f:GetName() return self.name end
    function f:GetLeft() return self.left or 0 end
    function f:RegisterForClicks(...) self.clicks = { ... } end
    function f:GetEffectiveScale() return 1 end
    function f:GetRegions() end
    function f:GetChildren() end
    function f:IsObjectType(kind) return self.kind == kind end
    function f:CreateFontString()
        local t = FakeFrame(env, "FontString")
        env.madeTexts = env.madeTexts or {}
        env.madeTexts[#env.madeTexts + 1] = t
        function t:SetText(s) self.text = s end
        function t:SetJustifyH() end
        function t:SetWordWrap() end
        function t:SetTextColor(r, g, b) self.color = { r, g, b } end
        function t:SetFont(file, size, flags) self.font = { file, size, flags } end
        function t:SetFontObject(name) self.font = { name } end
        function t:GetStringWidth() return #(self.text or "") * 6 end
        -- One line of words is as tall as its font.
        function t:GetStringHeight() return self.font and self.font[2] or 12 end
        return t
    end
    return f
end

local function Load()
    local env = H.newEnv()
    env._G = env
    env.UnitName = function() return "Tester" end
    env.GetUnitName = function() return "Tester" end
    env.GetRealmName = function() return "Realm" end
    env.C_Item = { GetItemCount = function() return 0 end, GetItemNameByID = function(id) return "Item" .. id end }
    env.GetQuestResetTime = function() return 3600 end
    env.GetCurrentRegion = function() return 1 end
    env.GetMoney = function() return 0 end
    env.date, env.time = os.date, os.time
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    env.GetBuildInfo = function() return "12.0.5", "1", "", 120005 end
    H.loadModule("Shared/Caps.lua", env, ns)
    env.madeTexts = {}
    local w = { store = {}, opened = nil, made = {}, pieces = {}, texts = env.madeTexts, timers = {} }
    -- What the game would run by now: every timer set, and those they set.
    function w.Run()
        while #w.timers > 0 do table.remove(w.timers, 1)() end
    end
    -- The block's frame, its header row, a note's row, a tracker's watch.
    function w.Block() return w.made[1] end
    function w.Rows()
        local rows = {}
        for _, made in ipairs(w.made) do
            -- The block's own rows (they carry words), not the fold button on each nor the frame over a line.
            if made.kind == "Button" and made.parent == w.made[1] and made.text then rows[#rows + 1] = made end
        end
        return rows[1], rows[2], rows
    end
    -- The frame laid over a note's line.
    function w.LineOf(id)
        for _, made in ipairs(w.made) do
            if made.kind == "Button" and made.parent == w.made[1] and not made.text and made.noteID == id then return made end
        end
    end
    function w.WatchOf(tracker)
        for _, made in ipairs(w.made) do
            if made.parent == tracker and made.allPoints == tracker then return made end
        end
    end
    local notesNS = { Context = {} }
    assert(loadfile(H.ADDON_ROOT .. "/Checklist.lua", "t", env))("EasyFind_Notes", notesNS)
    notesNS.AllNotes = function() return w.store end
    notesNS.NoteTitle = function(note) return note.name end
    notesNS.NoteByID = function(id)
        for _, note in ipairs(w.store) do if note.id == id then return note end end
    end
    notesNS.OpenNote = function(id) w.opened = id end
    notesNS.Open = function() w.notesOpened = true end
    notesNS.OpenReader = function(id) w.reader = id end
    notesNS.Windows = { OpenNote = function(id) w.window = id end }
    notesNS.UI = { ShowEasyNotesMenu = function(_, name, rows) w.menu = { name = name, rows = rows } end }
    env.GetTime = function() return 0 end
    -- The keys held for a click, and the chat box that is open, if any.
    env.held = {}
    env.IsShiftKeyDown = function() return env.held.shift == true end
    env.IsControlKeyDown = function() return env.held.ctrl == true end
    env.IsAltKeyDown = function() return env.held.alt == true end
    env.ChatEdit_GetActiveWindow = function() return env.chatBox end
    -- The game's own modified clicks (chat link, quest watch) that are held.
    env.modified = {}
    env.IsModifiedClick = function(action) return env.modified[action] == true end
    env.SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 856 }
    env.PlaySound = function(id) w.sound = id end
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    env.UIParent = FakeFrame(env, "ui")
    env.UIParent.w, env.UIParent.h = 1600, 900
    env.CreateFrame = function(kind, _, parent)
        local f = FakeFrame(env, kind)
        f.parent = parent
        w.made[#w.made + 1] = f
        return f
    end
    env.C_Timer = { After = function(_, fn) w.timers[#w.timers + 1] = fn end }
    env.EasyFind.API = env.EasyFind.API or {}
    env.EasyFind.API.RegisterTrackerPiece = function(frame) w.pieces[#w.pieces + 1] = frame end
    assert(loadfile(H.ADDON_ROOT .. "/Tracker.lua", "t", env))("EasyFind_Notes", notesNS)
    local CK = notesNS.Checklist
    local function Checklist(id, name, lines)
        local note = { id = id, name = name, body = "", decorations = {} }
        CK.Init(note)
        note.list.scope = "account"
        for _, words in ipairs(lines) do CK.AppendLine(note, { text = words }) end
        w.store[#w.store + 1] = note
        return note
    end
    return notesNS.Tracker, w, CK, Checklist, env
end

local function FakeTracker(env, texts)
    local tracker = FakeFrame(env, "tracker")
    tracker.h, tracker.w = 400, 127
    function tracker:GetLeft() return 1000 end
    function tracker:GetTop() return 600 end
    function tracker:GetBottom() return 200 end
    function tracker:GetRegions() return table.unpack(texts or {}) end
    return tracker
end

-- A tracker's text as the block reads it: where it starts, how high, its
-- font, its own color, its words (a color code in them is what shows).
local function TrackerText(env, left, top, file, size, words, width)
    local t = FakeFrame(env, "FontString")
    t.w = width or 80
    function t:GetLeft() return left end
    function t:GetTop() return top end
    function t:GetBottom() return top - size end
    function t:GetFont() return file, size, "OUTLINE" end
    function t:GetTextColor() return 1, 0.82, 0 end
    function t:GetText() return words end
    -- The row it sits on, as an addon's tracker sets a text on a frame of its own.
    t.parent = FakeFrame(env, "row")
    return t
end

-- The game's own tracker as its code lays it out, in its own units at a
-- scale of 0.9: 260 wide and 400 tall, a 26 header on each section, a
-- quest 20 in, 10 under the header, 4 between rows, 10 between quests and
-- between sections. Its Quests section fills it to the bottom.
local GAME_SCALE = 0.9
local function GamePiece(env, kind, left, top, wide, tall)
    local f = FakeFrame(env, kind)
    f.w, f.h = wide, tall
    function f:GetEffectiveScale() return GAME_SCALE end
    function f:GetLeft() return left end
    function f:GetRight() return left + self.w end
    function f:GetTop() return top end
    function f:GetBottom() return top - self.h end
    return f
end

local function GameSection(env, top, tall, shown)
    local section = GamePiece(env, "section", 100, top, 260, tall)
    section.shown = shown
    section.blockOffsetX, section.fromHeaderOffsetY, section.fromBlockOffsetY, section.lineSpacing = 20, -10, -10, 4
    local header = GamePiece(env, "header", 100, top, 260, 26)
    header.Text = GamePiece(env, "FontString", 107, top - 7, 200, 12)
    function header.Text:GetFont() return "Friz.ttf", 12, "" end
    function header.Text:GetTextColor() return 1, 0.82, 0 end
    header.MinimizeButton = GamePiece(env, "Button", 345, top - 5, 16, 16)
    header.Background = GamePiece(env, "Texture", 102, top, 256, 26)
    function header.Background:GetAtlas() return "UI-QuestTracker-Secondary-Objective-Header" end
    section.Header = header
    return section
end

local function GameTracker(env)
    local tracker = GamePiece(env, "tracker", 100, 700, 260, 400)
    tracker.name, tracker.moduleSpacing = "ObjectiveTrackerFrame", 10
    local quests, achievements = GameSection(env, 662, 362, true), GameSection(env, 290, 10, false)
    tracker.modules = { quests, achievements }
    env.ObjectiveTrackerFrame = tracker
    env.OBJECTIVE_TRACKER_COLOR = {
        Normal = { r = 0.8, g = 0.8, b = 0.8 }, NormalHighlight = { r = 1, g = 1, b = 1 },
        Header = { r = 0.75, g = 0.61, b = 0 }, HeaderHighlight = { r = 1, g = 0.82, b = 0 },
    }
    env.ObjectiveTrackerLineFont = { GetFont = function() return "Friz.ttf", 12, "" end }
    env.C_Texture = { GetAtlasInfo = function() return {} end }
    return tracker, quests, achievements
end

local function Near(got, want, what)
    H.assertTrue(math.abs(got - want) < 0.001, (what or "") .. ": expected " .. want .. ", got " .. tostring(got))
end

local tests = {}

function tests.aTrackedChecklist_showsWhatIsLeft_andHowFarItIs()
    local Tracker, w, CK, Checklist = Load()
    local note = Checklist(1, "Errands", { "Buy thread", "Sell junk", "Repair" })
    Checklist(2, "Not tracked", { "Something" })
    H.assertEq(#Tracker.Blocks(), 0, "nothing tracked")
    Tracker.SetTracked(1, true)
    CK.SetTicked(note, note.list.lines[2], nil, true)
    local blocks = Tracker.Blocks()
    H.assertEq(#blocks, 1, "the tracked note alone")
    H.assertEq(blocks[1].title, "Errands (1/3)")
    H.assertEq(table.concat(blocks[1].lines, " | "), "- Buy thread | - Repair", "as objectives; the ticked line is out")
    for _, line in ipairs(note.list.lines) do CK.SetTicked(note, line, nil, true) end
    blocks = Tracker.Blocks()
    H.assertEq(blocks[1].title, "Errands (3/3)")
    H.assertTrue(blocks[1].done and #blocks[1].lines == 1, "one line saying it is done")
    H.assertTrue(w.store[1].tracked == true)
end

function tests.aLongChecklist_stopsAtEight_andCountsTheRest()
    local Tracker, _, _, Checklist = Load()
    local words = {}
    for i = 1, 12 do words[i] = "Line " .. i end
    Checklist(1, "Long", words)
    Tracker.SetTracked(1, true)
    local lines = Tracker.Blocks()[1].lines
    H.assertEq(#lines, 9, "eight lines and the count of the rest")
    H.assertEq(lines[8], "- Line 8")
    H.assertEq(lines[9], "  " .. string.format("IMPORT_PREVIEW_MORE_FMT", 4))
end

-- A counted line reads as a tracker's objective does: the count first.
function tests.aCountedLine_leadsWithItsCount()
    local Tracker, w, CK = Load()
    local note = { id = 3, name = "Shopping", body = "", decorations = {}, tracked = true }
    CK.Init(note)
    note.list.scope, note.list.shopping = "account", true
    CK.AppendLine(note, { link = "item", item = 7, target = 5 })
    w.store[1] = note
    H.assertEq(Tracker.Blocks()[1].lines[1], "- 0/5 Item7", "have over need, then the name")
end

function tests.aPlainNote_showsItsFirstLines_asBareWords()
    local Tracker, w = Load()
    w.store[1] = { id = 5, name = "Route", tracked = true,
                   body = "\n|cffff0000Go north|r\nBuy |cffffffff|Hitem:1::|h[Thread]|h|r\n  \nThird\nFourth\nFifth" }
    local block = Tracker.Blocks()[1]
    H.assertEq(block.title, "Route", "no count on a plain note")
    H.assertEq(table.concat(block.lines, " | "), "- Go north | - Buy [Thread] | - Third | - Fourth",
        "four lines, no codes, blanks skipped")
end

function tests.theSwitch_isAMenuRow_checkedWhileOn()
    local Tracker, _, _, Checklist = Load()
    Checklist(1, "Errands", { "One" })
    local row = Tracker.MenuRow(1)
    H.assertEq(row.text, "NOTES_TRACK")
    H.assertNil(row.icon, "off: no check")
    row.onClick()
    H.assertTrue(Tracker.IsTracked(1), "a click turns it on")
    H.assertTrue(Tracker.MenuRow(1).icon ~= nil, "on: checked")
    Tracker.MenuRow(1).onClick()
    H.assertFalse(Tracker.IsTracked(1), "and off again")
end

-- The block: a Notes header, then each note's name behind a fold button,
-- then its lines. It comes with the first tracked note and goes with the
-- last, and no clock runs for it.
function tests.theBlock_isAHeader_thenEachNotesNameAndLines()
    local Tracker, w, _, Checklist = Load()
    Checklist(1, "Errands", { "One", "Two" })
    Tracker.Refresh()
    H.assertEq(#w.made, 0, "no frame while nothing is tracked")
    Tracker.SetTracked(1, true)
    local frame = w.Block()
    local header, title = w.Rows()
    H.assertTrue(frame.shown, "the block shows")
    H.assertEq(w.pieces[1], frame, "it goes with Toggle Objective Tracker")
    H.assertTrue(frame.events.BAG_UPDATE_DELAYED == true, "it hears what changes a line")
    H.assertNil(frame.scripts.OnUpdate, "and asks nothing every frame")
    H.assertEq(header.text.text, "APP_NOTES", "the header says Notes")
    H.assertEq(title.text.text, "Errands (0/2)", "the note's name under it")
    H.assertEq(title.fold.art.tex, "Interface\\Buttons\\UI-MinusButton-Up", "open: its fold button shows a minus")
    Tracker.SetTracked(1, false)
    H.assertFalse(frame.shown, "the last one untracked: gone")
    H.assertTrue(frame.events.BAG_UPDATE_DELAYED == nil, "and deaf again")
end

-- Clicks as a tracker takes them on a quest: the note's name opens the
-- note, the small button before it folds its lines, a right-click gives
-- its menu, Shift-click with the chat box open links it there.
function tests.aNotesName_isClickedAsAQuest()
    local Tracker, w, _, Checklist, env = Load()
    env.EasyFind._ns.ResultLinks = { BuildShareText = function(_, row) return "[link:" .. row.noteID .. "]" end }
    Checklist(1, "Errands", { "One", "Two" })
    Tracker.SetTracked(1, true)
    local frame = w.Block()
    local _, title = w.Rows()
    title.scripts.OnClick(title, "LeftButton")
    H.assertEq(w.opened, 1, "a click on the name opens the note")
    H.assertNil(w.store[1].trackFolded, "and folds nothing")
    -- A line under the name is the note's too, as an objective is its quest's.
    w.opened = nil
    local line = w.LineOf(1)
    line.scripts.OnClick(line, "LeftButton")
    H.assertEq(w.opened, 1, "a click on a line opens its note")
    -- The fold button.
    local open = frame.h
    title.fold.scripts.OnClick(title.fold)
    H.assertTrue(w.store[1].trackFolded == true, "the button folds its lines, kept on the note")
    H.assertEq(title.fold.art.tex, "Interface\\Buttons\\UI-PlusButton-Up", "folded: a plus")
    H.assertEq(title.text.text, "Errands (0/2)", "the name is not marked")
    H.assertTrue(frame.h < open, "its lines are away")
    title.fold.scripts.OnClick(title.fold)
    H.assertNil(w.store[1].trackFolded)
    H.assertEq(frame.h, open, "and back")
    -- A right-click: its menu, the switch checked.
    w.opened = nil
    title.scripts.OnClick(title, "RightButton")
    local texts = {}
    for i, r in ipairs(w.menu.rows) do texts[i] = r.isSeparator and "-" or r.text end
    H.assertEq(table.concat(texts, " | "), "Open | NOTES_OPEN_WINDOW | NOTES_READER | - | NOTES_TRACK")
    w.menu.rows[3].onClick()
    H.assertEq(w.reader, 1, "the reader opens that note")
    -- The game's chat link click with the chat box open links the note there, and opens nothing.
    local typed
    env.chatBox = { Insert = function(_, text) typed = text end }
    env.modified.CHATLINK, env.modified.QUESTWATCHTOGGLE = true, true
    title.scripts.OnClick(title, "LeftButton")
    H.assertEq(typed, "[link:1]", "its link in the chat box")
    H.assertNil(w.opened)
    H.assertTrue(Tracker.IsTracked(1), "and it stays tracked")
    env.chatBox, env.modified.CHATLINK, env.modified.QUESTWATCHTOGGLE = nil, nil, nil
    -- Any other left click opens, whatever key is held.
    env.held.ctrl = true
    title.scripts.OnClick(title, "LeftButton")
    H.assertEq(w.opened, 1, "a key held that the game gives no meaning still opens")
    env.held.ctrl = nil
    w.menu.rows[5].onClick()
    H.assertFalse(Tracker.IsTracked(1), "the menu's switch takes it off the tracker")
    -- The game's click that stops watching a quest takes a note off too.
    Tracker.SetTracked(1, true)
    w.opened = nil
    env.modified.QUESTWATCHTOGGLE = true
    title.scripts.OnClick(title, "LeftButton")
    H.assertFalse(Tracker.IsTracked(1), "off the tracker")
    H.assertNil(w.opened, "and not opened")
    env.modified.QUESTWATCHTOGGLE = nil
end

-- Under Questie the clicks are the ones the player bound there for quests.
function tests.underQuestie_theClicksBoundThereForQuests()
    local Tracker, w, _, Checklist, env = Load()
    local tracker = FakeTracker(env, { TrackerText(env, 1012, 600, "Name.ttf", 13, "Questie Tracker: 3/40"),
                                       TrackerText(env, 1000, 584, "Zone.ttf", 13, "Arathi Basin +") })
    tracker.name = "Questie_BaseFrame"
    env.Questie_BaseFrame = tracker
    env.Questie = { db = { char = { isTrackerExpanded = true },
                           profile = { trackerbindOpenQuestLog = "ctrlleft", trackerbindUntrack = "shiftright" } } }
    Checklist(1, "Errands", { "One" })
    Tracker.SetTracked(1, true)
    local _, title = w.Rows()
    title.scripts.OnClick(title, "LeftButton")
    H.assertNil(w.opened, "a plain click is bound to nothing there")
    env.held.ctrl = true
    title.scripts.OnClick(title, "LeftButton")
    H.assertEq(w.opened, 1, "the click bound to opening a quest opens the note")
    env.held.ctrl, env.held.shift = nil, true
    title.scripts.OnClick(title, "RightButton")
    H.assertFalse(Tracker.IsTracked(1), "the click bound to untracking takes the note off")
    H.assertNil(w.menu, "and is no menu")
    -- Two keys held is no shortcut there, and the game's own clicks mean nothing.
    Tracker.SetTracked(1, true)
    w.opened = nil
    env.held.ctrl, env.modified.QUESTWATCHTOGGLE = true, true
    title.scripts.OnClick(title, "LeftButton")
    H.assertNil(w.opened, "nothing happens")
    H.assertTrue(Tracker.IsTracked(1))
    env.held.shift, env.held.ctrl, env.modified.QUESTWATCHTOGGLE = nil, nil, nil
end

-- The Notes header is clicked as a zone's name: it folds every note away
-- and is marked as a folded zone is; Shift folds each note's lines; a
-- right-click opens Notes.
function tests.theNotesHeader_isClickedAsAZone()
    local Tracker, w, _, Checklist, env = Load()
    env.EasyNotesDB = {}
    Checklist(1, "Errands", { "One" })
    Checklist(2, "Shopping", { "Two" })
    Tracker.SetTracked(1, true)
    Tracker.SetTracked(2, true)
    local header, errands, rows = w.Rows()
    header.scripts.OnClick(header, "LeftButton")
    H.assertTrue(env.EasyNotesDB.trackerFolded == true, "folded, and kept")
    H.assertEq(header.text.text, "APP_NOTES +", "marked as a folded zone")
    H.assertFalse(errands.shown, "the notes are away")
    H.assertFalse(rows[3].shown)
    header.scripts.OnClick(header, "LeftButton")
    H.assertEq(header.text.text, "APP_NOTES")
    H.assertTrue(errands.shown and rows[3].shown, "and back")
    H.assertNil(env.EasyNotesDB.trackerFolded)
    env.held.shift = true
    header.scripts.OnClick(header, "LeftButton")
    H.assertTrue(w.store[1].trackFolded == true and w.store[2].trackFolded == true, "Shift: each note's lines fold")
    H.assertTrue(errands.shown, "their names stay")
    header.scripts.OnClick(header, "LeftButton")
    H.assertTrue(w.store[1].trackFolded == nil and w.store[2].trackFolded == nil, "and unfold")
    env.held.shift = nil
    header.scripts.OnClick(header, "RightButton")
    H.assertTrue(w.notesOpened, "a right-click opens Notes")
end

-- What draws the block again: a game event (once for a burst), a change
-- to a note, words typed in one while a note is tracked. Never a clock.
function tests.theBlock_isDrawnAgainOnlyWhenTold()
    local Tracker, w, CK, Checklist = Load()
    local note = Checklist(1, "Errands", { "One", "Two" })
    w.Run()
    Tracker.Typed()
    H.assertEq(#w.timers, 0, "typing with nothing tracked sets nothing going")
    Tracker.SetTracked(1, true)
    w.Run()
    local frame = w.Block()
    local _, title = w.Rows()
    CK.SetTicked(note, note.list.lines[1], nil, true)
    frame.scripts.OnEvent(frame, "BAG_UPDATE_DELAYED")
    frame.scripts.OnEvent(frame, "QUEST_LOG_UPDATE")
    frame.scripts.OnEvent(frame, "BAG_UPDATE_DELAYED")
    H.assertEq(#w.timers, 1, "a burst of events: one draw to come")
    H.assertEq(title.text.text, "Errands (0/2)", "not yet")
    w.Run()
    H.assertEq(title.text.text, "Errands (1/2)", "drawn once the burst settled")
    Tracker.Typed()
    H.assertEq(#w.timers, 1, "typing while a note is tracked: a draw to come")
    w.Run()
end

-- The block hangs from what it sits under, so the game moves it with a
-- dragged tracker at once: from a tall holder's lowest section (never a
-- child as tall as the holder, its backdrop), from the tracker's own
-- bottom where it ends with its last row.
function tests.theBlock_hangsFromTheTracker()
    local Tracker, w, _, Checklist, env = Load()
    local tracker = FakeTracker(env)
    tracker.h, tracker.w = 600, 235
    local function Kid(bottom, height)
        local kid = FakeFrame(env, "kid")
        kid.h, kid.left = height, 1010
        function kid:GetBottom() return bottom end
        return kid
    end
    local kids = { Kid(700, 60), Kid(520, 120), Kid(200, 600) }
    function tracker:GetChildren() return table.unpack(kids) end
    env.ObjectiveTrackerFrame = tracker
    Checklist(1, "Errands", { "One" })
    Tracker.SetTracked(1, true)
    local point = w.Block().points[1]
    H.assertEq(point[2], kids[2], "from its lowest section; the full-height child is no section")
    H.assertEq(point[3], "BOTTOMLEFT")
    H.assertEq(point[4], -10, "back to the tracker's own left edge")
    H.assertEq(point[5], -10, "a gap under it")
    H.assertEq(w.Block().w, 235, "as wide as the tracker")
    -- A tracker that ends with its last row: its own bottom, which follows every quest.
    kids[2] = Kid(204, 120)
    w.WatchOf(tracker).scripts.OnSizeChanged()
    w.Run()
    point = w.Block().points[1]
    H.assertEq(point[2], tracker, "from the tracker itself")
    H.assertEq(point[3], "BOTTOMLEFT")
    H.assertEq(point[4], 0)
end

-- Under Questie's tracker: its own name on a line of its own at the top is
-- no level; "Notes" stands as a zone, a note as a quest, its lines as
-- objectives. Colors are the words' own; quests differ by difficulty, so
-- the note's name takes none of theirs; objectives open with no dash.
function tests.underATrackerWithZones_notesIsAZone_theNoteAQuest()
    local Tracker, w, _, Checklist, env = Load()
    env.Questie_BaseFrame = FakeTracker(env, {
        TrackerText(env, 1012, 600, "Name.ttf", 13, "Questie Tracker: 37/40"),
        TrackerText(env, 1000, 584, "Zone.ttf", 13, "|cffe6e6e6Arathi Basin|r"),
        TrackerText(env, 1000, 500, "Zone.ttf", 13, "|cffe6e6e6Ashenvale|r"),
        TrackerText(env, 1035, 570, "Quest.ttf", 11, "|cffff8040[25] The Battle|r"),
        TrackerText(env, 1035, 486, "Quest.ttf", 11, "|cff40c040[19] Naga|r"),
        TrackerText(env, 1047, 556, "Objective.ttf", 11, "|cffffffff1/1 Mine Assaulted|r"),
        TrackerText(env, 1047, 542, "Objective.ttf", 11, "|cffffffff0/1 Stable Assaulted|r") })
    Checklist(1, "Errands", { "Buy thread" })
    Tracker.SetTracked(1, true)
    local look = Tracker.Look()
    H.assertEq(look.header.look.file, "Zone.ttf", "the tracker's own name is no level: zones lead")
    H.assertEq(look.title.look.file, "Quest.ttf")
    H.assertEq(look.line.look.file, "Objective.ttf")
    local header, title = w.Rows()
    H.assertEq(header.text.font[1], "Zone.ttf", "Notes as a zone's name")
    H.assertEq(header.text.points[1][4], 0, "at the zones' inset")
    H.assertTrue(math.abs(header.text.color[1] - 0.902) < 0.01, "in the color its words carry, not the text's gold")
    H.assertEq(title.text.font[1], "Quest.ttf", "the note as a quest")
    H.assertEq(title.text.points[1][4], 35)
    H.assertEq(title.text.color[1] .. "," .. title.text.color[2] .. "," .. title.text.color[3], "1,1,1",
        "quests differ in color: the note takes white")
    H.assertEq(title.fold.points[1][4], 35, "its fold button ends where the name starts")
    local line
    for _, region in ipairs(w.texts) do
        if region.text == "Buy thread" then line = region end
    end
    H.assertTrue(line ~= nil, "objectives there open with no dash: neither does the line")
    H.assertEq(line.font[1], "Objective.ttf")
    H.assertEq(line.points[1][4], 47)
end

-- Every zone folded shut: no quest and no objective is on screen to read.
-- The look they had when last seen stands in (kept in the saved data, so
-- a login with all of it folded still matches); never the tracker's own
-- name line, and never gold dashed lines of our own guessing.
function tests.zonesAllFolded_theNoteKeepsTheLookQuestsHad()
    local Tracker, w, _, Checklist, env = Load()
    env.EasyNotesDB = {}
    local open = {
        TrackerText(env, 1012, 600, "Name.ttf", 13, "|cffffd100Questie Tracker: 37/40|r"),
        TrackerText(env, 1000, 584, "Zone.ttf", 13, "|cffe6e6e6Recipes|r"),
        TrackerText(env, 1035, 570, "Quest.ttf", 11, "|cffffd100Toughened Leather Gloves|r"),
        TrackerText(env, 1035, 500, "Quest.ttf", 11, "|cffffd100Dark Leather Pants|r"),
        TrackerText(env, 1047, 556, "Objective.ttf", 11, "|cffffffffMedium Leather: 0/4|r"),
        TrackerText(env, 1047, 542, "Objective.ttf", 11, "|cffffffffFine Thread: 2/2|r") }
    local folded = {
        TrackerText(env, 1012, 600, "Name.ttf", 13, "|cffffd100Questie Tracker: 37/40|r"),
        TrackerText(env, 1000, 584, "Zone.ttf", 13, "|cffe6e6e6Arathi Basin +|r"),
        TrackerText(env, 1000, 570, "Zone.ttf", 13, "|cffe6e6e6Ashenvale +|r") }
    local shown = open
    local tracker = FakeTracker(env)
    tracker.name = "Questie_BaseFrame"
    function tracker:GetRegions() return table.unpack(shown) end
    env.Questie_BaseFrame = tracker
    Checklist(1, "Errands", { "Buy thread" })
    Tracker.SetTracked(1, true)
    local _, title = w.Rows()
    H.assertEq(title.text.font[1], "Quest.ttf")
    H.assertTrue(env.EasyNotesDB.trackerLooks.Questie_BaseFrame.line ~= nil, "the look is kept")
    -- Now every zone folds shut.
    shown = folded
    w.WatchOf(tracker).scripts.OnSizeChanged()
    w.Run()
    local look = Tracker.Look()
    H.assertEq(look.header.look.file, "Zone.ttf", "zones still lead; the tracker's own name is no level")
    H.assertEq(title.text.font[1], "Quest.ttf", "the note as quests were")
    H.assertEq(title.text.points[1][4], 35, "at their inset")
    local line
    for _, region in ipairs(w.texts) do
        if region.text == "Buy thread" then line = region end
    end
    H.assertTrue(line ~= nil and line.shown, "its line still with no dash")
    H.assertEq(line.font[1], "Objective.ttf")
    H.assertEq(line.points[1][4], 47)
    H.assertEq(line.color[1] .. "," .. line.color[2] .. "," .. line.color[3], "1.0,1.0,1.0", "white as objectives were")
end

-- Under the game's own tracker: its header leads, a zone's name (bigger
-- than a quest's title beside it) is the note's look, objectives keep
-- their dash; a fold mark's sliver of text is not read as words.
function tests.underATrackerWithAHeader_notesIsTheHeader_theNoteAZone()
    local Tracker, w, _, Checklist, env = Load()
    env.ObjectiveTrackerFrame = FakeTracker(env, {
        TrackerText(env, 1000, 600, "Header.ttf", 14, "Quests"),
        TrackerText(env, 1000, 580, "Mark.ttf", 13, "+", 8),
        TrackerText(env, 1020, 580, "Zone.ttf", 13, "Hillsbrad Foothills"),
        TrackerText(env, 1018, 560, "Quest.ttf", 11, "[22] The Rescue"),
        TrackerText(env, 1030, 546, "Objective.ttf", 11, "- 0/1 Rescue Drull"),
        TrackerText(env, 1030, 532, "Objective.ttf", 11, "- 0/1 Rescue Tog'thar") })
    Checklist(1, "Errands", { "A line of some length to be wider than the tracker" })
    Tracker.SetTracked(1, true)
    local frame = w.Block()
    local header, title = w.Rows()
    H.assertEq(header.text.font[1], "Header.ttf")
    H.assertEq(title.text.font[1], "Zone.ttf", "the biggest text of its level")
    H.assertEq(title.text.points[1][4], 20, "at the zone name's inset")
    H.assertEq(title.fold.points[1][4], 20, "its fold button ending there")
    H.assertEq(title.fold.w, 15, "sized to the name's font where the tracker shows no button to measure")
    local line
    for _, region in ipairs(w.texts) do
        if region.text == "- A line of some length to be wider than the tracker" then line = region end
    end
    H.assertTrue(line ~= nil, "objectives there open with a dash: so does the line")
    H.assertTrue(frame.w > 127 and frame.w <= 320, "wider than the tracker for its words, never past the most: " .. frame.w)
end

-- No gap past the tracker's bottom padding: the block starts where the
-- tracker's next row would, the blank between two of its zone rows under
-- its last line of text.
function tests.underATrackerThatEndsWithItsRows_noGapPastItsPadding()
    local Tracker, w, _, Checklist, env = Load()
    local tracker = FakeTracker(env, {
        TrackerText(env, 1012, 600, "Name.ttf", 13, "Questie Tracker: 37/40"),
        TrackerText(env, 1000, 584, "Zone.ttf", 13, "Arathi Basin +"),
        TrackerText(env, 1000, 566, "Zone.ttf", 13, "Recipes"),
        TrackerText(env, 1035, 550, "Quest.ttf", 11, "Dark Leather Pants"),
        TrackerText(env, 1047, 536, "Objective.ttf", 11, "Fine Thread: 2/1") })
    tracker.name = "Questie_BaseFrame"
    env.Questie_BaseFrame = tracker
    Checklist(1, "Errands", { "One" })
    Tracker.SetTracked(1, true)
    local point = w.Block().points[1]
    H.assertEq(point[2], tracker)
    H.assertEq(point[3], "BOTTOMLEFT")
    -- Zones sit 18 apart in a 13 px font: 5 blank. The last text ends at 536 - 11; the tracker at 200.
    H.assertEq(point[5], (536 - 11) - 5 - 200, "up into the tracker's padding, a row's blank under its last text")
end

-- A hover dims by the tracker's own rule: what is under the mouse stays
-- full, every other row dims. A note's name or line keeps that note; the
-- Notes header keeps itself alone, as a zone's name does; an addon
-- tracker's rows dim with ours, and ours dim while one of its rows or
-- buttons is under the mouse, by its own amount once that is seen.
function tests.aHover_dimsEveryOtherRow_byTheTrackersOwnRule()
    local Tracker, w, _, Checklist, env = Load()
    env.EasyNotesDB = {}
    local texts = {
        TrackerText(env, 1012, 600, "Name.ttf", 13, "Questie Tracker: 37/40"),
        TrackerText(env, 1000, 584, "Zone.ttf", 13, "Arathi Basin +"),
        TrackerText(env, 1035, 566, "Quest.ttf", 11, "[25] The Battle"),
        TrackerText(env, 1047, 552, "Objective.ttf", 11, "1/1 Mine Assaulted") }
    local tracker = FakeTracker(env, texts)
    tracker.name = "Questie_BaseFrame"
    -- The button a tracker lays over a zone's name: the mouse lands on it, not on the row.
    local zoneButton = FakeFrame(env, "Button")
    zoneButton.mouse, zoneButton.w, zoneButton.h = true, 120, 14
    -- And the small square one it sets before a quest's name.
    local questFold = FakeFrame(env, "Button")
    questFold.mouse, questFold.w, questFold.h = true, 13, 13
    function tracker:GetChildren() return zoneButton, questFold end
    env.Questie_BaseFrame = tracker
    env.Questie = { db = { char = { isTrackerExpanded = true }, profile = {} } }
    Checklist(1, "Errands", { "One" })
    Checklist(2, "Shopping", { "Two" })
    Tracker.SetTracked(1, true)
    Tracker.SetTracked(2, true)
    local header, errands, rows = w.Rows()
    local shopping = rows[3]
    H.assertEq(errands.fold.w, 13, "a note's fold button is the size of the tracker's own")
    -- The mouse on a note's fold button counts for its note.
    errands.fold.scripts.OnEnter(errands.fold)
    H.assertEq(errands.alpha, 1)
    H.assertEq(shopping.alpha, 0.5)
    errands.fold.scripts.OnLeave(errands.fold)
    local zone, quest = texts[2].parent, texts[3].parent
    local function LineOf(id)
        for _, region in ipairs(w.texts) do
            if region.noteID == id then return region end
        end
    end
    -- A note's name under the mouse.
    errands.scripts.OnEnter(errands)
    H.assertEq(errands.alpha, 1, "the note under the mouse stays full")
    H.assertEq(LineOf(1).alpha, 1, "with its lines")
    H.assertEq(shopping.alpha, 0.5, "the other note dims")
    H.assertEq(header.alpha, 0.5, "and the header over them")
    H.assertEq(zone:GetAlpha(), 0.5, "and the tracker's own rows")
    errands.scripts.OnLeave(errands)
    H.assertEq(shopping.alpha, 1, "the mouse gone: all full")
    H.assertEq(zone:GetAlpha(), 1)
    -- The Notes header under the mouse: it alone stays, as a zone's name does.
    header.scripts.OnEnter(header)
    H.assertEq(header.alpha, 1)
    H.assertEq(errands.alpha, 0.5, "the notes under it dim")
    H.assertEq(LineOf(1).alpha, 0.5, "and their lines")
    H.assertEq(quest:GetAlpha(), 0.5)
    header.scripts.OnLeave(header)
    H.assertEq(errands.alpha, 1)
    -- The mouse over a line counts for its note.
    local hover = w.LineOf(2)
    hover.scripts.OnEnter(hover)
    H.assertEq(shopping.alpha, 1)
    H.assertEq(errands.alpha, 0.5)
    hover.scripts.OnLeave(hover)
    -- One of the tracker's rows under the mouse: it dims its others; ours take the same amount.
    H.assertTrue(quest.hooks ~= nil and quest.hooks.OnEnter ~= nil, "each of its rows is listened to")
    zone:SetAlpha(0.35)
    quest.hooks.OnEnter(quest)
    H.assertEq(errands.alpha, 0.35, "ours dim as its rows did")
    H.assertEq(header.alpha, 0.35)
    H.assertEq(zone:GetAlpha(), 0.35, "its rows are its own while the mouse is on it")
    zone:SetAlpha(1)
    quest.hooks.OnLeave(quest)
    H.assertEq(errands.alpha, 1)
    -- A zone's name under the mouse: the button over it is heard too.
    H.assertTrue(zoneButton.hooks ~= nil and zoneButton.hooks.OnEnter ~= nil, "a frame of it that takes the mouse is listened to")
    quest:SetAlpha(0.35)
    zoneButton.hooks.OnEnter(zoneButton)
    H.assertEq(header.alpha, 0.35, "Notes dims with the other zones")
    quest:SetAlpha(1)
    zoneButton.hooks.OnLeave(zoneButton)
    H.assertEq(header.alpha, 1)
    -- Its amount, once seen, is what a hover on ours uses too.
    errands.scripts.OnEnter(errands)
    H.assertEq(shopping.alpha, 0.35)
    H.assertEq(zone:GetAlpha(), 0.35)
    errands.scripts.OnLeave(errands)
    -- A tracker that dims a moment after the mouse lands: read once more, then ours follow.
    w.Run()
    quest.over = true
    quest.hooks.OnEnter(quest)
    H.assertEq(errands.alpha, 1, "not dimmed yet")
    zone:SetAlpha(0.35)
    w.Run()
    H.assertEq(errands.alpha, 0.35, "dimmed once the tracker's rows were")
    zone:SetAlpha(1)
    quest.hooks.OnLeave(quest)
    -- Questie set not to dim on a hover: nothing of ours dims either, nor its rows by us.
    env.Questie.db.profile.trackerDisableHoverFade = true
    errands.scripts.OnEnter(errands)
    H.assertEq(shopping.alpha, 1, "no dimming")
    H.assertEq(header.alpha, 1)
    H.assertEq(zone:GetAlpha(), 1)
    errands.scripts.OnLeave(errands)
end

-- A login: the notes draw before the tracker addon has built its frame.
-- When it comes, hidden at first and then shown and laid out, the block is
-- told each time and ends up under it, never over it.
function tests.aTrackerBuiltAfterTheBlock_isHeard_andTheBlockGoesUnderIt()
    local Tracker, w, _, Checklist, env = Load()
    Checklist(1, "Errands", { "One" })
    Tracker.SetTracked(1, true)
    local frame = w.Block()
    H.assertEq(frame.points[1][2], env.UIParent, "no tracker yet: its own spot")
    H.assertTrue(#w.timers >= 4, "a few looks for a late tracker are set, once")
    local tracker = FakeTracker(env, { TrackerText(env, 1012, 600, "Name.ttf", 13, "Questie Tracker: 37/40") })
    tracker.shown = false
    env.Questie_BaseFrame = tracker
    w.Run()
    H.assertEq(frame.points[1][2], tracker, "the late look found it")
    H.assertEq(frame.points[1][3], "TOPLEFT", "hidden still: at its top")
    local watch = w.WatchOf(tracker)
    H.assertTrue(watch ~= nil and watch.scripts.OnShow ~= nil and watch.scripts.OnSizeChanged ~= nil,
        "its sliver listens from the start, though the block was already watching")
    tracker.shown = true
    watch.scripts.OnShow()
    w.Run()
    H.assertEq(frame.points[1][3], "BOTTOMLEFT", "shown: under it, also before its rows are laid out")
    H.assertEq(#w.timers, 0, "and no look is left running")
    Tracker.Refresh()
    H.assertEq(#w.timers, 0, "the late looks are set only once")
end

-- The tracker above folded down to its header: it changes size, the block
-- hears that and folds away in the next frame; and back when it opens.
function tests.theTrackerMinimized_theNotesFoldAwayWithIt()
    local Tracker, w, _, Checklist, env = Load()
    local tracker = FakeTracker(env, { TrackerText(env, 1012, 600, "Name.ttf", 13, "Questie Tracker: 37/40") })
    env.Questie_BaseFrame = tracker
    env.Questie = { db = { char = { isTrackerExpanded = true } } }
    Checklist(1, "Errands", { "One", "Two" })
    Tracker.SetTracked(1, true)
    local frame = w.Block()
    local header, title = w.Rows()
    local watch = w.WatchOf(tracker)
    H.assertTrue(watch ~= nil and watch.scripts.OnSizeChanged ~= nil, "a sliver of ours on the tracker hears it change")
    H.assertTrue(header.shown and title.shown and frame.h > 1, "open: the notes show")
    env.Questie.db.char.isTrackerExpanded = false
    watch.scripts.OnSizeChanged()
    w.Run()
    H.assertFalse(header.shown, "minimized: the header goes")
    H.assertFalse(title.shown, "and the notes")
    H.assertEq(frame.h, 1, "the block takes no room")
    env.Questie.db.char.isTrackerExpanded = true
    watch.scripts.OnSizeChanged()
    w.Run()
    H.assertTrue(header.shown and title.shown and frame.h > 1, "opened again: back")
    -- The game's own tracker says it on its frame.
    env.Questie_BaseFrame, env.Questie = nil, nil
    env.ObjectiveTrackerFrame = FakeTracker(env, { TrackerText(env, 1000, 600, "Header.ttf", 14, "Quests") })
    env.ObjectiveTrackerFrame.isCollapsed = true
    Tracker.Refresh()
    H.assertFalse(header.shown, "the game's tracker collapsed: gone too")
end

-- With no tracker text to read, EasyFind's own fonts and plain insets.
function tests.noTrackerTextToRead_itsOwnLook()
    local Tracker, w, _, Checklist = Load()
    Checklist(1, "Errands", { "One" })
    Tracker.SetTracked(1, true)
    H.assertNil(Tracker.Look(), "nothing read")
    local header, title = w.Rows()
    H.assertEq(header.text.font[1], "GameFontNormal")
    H.assertEq(title.text.font[1], "GameFontHighlight")
    H.assertEq(title.text.points[1][4], 16, "the name clear of its fold button")
    H.assertEq(title.fold.points[1][4], 16, "the button ending where the name starts")
end

-- Under the game's own tracker the block is one more section of it: hung
-- from its last section as far under as it sets two apart, however full
-- the tracker is; the section header's height, font, art and fold button;
-- a note where it sets a quest, its lines as objectives with their dash.
function tests.underTheGamesTracker_notesIsOneMoreSection()
    local Tracker, w, _, Checklist, env = Load()
    local _, quests = GameTracker(env)
    Checklist(1, "Errands", { "One", "Two" })
    Checklist(2, "Shopping", { "Three" })
    Tracker.SetTracked(1, true)
    Tracker.SetTracked(2, true)
    local frame = w.Block()
    local point = frame.points[1]
    H.assertEq(point[2], quests, "from its last section, though that fills the tracker")
    H.assertEq(point[3], "BOTTOMLEFT")
    Near(point[4], 0, "its left edge")
    Near(point[5], -9, "as far under as two of its sections are apart")
    Near(frame.w, 234, "as wide as the tracker, whatever its words")
    local header, errands, rows = w.Rows()
    local shopping = rows[3]
    Near(header.h, 23.4, "the header as tall as a section's")
    H.assertEq(header.text.text, "APP_NOTES")
    H.assertEq(header.text.points[1][1], "LEFT", "its name midway up it")
    Near(header.text.points[1][4], 6.3, "where a section's name starts")
    Near(header.text.font[2], 10.8, "in its font")
    H.assertEq(table.concat(header.text.color, " "), "1 0.82 0")
    H.assertEq(header.fold.normalAtlas, "ui-questtrackerbutton-secondary-collapse", "the tracker's own fold button")
    H.assertEq(header.fold.pushedAtlas, "ui-questtrackerbutton-secondary-collapse-pressed")
    Near(header.fold.w, 14.4, "its size")
    H.assertEq(header.fold.points[1][1], "RIGHT")
    H.assertEq(header.fold.points[1][3], "RIGHT", "at the header's right end")
    Near(header.fold.points[1][4], 0.9, "as far past it as the tracker's own sit")
    H.assertEq(header.art.atlas, "UI-QuestTracker-Secondary-Objective-Header", "the header's art behind it")
    -- A note where the tracker sets a quest.
    Near(errands.text.points[1][4], 18, "a quest's inset")
    Near(errands.text.points[1][5], -32.4, "the tracker's blank under the header")
    Near(errands.text.font[2], 10.8, "the tracker's row font")
    H.assertEq(table.concat(errands.text.color, " "), "0.75 0.61 0", "the color it names a thing in")
    H.assertEq(errands.fold.art.atlas, "ui-questtrackerbutton-secondary-collapse", "its fold button in the tracker's art")
    H.assertEq(errands.fold.points[1][3], "TOPRIGHT", "at the row's right end")
    Near(errands.fold.points[1][4], 0.9, "under the header's own")
    Near(errands.fold.points[1][5], -37.8, "level with the name's words")
    Near(errands.fold.w, 14.4)
    local nameEnd = errands.text.points[#errands.text.points]
    H.assertEq(nameEnd[1], "RIGHT")
    Near(nameEnd[4], -16.4, "the name stops short of the button")
    -- Its lines as objectives: the dash, under the name, the tracker's blank between rows.
    local one, two, three = w.texts[#w.texts - 3], w.texts[#w.texts - 2], w.texts[#w.texts]
    H.assertEq(one.text, "- One", "the dash stays")
    Near(one.points[1][4], 18, "a line starts under its note's name")
    Near(one.points[1][5], -46.8, "a row's words and the blank under them further down")
    Near(two.points[1][5], -61.2)
    H.assertEq(table.concat(one.color, " "), "0.8 0.8 0.8", "the color of an objective")
    -- The next note as far under as the tracker sets two quests apart.
    Near(shopping.text.points[1][5], -81, "its blank between two quests")
    H.assertEq(three.text, "- Three")
    Near(frame.h, 106.2, "the section ends with its last row")
    H.assertEq(header.text.text:find("+", 1, true), nil)
end

-- The game's tracker lights the words under the mouse and dims nothing.
function tests.underTheGamesTracker_aHoverLightsTheNote()
    local Tracker, w, _, Checklist, env = Load()
    GameTracker(env)
    Checklist(1, "Errands", { "One" })
    Checklist(2, "Shopping", { "Two" })
    Tracker.SetTracked(1, true)
    Tracker.SetTracked(2, true)
    local header, errands, rows = w.Rows()
    local shopping = rows[3]
    local one, two = w.texts[#w.texts - 2], w.texts[#w.texts]
    errands.scripts.OnEnter(errands)
    H.assertEq(table.concat(errands.text.color, " "), "1 0.82 0", "the name lit")
    H.assertEq(table.concat(one.color, " "), "1 1 1", "its line lit")
    H.assertEq(table.concat(shopping.text.color, " "), "0.75 0.61 0", "the other note as it was")
    H.assertEq(table.concat(two.color, " "), "0.8 0.8 0.8")
    H.assertEq(shopping.alpha, 1, "and nothing dimmed")
    H.assertEq(header.alpha, 1)
    errands.scripts.OnLeave(errands)
    H.assertEq(table.concat(errands.text.color, " "), "0.75 0.61 0", "back when the mouse leaves")
    H.assertEq(table.concat(one.color, " "), "0.8 0.8 0.8")
    -- A line is its note's.
    local line = w.LineOf(2)
    line.scripts.OnEnter(line)
    H.assertEq(table.concat(shopping.text.color, " "), "1 0.82 0")
    H.assertEq(table.concat(two.color, " "), "1 1 1")
    line.scripts.OnLeave(line)
end

-- Its header's fold button folds the section to its header, as a section
-- of the tracker folds; a note's own folds its lines.
function tests.underTheGamesTracker_theFoldButtons()
    local Tracker, w, _, Checklist, env = Load()
    GameTracker(env)
    env.EasyNotesDB = {}
    Checklist(1, "Errands", { "One", "Two" })
    Tracker.SetTracked(1, true)
    local frame = w.Block()
    local header, errands = w.Rows()
    local open = frame.h
    errands.fold.scripts.OnClick(errands.fold)
    H.assertEq(errands.fold.art.atlas, "ui-questtrackerbutton-secondary-expand", "a folded note's button")
    Near(frame.h, 43.2, "its name alone under the header")
    errands.fold.scripts.OnClick(errands.fold)
    Near(frame.h, open, "and back")
    header.fold.scripts.OnClick(header.fold)
    H.assertTrue(env.EasyNotesDB.trackerFolded == true, "folded, and kept")
    H.assertEq(w.sound, 856, "with the tracker's own click")
    H.assertEq(header.fold.normalAtlas, "ui-questtrackerbutton-secondary-expand", "the button says so")
    H.assertEq(header.text.text, "APP_NOTES", "no mark on the name")
    H.assertFalse(errands.shown, "the notes are away")
    Near(frame.h, 23.4, "the section is its header")
    header.fold.scripts.OnClick(header.fold)
    H.assertTrue(errands.shown, "and back")
    Near(frame.h, open)
end

-- The game's tracker keeps its height while its sections come, go and
-- grow: each is heard, and the block hangs from whichever is last. It
-- folds away with the tracker, and stands at its top when nothing else
-- is tracked, still in its look.
function tests.underTheGamesTracker_itFollowsTheSections()
    local Tracker, w, _, Checklist, env = Load()
    local tracker, quests, achievements = GameTracker(env)
    Checklist(1, "Errands", { "One" })
    Tracker.SetTracked(1, true)
    local frame = w.Block()
    H.assertEq(frame.points[1][2], quests)
    H.assertTrue(w.WatchOf(quests) ~= nil and w.WatchOf(achievements) ~= nil, "a sliver on each section, shown or not")
    -- A section shown under the last one.
    quests.h = 200
    achievements.shown = true
    w.WatchOf(achievements).scripts.OnShow()
    w.Run()
    H.assertEq(frame.points[1][2], achievements, "from the new last section")
    -- The tracker folded to its header.
    tracker.isCollapsed = true
    quests.shown, achievements.shown = false, false
    w.WatchOf(quests).scripts.OnHide()
    w.Run()
    H.assertEq(frame.h, 1, "the notes fold away with it")
    tracker.isCollapsed = nil
    quests.shown = true
    w.WatchOf(quests).scripts.OnShow()
    w.Run()
    H.assertEq(frame.points[1][2], quests)
    H.assertTrue(frame.h > 1)
    -- Nothing else tracked: the game hides its tracker.
    tracker.shown, quests.shown = false, false
    w.WatchOf(tracker).scripts.OnHide()
    w.Run()
    local point = frame.points[1]
    H.assertEq(point[2], tracker, "at the tracker's own top")
    H.assertEq(point[3], "TOPLEFT")
    local header = w.Rows()
    Near(header.text.font[2], 10.8, "still in the tracker's look")
    Near(header.h, 23.4)
end

-- A client without the tracker's fold art still gets the buttons at the
-- right end, as plus and minus.
function tests.underTheGamesTracker_withoutItsFoldArt_plusAndMinusAtTheRight()
    local Tracker, w, _, Checklist, env = Load()
    GameTracker(env)
    env.C_Texture = { GetAtlasInfo = function() return nil end }
    Checklist(1, "Errands", { "One" })
    Tracker.SetTracked(1, true)
    local header, errands = w.Rows()
    H.assertEq(header.fold.normalTex, "Interface\\Buttons\\UI-MinusButton-Up", "the header's fold button, a minus")
    H.assertEq(header.fold.points[1][3], "RIGHT")
    H.assertEq(errands.fold.art.tex, "Interface\\Buttons\\UI-MinusButton-Up")
    H.assertEq(errands.fold.points[1][3], "TOPRIGHT", "a note's at the right end too")
    H.assertEq(header.text.text, "APP_NOTES")
end

-- What would run past the screen's bottom edge is cut, as a tracker cuts
-- what it has no room for: rows from the bottom up, then the whole block.
function tests.noRoomUnderTheTracker_theBlockIsCut()
    local Tracker, w, _, Checklist, env = Load()
    local _, quests = GameTracker(env)
    Checklist(1, "Errands", { "One", "Two" })
    Checklist(2, "Shopping", { "Three" })
    Tracker.SetTracked(1, true)
    Tracker.SetTracked(2, true)
    local frame = w.Block()
    local header, errands, rows = w.Rows()
    local shopping = rows[3]
    Near(frame.h, 106.2, "all of it with room to spare")
    -- The last section ends this many screen pixels above the bottom edge.
    local function EndsAt(pixels)
        quests.h = 662 - pixels / GAME_SCALE
        w.WatchOf(quests).scripts.OnSizeChanged()
        w.Run()
    end
    -- Room for the header, the first name and one line: 60 pixels under the gap.
    EndsAt(69)
    Near(frame.h, 57.6, "the block ends with the last row that fits")
    H.assertTrue(errands.shown)
    H.assertTrue(w.LineOf(1).shown)
    local shownLines = 0
    for _, made in ipairs(w.made) do
        if made.kind == "Button" and made.parent == frame and not made.text and made.shown then shownLines = shownLines + 1 end
    end
    H.assertEq(shownLines, 1, "one line, the second cut")
    H.assertFalse(shopping.shown, "and the note under it")
    -- Room for the header alone.
    EndsAt(39)
    Near(frame.h, 23.4, "its header alone")
    H.assertTrue(header.shown)
    H.assertFalse(errands.shown)
    -- No room for the header: nothing shows.
    EndsAt(19)
    H.assertEq(frame.h, 1)
    H.assertFalse(header.shown, "not even the header")
    -- Room again: all of it back.
    EndsAt(270)
    Near(frame.h, 106.2)
    H.assertTrue(header.shown and errands.shown and shopping.shown)
end

-- Under a tracker that ends with its rows the same cut holds.
function tests.noRoomUnderAnyTracker_theBlockIsCut()
    local Tracker, w, _, Checklist, env = Load()
    local tracker = FakeTracker(env)
    function tracker:GetBottom() return 35 end
    env.ObjectiveTrackerFrame = tracker
    Checklist(1, "Errands", { "One" })
    Tracker.SetTracked(1, true)
    local header, errands = w.Rows()
    H.assertTrue(header.shown, "the header fits in the 25 under the gap")
    H.assertTrue(errands == nil or not errands.shown, "the note's name does not")
end

-- The block moved with its tracker (a drag): its room is taken again, the
-- look it has kept. The same place twice draws nothing.
function tests.theBlockMoved_itsRoomIsTakenAgain()
    local Tracker, w, _, Checklist, env = Load()
    local _, quests = GameTracker(env)
    Checklist(1, "Errands", { "One", "Two" })
    Tracker.SetTracked(1, true)
    local frame = w.Block()
    local reach
    for _, made in ipairs(w.made) do
        if made.parent == frame and made.points[2] and made.points[2][2] == env.UIParent then reach = made end
    end
    H.assertTrue(reach ~= nil and reach.scripts.OnSizeChanged ~= nil, "a frame from the block's corner to the screen's")
    w.Run()
    quests.h = 662 - 69 / GAME_SCALE
    reach.scripts.OnSizeChanged(reach, 500, 60)
    H.assertEq(#w.timers, 1, "a move draws it once")
    w.Run()
    Near(frame.h, 57.6, "cut to its new room")
    reach.scripts.OnSizeChanged(reach, 500, 60)
    H.assertEq(#w.timers, 0, "the same place again draws nothing")
    Tracker.SetTracked(1, false)
    H.assertNil(reach.scripts.OnSizeChanged, "deaf with nothing tracked")
end

local pass, fail, failures = H.runSuite("NotesTracker", tests)
return { pass = pass, fail = fail, failures = failures }
