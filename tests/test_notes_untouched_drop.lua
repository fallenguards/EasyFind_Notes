-- A note started and closed with nothing put in it goes, not to the trash
-- (2026-12-07: "when a note is started but gets closed before having any
-- contents, i feel like we should delete the note"). A note that was there
-- before is never taken, emptied or not.
local H = require("Harness")

local function Load()
    local f = assert(io.open(H.Path("Notes.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("-- A note started and closed with nothing put in it goes", 1, true))
    local e = assert(src:find("\n-- Checklists an extension keeps in step", s, true))
    local store, refreshed, logout = {}, 0, nil
    local main, side = { selectedID = nil }, { selectedID = nil }
    local shown = {}
    local env = setmetatable({
        tremove = table.remove,
        FindNoteIndex = function(id) for i, n in ipairs(store) do if n.id == id then return i end end end,
        NotesStore = function() return store end,
        UI = { FocusEasyNoteEditor = function() end },
        CreateFrame = function()
            return { RegisterEvent = function() end, SetScript = function(_, _, fn) logout = fn end }
        end,
        notesNS = {
            Refresh = function() refreshed = refreshed + 1 end,
            Windows = {
                list = { main, side },
                OpenNote = function(id) side.selectedID = id shown[id] = true end,
                ShowingNote = function(id) return shown[id] and side or nil end,
            },
        },
    }, { __index = _G })
    assert(load(src:sub(s, e) .. "return notesNS", "=Notes.lua untouched", "t", env))()
    local w = { store = store, main = main, side = side, shown = shown, notesNS = env.notesNS }
    function w.New(fields)
        local note = { id = #store + 100, name = "", body = "", tags = {}, appliesIn = {}, showsOn = {} }
        for k, v in pairs(fields or {}) do note[k] = v end
        table.insert(store, 1, note)
        main.selectedID = note.id
        env.notesNS.OpenNewNote(note)
        return note
    end
    function w.Close(id) shown[id] = nil env.notesNS.ClosingNote(id) end
    function w.Logout() logout() end
    w.refreshed = function() return refreshed end
    return w
end

local tests = {}

function tests.closedWithNothingPutIn_goes()
    local w = Load()
    local note = w.New()
    w.Close(note.id)
    H.assertEq(#w.store, 0, "gone, not kept empty")
    H.assertNil(w.main.selectedID, "the list no longer points at it")
    H.assertEq(w.refreshed(), 2, "the list redrawn")
end

function tests.typedThenErased_stillNothing_goes()
    local w = Load()
    local note = w.New()
    note.body = "milk"
    note.body = ""
    w.Close(note.id)
    H.assertEq(#w.store, 0)
end

function tests.anythingPutIn_stays()
    for _, put in ipairs({
        function(n) n.body = "milk" end,
        function(n) n.name = "Groceries" end,
        function(n) n.tags = { "Bank" } end,
        function(n) n.pinned = true end,
        function(n) n.reminders = { { at = 1 } } end,
    }) do
        local w = Load()
        local note = w.New()
        put(note)
        w.Close(note.id)
        H.assertEq(#w.store, 1)
    end
end

-- A note started with its words given (a search's title, a list's first
-- box) is that start: closed as given, it goes too.
function tests.startedWithAGivenTitle_closedAsGiven_goes()
    local w = Load()
    local note = w.New({ name = "Copper Ore" })
    w.Close(note.id)
    H.assertEq(#w.store, 0)
end

function tests.aNoteThatWasThere_neverTaken()
    local w = Load()
    table.insert(w.store, { id = 7, name = "", body = "" })
    w.Close(7)
    w.Logout()
    H.assertEq(#w.store, 1)
end

function tests.anotherWindowStillShowsIt_waitsForThatOne()
    local w = Load()
    local note = w.New()
    w.notesNS.ClosingNote(note.id)   -- the list closes while its own window shows it
    H.assertEq(#w.store, 1)
    w.Close(note.id)
    H.assertEq(#w.store, 0)
end

function tests.leftOpenAtALogout_goesThen()
    local w = Load()
    local kept = w.New()
    kept.body = "milk"
    w.New()
    w.Logout()
    H.assertEq(#w.store, 1)
    H.assertEq(w.store[1].body, "milk")
end

local pass, fail, failures = H.runSuite("NotesUntouchedDrop", tests)
return { pass = pass, fail = fail, failures = failures }
