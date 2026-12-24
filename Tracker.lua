local _, notesNS = ...
local ns = EasyFind and EasyFind._ns
if not (ns and notesNS.Checklist and notesNS.AllNotes) then return end

-- Notes shown with the tracked quests: a block of our own under the
-- objective tracker (never inside it: the game's tracker holds secure quest
-- item buttons). A "Notes" header, then each note as a tracker sets a zone:
-- its name beside a fold mark, its lines still to do set as objectives.
local Tracker = {}
notesNS.Tracker = Tracker

local CK = notesNS.Checklist
local L = ns.L
local sformat, mmin, mmax = string.format, math.min, math.max

local MAX_LINES = 8          -- lines a note shows before "and N more"
local PLAIN_LINES = 4        -- a plain note's first lines
local GAP, BLOCK_GAP = 10, 2
local MIN_WIDTH, MAX_WIDTH = 160, 320
-- With no tracker text to read: EasyFind's fonts, and these insets and heights.
local OWN = { headerH = 20, titleH = 18, lineH = 14, titleX = 16, lineX = 30 }
local FOLD_OVER = 2          -- a fold button's size over its name's font, where the tracker shows none to measure
local FOLD_GAP = 2           -- blank pixels between a fold button and the header's edge where the name leaves no room
local MINUS_TEX, PLUS_TEX = "Interface\\Buttons\\UI-MinusButton-Up", "Interface\\Buttons\\UI-PlusButton-Up"
local SAMPLE_DEPTH, SAMPLE_MOST = 5, 80   -- how deep and how many texts the tracker's look is read from
local LOOK_KEPT = 10         -- seconds a look read stands while the tracker has not changed shape
local SETTLE = 0.2           -- a burst of game events draws the block once, this long after its first
local NEAR_BOTTOM = 8        -- a tracker ending within this many pixels of its last row sizes to its rows
-- A tracker addon builds its frame some seconds into a login, with no game
-- event to say so: looked for at these seconds after the block's first draw, then no more.
local LATE_LOOKS = { 1, 3, 6, 12 }
local DIM = 0.5              -- the rows a hover leaves, until the tracker's own dimming is seen and taken
local HOVER_SETTLE = 0.1     -- a tracker may dim its rows a moment after the mouse lands: read once more then
local ROW_GAP = 4            -- blank pixels between rows where the tracker shows no two to measure
local MARK_WIDE = 12         -- a text no wider than this many pixels is a mark, not words
local LEVEL_NEAR = 3         -- texts starting within this many pixels of each other are one level
local FULL = 0.9             -- a child this much of its tracker's height is its backdrop, not a quest
local MENU_CHECK_TEX = "Interface\\Buttons\\UI-CheckBox-Check"
local DONE_COLOR = { 0.45, 0.85, 0.45 }
local GOLD, WHITE = { 1, 0.82, 0 }, { 1, 1, 1 }
local NONE = {}
local FOLDED_MARK = " +"     -- after the Notes header while it is folded, as a tracker marks a folded zone
-- The game's own tracker (retail and Forever) and what it folds a section
-- with: its art for open and shut ("-pressed" after each while held).
local GAME = "ObjectiveTrackerFrame"
local SECTION_FOLD = { open = "ui-questtrackerbutton-secondary-collapse", shut = "ui-questtrackerbutton-secondary-expand",
                       glow = "ui-questtrackerbutton-yellow-highlight" }
local SECTION_FOLD_SIZE = 16 -- a fold button's size in the tracker's own units, where a header shows none to measure
-- The trackers a block can sit under: another addon's standing in for the
-- game's first, then the game's by client.
local QUESTIE = "Questie_BaseFrame"
local ANCHORS = { QUESTIE, "KT_ObjectiveTrackerFrame", "ObjectiveTrackerFrame", "WatchFrame", "QuestWatchFrame" }
-- Trackers whose rows are another addon's frames: only theirs are dimmed
-- with ours and listened to for a hover, never the game's own.
local ADDON_TRACKERS = { [QUESTIE] = true, KT_ObjectiveTrackerFrame = true }
-- What changes a line's state: heard only while a note is tracked.
local EVENTS = { "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_WATCH_LIST_CHANGED",
                 "ACHIEVEMENT_EARNED", "NEW_MOUNT_ADDED", "NEW_PET_ADDED", "NEW_TOY_ADDED", "CURRENCY_DISPLAY_UPDATE",
                 "PLAYER_MONEY", "PLAYER_LEVEL_UP", "UPDATE_FACTION", "PLAYER_ENTERING_WORLD" }

-- ==== what the block says ====================================================

