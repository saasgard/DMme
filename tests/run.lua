-- Tests for DMme's text handling (names, links, emoji, /who lines...).
-- Runs outside the game with plain Lua 5.1, from the addon folder:
--     lua tests/run.lua
-- The WoW API is replaced by simple stand-ins (below), and every addon
-- file in DMme.toc is loaded the way the game loads it.

----------------------------------------------------------------------
-- WoW stand-ins
----------------------------------------------------------------------
-- An object that accepts any method call (frames, fonts, textures...).
local function Dummy()
    return setmetatable({}, {
        __index = function() return function() return Dummy() end end,
    })
end

local units = { player = { "Tester" } } -- [unit] = { name, realm }

date, time = os.date, os.time
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, tremove = table.insert, table.remove
hooksecurefunc = function() end
local onEvent = {} -- every OnEvent handler set while loading, in order
CreateFrame = function()
    local f = Dummy()
    f.SetScript = function(_, what, fn) if what == "OnEvent" then onEvent[#onEvent + 1] = fn end end
    return f
end
local sentTo = {} -- who whispers went to
local refuse -- set: the game refuses the whisper
SendChatMessage = function(_, _, _, to)
    if refuse then refuse() else sentTo[#sentTo + 1] = to end
end
CreateFont = function() return Dummy() end
ChatFontNormal, GameTooltip, DEFAULT_CHAT_FRAME, UIParent = Dummy(), Dummy(), Dummy(), Dummy()
UISpecialFrames, StaticPopupDialogs, SlashCmdList = {}, {}, {}
SOUNDKIT = { TELL_MESSAGE = 1 }
GetLocale = function() return "enUS" end
GetRealmName = function() return "My Realm" end
GetNormalizedRealmName = function() return "MyRealm" end
GetTime = function() return 0 end
UnitName = function(unit) local u = units[unit] if u then return u[1], u[2] end end
UnitIsPlayer = function(unit) return units[unit] ~= nil end
UnitClass = function() return "Warrior", "WARRIOR" end
IsInGroup = function() return units.party1 ~= nil end
IsInRaid = function() return false end
GetNumGroupMembers = function() return units.party1 and 2 or 0 end
GetNumSubgroupMembers = function() return units.party1 and 1 or 0 end
LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior", DEMONHUNTER = "Demon Hunter" }
C_Timer = { After = function() end, NewTimer = function() return Dummy() end, NewTicker = function() return Dummy() end }
GetBindingKey = function() end

----------------------------------------------------------------------
-- Load the addon
----------------------------------------------------------------------
local ns = {}
local whisperEvent -- the OnEvent handler of Whispers.lua
local toc = assert(io.open("DMme.toc"))
for line in toc:lines() do
    local file = line:match("^([%w_]+%.lua)%s*$")
    if file then
        local chunk = assert(loadfile(file))
        chunk("DMme", ns)
        if file == "Whispers.lua" then whisperEvent = onEvent[#onEvent] end
    end
end
toc:close()

----------------------------------------------------------------------
-- Tiny test runner
----------------------------------------------------------------------
local passed, failed = 0, 0
local function eq(got, want, what)
    if got == want then
        passed = passed + 1
    else
        failed = failed + 1
        print(("FAIL %s\n     got:  %s\n     want: %s"):format(what, tostring(got), tostring(want)))
    end
end

----------------------------------------------------------------------
-- Names
----------------------------------------------------------------------
eq(ns.FullName("  bob "), "Bob", "FullName trims and capitalises")
eq(ns.FullName("Bob-MyRealm"), "Bob", "FullName drops your own realm")
eq(ns.FullName("Bob-Other"), "Bob-Other", "FullName keeps other realms")
eq(ns.FullName("BN:Bob#1234"), "BN:Bob#1234", "FullName keeps Battle.net keys")
eq(ns.FullName(""), nil, "FullName of an empty name")
eq(ns.FullName("дима"), "Дима", "FullName capitalises Cyrillic")
eq(ns.FullName("ярослав"), "Ярослав", "FullName capitalises Cyrillic Р-Я")
eq(ns.FullName("élodie"), "Élodie", "FullName capitalises accented Latin")
eq(ns.FullName("하늘"), "하늘", "FullName leaves Korean untouched")
eq(ns.FullName("龙王-Other"), "龙王-Other", "FullName leaves Chinese untouched")
eq(ns.Lower("ДИМА Élodie ABC 하늘"), "дима élodie abc 하늘", "Lower handles Cyrillic, accents and Korean")
eq(ns.ShortName("BN:Bob#1234"), "Bob", "ShortName of a Battle.net key")
eq(ns.ShortName("Bob-Other"), "Bob", "ShortName drops the realm")

----------------------------------------------------------------------
-- Web addresses
----------------------------------------------------------------------
local function url(word)
    local lead, u, trail = ns.FindURL(word)
    if not u then return nil end
    return lead .. "<" .. u .. ">" .. trail
end
eq(url("https://wowhead.com/item=1"), "<https://wowhead.com/item=1>", "URL with http")
eq(url("www.example.org"), "<www.example.org>", "URL with www")
eq(url("(discord.gg/abc)."), "(<discord.gg/abc>).", "URL inside punctuation")
eq(url("example.de"), "<example.de>", "country ending .de")
eq(url("10:30"), nil, "a time is not a URL")
eq(url("do.it"), nil, ".it is not taken as a URL")
eq(url("hello"), nil, "a word is not a URL")
eq(url("|Hitem:1|h[a.com]|h"), nil, "never inside a game link")

----------------------------------------------------------------------
-- Community invites and plain text
----------------------------------------------------------------------
local invite = ns.LabelInvites("look |HclubTicket:abc|h[Pristine Circlet]|h")
eq(invite:find("[Community invite: Pristine Circlet]", 1, true) ~= nil, true, "invite is labelled")
eq(ns.PlainText("|cffff0000red|r |Hitem:1|h[Sword]|h"), "red [Sword]", "PlainText removes colours and links")
eq(ns.PlainText("a||b"), "a|b", "PlainText unescapes ||")
eq(ns.SearchText({ m = "|cffff0000HeLLo|r" }), "hello", "SearchText is lower-case plain text")

----------------------------------------------------------------------
-- Emoji
----------------------------------------------------------------------
local E = ns.Emoji
eq(E.Render(":) hi"), E.Tex("smile") .. " hi", "emoji shortcut")
eq(E.Render("nice :D!"), "nice " .. E.Tex("grin") .. "!", "emoji with punctuation after it")
eq(E.Render("at 10:30"), "at 10:30", "a time stays text")
eq(E.Render("\240\159\148\165"), E.Tex("fire"), "real emoji")

----------------------------------------------------------------------
-- /who lines in chat
----------------------------------------------------------------------
local stored
ns.StoreProfile = function(name, data) stored = { name = name, data = data } end
eq(ns.ParseWhoLine("|Hplayer:Bob|h[Bob]|h: Level 60 Night Elf Warrior <The Guild> - Darnassus"), true, "who line parsed")
eq(stored and stored.name, "Bob", "who: name")
eq(stored and stored.data.level, 60, "who: level")
eq(stored and stored.data.race, "Night Elf", "who: two-word race")
eq(stored and stored.data.classFile, "WARRIOR", "who: class")
eq(stored and stored.data.guild, "The Guild", "who: guild")
eq(stored and stored.data.zone, "Darnassus", "who: zone")
ns.ParseWhoLine("|Hplayer:Ann|h[Ann]|h: Level 70 Blood Elf Demon Hunter - Silvermoon")
eq(stored and stored.data.classFile, "DEMONHUNTER", "who: two-word class")
eq(stored and stored.data.race, "Blood Elf", "who: race before a two-word class")
eq(ns.ParseWhoLine("|Hplayer:Bob|h[Bob]|h: hello there"), false, "a normal message is not a who line")

----------------------------------------------------------------------
-- Game message patterns (notices)
----------------------------------------------------------------------
local p = ns.GamePattern("No player named '%s' is currently playing.")
eq(("No player named 'Bob' is currently playing."):match(p), "Bob", "GamePattern captures the name")
eq(("No player named Bob."):match(p), nil, "GamePattern needs the whole message")

----------------------------------------------------------------------
-- Group check: same name on another realm doesn't count
----------------------------------------------------------------------
units.party1 = { "Bob", "Other" }
eq(ns.InMyGroup("Bob-Other"), true, "groupmate from another realm")
eq(ns.InMyGroup("Bob"), false, "same name, your realm, not in group")
units.party1 = nil

----------------------------------------------------------------------
-- Cleaning old saved data
----------------------------------------------------------------------
local now = time()
ns.session = {}
ns.DB = {
    guids = { Old = "g1", Logged = "g2", New = "g3" },
    profiles = { Old = {}, Fresh = {} },
    positions = { Old = {} },
    seen = { Old = now - 40 * 86400, Logged = now - 40 * 86400, New = now },
    log = { Logged = { entries = {} } },
    pinned = {}, mutes = {},
}
eq(ns.PruneStale(), 1, "one stale person removed")
eq(ns.DB.guids.Old, nil, "stale guid removed")
eq(ns.DB.profiles.Old, nil, "stale profile removed")
eq(ns.DB.positions.Old, nil, "stale position removed")
eq(ns.DB.guids.Logged, "g2", "kept: has saved history")
eq(ns.DB.guids.New, "g3", "kept: seen recently")
eq(ns.DB.seen.Fresh ~= nil, true, "unseen entries start their 30 days now")

----------------------------------------------------------------------
-- Long messages (sent as several whispers)
----------------------------------------------------------------------
local word = ("a"):rep(99) .. " " -- 100 bytes
local parts = ns.SplitMessage(("a"):rep(255))
eq(#parts, 1, "255 bytes fit in one whisper")
parts = ns.SplitMessage(word:rep(5))
eq(#parts, 3, "long message is split at spaces")
eq(parts[1], word .. ("a"):rep(99), "no space at the end of a part")
eq(parts[3], ("a"):rep(99), "last part")
parts = ns.SplitMessage(("a"):rep(255) .. " b")
eq(#parts, 2, "a space right after a full part")
eq(parts[1], ("a"):rep(255), "full part before the space")
eq(parts[2], "b", "text after a full part")
parts = ns.SplitMessage(("a"):rep(600))
eq(#parts, 3, "one very long word is cut")
eq(parts[1] .. parts[2] .. parts[3], ("a"):rep(600), "nothing lost from a very long word")
parts = ns.SplitMessage(("\208\180"):rep(200))
eq(#parts[1], 254, "never cut inside a multi-byte character")
parts = ns.SplitMessage(("a"):rep(254) .. "||b")
eq(parts[2], "||b", "never cut inside a || escape")
local link = "|cff0070dd|Hitem:19019::::|h[Some Long Sword]|h|r"
parts = ns.SplitMessage(("a "):rep(120) .. link .. " ok")
eq(parts[2], link .. " ok", "a link moves to the next part whole")
eq(#ns.SplitMessage((" "):rep(300)), 0, "only spaces: nothing to send")

----------------------------------------------------------------------
-- Joining long messages again
----------------------------------------------------------------------
local long = ("word "):rep(80) .. ("x"):rep(300) .. "  the end"
local function joinAll(text)
    local ps, sp = ns.SplitMessage(text)
    local r = ps[1]
    for i = 2, #ps do r = ns.JoinText({ spaced = sp }, i, r, ps[i]) end
    return r
end
eq(joinAll(long), long, "split and joined: same text")
eq(joinAll(("a"):rep(255) .. " b"), ("a"):rep(255) .. " b", "joined: space at the cut")
local ps, sp = ns.SplitMessage(long)
local sums = {}
for i, t in ipairs(ps) do sums[i] = ns.Checksum(t) end
local header = ns.MakeHeader(sums, sp)
eq(#header <= 255, true, "header fits in an addon message")
local function theirs(t) return { t = time(), i = true, m = t } end
-- header before the whispers
eq(next(ns.ReadHeader("Ann", header, {})), nil, "header first: nothing to join yet")
local g, n = ns.MatchPart("Ann", true, ps[1])
eq(g and n, 1, "first part matches")
eq(ns.MatchPart("Ann", true, "something else"), nil, "other whispers stay separate")
eq(ns.MatchPart("Cat", true, ps[2]), nil, "another person's whisper isn't joined")
eq(ns.MatchPart("Ann", false, ps[2]), nil, "your own whisper isn't joined")
eq(select(2, ns.MatchPart("Ann", true, ps[2])), 2, "second part matches")
-- header after some of the whispers
local lines = { theirs("hi"), theirs(ps[1]), { t = time(), m = "mine" }, theirs(ps[2]) }
local joined, entry = ns.ReadHeader("Dan", header, lines)
eq(entry, lines[2], "late header: first part found")
eq(joined[lines[4]], true, "late header: second part joined")
eq(joined[lines[3]], nil, "late header: your line untouched")
eq(select(2, ns.MatchPart("Dan", true, ps[3])), 3, "late header: the next part follows")
local hidden = theirs(ps[1])
hidden.cl = 1
eq(select(2, ns.ReadHeader("Eve", header, { hidden })), nil, "a censored line is never joined")
eq(ns.ReadHeader("Ann", "J1garbage", {}), nil, "broken header ignored")
eq(ns.ReadHeader("Ann", "J1" .. ("sabcdef"):rep(31), {}), nil, "too many parts ignored")
eq(ns.MakeHeader({ "abcdef", "012345" }, { false, true }), "J1-abcdefs012345", "header format")

----------------------------------------------------------------------
-- Player menu: never tied to a hidden chat frame (the game closes it at once)
----------------------------------------------------------------------
local chatShown, modifier, opened, itemRef
local function Frame(shown) return { IsVisible = function() return shown() end } end
local window = Frame(function() return true end)
DEFAULT_CHAT_FRAME = Frame(function() return chatShown end)
IsModifierKeyDown = function() return modifier end
UnitPopup_OpenMenu = function(which, data)
    opened = { which = which, data = data, copyName = ns.menuCopyName }
end
SetItemRef = function(l) itemRef = l end
local function click(target, button)
    opened, itemRef = nil, nil
    ns.HandleLink(window, target, "[x]", button)
end
local function nameClick()
    opened, itemRef = nil, nil
    ns.ShowPlayerMenu("Mrs Karma", window)
end
chatShown = true
nameClick()
eq(opened, nil, "chat visible: the game opens the menu")
eq(itemRef, "player:Mrs Karma", "chat visible: player link")
chatShown = false
nameClick()
eq(itemRef, nil, "chat hidden: not tied to the chat frame")
eq(opened and opened.which, "FRIEND", "chat hidden: player menu")
eq(opened and opened.data.name, "Mrs Karma", "chat hidden: whole name")
eq(opened and opened.data.ownerFrame, window, "chat hidden: tied to the DMme window")
eq(opened and opened.copyName, "Mrs Karma", "chat hidden: copy name still works")
eq(ns.menuCopyName, nil, "copy name is cleared again")
click("player:Mrs Karma:0:WHISPER", "RightButton")
eq(opened and opened.data.name, "Mrs Karma", "chat hidden: right-click on a name link")
click("BNplayer:|Kq1|k:7:0:BN_WHISPER:|Kq1|k", "RightButton")
eq(opened and opened.which, "BN_FRIEND", "chat hidden: Battle.net menu")
eq(opened and opened.data.bnetIDAccount, 7, "chat hidden: Battle.net id")
eq(opened and opened.data.name, "|Kq1|k", "chat hidden: Battle.net name")
click("item:19019", "RightButton")
eq(itemRef, "item:19019", "chat hidden: item links as usual")
modifier = true
click("player:Mrs Karma", "RightButton")
eq(itemRef, "player:Mrs Karma", "modified clicks as usual")

-- Shift-click on a name: never let the game write in an open chat box
local activeBox, copied
IsModifiedClick = function(what) return what == "CHATLINK" end
ChatEdit_GetActiveWindow = function() return activeBox end
local realCopy = ns.ShowCopyBox
ns.ShowCopyBox = function(text) copied = text end
activeBox = true
click("player:Mrs Karma:0:WHISPER", "LeftButton")
eq(itemRef, nil, "shift-click, chat box open: no SetItemRef")
eq(copied, "Mrs Karma", "shift-click, chat box open: whole name offered to copy")
copied = nil
click("BNplayer:|Kq1|k:7:0:BN_WHISPER:|Kq1|k", "LeftButton")
eq(itemRef == nil and copied == nil, true, "shift-click Battle.net name, chat box open: left alone")
activeBox = false
click("player:Mrs Karma", "LeftButton")
eq(itemRef, "player:Mrs Karma", "shift-click, no chat box: game's /who as usual")
modifier = false
IsModifiedClick, ChatEdit_GetActiveWindow, ns.ShowCopyBox = nil, nil, realCopy

----------------------------------------------------------------------
-- Tooltips: one layout, long control lists behind Shift
----------------------------------------------------------------------
local tip = { lines = {} }
function tip:SetOwner(o) self.owner, self.lines, self.shown = o, {}, false end
function tip:SetText(t) self.lines = { t } end
function tip:AddLine(t) self.lines[#self.lines + 1] = t end
function tip:AddDoubleLine(l, r) self.lines[#self.lines + 1] = l .. "=" .. r end
function tip:NumLines() return #self.lines end
function tip:Show() self.shown = true end
function tip:Hide() self.shown, self.owner = false, nil end
function tip:IsShown() return self.shown end
function tip:IsOwned(o) return self.owner == o end
local function text() return table.concat(tip.lines, "/") end
local realTip, shift = GameTooltip, false
GameTooltip = tip
IsShiftKeyDown = function() return shift end
local function press(down) shift = down; ns.RedrawTooltip(nil, nil, "LSHIFT") end
local owner = {}
local three = { { "Left-click", "a" }, { "Right-click", "b" }, { "Drag", "c" } }
ns.ShowTooltip(owner, "Title", "Text")
eq(text(), "Title/Text", "tooltip without controls: no hint")
ns.ShowTooltip(owner, "Title", nil, { { "Drag", "c" } })
eq(text(), "Title/Drag=c", "a short control list is always shown")
ns.ShowTooltip(owner, "Title", "Text", three)
eq(text(), "Title/Text/ /Hold Shift for controls", "a long control list waits for Shift")
press(true)
eq(text(), "Title/Text/ /Left-click=a/Right-click=b/Drag=c", "Shift shows the controls")
press(false)
eq(text(), "Title/Text/ /Hold Shift for controls", "letting go hides them again")
tip:SetOwner("another addon"); tip:SetText("Theirs"); tip:Show()
press(true)
eq(text(), "Theirs", "another addon's tooltip is left alone")
shift = false
ns.ShowTooltip(owner, "Title", nil, three)
ns.HideTooltip()
press(true)
eq(tip.shown, false, "Shift doesn't bring back a hidden tooltip")
shift = false
ns.DB.profiles["Mrs Karma"] = { t = now, guild = "The Guild", zone = "Darnassus" }
ns.ShowPlayerTooltip(owner, "ANCHOR_TOP", "Mrs Karma", three)
eq(tip.lines[1], "Mrs Karma", "player tooltip: whole name")
eq(text():find("<The Guild>/Darnassus/", 1, true) ~= nil, true, "player tooltip: guild and zone")
eq(tip.lines[#tip.lines], "Hold Shift for controls", "player tooltip: hint last")
ns.DB.minimap, ns.DB.floatButton = {}, { locked = true }
ns.ShowSessionTooltip(owner, nil, "float")
eq(tip.lines[#tip.lines], "Hold Shift for controls", "button tooltip: hint last")
press(true)
eq(tip.lines[#tip.lines], "Locked=unlock in Settings > General", "button tooltip: locked button")

----------------------------------------------------------------------
-- Whisper list: tooltip on the rows (the real window on fake frames)
----------------------------------------------------------------------
shift = false
local FakeFrame
local fakeMethods = {
    SetScript = function(f, k, fn) f.scripts[k] = fn end,
    HookScript = function(f, k, fn) f.scripts[k] = f.scripts[k] or fn end,
    GetScript = function(f, k) return f.scripts[k] end,
    CreateTexture = function() return FakeFrame() end,
    CreateFontString = function() return FakeFrame() end,
    Show = function(f) f.shown = true end,
    Hide = function(f) f.shown = false end,
    SetShown = function(f, on) f.shown = on and true or false end,
    IsShown = function(f) return f.shown end,
    IsMouseOver = function() return false end,
    GetCenter = function(f) return f.x or 100, 100 end,
    GetEffectiveScale = function() return 1 end,
    GetStringWidth = function() return 50 end,
}
FakeFrame = function()
    local f = setmetatable({ scripts = {}, shown = true }, { __index = function(_, k)
        if fakeMethods[k] then return fakeMethods[k] end
        if type(k) == "string" and k:match("^[A-Z]") and not k:match("Corner$") and not k:match("Edge$") then return function() end end
    end })
    return f
end
local realCreate, realParent = CreateFrame, UIParent
CreateFrame, UIParent = FakeFrame, FakeFrame()
ns.DB.menu, ns.DB.buttons = {}, {}
for i = 1, 30 do ns.session[("Friend %02d"):format(i)] = { t = now - i, text = "hi", incoming = true } end
local list = ns.CreateSessionPanel()
list.shown = true
list:Refresh()
local row = list.rows[1]
eq(row.key, "Friend 01", "list: newest first")
row.scripts.OnEnter(row)
eq(tip.lines[1], "Friend 01", "list tooltip: the name")
eq(tip.lines[#tip.lines - 1], "Right-click=player menu", "list tooltip: right-click")
eq(tip.lines[#tip.lines], "Shift-click=keep this list open", "list tooltip: Shift-click")
list.scripts.OnMouseWheel(list, -1)
eq(row.key, "Friend 02", "list: scrolled by one")
eq(tip.lines[1], "Friend 02", "list tooltip follows when the list scrolls")
wipe(ns.session)
list:Refresh()
eq(tip.shown, false, "list tooltip goes away with its row")
CreateFrame, UIParent = realCreate, realParent
GameTooltip, IsShiftKeyDown = realTip, nil

----------------------------------------------------------------------
-- Header: the middle of the band, below the border in the game styles
----------------------------------------------------------------------
local placed
local region = { ClearAllPoints = function() end, SetPoint = function(_, ...) placed = { ... } end }
ns.DB.theme = "modern"
ns.PlaceInHeader(region, "f", "LEFT", 8, 33)
eq(placed[3] .. placed[5], "TOPLEFT-17", "header middle in Dark")
ns.DB.theme = "classic"
ns.PlaceInHeader(region, "f", "RIGHT", -6, 33)
eq(placed[3] .. placed[5], "TOPRIGHT-19", "header middle in Forever")

----------------------------------------------------------------------
-- A refused whisper is explained once, until addons can whisper again
----------------------------------------------------------------------
local said, told, locked = 0, nil, true
local realChat, realChatInfo = DEFAULT_CHAT_FRAME, C_ChatInfo
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) if m:find("blocks addon whispers", 1, true) then said = said + 1 end end }
C_ChatInfo = { InChatMessagingLockdown = function() return locked end }
ChatFrame_SendTell = function(name) told = name end
Enum = { AddOnRestrictionType = { Combat = 0, Chat = 5 }, AddOnRestrictionState = { Inactive = 0, Active = 2 } }
eq(ns.SendWhisperTo("Bob", "hi"), false, "a locked whisper is not sent")
eq(told, "Bob", "the normal chat box opens for them")
told = nil
ns.SendWhisperTo("Bob", "hi")
eq(said, 1, "the refusal is explained once")
eq(told, "Bob", "the chat box still opens the second time")
whisperEvent({}, "ADDON_RESTRICTION_STATE_CHANGED", 0, 0)
ns.SendWhisperTo("Bob", "hi")
eq(said, 1, "another restriction ending changes nothing")
whisperEvent({}, "ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
ns.SendWhisperTo("Bob", "hi")
eq(said, 2, "explained again after chat was unlocked")
eq(#sentTo, 0, "nothing was sent while locked")
locked = false
eq(ns.SendWhisperTo("Bob", "hi"), true, "sent when unlocked")
eq(sentTo[1], "Bob", "sent to the right person")
locked = true
ns.SendWhisperTo("Bob", "hi")
eq(said, 3, "explained again after a whisper went through")
-- the lock check says no, but the game refuses the send itself
locked, ns.lockedTold = false, nil
refuse = function() whisperEvent({}, "ADDON_ACTION_BLOCKED", "DMme", "UNKNOWN()") end
eq(ns.SendWhisperTo("Bob", "hi"), false, "a refused send is noticed")
ns.SendWhisperTo("Bob", "hi")
eq(said, 4, "a refused send is explained once too")
DEFAULT_CHAT_FRAME, C_ChatInfo, ChatFrame_SendTell, Enum = realChat, realChatInfo, nil, nil

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
