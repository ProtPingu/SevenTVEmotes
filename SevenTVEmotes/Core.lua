local addonName, ns = ...

-- Emotes are sent as plain text and drawn locally, so everyone who has the
-- addon sees them and everyone else just sees the word.
--
-- Only the on-screen font strings are changed. Replacing AddMessage or the
-- stored message would taint Blizzard's chat code on current clients.

local PATH = "Interface\\AddOns\\" .. addonName .. "\\Emotes\\"
local TICK = 0.05

ns.defaults = { enabled = true, animate = true, bubbles = true, size = 26, words = false,
    minimap = true, minimapAngle = 200 }
ns.db = ns.defaults
ns.emotes, ns.byName = {}, {}

for _, d in ipairs(ns.EmoteData or {}) do
    local emote = {
        name = d[1], texture = PATH .. d[2] .. ".tga",
        sheetW = d[3], sheetH = d[4], cellW = d[5], cellH = d[6],
        columns = d[7], frames = d[8], fps = d[9], needsColons = d[10],
    }
    emote.lower = emote.name:lower()
    ns.emotes[#ns.emotes + 1] = emote
    ns.byName[emote.name] = emote
end

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end
ns.IsSecret = IsSecret

function ns.Print(message)
    print("|cff29b6f67TV Emotes:|r " .. message)
end

-- What to type so that the emote always shows.
function ns.Code(emote)
    if emote.needsColons and not ns.db.words then return ":" .. emote.name .. ":" end
    return emote.name
end

-- Pixel rectangle of the frame that is current at time `now`.
function ns.FrameRect(emote, now)
    local index = 0
    if emote.frames > 1 and ns.db.animate then
        index = math.floor(now * emote.fps) % emote.frames
    end
    local left = (index % emote.columns) * emote.cellW
    local top = math.floor(index / emote.columns) * emote.cellH
    return left, left + emote.cellW, top, top + emote.cellH
end

local function Markup(emote, now)
    local left, right, top, bottom = ns.FrameRect(emote, now)
    local height = ns.db.size
    local width = math.floor(height * emote.cellW / emote.cellH + 0.5)
    return ("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t"):format(emote.texture, height, width,
        emote.sheetW, emote.sheetH, left, right, top, bottom)
end

local function Lookup(word)
    local emote = ns.byName[word]
    if emote and (ns.db.words or not emote.needsColons) then return emote end
    local inner = word:match("^:(.+):$")
    return inner and ns.byName[inner]
end

-- Escape sequences that must be copied through untouched.
local ESCAPES = {
    H = "^|H.-|h.-|h", T = "^|T.-|t", A = "^|A.-|a", K = "^|K.-|k",
    c = "^|c%x%x%x%x%x%x%x%x",
}

-- Returns the text with emotes, and whether any of them move.
function ns.Render(text, now)
    local moving = false
    local function Replace(word)
        local emote = Lookup(word)
        if not emote then return nil end
        if emote.frames > 1 and ns.db.animate then moving = true end
        return Markup(emote, now)
    end
    local out, position = {}, 1
    while position <= #text do
        local bar = text:find("|", position, true)
        out[#out + 1] = text:sub(position, (bar or 0) - 1):gsub("%S+", Replace)
        if not bar then break end
        local pattern = ESCAPES[text:sub(bar + 1, bar + 1)]
        local _, last = nil, nil
        if pattern then _, last = text:find(pattern, bar) end
        if not last and text:find("^|cn", bar) then _, last = text:find("^|cn[^:]+:", bar) end
        last = last or bar + 1
        out[#out + 1] = text:sub(bar, last)
        position = last + 1
    end
    return table.concat(out), moving
end

-- fontString -> { raw, shown, moving }
local states = setmetatable({}, { __mode = "k" })

function ns.UpdateFontString(fontString, now, tick)
    local text = fontString:GetText()
    if IsSecret(text) or type(text) ~= "string" or text == "" then return end
    local state = states[fontString]
    if state and text == state.shown then
        if not (tick and state.moving) and state.version == ns.version then return end
        text = state.raw
    end
    if not state then
        state = {}
        states[fontString] = state
    end
    local shown, moving = text, false
    if ns.db.enabled then shown, moving = ns.Render(text, now) end
    local previous = fontString:GetText()
    state.raw, state.shown, state.moving, state.version = text, shown, moving, ns.version
    if shown ~= previous then fontString:SetText(shown) end
end

-- Bumped when a setting changes so that visible lines are drawn again.
ns.version = 0
function ns.Refresh() ns.version = ns.version + 1 end

local lastTick = setmetatable({}, { __mode = "k" })
local function OnChatUpdate(frame)
    local lines = frame.visibleLines
    if type(lines) ~= "table" then return end
    local now = GetTime()
    local tick = now - (lastTick[frame] or 0) >= TICK
    if tick then lastTick[frame] = now end
    for index = 1, #lines do
        local line = lines[index]
        local visible = line:IsShown()
        if not IsSecret(visible) and visible then ns.UpdateFontString(line, now, tick) end
    end
end

-- Runs after Blizzard's own OnUpdate, so new lines never flash as plain text.
local hooked = {}
local function HookChatFrames()
    for _, name in ipairs(CHAT_FRAMES or {}) do
        local frame = _G[name]
        if frame and not hooked[frame] and frame ~= ChatFrame2 then
            hooked[frame] = true
            frame:HookScript("OnUpdate", OnChatUpdate)
            if ns.AttachEditBox then ns.AttachEditBox(frame.editBox or _G[name .. "EditBox"]) end
        end
    end
end

local function Usable(object)
    return not (object.IsForbidden and object:IsForbidden())
end

local function UpdateBubbles(now)
    local bubbles = C_ChatBubbles.GetAllChatBubbles(false)
    if IsSecret(bubbles) or type(bubbles) ~= "table"
        or (canaccesstable and not canaccesstable(bubbles)) then return end
    local function Scan(holder)
        for _, region in ipairs({ holder:GetRegions() }) do
            if Usable(region) and region:IsObjectType("FontString") then
                ns.UpdateFontString(region, now, true)
            end
        end
    end
    for _, bubble in pairs(bubbles) do
        if Usable(bubble) then
            Scan(bubble)
            for _, child in ipairs({ bubble:GetChildren() }) do
                if Usable(child) then Scan(child) end
            end
        end
    end
end

local function Toggle(key, label)
    ns.db[key] = not ns.db[key]
    ns.Refresh()
    ns.Print(label .. (ns.db[key] and " on." or " off."))
end

local function OnSlash(input)
    local command, value = input:match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()
    if command == "" then
        ns.ToggleWindow()
    elseif command == "settings" or command == "config" or command == "options" then
        ns.ToggleWindow("settings")
    elseif command == "size" then
        local size = tonumber(value)
        if size and size >= 12 and size <= 64 then
            ns.db.size = math.floor(size)
            ns.Refresh()
            ns.Print("size set to " .. ns.db.size .. ".")
        else
            ns.Print("use a size from 12 to 64, for example /7tv size 32 (now " .. ns.db.size .. ").")
        end
    elseif command == "toggle" then Toggle("enabled", "emotes")
    elseif command == "animate" then Toggle("animate", "animation")
    elseif command == "bubbles" then Toggle("bubbles", "speech bubble emotes")
    elseif command == "words" then Toggle("words", "everyday-word emotes without colons")
    else
        ns.Print("/7tv opens the emote window. Options:")
        print("  /7tv settings - all settings in one place")
        print("  /7tv size 32 - emote size")
        print("  /7tv animate - animation on/off")
        print("  /7tv bubbles - emotes in speech bubbles on/off")
        print("  /7tv words - let everyday words like \"ok\" be emotes without colons")
        print("  /7tv toggle - all emotes on/off")
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("UPDATE_CHAT_WINDOWS")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name ~= addonName then return end
        SevenTVEmotesDB = type(SevenTVEmotesDB) == "table" and SevenTVEmotesDB or {}
        for key, value in pairs(ns.defaults) do
            if type(SevenTVEmotesDB[key]) ~= type(value) then SevenTVEmotesDB[key] = value end
        end
        for _, key in ipairs({ "favourites", "recent", "position" }) do
            if type(SevenTVEmotesDB[key]) ~= "table" then SevenTVEmotesDB[key] = {} end
        end
        ns.db = SevenTVEmotesDB
        ns.UpdateMinimapButton()
        ns.RegisterOptions()
        SLASH_SEVENTVEMOTES1, SLASH_SEVENTVEMOTES2 = "/7tv", "/emotes7tv"
        SlashCmdList.SEVENTVEMOTES = OnSlash
    else
        HookChatFrames()
    end
end)

-- Whisper windows are created on demand.
if FCF_OpenTemporaryWindow then hooksecurefunc("FCF_OpenTemporaryWindow", HookChatFrames) end

if C_ChatBubbles and C_ChatBubbles.GetAllChatBubbles then
    local elapsed = 0
    events:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < TICK then return end
        elapsed = 0
        if ns.db.bubbles then UpdateBubbles(GetTime()) end
    end)
end
