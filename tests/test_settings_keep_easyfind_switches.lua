-- This extension's settings page takes over EasyFind's Notes page when it
-- loads: it shows EasyFind's switches for notes too (the tooltip hint's,
-- chat names...), and so do its settings search rows. They went missing
-- (2026-11-23: "why no way to hide the tip for ctrl+right click"). Each
-- stands in the section it belongs to (2026-11-30: "why not properly
-- section things"); an EasyFind without the controls one by one still
-- gives them as a column.
local H = require("Harness")

local function Body(src, header)
    local s = assert(src:find(header, 1, true), header)
    local e = assert(src:find("\nend\n", s, true), header .. " end")
    return src:sub(s, e)
end

local tests = {}

function tests.pageAndSearchRows_carryEasyFindsSwitches()
    local f = assert(io.open(H.ADDON_ROOT .. "/Notes.lua", "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local page = Body(src, "function notesNS.BuildSettingsPage(page, kit)")
    for _, name in ipairs({ "click", "menus", "hint", "showOn", "here", "shopOffer", "prices", "priceSource" }) do
        H.assertTrue(page:find('Place(Core("' .. name .. '"))', 1, true) ~= nil, name .. " placed in its section")
    end
    H.assertTrue(page:find("if not core and ns.NotesSaveSwitches then ns.NotesSaveSwitches(page, kit, anchor) end", 1, true) ~= nil,
        "an older EasyFind's switches, as a column")
    local sections = {}
    for key in page:gmatch('Section%("([%u_]+)"%)') do sections[#sections + 1] = key end
    H.assertEq(table.concat(sections, ","),
        "NOTES_SEC_MAKING,NOTES_SEC_SHOWN,NOTES_SEC_LIST,NOTES_SEC_SHOPPING,NOTES_SEC_WINDOW")
    H.assertTrue(Body(src, "function notesNS.SettingRows()"):find("ns.NotesSaveSwitchRows()", 1, true) ~= nil,
        "the settings search lists them")
end

-- In a section, the rows of a kind stand together: its dropdowns and
-- number rows first, then its switches (2026-11-30: "why are they not
-- like all dropdowns by each other and radios by each other, for a given
-- section").
local SWITCHES = { menus = true, hint = true, here = true, shopOffer = true, lock = true, resize = true, esc = true,
                   classColors = true, foldHover = true }

function tests.inASection_theSwitchesComeAfterTheDropdowns()
    local f = assert(io.open(H.ADDON_ROOT .. "/Notes.lua", "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local page = Body(src, "function notesNS.BuildSettingsPage(page, kit)")
    local switched, placed = nil, 0
    for line in page:gmatch("[^\n]+") do
        local name = line:match('Place%(Core%("(%a+)"%)') or line:match('Place%(Own%("(%a+)"%)')
        if line:find('Section("', 1, true) and not line:find("local function", 1, true) then
            switched = nil
        elseif name and SWITCHES[name] then
            switched, placed = name, placed + 1
        elseif name or line:find("Place(kit.Keybind(", 1, true) or line:find("Place(kit.Checks(", 1, true)
            or line:find("Place(colorRow)", 1, true) then
            placed = placed + 1
            H.assertNil(switched, "a dropdown or button row under the switch " .. tostring(switched) .. ": " .. line)
        end
    end
    H.assertTrue(placed >= 15, "the page's rows were read: " .. placed)
end

function tests.theKeybindsLabel_isInSentenceCase_asTheRowsAroundIt()
    local f = assert(io.open(H.ADDON_ROOT .. "/Locales/enUS.lua", "rb"))
    local text = f:read("*a")
    f:close()
    H.assertTrue(text:find('L["OPT_KEYBIND_HOVER_NOTE"]             = "Open mouseover note"', 1, true) ~= nil)
end

local pass, fail, failures = H.runSuite("SettingsKeepEasyFindSwitches", tests)
return { pass = pass, fail = fail, failures = failures }
