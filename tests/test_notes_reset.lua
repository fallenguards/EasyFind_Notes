-- Reset to default on the Notes page: wired to the page, and every named
-- switch of the page has its default in the reset's list, so a switch
-- added later cannot be left out.
local H = require("Harness")

local function Read(path)
    local f = assert(io.open(H.ADDON_ROOT .. "/" .. path, "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local tests = {}

function tests.thePage_isWiredToItsReset()
    local src = Read("Notes.lua")
    H.assertTrue(src:find("resetSettings = notesNS.ResetSettings", 1, true) ~= nil, "the page's Reset to default button")
    H.assertTrue(src:find("if ns.NotesResetSwitches then ns.NotesResetSwitches() end", 1, true) ~= nil,
        "EasyFind's switches for notes go back with it")
end

function tests.everyNamedSwitch_hasItsDefaultInTheReset()
    local src = Read("Notes.lua")
    local s = assert(src:find("local function OwnSettingRows()", 1, true))
    local e = assert(src:find("\n    return list, named\nend", s, true))
    local rows = src:sub(s, e)
    local list = assert(src:match("local RESET_TO = (%b{})"), "the reset's defaults")
    local missing = {}
    for key in rows:gmatch('Row%("(%w+)", [^\n]-, "check"') do
        if not list:find("%f[%w]" .. key .. " = ") then missing[#missing + 1] = key end
    end
    H.assertEq(table.concat(missing, ", "), "", "switches the reset leaves out")
    local count = 0
    for _ in list:gmatch("%w+ = ") do count = count + 1 end
    H.assertTrue(count >= 5, "defaults listed: " .. count)
end

local pass, fail, failures = H.runSuite("NotesReset", tests)
return { pass = pass, fail = fail, failures = failures }
