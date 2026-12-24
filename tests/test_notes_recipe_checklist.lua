-- Notes.lua RecipeRow, cut from the file: a recipe's reagents as a new
-- checklist, an item line each at what one craft takes.
local H = require("Harness")

local function Load(schematics)
    local f = assert(io.open(H.ADDON_ROOT .. "/Notes.lua", "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local s = assert(src:find("function notesNS.RecipeRow(recipeID, name)", 1, true))
    local e = assert(src:find("\nend\n", s, true))
    local w = { notes = {}, added = {}, opened = nil }
    local notesNS = {
        Checklist = { Init = function(note) note.list = { lines = {} } end },
        Lines = { Add = function(note, line) w.added[#w.added + 1] = line; note.list.lines[#note.list.lines + 1] = line end },
        OpenNote = function(id) w.opened = id end,
    }
    local env = {
        notesNS = notesNS, L = setmetatable({}, { __index = function(_, k) return k end }),
        CreateNote = function() local note = { id = #w.notes + 1 }; w.notes[#w.notes + 1] = note; return note end,
        C_TradeSkillUI = schematics and { GetRecipeSchematic = function(id)
            if not schematics[id] then error("no recipe") end
            return schematics[id]
        end } or nil,
        pcall = pcall, ipairs = ipairs, type = type,
    }
    assert(load(src:sub(s, e + 3), "=RecipeRow", "t", env))()
    return notesNS.RecipeRow, w
end

local RECIPES = {
    [100] = { reagentSlotSchematics = {
        { required = true, quantityRequired = 3, reagents = { { itemID = 2996 }, { itemID = 2589 } } },
        { required = true, quantityRequired = 1, reagents = { { itemID = 2320 } } },
        { required = false, quantityRequired = 1, reagents = { { itemID = 4305 } } } } },
    [200] = { reagentSlotSchematics = { { required = false, quantityRequired = 1, reagents = { { itemID = 1 } } } } },
}

local tests = {}

function tests.aRecipe_becomesAChecklistOfItsRequiredReagents()
    local RecipeRow, w = Load(RECIPES)
    local row = RecipeRow(100, "Linen Bag")
    H.assertEq(row.text, "RECIPE_CHECKLIST")
    H.assertEq(#w.notes, 0, "nothing made until the click")
    row.onClick()
    H.assertEq(w.notes[1].name, "Linen Bag", "named after the recipe")
    H.assertEq(#w.added, 2, "the optional slot is no line")
    H.assertEq(w.added[1].item, 2996, "a slot's first choice")
    H.assertEq(w.added[1].target, 3)
    H.assertEq(w.added[1].link, "item", "a counted item line")
    H.assertEq(w.added[2].item, 2320)
    H.assertEq(w.opened, 1, "the note opened")
end

function tests.noReagents_orNoRecipe_orNoSuchClient_noRow()
    local RecipeRow = Load(RECIPES)
    H.assertNil(RecipeRow(200, "Only optional"), "nothing required")
    H.assertNil(RecipeRow(424242, "Unknown"), "no such recipe")
    H.assertNil(Load(nil)(100, "Linen Bag"), "a client without recipe reagents")
end

local pass, fail, failures = H.runSuite("NotesRecipeChecklist", tests)
return { pass = pass, fail = fail, failures = failures }
