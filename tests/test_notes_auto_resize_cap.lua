-- Notes.lua UpdateEasyNotesAutoResize, cut from the file: the window grows
-- with its note up to a share of the screen, then the note scrolls.
local H = require("Harness")

local function Load(contentH, screenH)
    local f = assert(io.open(H.ADDON_ROOT .. "/Notes.lua", "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("function UI:UpdateEasyNotesAutoResize()", 1, true))
    local e = assert(src:find("\nend\n", s, true))
    local share = tonumber(src:match("local AUTO_MAX_SCREEN = ([%d.]+)"))
    local frame = { h = 300, editor = { GetHeight = function() return contentH end } }
    function frame:GetHeight() return self.h end
    function frame:SetHeight(h) self.h = h end
    function frame:GetWidth() return 400 end
    function frame:GetEffectiveScale() return 1 end
    local UI = { _notes = { frame = frame } }
    local env = {
        UI = UI, NormalizeDB = function() return { autoResize = true } end,
        HEADER_H = 30, FOOTER_H = 26, ATTACH_H = 20, MIN_HEIGHT = 180, AUTO_MAX_SCREEN = share,
        Fmt = { ToolbarRoom = function() return 0 end }, EasyNotesDB = { editorWindow = {} },
        UIParent = { GetHeight = function() return screenH end, GetEffectiveScale = function() return 1 end },
        mmax = math.max, mmin = math.min, math = math,
    }
    assert(load(src:sub(s, e + 3), "=AutoResize", "t", env))()
    UI:UpdateEasyNotesAutoResize()
    return frame.h, share, env.EasyNotesDB.editorWindow.h
end

local tests = {}

function tests.aShortNote_fitsItsWords()
    local h = Load(200, 1000)
    H.assertEq(h, 200 + 30 + 14 + 26 + 4, "the words and the window's own rows")
end

function tests.aLongNote_stopsAtItsShareOfTheScreen()
    local h, share, saved = Load(5000, 1000)
    H.assertTrue(share ~= nil and share > 0.3 and share < 1, "a share of the screen: " .. tostring(share))
    H.assertEq(h, 1000 * share, "no taller: the note scrolls from there")
    H.assertEq(saved, 1000 * share, "kept as the window's size")
end

function tests.aSmallScreen_neverUnderTheLeastHeight()
    H.assertEq((Load(5000, 200)), 180, "the least height stands")
end

local pass, fail, failures = H.runSuite("NotesAutoResizeCap", tests)
return { pass = pass, fail = fail, failures = failures }
