-- Undo in a note: the first edit after a note comes up can be undone, and
-- an undo puts the caret back where it stood before the edit. The history
-- starts at the caret's first move over the note's own text (Notes.lua).
local H = require("Harness")

local function Load()
    local f = assert(io.open(H.ADDON_ROOT .. "/Notes.lua", "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("function Fmt.CopyDecorations(src, into)", 1, true))
    local e = assert(src:find("\n-- Ctrl-key editing actions shared by both editors", s, true))
    local editor = { text = "", cursor = 0 }
    function editor:GetText() return self.text end
    function editor:GetCursorPosition() return self.cursor end
    function editor:SetText(t) self.text = t end
    function editor:SetCursorPosition(c) self.cursor = c end
    local doc = { body = "", decorations = {} }
    local UI = { _notes = { selectedID = 1 } }
    function UI:UpdateEasyNotesCharCounter() end
    function UI:QueueEasyNotesOverlayUpdate() end
    function UI:RefreshFormatButtonStates() end
    local Fmt = {}
    function Fmt.ActiveFormatEditor() return editor end
    function Fmt.ActiveFormatDoc() return doc end
    function Fmt.SnippetHostActive() return false end
    local clock = { now = 100 }
    local env = setmetatable({
        Fmt = Fmt, UI = UI, GetTime = function() return clock.now end, time = function() return 0 end,
        UpdateBody = function(_, body) doc.body = body end,
    }, { __index = _G })
    assert(load(src:sub(s, e), "=Notes.lua history", "t", env))()
    -- The note comes up, then the player's edits as the editor reports them.
    local function Show(body)
        UI._notes.loadingNote = true
        editor.text, editor.cursor, doc.body = body, 0, body
        UI._notes.loadingNote = nil
    end
    local function Caret(at)
        editor.cursor = at
        Fmt.HistoryCaret(editor)
    end
    local function Type(text, at)
        clock.now = clock.now + 5
        editor.text = editor.text:sub(1, editor.cursor) .. text .. editor.text:sub(editor.cursor + 1)
        editor.cursor = at or (editor.cursor + #text)
        doc.body = editor.text
        Fmt.HistoryRecord(false)
        Fmt.HistoryCaret(editor)
    end
    return { Fmt = Fmt, UI = UI, editor = editor, doc = doc, Show = Show, Caret = Caret, Type = Type }
end

local tests = {}

function tests.theFirstEdit_isUndone()
    local s = Load()
    s.Show("Bring flasks to the raid")
    s.Caret(22)
    s.Type("X")
    H.assertEq(s.editor.text, "Bring flasks to the raXid")
    s.Fmt.HistoryUndo()
    H.assertEq(s.editor.text, "Bring flasks to the raid", "the first edit is gone")
    H.assertEq(s.doc.body, "Bring flasks to the raid")
end

function tests.anUndo_putsTheCaretWhereItStoodBeforeTheEdit()
    local s = Load()
    s.Show("Bring flasks to the raid")
    s.Caret(22)
    s.Type("X")
    s.Fmt.HistoryUndo()
    H.assertEq(s.editor.cursor, 22, "not the top of the note")
    s.Caret(5)
    s.Type(" two")
    s.Caret(0)
    s.Fmt.HistoryUndo()
    H.assertEq(s.editor.text, "Bring flasks to the raid")
    H.assertEq(s.editor.cursor, 5, "the caret of the second edit")
end

-- A caret move and a change in one frame: the game reports the caret
-- after the change, so the spot comes from the change itself.
function tests.aChangeBeforeTheCaretIsReported_stillComesBackToIt()
    local s = Load()
    s.Show("first line\nsecond line")
    s.Caret(0)
    s.editor.cursor = 22
    s.editor.text = s.editor.text .. "\n"
    s.editor.cursor = 23
    s.doc.body = s.editor.text
    s.Fmt.HistoryRecord(true)
    s.Fmt.HistoryUndo()
    H.assertEq(s.editor.text, "first line\nsecond line")
    H.assertEq(s.editor.cursor, 22, "where the Enter was")
end

function tests.anUndoneDelete_putsTheCaretAfterWhatCameBack()
    local s = Load()
    s.Show("Bring flasks to the raid")
    s.Caret(0)
    s.editor.text, s.editor.cursor = "Bring to the raid", 6
    s.doc.body = s.editor.text
    s.Fmt.HistoryRecord(false)
    s.Fmt.HistoryUndo()
    H.assertEq(s.editor.text, "Bring flasks to the raid")
    H.assertEq(s.editor.cursor, 13, "after \"flasks \"")
end

function tests.theCaretOfAChange_isFoundInTheOldText()
    local Fmt = Load().Fmt
    H.assertEq(Fmt.ChangeCaret("abc", "abXc"), 2, "an insert: where it went in")
    H.assertEq(Fmt.ChangeCaret("abc", "ac"), 2, "a delete: after what was removed")
    H.assertEq(Fmt.ChangeCaret("abc", "aXYc"), 2, "a replace: after what was replaced")
    H.assertEq(Fmt.ChangeCaret("", "new"), 0)
    H.assertEq(Fmt.ChangeCaret("gone", ""), 4)
    H.assertEq(Fmt.ChangeCaret("a b", "a x b", 1), 1, "the caret seen, where the insert fits there")
    H.assertEq(Fmt.ChangeCaret("a b", "a x b", 0), 2, "a caret seen elsewhere is not it")
end

function tests.aRedo_bringsTheEditBack()
    local s = Load()
    s.Show("Bring flasks")
    s.Caret(12)
    s.Type("!")
    s.Fmt.HistoryUndo()
    s.Fmt.HistoryRedo()
    H.assertEq(s.editor.text, "Bring flasks!")
end

-- A text in the editor that is not the note's own starts no history: an
-- undo would write it over the note.
function tests.aTextThatIsNotTheNotesOwn_startsNoHistory()
    local s = Load()
    s.Show("Bring flasks")
    s.editor.text = "Bring flasks (shown another way)"
    s.Caret(3)
    H.assertNil(s.UI._notes.editHistory)
    s.UI._notes.loadingNote = true
    s.editor.text = "Bring flasks"
    s.Caret(3)
    H.assertNil(s.UI._notes.editHistory, "nor while a note is coming up")
end

function tests.bothEditors_reportTheirCaret()
    local f = assert(io.open(H.ADDON_ROOT .. "/Notes.lua", "rb"))
    local src = f:read("*a")
    f:close()
    local _, calls = src:gsub("Fmt%.HistoryCaret%(self%)", "")
    H.assertTrue(calls >= 3, "the note editor's caret and focus, and the snippet editor's caret: " .. calls)
end

local pass, fail, failures = H.runSuite("NotesUndoCaret", tests)
return { pass = pass, fail = fail, failures = failures }