-- A plain note's first lines, their colors and links as bare words.
local function PlainLines(body)
    local out = {}
    for text in (body or ""):gmatch("[^\n]+") do
        text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):match("^%s*(.-)%s*$")
        if text ~= "" then
            out[#out + 1] = "- " .. text
            if #out == PLAIN_LINES then break end
        end
    end
    return out
end

-- A line as a tracker words an objective: a count first ("- 3/5 Linen
-- Cloth"), any other progress after the name.
local function LineWords(label, progress)
    if not progress or progress == "" then return "- " .. label end
    if progress:match("^%d+/%d+$") then return "- " .. progress .. " " .. label end
    return "- " .. label .. ": " .. progress
end

-- Each tracked note in the notes' own order: { id, title, lines, done,
-- folded }. A checklist shows what is left, its title how far it is.
function Tracker.Blocks()
    local blocks = {}
    for _, note in ipairs(notesNS.AllNotes()) do
        if note.tracked then
            local block = { id = note.id, title = notesNS.NoteTitle(note), lines = {}, folded = note.trackFolded == true }
            if CK.Is(note) then
                local left = 0
                for _, line in ipairs(note.list.lines) do
                    local done, progress = CK.LineState(note, line)
                    if not done then
                        left = left + 1
                        if #block.lines < MAX_LINES then block.lines[#block.lines + 1] = LineWords(CK.LineLabel(line), progress) end
                    end
                end
                local total = #note.list.lines
                block.title = sformat("%s (%d/%d)", block.title, total - left, total)
                if left > #block.lines then
                    block.lines[#block.lines + 1] = "  " .. sformat(L["IMPORT_PREVIEW_MORE_FMT"], left - #block.lines)
                end
                if left == 0 then block.lines[1], block.done = "- " .. L["CHECK_DONE"], true end
            else
                block.lines = PlainLines(note.body)
            end
            blocks[#blocks + 1] = block
        end
    end
    return blocks
end

function Tracker.IsTracked(id)
    local note = notesNS.NoteByID(id)
    return note ~= nil and note.tracked == true
end

function Tracker.SetTracked(id, on)
    local note = notesNS.NoteByID(id)
    if not note then return end
    note.tracked = on and true or nil
    if not on then note.trackFolded = nil end
    Tracker.Refresh()
end

-- A tracked note's lines folded under its name, or out again.
function Tracker.SetFolded(id, folded)
    local note = notesNS.NoteByID(id)
    if not note then return end
    note.trackFolded = folded and true or nil
    Tracker.Refresh()
end

-- The switch as a menu row, for the notes list and a note's own menu.
function Tracker.MenuRow(id)
    local on = Tracker.IsTracked(id)
    return { text = L["NOTES_TRACK"], icon = on and MENU_CHECK_TEX or nil, iconSide = "right",
             onClick = function() Tracker.SetTracked(id, not on) end }
end

-- ==== the block ==============================================================

local S = { frame = nil, header = nil, titles = {}, lines = {}, hovers = {}, watching = false, pending = nil,
            watches = {}, look = nil, lookAt = 0, reread = true, found = {},
            rows = {}, ears = {}, heard = {}, hot = nil, dim = nil }

local function Anchor()
    for i = 1, #ANCHORS do
        local f = _G[ANCHORS[i]]
        if f and f:IsShown() and f:GetLeft() then return f end
    end
    for i = 1, #ANCHORS do
        local f = _G[ANCHORS[i]]
        if f and f:GetLeft() then return f end
    end
    return nil
end

-- Whether the tracker above is folded down to its header (Questie keeps
-- that per character; the game's and its look-alikes on the frame): the
-- notes fold away with it.
local function Minimized()
    local anchor = Anchor()
    if not anchor then return false end
    if anchor == _G[QUESTIE] then
        local char = _G["Questie"] and _G["Questie"].db and _G["Questie"].db.char
        return char ~= nil and char.isTrackerExpanded == false
    end
    return anchor.isCollapsed == true
end

-- The game's own tracker is a tall holder of sections (Quests,
-- Achievements), each a header over its rows and as tall as they are; it
-- keeps its own height however many it shows. Its sections, nil for any
-- other tracker.
local function SectionsOf(anchor)
    if anchor ~= _G[GAME] then return nil end
    local sections = anchor.modules
    return type(sections) == "table" and sections or nil
end

local function LastSection(sections)
    local last, low
    for i = 1, #sections do
        local section = sections[i]
        if section:IsShown() and section:GetBottom() then
            local bottom = section:GetBottom() * section:GetEffectiveScale()
            if not low or bottom < low then last, low = section, bottom end
        end
    end
    return last
end

local function Num(value, fallback)
    if type(value) == "number" then return value end
    return fallback
end

-- The look of a section of the game's tracker, off one of its own (a shown
-- one first) and the tracker's own fonts and colors, in screen pixels:
-- Notes is laid out as one more. Read whether or not the tracker shows.
local function SectionLook(anchor)
    local sections = SectionsOf(anchor)
    local colors, rowFont = _G["OBJECTIVE_TRACKER_COLOR"], _G["ObjectiveTrackerLineFont"]
    if not (sections and type(colors) == "table" and rowFont) then return nil end
    local name, words = colors["Header"], colors["Normal"]
    local model
    for i = 1, #sections do
        local section = sections[i]
        if section.Header and section.Header.Text and (not model or section:IsShown()) then
            model = section
            if section:IsShown() then break end
        end
    end
    if not (model and name and words) then return nil end
    local header, scale = model.Header, anchor:GetEffectiveScale()
    local file, size, flags = header.Text:GetFont()
    local rowFile, rowSize, rowFlags = rowFont:GetFont()
    if not (file and size and rowFile and rowSize) then return nil end
    local r, g, b = header.Text:GetTextColor()
    local left, textLeft = header:GetLeft(), header.Text:GetLeft()
    local blockX = Num(model.blockOffsetX, 20) * scale
    local section = {
        row = header:GetHeight() * scale,
        -- Blank from the header to the first row, between two rows' words, and between two things listed.
        drop = -Num(model.fromHeaderOffsetY, -10) * scale,
        spacing = Num(model.lineSpacing, 4) * scale,
        between = -Num(model.fromBlockOffsetY, -10) * scale,
        width = header:GetWidth() * scale,
        hotTitle = colors["HeaderHighlight"] or name, hotLine = colors["NormalHighlight"] or words,
    }
    -- The fold button at a header's right end: its size and place off the
    -- tracker's own, its art the tracker's where the client has it.
    local button, art = header.MinimizeButton, header.Background
    local right, edge = button and button:GetRight(), header:GetRight()
    section.button = { wide = (button and button:GetWidth() or SECTION_FOLD_SIZE) * scale,
                       tall = (button and button:GetHeight() or SECTION_FOLD_SIZE) * scale,
                       past = (right and edge) and (right - edge) * scale or scale,
                       arrows = C_Texture.GetAtlasInfo(SECTION_FOLD.open) ~= nil }
    if art and art:IsShown() and art:GetAtlas() then
        section.art = { atlas = art:GetAtlas(), wide = art:GetWidth() * scale, tall = art:GetHeight() * scale }
    end
    return {
        header = { look = { file = file, size = size * scale, flags = flags, r = r, g = g, b = b,
                            inset = (left and textLeft) and (textLeft - left) * scale or 7 * scale } },
        title = { look = { file = rowFile, size = rowSize * scale, flags = rowFlags, r = name.r, g = name.g, b = name.b,
                           inset = blockX } },
        line = { look = { file = rowFile, size = rowSize * scale, flags = rowFlags, r = words.r, g = words.g, b = words.b,
                          inset = blockX }, dash = true },
        section = section,
    }
end

-- What the block hangs from, and by which corner: the tracker's own
-- bottom where it sizes to its rows, the last section of the game's (as
-- its next would be, however full it is), its lowest shown child where
-- another is a tall holder, its top while it is hidden or empty. Hung so,
-- the block moves and grows with the tracker at once. Third: a section.
local function Hold(anchor)
    if not anchor:IsShown() then return anchor, "TOPLEFT" end
    -- Questie's ends with its last row, also while it is still laying them out.
    if anchor == _G[QUESTIE] then return anchor, "BOTTOMLEFT" end
    local sections = SectionsOf(anchor)
    if sections then
        local last = LastSection(sections)
        if last then return last, "BOTTOMLEFT", true end
        return anchor, "TOPLEFT"
    end
    local scale = anchor:GetEffectiveScale()
    local whole, own = anchor:GetHeight() * scale, anchor:GetBottom() * scale
    local lowest, low
    local kids = { anchor:GetChildren() }
    for i = 1, #kids do
        local kid = kids[i]
        if kid:IsShown() and kid:GetBottom() and kid:GetLeft() then
            local s = kid:GetEffectiveScale()
            local tall = kid:GetHeight() * s
            if tall > 1 and tall < whole * FULL then
                local bottom = kid:GetBottom() * s
                if not low or bottom < low then lowest, low = kid, bottom end
            end
        end
    end
    if lowest and low - own > NEAR_BOTTOM then return lowest, "BOTTOMLEFT" end
    local screen = UIParent:GetHeight() * UIParent:GetEffectiveScale()
    if lowest or whole < screen * 0.5 then return anchor, "BOTTOMLEFT" end
    return anchor, "TOPLEFT"
end

-- The shown texts under a tracker, to SAMPLE_DEPTH: geometry and font only
-- (the game's own text may be withheld from addons in a fight). A fold
-- mark's sliver of text is no words.
local function Texts(frame, depth)
    local found = S.found
    local regions = { frame:GetRegions() }
    for i = 1, #regions do
        local region = regions[i]
        if #found < SAMPLE_MOST and region:IsObjectType("FontString") and region:IsShown() and region:GetLeft()
           and region:GetWidth() * region:GetEffectiveScale() > MARK_WIDE then
            found[#found + 1] = region
        end
    end
    if depth >= SAMPLE_DEPTH then return end
    local kids = { frame:GetChildren() }
    for i = 1, #kids do
        local kid = kids[i]
        if kid:IsShown() then
            -- An addon tracker's frames that take the mouse (a row, a zone's fold button): a hover on one is heard.
            if S.addon and kid:IsMouseEnabled() then S.ears[kid] = true end
            Texts(kid, depth + 1)
        end
    end
end

-- A text's words where an addon may read them (the game withholds some in a fight).
local function WordsOf(text)
    local words = text:GetText()
    if words == nil or (issecretvalue and issecretvalue(words)) or type(words) ~= "string" then return nil end
    return words
end

-- A text's look: its font in screen pixels, the color it shows (its words'
-- own color code over the text's), how far in from the tracker's left edge
-- it starts, how high it sits, whether its words open with a dash.
local function LookOf(text, edge)
    local file, size, flags = text:GetFont()
    if not (file and size) then return nil end
    local scale = text:GetEffectiveScale()
    local r, g, b = text:GetTextColor()
    local words = WordsOf(text)
    local code = words and words:match("|c%x%x(%x%x%x%x%x%x)")
    if code then
        r, g, b = tonumber(code:sub(1, 2), 16) / 255, tonumber(code:sub(3, 4), 16) / 255, tonumber(code:sub(5, 6), 16) / 255
    end
    local bare = words and words:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return { file = file, size = size * scale, flags = flags, r = r, g = g, b = b,
             inset = text:GetLeft() * scale - edge, top = (text:GetTop() or 0) * scale,
             bottom = (text:GetBottom() or 0) * scale,
             dash = bare and bare:match("^%s*%-%s") ~= nil, read = words ~= nil }
end

local function InsetLess(a, b) return a.inset < b.inset end

local function SameColor(a, b)
    return math.abs(a.r - b.r) < 0.05 and math.abs(a.g - b.g) < 0.05 and math.abs(a.b - b.b) < 0.05
end

-- The tracker's look, read off what it shows. Its texts fall into levels by
-- how far in they start: the first level is what it groups quests under (a
-- header, or a zone), the next what it lists there, the deepest an
-- objective. A level's look is its biggest text's; `mixed` when its texts
-- differ in color (a quest's by its difficulty), `dash` when they open
-- with one. A lone line of its own at the very top (the tracker's own
-- name) is no level. Nil with no text to read.
local function Sample(anchor)
    local found = S.found
    wipe(found)
    -- An addon's rows: the frames its texts sit on, to dim with ours.
    local addon = ADDON_TRACKERS[anchor:GetName() or ""] == true
    S.addon = addon
    wipe(S.rows)
    wipe(S.ears)
    Texts(anchor, 0)
    local edge = anchor:GetLeft() * anchor:GetEffectiveScale()
    local looks, top, low = {}, nil, nil
    for i = 1, #found do
        local look = LookOf(found[i], edge)
        if look then
            looks[#looks + 1] = look
            if not top or look.top > top.top then top = look end
            if not low or look.bottom < low then low = look.bottom end
            local row = addon and found[i]:GetParent()
            if row and row ~= anchor then S.rows[row] = true end
        end
    end
    wipe(found)
    -- Questie's first line is its own name, never a level.
    local named = anchor == _G[QUESTIE]
    if named and top then
        for i = #looks, 1, -1 do
            if looks[i] == top then table.remove(looks, i) end
        end
    end
    if #looks == 0 then return nil end
    table.sort(looks, InsetLess)
    local levels = {}
    for i = 1, #looks do
        local look = looks[i]
        local level = levels[#levels]
        if level and look.inset - level.from <= LEVEL_NEAR then
            level.count = level.count + 1
            level.mixed = level.mixed or not SameColor(level.first, look)
            level.dash = level.dash or look.dash
            level.unread = level.unread or not look.read
            level.hasTop = level.hasTop or look == top
            if look.size > level.look.size + 0.1 then level.look = look end
        else
            levels[#levels + 1] = { from = look.inset, look = look, first = look, count = 1, dash = look.dash,
                                    unread = not look.read, hasTop = look == top }
        end
    end
    if not named and #levels >= 4 then
        for i = 1, #levels do
            if levels[i].hasTop and levels[i].count == 1 then
                table.remove(levels, i)
                break
            end
        end
    end
    -- How far apart the tracker sets two rows of its first level (zone under zone).
    local step
    for i = 1, #looks do
        for j = 1, #looks do
            local apart = looks[i].top - looks[j].top
            if apart > 2 and looks[i].inset - levels[1].from <= LEVEL_NEAR and looks[j].inset - levels[1].from <= LEVEL_NEAR
               and (not step or apart < step) then
                step = apart
            end
        end
    end
    -- The small square buttons the tracker sets before a row (a quest's fold): their size, the commonest.
    local sizes, foldSize, most = {}, nil, 0
    for ear in pairs(S.ears) do
        local scale = ear:GetEffectiveScale()
        local wide, tall = ear:GetWidth() * scale, ear:GetHeight() * scale
        if math.abs(wide - tall) <= 1.5 and wide >= 6 and wide <= 30 then
            local size = math.floor(wide + 0.5)
            sizes[size] = (sizes[size] or 0) + 1
            if sizes[size] > most then foldSize, most = size, sizes[size] end
        end
    end
    return { header = levels[1], title = levels[2], line = #levels >= 3 and levels[#levels] or nil, low = low, step = step,
             foldSize = foldSize }
end

-- A level as it is kept between sessions: what the block wears, no more.
local function Kept(level)
    local l = level.look
    return { look = { file = l.file, size = l.size, flags = l.flags, r = l.r, g = l.g, b = l.b, inset = l.inset },
             mixed = level.mixed or nil, dash = level.dash or nil, unread = level.unread or nil, count = level.count }
end

-- A tracker with every zone folded shut shows no quest and no objective to
-- read: the look they had when last seen stands in, kept by tracker (and
-- saved, so a login with all of it folded still matches).
local function Recall(name, look)
    local db = EasyNotesDB
    if type(db) ~= "table" then return look end
    db.trackerLooks = type(db.trackerLooks) == "table" and db.trackerLooks or {}
    local kept = db.trackerLooks[name] or {}
    db.trackerLooks[name] = kept
    if look.title and look.line then
        kept.title, kept.line = Kept(look.title), Kept(look.line)
    elseif not look.line then
        -- With no objective read, a second level is a quest's only if it sits where quests were.
        local seen = kept.title
        if not (look.title and seen and math.abs(look.title.look.inset - seen.look.inset) <= LEVEL_NEAR) then
            look.title = seen or look.title
        end
        look.line = kept.line
    end
    return look
end

-- Where the block hangs: what from, by which corner, and how far from it
-- in its own units.
local function Place(anchor)
    local ui, scale = UIParent:GetEffectiveScale(), anchor:GetEffectiveScale()
    local hold, corner, section = Hold(anchor)
    -- The block's left edge is the tracker's, whatever it hangs from.
    local dx = (anchor:GetLeft() * scale - hold:GetLeft() * hold:GetEffectiveScale()) / ui
    local dy = -GAP
    -- Under a tracker that ends with its rows: where its next row would start, not past its bottom padding.
    local look = S.look
    if section then
        -- As far under the game's last section as it sets two of its own apart.
        dy = -Num(anchor.moduleSpacing, GAP) * scale / ui
    elseif hold == anchor and corner == "BOTTOMLEFT" and look and look.low and not S.small then
        local bottom = anchor:GetBottom() * scale
        local between = look.step and mmax(2, look.step - look.header.look.size) or ROW_GAP
        dy = (mmax(look.low, bottom) - between - bottom) / ui
    end
    return hold, corner, dx, dy
end

-- How far down the block may reach before the screen's bottom edge, in its
-- own units: what does not fit is cut. Nil with no tracker to hang from.
local function Room()
    local anchor = Anchor()
    if not anchor then return nil end
    local hold, corner, _, dy = Place(anchor)
    local edge
    if corner == "TOPLEFT" then edge = hold:GetTop() else edge = hold:GetBottom() end
    if not edge then return nil end
    return edge * hold:GetEffectiveScale() / UIParent:GetEffectiveScale() + dy
end

local function Hang()
    local frame, ui = S.frame, UIParent:GetEffectiveScale()
    local anchor = Anchor()
    local width
    frame:ClearAllPoints()
    if anchor then
        local hold, corner, dx, dy = Place(anchor)
        frame:SetPoint("TOPLEFT", hold, corner, dx, dy)
        width = anchor:GetWidth() * anchor:GetEffectiveScale() / ui
    else
        -- No tracker on this client: by the screen's right edge.
        width = MAX_WIDTH
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", UIParent:GetWidth() - width - 60, UIParent:GetHeight() * 0.7)
    end
    -- A section of the game's tracker is as wide as the tracker. Else never
    -- narrower than its own words, up to the most a block is wide.
    if S.look and S.look.section then
        frame:SetWidth(S.look.section.width / ui)
    else
        frame:SetWidth(mmax(MIN_WIDTH, mmin(mmax(width, S.wanted or 0), MAX_WIDTH)))
    end
end

-- ==== a hover dims the rest ==================================================

-- Whether a hover dims at all: under Questie, its own switch for that.
local function Fades()
    if S.anchorName == QUESTIE then
        local profile = _G["Questie"] and _G["Questie"].db and _G["Questie"].db.profile
        if profile and profile.trackerDisableHoverFade then return false end
    end
    return true
end

-- The rows as a hover leaves them, by the tracker's own rule: what is
-- under the mouse stays full and every other row dims. A note's name or
-- line keeps that note's name and lines; the Notes header keeps itself
-- alone, as a zone's name does. An addon tracker's own rows dim with ours
-- while the mouse is on ours, and come back when it leaves.
local function Shade()
    local hot = S.hot
    local section = S.look and S.look.section
    if section then
        -- The game's tracker lights the words under the mouse and dims nothing.
        local name, words = S.look.title.look, S.look.line.look
        if S.header then S.header:SetAlpha(1) end
        for i = 1, #S.titles do
            local title = S.titles[i]
            local color = hot == title.noteID and section.hotTitle or name
            title.text:SetTextColor(color.r, color.g, color.b)
            title:SetAlpha(1)
        end
        for i = 1, #S.lines do
            local line = S.lines[i]
            local color = hot == line.noteID and section.hotLine or words
            if not line.done then line:SetTextColor(color.r, color.g, color.b) end
            line:SetAlpha(1)
        end
        return
    end
    local dim = (hot and Fades()) and (S.dim or DIM) or 1
    if S.header then S.header:SetAlpha((not hot or hot == "header") and 1 or dim) end
    for i = 1, #S.titles do
        local title = S.titles[i]
        title:SetAlpha((not hot or hot == title.noteID) and 1 or dim)
    end
    for i = 1, #S.lines do
        local line = S.lines[i]
        line:SetAlpha((not hot or hot == line.noteID) and 1 or dim)
    end
    -- While the mouse is on the tracker itself, its rows are its own to dim.
    if hot and hot ~= "tracker" then
        for row in pairs(S.rows) do row:SetAlpha(dim) end
        S.dimmedTracker = true
    elseif not hot and S.dimmedTracker then
        for row in pairs(S.rows) do row:SetAlpha(1) end
        S.dimmedTracker = false
    end
end

local function RowEnter(self)
    S.hot = self.noteID or "header"
    Shade()
end

local function RowLeave()
    S.hot = nil
    Shade()
end

-- The tracker's own dimming, read off its rows: the least alpha among
-- them while one is hovered, nil when none is dimmed.
local function TrackerDim()
    local least = 1
    for row in pairs(S.rows) do
        local alpha = row:GetAlpha()
        if alpha < least then least = alpha end
    end
    return least < 1 and least or nil
end

-- Ours dim as the tracker's rows did; true when they did. final: no
-- dimming seen means the tracker is set not to dim, and that is kept.
local function FollowTracker(final)
    local dim = TrackerDim()
    if dim or final then
        S.dim = dim
        local kept = type(EasyNotesDB) == "table" and type(EasyNotesDB.trackerLooks) == "table" and S.anchorName
            and EasyNotesDB.trackerLooks[S.anchorName]
        if kept then kept.dim = dim end
    end
    if not dim then return false end
    S.hot = "tracker"
    if S.header then S.header:SetAlpha(dim) end
    for i = 1, #S.titles do S.titles[i]:SetAlpha(dim) end
    for i = 1, #S.lines do S.lines[i]:SetAlpha(dim) end
    return true
end

-- A tracker that dims a moment after the mouse lands is read once more.
local function FollowLate()
    local over = S.over
    if over and over:IsMouseOver() then FollowTracker(true) end
end

-- A row or a button of the tracker above under the mouse: it dims its
-- other rows (or not, when it is set not to); ours take the same.
local function TrackerRowEnter(self)
    S.over = self
    if not FollowTracker(false) then C_Timer.After(HOVER_SETTLE, FollowLate) end
end

local function TrackerRowLeave(self)
    if S.over == self then S.over = nil end
    if S.hot ~= "tracker" then return end
    S.hot = nil
    Shade()
end

local function Hear(frame)
    if S.heard[frame] or not frame.HookScript then return end
    S.heard[frame] = true
    frame:HookScript("OnEnter", TrackerRowEnter)
    frame:HookScript("OnLeave", TrackerRowLeave)
end

-- Each row of an addon's tracker, and each frame of it that takes the
-- mouse (the button over a zone's name), is listened to once.
local function HearRows()
    for row in pairs(S.rows) do Hear(row) end
    for ear in pairs(S.ears) do Hear(ear) end
end

-- A right-click on a note's name with no shortcut bound to it: where to
-- open it, and the switch that takes it off the tracker again.
local function TitleMenu(id)
    notesNS.UI:ShowEasyNotesMenu("EasyNotesTrackerMenu", {
        { text = _G["OPEN"] or "Open", onClick = function() notesNS.OpenNote(id) end },
        { text = L["NOTES_OPEN_WINDOW"], onClick = function() notesNS.Windows.OpenNote(id) end },
        { text = L["NOTES_READER"], onClick = function() notesNS.OpenReader(id) end },
        { isSeparator = true },
        Tracker.MenuRow(id),
    }, {})
end

-- A click as a tracker names one: its mouse button behind at most one held
-- key ("left", "shiftleft", "ctrlright"); nil with two keys held.
local BUTTONS = { LeftButton = "left", RightButton = "right" }
local function Shortcut(button)
    local name = BUTTONS[button]
    if not name then return nil end
    local shift, ctrl, alt = IsShiftKeyDown(), IsControlKeyDown(), IsAltKeyDown()
    local held = (shift and 1 or 0) + (ctrl and 1 or 0) + (alt and 1 or 0)
    if held > 1 then return nil end
    return (shift and "shift" or ctrl and "ctrl" or alt and "alt" or "") .. name
end

-- What a click on a note does, as the tracker above takes it on a quest:
-- "link" (into the open chat box), "open", "untrack", "menu" or nothing.
-- Under Questie the clicks the player bound there, each one shortcut;
-- else the game's own rule: its chat link and quest watch clicks, any
-- other left click opening, a right-click the menu.
local function ClickOf(button)
    local box = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    local profile = S.anchorName == QUESTIE and _G["Questie"] and _G["Questie"].db and _G["Questie"].db.profile
    if profile then
        local click = Shortcut(button)
        if click == "shiftleft" and box then return "link", box end
        if click and click == profile.trackerbindUntrack then return "untrack" end
        if click and click == profile.trackerbindOpenQuestLog then return "open" end
        return button == "RightButton" and "menu" or nil
    end
    if box and IsModifiedClick("CHATLINK") then return "link", box end
    if button == "RightButton" then return "menu" end
    return IsModifiedClick("QUESTWATCHTOGGLE") and "untrack" or "open"
end

local function TitleClicked(self, button)
    local id = self.noteID
    if not id then return end
    local what, box = ClickOf(button)
    if what == "link" then
        local note = notesNS.NoteByID(id)
        local link = note and ns.ResultLinks and ns.ResultLinks:BuildShareText({ name = notesNS.NoteTitle(note),
            category = "Notes", noteID = id })
        if link then box:Insert(link) end
    elseif what == "untrack" then
        Tracker.SetTracked(id, false)
    elseif what == "open" then
        notesNS.OpenNote(id)
    elseif what == "menu" then
        TitleMenu(id)
    end
end

-- The small button before a note's name folds its lines, as the one before a quest's.
local function FoldClicked(self)
    local title = self:GetParent()
    if title.noteID then Tracker.SetFolded(title.noteID, not title.folded) end
end

-- The Notes header is clicked as a zone's name: it folds every note away
-- under it; with Shift it folds each note's lines; a right-click opens Notes.
local function HeaderClicked(_, button)
    if button == "RightButton" then return notesNS.Open() end
    if IsShiftKeyDown() then
        local fold = false
        for _, note in ipairs(notesNS.AllNotes()) do
            if note.tracked and not note.trackFolded then fold = true end
        end
        for _, note in ipairs(notesNS.AllNotes()) do
            if note.tracked then note.trackFolded = fold or nil end
        end
    elseif type(EasyNotesDB) == "table" then
        EasyNotesDB.trackerFolded = not EasyNotesDB.trackerFolded or nil
    end
    Tracker.Refresh()
end

-- The fold button a section's header carries in the game's tracker.
local function SectionFoldClicked()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    HeaderClicked(nil, "LeftButton")
end

-- Text between the block's sides, cut with dots where it runs past them.
local function Fit(text, y, indent)
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", S.frame, "TOPLEFT", indent, y)
    text:SetPoint("RIGHT", S.frame, "RIGHT", 0, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
end

-- A text in a tracker level's font and color, else EasyFind's. A level
-- whose texts differ in color (quests by their difficulty) lends none.
local function Wear(text, level, ours, color)
    if level then
        local look = level.look
        text:SetFont(look.file, look.size / UIParent:GetEffectiveScale(), look.flags)
        if level.mixed then text:SetTextColor(color[1], color[2], color[3]) else text:SetTextColor(look.r, look.g, look.b) end
    else
        text:SetFontObject(ours)
        text:SetTextColor(color[1], color[2], color[3])
    end
end

-- A row the whole block wide that takes clicks, its words on it.
local function Row(onClick)
    local row = CreateFrame("Button", nil, S.frame)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", onClick)
    row:SetScript("OnEnter", RowEnter)
    row:SetScript("OnLeave", RowLeave)
    return row
end

local function Span(row, y, height)
    row:SetHeight(height)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", S.frame, "TOPLEFT", 0, y)
    row:SetPoint("RIGHT", S.frame, "RIGHT", 0, 0)
end

-- The mouse on a note's fold button counts for its note, as on its name.
local function FoldEnter(self) RowEnter(self:GetParent()) end

local function Title(n)
    local title = S.titles[n]
    if not title then
        title = Row(TitleClicked)
        local fold = CreateFrame("Button", nil, title)
        fold.art = fold:CreateTexture(nil, "ARTWORK")
        fold.art:SetAllPoints(fold)
        fold:SetScript("OnClick", FoldClicked)
        fold:SetScript("OnEnter", FoldEnter)
        fold:SetScript("OnLeave", RowLeave)
        title.fold = fold
        S.titles[n] = title
    end
    return title
end

local function Line(n)
    local line = S.lines[n]
    if not line then
        line = S.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        S.lines[n] = line
        -- A line is its note's, as an objective is its quest's: the mouse
        -- over it counts for the note, and a click on it is a click on its name.
        local hover = CreateFrame("Button", nil, S.frame)
        hover:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        hover:SetScript("OnClick", TitleClicked)
        hover:SetScript("OnEnter", RowEnter)
        hover:SetScript("OnLeave", RowLeave)
        S.hovers[n] = hover
    end
    return line
end

-- The Notes header as a section's in the game's tracker: that header's art
-- behind it, a fold button at its right end as the tracker's own have, in
-- the tracker's arrows where the client has that art, else plus and minus.
-- Neither on any other tracker.
local function Dress(section, folded)
    local header, ui = S.header, UIParent:GetEffectiveScale()
    local button, art = section and section.button, section and section.art
    if button and not header.fold then
        header.fold = CreateFrame("Button", nil, header)
        header.fold:SetScript("OnClick", SectionFoldClicked)
        header.fold:SetScript("OnEnter", FoldEnter)
        header.fold:SetScript("OnLeave", RowLeave)
    end
    local fold = header.fold
    if fold then
        fold:SetShown(button ~= nil)
        if button then
            fold:SetSize(button.wide / ui, button.tall / ui)
            fold:ClearAllPoints()
            fold:SetPoint("RIGHT", header, "RIGHT", button.past / ui, 0)
            if button.arrows then
                local state = folded and SECTION_FOLD.shut or SECTION_FOLD.open
                fold:SetNormalAtlas(state)
                fold:SetPushedAtlas(state .. "-pressed")
                fold:SetHighlightAtlas(SECTION_FOLD.glow, "ADD")
            else
                local face = folded and PLUS_TEX or MINUS_TEX
                fold:SetNormalTexture(face)
                fold:SetPushedTexture(face)
                fold:SetHighlightTexture(face, "ADD")
            end
        end
    end
    if art and not header.art then header.art = header:CreateTexture(nil, "BACKGROUND") end
    if header.art then
        header.art:SetShown(art ~= nil)
        if art then
            header.art:SetAtlas(art.atlas)
            header.art:SetSize(art.wide / ui, art.tall / ui)
            header.art:ClearAllPoints()
            header.art:SetPoint("CENTER", header, "CENTER", 0, 0)
        end
    end
end

-- Nothing of the block shows: its tracker folded, or no room for its header.
local function Away()
    if S.header then S.header:Hide() end
    for i = 1, #S.titles do S.titles[i]:Hide() end
    for i = 1, #S.lines do
        S.lines[i]:Hide()
        S.hovers[i]:Hide()
    end
    S.frame:SetHeight(1)
end

-- The header in the tracker's header look; a note's name where and how the
-- tracker names a group of quests, its fold mark at the header's edge; its
-- lines as the tracker's objectives. Under the game's tracker the block is
-- a section of it: its header's height, its rows as tall as their words
-- with its blank between, each note set apart as it sets two quests, a
-- note's fold button at its row's right end under the header's. What
-- would run past the screen's bottom edge is cut, as a tracker cuts what
-- it has no room for.
local function Render(blocks)
    local allFolded = type(EasyNotesDB) == "table" and EasyNotesDB.trackerFolded == true
    if S.small then return Away() end
    local look, ui = S.look, UIParent:GetEffectiveScale()
    local headerLevel, titleLevel, lineLevel = look and look.header, look and look.title, look and look.line
    titleLevel = titleLevel or headerLevel
    local headerX = headerLevel and headerLevel.look.inset / ui or 0
    local headerH = headerLevel and headerLevel.look.size / ui + 6 or OWN.headerH
    local titleSize = titleLevel and titleLevel.look.size / ui
    local titleH = titleSize and titleSize + 5 or OWN.titleH
    local lineH = lineLevel and lineLevel.look.size / ui + 3 or (titleSize and titleSize + 1) or OWN.lineH
    -- A fold button ends where its note's name starts, as a tracker sets a
    -- quest's; the name moves in where that leaves the button no room.
    local foldSize = look and look.foldSize and look.foldSize / ui or (titleSize or 12) + FOLD_OVER
    local titleX = look and look.title and look.title.look.inset / ui or headerX + OWN.titleX
    local section = look and look.section
    local spacing, between = 0, BLOCK_GAP
    if section then
        headerH, spacing = section.row / ui, section.spacing / ui
        between = section.between / ui - spacing
        foldSize = section.button.tall / ui
    elseif titleX < headerX + foldSize + FOLD_GAP then
        titleX = headerX + foldSize + FOLD_GAP
    end
    local room, full = S.room, false
    if room and headerH > room + 0.5 then return Away() end
    local lineX = lineLevel and lineLevel.look.inset / ui or titleX + (OWN.lineX - OWN.titleX)
    if lineX <= titleX and not section then lineX = titleX + (OWN.lineX - OWN.titleX) end
    -- A tracker whose objectives were read and open with no dash gets none.
    local dashless = lineLevel ~= nil and not lineLevel.unread and not lineLevel.dash

    if not S.header then S.header = Row(HeaderClicked) end
    Span(S.header, 0, headerH)
    if section then
        -- Its name midway up the header, clear of the fold button.
        local text = S.header.text
        text:ClearAllPoints()
        text:SetPoint("LEFT", S.header, "LEFT", headerX, 0)
        text:SetPoint("RIGHT", S.header, "RIGHT", -(section.button.wide / ui + FOLD_GAP), 0)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
    else
        Fit(S.header.text, 0, headerX)
    end
    Wear(S.header.text, headerLevel, "GameFontNormal", GOLD)
    S.header.text:SetText((allFolded and not section) and (L["APP_NOTES"] .. FOLDED_MARK) or L["APP_NOTES"])
    Dress(section, allFolded)
    S.header:Show()
    if allFolded then blocks = NONE end
    local y, t, l = -headerH, 0, 0
    if section then y = y - section.drop / ui end
    local wanted = headerX + S.header.text:GetStringWidth()
    -- Where the last row's words end, down from the block's top.
    local bottom = headerH
    for _, block in ipairs(blocks) do
        local title = Title(t + 1)
        title.noteID, title.folded = block.id, block.folded
        Fit(title.text, y, titleX)
        Wear(title.text, titleLevel, "GameFontHighlight", WHITE)
        title.text:SetText(block.title)
        local tall = section and title.text:GetStringHeight() + spacing or titleH
        if room and tall - spacing - y > room + 0.5 then break end
        t = t + 1
        Span(title, y, tall)
        local fold = title.fold
        fold:SetSize(foldSize, foldSize)
        fold:ClearAllPoints()
        if section then
            -- At the row's right end, under the header's own, level with the name's words; the name stops short of it.
            fold:SetPoint("RIGHT", S.frame, "TOPRIGHT", section.button.past / ui, y - (tall - spacing) / 2)
            title.text:SetPoint("RIGHT", S.frame, "RIGHT", -(foldSize + FOLD_GAP), 0)
        else
            fold:SetPoint("TOPRIGHT", S.frame, "TOPLEFT", titleX, y - (titleH - foldSize) / 2)
        end
        if section and section.button.arrows then
            fold.art:SetAtlas(block.folded and SECTION_FOLD.shut or SECTION_FOLD.open)
            fold:SetHighlightAtlas(SECTION_FOLD.glow, "ADD")
        else
            fold.art:SetTexCoord(0, 1, 0, 1)
            fold.art:SetTexture(block.folded and PLUS_TEX or MINUS_TEX)
            fold:SetHighlightTexture(block.folded and PLUS_TEX or MINUS_TEX, "ADD")
        end
        wanted = mmax(wanted, titleX + title.text:GetStringWidth())
        title:Show()
        bottom = tall - spacing - y
        y = y - tall
        for i = 1, block.folded and 0 or #block.lines do
            local line = Line(l + 1)
            Fit(line, y, lineX)
            Wear(line, lineLevel or titleLevel, "GameFontHighlightSmall", WHITE)
            line:SetText(dashless and block.lines[i]:gsub("^%- ", "", 1) or block.lines[i])
            local high = section and line:GetStringHeight() + spacing or lineH
            if room and high - spacing - y > room + 0.5 then
                full = true
                break
            end
            l = l + 1
            line.noteID, S.hovers[l].noteID, line.done = block.id, block.id, block.done
            Span(S.hovers[l], y, high)
            S.hovers[l]:Show()
            if block.done then line:SetTextColor(DONE_COLOR[1], DONE_COLOR[2], DONE_COLOR[3]) end
            wanted = mmax(wanted, lineX + line:GetStringWidth())
            line:Show()
            bottom = high - spacing - y
            y = y - high
        end
        if full then break end
        y = y - between
    end
    for i = t + 1, #S.titles do S.titles[i]:Hide() end
    for i = l + 1, #S.lines do
        S.lines[i]:Hide()
        S.hovers[i]:Hide()
    end
    if section then
        -- A section ends with its last row; folded, or cut to nothing, it is its header.
        S.frame:SetHeight(t > 0 and bottom or headerH)
    else
        S.frame:SetHeight(mmax(1, -y))
    end
    S.wanted = wanted + 4
    Shade()
end

-- The look of the tracker the block hangs from: read when the tracker
-- changed shape, and after LOOK_KEPT seconds at the next draw.
local function ReadLook()
    local anchor = Anchor()
    S.anchorName = anchor and anchor:GetName() or nil
    -- The game's tracker says how its sections look, shown or not; another is read off what it shows.
    local look = anchor and SectionLook(anchor) or nil
    local read = not look and anchor ~= nil and anchor:IsShown()
    if read then look = Sample(anchor) end
    if read and look then
        look = Recall(S.anchorName or "?", look)
        -- The dimming seen on this tracker before stands until it is seen again.
        local kept = type(EasyNotesDB) == "table" and EasyNotesDB.trackerLooks and EasyNotesDB.trackerLooks[S.anchorName or "?"]
        if S.dim == nil and kept and type(kept.dim) == "number" then S.dim = kept.dim end
        HearRows()
    end
    S.look, S.lookAt, S.reread = look, GetTime(), false
end

-- For the dev probe: the look last read.
function Tracker.Look() return S.look end

local function Fire()
    S.pending = nil
    Tracker.Refresh()
end

-- The block drawn again soon: in the next frame when the tracker itself
-- changed (now), else once a burst of game events has settled. No clock
-- runs between.
function Tracker.Soon(now)
    if now then
        if S.pending ~= "now" then
            S.pending = "now"
            C_Timer.After(0, Fire)
        end
    elseif not S.pending then
        S.pending = "later"
        C_Timer.After(SETTLE, Fire)
    end
end

local function TrackerChanged()
    S.reread = true
    Tracker.Soon(true)
end

-- The block moved with its tracker (a drag): only its room on the screen
-- changed, so it is drawn again with the look it has.
local function Moved(_, wide, tall)
    if wide == S.reachWide and tall == S.reachTall then return end
    S.reachWide, S.reachTall = wide, tall
    Tracker.Soon(true)
end

local function GameChanged()
    Tracker.Soon()
end

-- Words typed in a note: only a note on the tracker has anything to draw.
function Tracker.Typed()
    if S.watching then Tracker.Soon() end
end

local function Listen(watch, on)
    watch:SetScript("OnSizeChanged", on and TrackerChanged or nil)
    watch:SetScript("OnShow", on and TrackerChanged or nil)
    watch:SetScript("OnHide", on and TrackerChanged or nil)
end

local function Sliver(frame)
    if S.watches[frame] then return end
    local watch = CreateFrame("Frame", nil, frame)
    watch:SetAllPoints(frame)
    Listen(watch, true)
    S.watches[frame] = watch
end

-- A sliver of ours on each tracker hears it show, hide and change size (a
-- fold, a quest more): the game tells it, nothing asks. A tracker made
-- since the last draw gets its sliver, listening from the start.
local function Watch(on)
    if on then
        for i = 1, #ANCHORS do
            local anchor = _G[ANCHORS[i]]
            if anchor then
                Sliver(anchor)
                -- The game's tracker keeps its height while its sections grow, fold and go: each tells of itself.
                local sections = SectionsOf(anchor)
                for j = 1, sections and #sections or 0 do Sliver(sections[j]) end
            end
        end
    end
    if on == S.watching then return end
    S.watching = on
    S.reach:SetScript("OnSizeChanged", on and Moved or nil)
    for _, watch in pairs(S.watches) do Listen(watch, on) end
    for i = 1, #EVENTS do
        -- A client without the event throws on it.
        if on then pcall(S.frame.RegisterEvent, S.frame, EVENTS[i]) else pcall(S.frame.UnregisterEvent, S.frame, EVENTS[i]) end
    end
end

function Tracker.Refresh()
    local blocks = Tracker.Blocks()
    if #blocks == 0 then
        if S.frame then
            Watch(false)
            S.frame:Hide()
        end
        return
    end
    if not S.frame then
        S.frame = CreateFrame("Frame", "EasyNotesTrackerFrame", UIParent)
        S.frame:SetClampedToScreen(true)
        S.frame:SetScript("OnEvent", GameChanged)
        -- Hidden and shown with the tracker by Toggle Objective Tracker.
        if EasyFind.API.RegisterTrackerPiece then EasyFind.API.RegisterTrackerPiece(S.frame) end
        -- From the block's corner to the screen's: its size changes when the block is moved.
        S.reach = CreateFrame("Frame", nil, S.frame)
        S.reach:SetPoint("TOPLEFT", S.frame, "TOPLEFT", 0, 0)
        S.reach:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 0)
    end
    S.small = Minimized()
    -- A folded tracker shows too little to read: the look last read stays.
    if not S.small and (S.reread or GetTime() - S.lookAt >= LOOK_KEPT) then ReadLook() end
    S.room = Room()
    Render(blocks)
    Hang()
    S.frame:Show()
    Watch(true)
    if not S.lateLooks then
        S.lateLooks = true
        for i = 1, #LATE_LOOKS do C_Timer.After(LATE_LOOKS[i], TrackerChanged) end
    end
end

-- The notes loaded: the tracked ones come up a frame later, the tracker's
-- own place settled.
C_Timer.After(0, Tracker.Refresh)
