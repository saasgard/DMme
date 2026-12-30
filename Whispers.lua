-- DMme: Spam filter, whisper and /who handling, events, chat filters and right-click menus.
-- Part of DMme; loads after the files before it in DMme.toc and shares
-- names with them through the addon namespace (ns).
local ADDON, ns = ...

-- from earlier files (these never change after loading)
local AddFilter = ns.AddFilter
local AddTab = ns.AddTab
local AnySecret = ns.AnySecret
local ApplyFontSize = ns.ApplyFontSize
local BACKDROP_TEMPLATE = ns.BACKDROP_TEMPLATE
local BNKeyFromID = ns.BNKeyFromID
local ClassFileFromName = ns.ClassFileFromName
local DEFAULT_REPLIES = ns.DEFAULT_REPLIES
local FillMessages = ns.FillMessages
local FlatButton = ns.FlatButton
local FormatEntry = ns.FormatEntry
local FullName = ns.FullName
local Lower = ns.Lower
local GetWindow = ns.GetWindow
local GuildInviteName = ns.GuildInviteName
local InMyGroup = ns.InMyGroup
local IsBN = ns.IsBN
local IsFriendly = ns.IsFriendly
local IsSecret = ns.IsSecret
local KeyInfo = ns.KeyInfo
local LoadPalette = ns.LoadPalette
local LogEntry = ns.LogEntry
local PlayWhisperSound = ns.PlayWhisperSound
local Print = ns.Print
local PruneHistory = ns.PruneHistory
local RunThemeHooks = ns.RunThemeHooks
local SESSION_LINES = ns.SESSION_LINES
local ShortName = ns.ShortName
local Skin = ns.Skin
local SkinHeader = ns.SkinHeader
local PlaceInHeader = ns.PlaceInHeader
local StartFlash = ns.StartFlash
local Trim = ns.Trim
local UpdateTitle = ns.UpdateTitle
local defaults = ns.defaults
local playerName = ns.playerName
local whoAlias = ns.whoAlias
local whoPending = ns.whoPending
local windows = ns.windows

----------------------------------------------------------------------
-- Spam filter: whispers containing one of DB.spamWords are dropped (not
-- shown in DMme or the main chat). Never applied to friends, guild, your
-- group, Battle.net, GMs, or anyone you already have a conversation with.
----------------------------------------------------------------------
local DEFAULT_SPAM_WORDS = {
    "cheap gold", "gold for sale", "selling gold", "sell gold", "buy gold",
    "wts gold", "gold delivery", "fast delivery", "instant delivery",
    "power leveling", "powerleveling", "boosting service", "boost service",
    "discount code", "coupon code", "best price",
}
-- Blocked whispers: { t, key, text, word | muted }. Saved (DB.spamLog) for
-- SPAM_LOG_DAYS so a whisper blocked by mistake can still be found later.
-- The same table is kept for good: ADDON_LOADED copies the saved entries in.
local spamLog = {}
local SPAM_LOG_MAX = 100
local SPAM_LOG_DAYS = 7

-- Drop blocked whispers older than SPAM_LOG_DAYS (at login).
local function PruneSpamLog()
    local cutoff = time() - SPAM_LOG_DAYS * 86400
    while spamLog[1] and (spamLog[1].t or 0) < cutoff do table.remove(spamLog, 1) end
end

-- Saved data about people you haven't whispered with for 30 days is
-- dropped at login (class, /who profile, window position), unless you have
-- saved history with them, pinned or muted them. Keeps DMmeDB small.
local STALE_SECS = 30 * 86400
local function PruneStale()
    local DB, now = ns.DB, time()
    local tables = { DB.guids, DB.profiles, DB.positions }
    -- entries saved before "seen" existed: start their clock now
    for _, tbl in ipairs(tables) do
        for k in pairs(tbl) do
            if not DB.seen[k] then DB.seen[k] = now end
        end
    end
    local removed = 0
    for k, t in pairs(DB.seen) do
        if now - t > STALE_SECS and not (DB.log[k] or DB.pinned[k] or DB.mutes[k] or ns.session[k]) then
            for _, tbl in ipairs(tables) do tbl[k] = nil end
            DB.seen[k] = nil
            removed = removed + 1
        end
    end
    return removed
end

local function IsSpam(key, text, guid, flags)
    if not (ns.DB and ns.DB.spamFilter) or type(text) ~= "string" or not key then return false end
    if IsBN(key) or ns.session[key] then return false end
    if flags == "GM" or flags == "DEV" then return false end
    if IsFriendly(key, guid) or InMyGroup(key) then return false end
    local t = Lower(text)
    for _, w in ipairs(ns.DB.spamWords or {}) do
        if w ~= "" and t:find(w, 1, true) then return true, w end
    end
    return false
end

local function RecordSpam(key, text, word, muted)
    spamLog[#spamLog + 1] = { t = time(), key = key, text = text, word = word, muted = muted or nil }
    if #spamLog > SPAM_LOG_MAX then table.remove(spamLog, 1) end
    if ns.settings and ns.settings:IsShown() then ns.settings:Refresh() end
end

-- Blocked whispers as plain text (Settings > Chat > Show blocked).
local function SpamLogText()
    if #spamLog == 0 then return "Nothing blocked in the last " .. SPAM_LOG_DAYS .. " days." end
    local out = {}
    for _, e in ipairs(spamLog) do
        out[#out + 1] = "[" .. date("%d %b %H:%M", e.t) .. "] " .. ShortName(e.key) .. ": " .. e.text
            .. (e.muted and "   (muted)" or ("   (matched \"" .. e.word .. "\")"))
    end
    return table.concat(out, "\n")
end

----------------------------------------------------------------------
-- Mute: silence one person's whispers (and Battle.net whispers) for a
-- while. Muted whispers open no window, play no sound and are hidden from
-- the main chat too. They are listed under Settings > Chat > Show blocked.
-- DB.mutes[key] = time the mute ends, or 0 for forever.
----------------------------------------------------------------------
local MUTE_OPTIONS = {
    { id = "1h",      label = "1 hour",   secs = 3600 },
    { id = "24h",     label = "24 hours", secs = 86400 },
    { id = "week",    label = "1 week",   secs = 7 * 86400 },
    { id = "month",   label = "1 month",  secs = 30 * 86400 },
    { id = "forever", label = "Forever",  secs = 0 },
}
local MUTE_ALIASES = {
    ["1h"] = "1h", hour = "1h", ["1hour"] = "1h",
    ["24h"] = "24h", day = "24h", ["1d"] = "24h", ["24hours"] = "24h",
    week = "week", ["1w"] = "week", ["7d"] = "week",
    month = "month", ["1m"] = "month", ["30d"] = "month",
    forever = "forever", perm = "forever", always = "forever",
}
local function MuteOption(id)
    id = MUTE_ALIASES[(id or ""):lower():gsub("%s", "")]
    for _, o in ipairs(MUTE_OPTIONS) do if o.id == id then return o end end
end

-- Mute end time for a key, or nil. Expired mutes are removed here.
local function MutedUntil(key)
    local until_ = key and ns.DB and ns.DB.mutes[key]
    if not until_ then return nil end
    if until_ ~= 0 and until_ <= time() then
        ns.DB.mutes[key] = nil
        return nil
    end
    return until_
end
local function IsMuted(key) return MutedUntil(key) ~= nil end

-- "forever" / "3d 4h" / "2h 10m" / "5m"
local function MuteLeftText(key)
    local until_ = MutedUntil(key)
    if not until_ then return nil end
    if until_ == 0 then return "forever" end
    local left = until_ - time()
    local d, h, m = math.floor(left / 86400), math.floor(left % 86400 / 3600), math.ceil(left % 3600 / 60)
    if m == 60 then h, m = h + 1, 0 end
    if d > 0 then return d .. "d " .. h .. "h" end
    if h > 0 then return h .. "h " .. m .. "m" end
    return math.max(m, 1) .. "m"
end

local function AfterMutesChanged()
    if ns.settings and ns.settings:IsShown() then ns.settings:Refresh() end
    if ns.mutedList and ns.mutedList:IsShown() then ns.mutedList:Refresh() end
end

local function MuteName(name, optId)
    local key, o = FullName(name), MuteOption(optId)
    if not key or not o or not ns.DB then return end
    ns.DB.mutes[key] = o.secs == 0 and 0 or time() + o.secs
    Print("Muted " .. ShortName(key) .. (o.secs == 0 and " forever" or (" for " .. o.label)) ..
        ". Undo with |cffffd100/dm unmute " .. ShortName(key) .. "|r.")
    AfterMutesChanged()
end

local function UnmuteName(name)
    local key = FullName(name)
    if not key or not ns.DB then return end
    if not ns.DB.mutes[key] then
        -- typed without a realm: match a muted "Name-Realm" by its first part
        for k in pairs(ns.DB.mutes) do
            if Lower(ShortName(k)) == Lower(ShortName(key)) then key = k; break end
        end
    end
    if ns.DB.mutes[key] then
        ns.DB.mutes[key] = nil
        Print("Unmuted " .. ShortName(key) .. ".")
    else
        Print(ShortName(key) .. " is not muted.")
    end
    AfterMutesChanged()
end

-- Drop expired mutes (at login); returns the number still muted.
local function PruneMutes()
    local n = 0
    for key in pairs(ns.DB.mutes) do
        if IsMuted(key) then n = n + 1 end
    end
    return n
end

-- Window listing muted people, with an Unmute button each.
local function ShowMutedList()
    local m = ns.mutedList
    if not m then
        local ROWS, ROW_H = 10, 22
        m = CreateFrame("Frame", "DMmeMutedList", UIParent, BACKDROP_TEMPLATE)
        m:SetSize(320, 74 + ROWS * ROW_H)
        m:SetPoint("CENTER", 60, 0)
        Skin(m, "window")
        m:SetFrameStrata("FULLSCREEN_DIALOG")
        m:SetToplevel(true)
        m:SetClampedToScreen(true)
        m:EnableMouse(true)
        ns.MakeMovable(m)
        tinsert(UISpecialFrames, "DMmeMutedList")

        local header = m:CreateTexture(nil, "BORDER")
        SkinHeader(header, 29)
        local title = m:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        PlaceInHeader(title, m, "LEFT", 12, 29)
        title:SetText("Muted players")
        local close = FlatButton(m, "x", { bare = true, width = 20, height = 20,
            font = "GameFontHighlight", hoverColor = { 0.9, 0.25, 0.25 } })
        PlaceInHeader(close, m, "RIGHT", -6, 29)
        close:SetScript("OnClick", function() m:Hide() end)

        local empty = m:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        empty:SetPoint("TOP", 0, -60)
        empty:SetText("Nobody is muted.")
        local hint = m:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetPoint("BOTTOMLEFT", 12, 12)
        hint:SetPoint("RIGHT", -12, 0)
        hint:SetJustifyH("LEFT")
        hint:SetText("Mute someone: right-click their name > Mute whispers,\nor /dm mute <name> [1h|24h|week|month|forever].")

        m.offset = 0
        m.rows = {}
        for i = 1, ROWS do
            local r = CreateFrame("Frame", nil, m)
            r:SetHeight(ROW_H)
            r:SetPoint("TOPLEFT", 12, -36 - (i - 1) * ROW_H)
            r:SetPoint("RIGHT", -12, 0)
            r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            r.name:SetPoint("LEFT", 0, 0)
            r.name:SetWidth(150)
            r.name:SetJustifyH("LEFT")
            r.left = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            r.left:SetPoint("LEFT", r.name, "RIGHT", 4, 0)
            r.btn = FlatButton(r, "Unmute", { width = 64, height = 18 })
            r.btn:SetPoint("RIGHT", 0, 0)
            r.btn:SetScript("OnClick", function(self) UnmuteName(self.key) end)
            m.rows[i] = r
        end
        m:EnableMouseWheel(true)
        m:SetScript("OnMouseWheel", function(self, delta)
            self.offset = self.offset - delta
            self:Refresh()
        end)

        function m:Refresh()
            local keys = {}
            for key in pairs(ns.DB.mutes) do
                if IsMuted(key) then keys[#keys + 1] = key end
            end
            table.sort(keys, function(a, b) return Lower(ShortName(a)) < Lower(ShortName(b)) end)
            self.offset = math.max(0, math.min(self.offset, #keys - ROWS))
            for i, r in ipairs(self.rows) do
                local key = keys[i + self.offset]
                if key then
                    r.name:SetText(ShortName(key))
                    r.left:SetText(MuteLeftText(key) == "forever" and "forever" or (MuteLeftText(key) .. " left"))
                    r.btn.key = key
                    r:Show()
                else
                    r:Hide()
                end
            end
            empty:SetShown(#keys == 0)
        end
        m:SetScript("OnShow", m.Refresh)
        ns.mutedList = m
    end
    m:SetScale(ns.DB.scale or 1)
    m:Show()
    m:Raise()
    m:Refresh()
end

-- Editor for the spam word list: one word or phrase per line.
local spamEditor
local function ShowSpamEditor()
    if not spamEditor then
        local e = CreateFrame("Frame", "DMmeSpamWords", UIParent, BACKDROP_TEMPLATE)
        e:SetSize(340, 360)
        e:SetPoint("CENTER", 60, 0)
        Skin(e, "window")
        e:SetFrameStrata("FULLSCREEN_DIALOG")
        e:SetToplevel(true)
        e:SetClampedToScreen(true)
        e:EnableMouse(true)
        ns.MakeMovable(e)
        tinsert(UISpecialFrames, "DMmeSpamWords")

        local header = e:CreateTexture(nil, "BORDER")
        SkinHeader(header, 29)
        local title = e:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        PlaceInHeader(title, e, "LEFT", 12, 29)
        title:SetText("Spam filter words")
        local close = FlatButton(e, "x", { bare = true, width = 20, height = 20,
            font = "GameFontHighlight", hoverColor = { 0.9, 0.25, 0.25 } })
        PlaceInHeader(close, e, "RIGHT", -6, 29)
        close:SetScript("OnClick", function() e:Hide() end)

        local hint = e:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetPoint("TOPLEFT", 12, -38)
        hint:SetPoint("RIGHT", -12, 0)
        hint:SetJustifyH("LEFT")
        hint:SetText("One word or phrase per line (not case sensitive). A whisper that contains any of them is blocked - never from friends, guild, your group, Battle.net, or people you already talk to.")

        local box = CreateFrame("Frame", nil, e, BACKDROP_TEMPLATE)
        box:SetPoint("TOPLEFT", 10, -80)
        box:SetPoint("BOTTOMRIGHT", -10, 40)
        Skin(box, "inset")
        local sf = CreateFrame("ScrollFrame", nil, box)
        sf:SetPoint("TOPLEFT", 8, -6)
        sf:SetPoint("BOTTOMRIGHT", -8, 6)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(300)
        eb:SetMaxLetters(0)
        sf:SetScrollChild(eb)
        sf:SetScript("OnSizeChanged", function(_, w) eb:SetWidth(w) end)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        eb:SetScript("OnCursorChanged", function(_, _, y, _, h)
            y = -y
            local top, height = sf:GetVerticalScroll(), sf:GetHeight()
            if y < top then
                sf:SetVerticalScroll(y)
            elseif y + h > top + height then
                sf:SetVerticalScroll(math.min(y + h - height, sf:GetVerticalScrollRange()))
            end
        end)
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(self, delta)
            local v = self:GetVerticalScroll() - delta * 40
            self:SetVerticalScroll(math.max(0, math.min(v, self:GetVerticalScrollRange())))
        end)
        box:EnableMouse(true)
        box:SetScript("OnMouseDown", function() eb:SetFocus() end)

        local save = FlatButton(e, "Save", { width = 80 })
        save:SetPoint("BOTTOMRIGHT", -10, 10)
        save:SetScript("OnClick", function()
            local list, seen = {}, {}
            for line in (eb:GetText() .. "\n"):gmatch("(.-)\n") do
                local w = Lower(Trim(line))
                if w ~= "" and not seen[w] then
                    seen[w] = true
                    list[#list + 1] = w
                end
            end
            ns.DB.spamWords = list
            Print("Spam filter: " .. #list .. " words saved.")
            e:Hide()
            if ns.settings and ns.settings:IsShown() then ns.settings:Refresh() end
        end)
        local defaultsBtn = FlatButton(e, "Defaults", { width = 80, tooltip = "Default words",
            tooltipText = "Put back the default word list.\n(Not saved until you click Save.)" })
        defaultsBtn:SetPoint("RIGHT", save, "LEFT", -6, 0)
        defaultsBtn:SetScript("OnClick", function() eb:SetText(table.concat(DEFAULT_SPAM_WORDS, "\n")) end)
        e.eb = eb
        spamEditor = e
    end
    spamEditor:SetScale(ns.DB.scale or 1)
    spamEditor.eb:SetText(table.concat(ns.DB.spamWords or {}, "\n"))
    spamEditor:Show()
    spamEditor:Raise()
    spamEditor.eb:SetFocus()
end

----------------------------------------------------------------------
-- Whisper handling
----------------------------------------------------------------------
-- Conversations whose window was held back during combat: [key] = true
local heldOpen = {}
-- Whispers that came in while paused in a battleground: [key] = count
ns.pausedFrom = {}
-- Whispers that were hidden from DMme and read back later: [key] = count
ns.lateFrom = {}
-- You closed the window (or all of them): don't reopen it when combat ends.
-- key = nil forgets every held window.
function ns.ForgetHeld(key)
    if key then heldOpen[key] = nil else wipe(heldOpen) end
end

local function AddLine(key, text, incoming, guid, censoredLine)
    if incoming and guid then ns.DB.guids[key] = guid end
    ns.DB.seen[key] = time()
    -- (a whisper read back later keeps the time it really came)
    local entry = { t = ns.lateTime or time(), i = incoming or nil, m = text, me = (not incoming) and playerName or nil }
    -- the game hid this one behind "potentially inappropriate [Show Message]":
    -- remember its chat line so the real text can replace it (ns.RevealCensored)
    if censoredLine then entry.cl = censoredLine end
    local s = ns.session[key] or {}
    s.t, s.text, s.incoming = entry.t, text, incoming
    if incoming then ns.lastIncoming = key end -- for the "Reply to last whisper" key binding
    s.lines = s.lines or {}
    ns.session[key] = s

    -- Create/show the window BEFORE logging so the new line isn't replayed twice
    local f = windows[key]
    local wantOpen = not incoming or ns.DB.autoOpen
    -- in combat: don't pop anything open, open it when combat ends
    -- (nothing to hold if their window is already on screen)
    local hold = incoming and ns.DB.autoOpen and ns.DB.combatHold and InCombatLockdown and InCombatLockdown()
        and not (f and f:IsShown())
    -- battleground or arena: open, switch or show nothing (the whisper is in
    -- the normal chat); a window already on screen still gets the line
    local paused = ns.Paused()
    if paused then
        if incoming then ns.pausedFrom[key] = (ns.pausedFrom[key] or 0) + 1 end
    elseif ns.lateAdding then
        -- an old whisper read back later: just add it, open nothing
        if incoming then ns.lateFrom[key] = (ns.lateFrom[key] or 0) + 1 end
    elseif hold then
        heldOpen[key] = true
    elseif ns.DB.tabbed then
        if wantOpen or (f and ns.HasTab(key)) then
            if incoming then
                f = AddTab(key) -- new tab in the background (shows it if nothing is open)
            elseif key ~= ns.activeKey or not f or not f:IsShown() then
                f = ns.ActivateTab(key) -- you whispered someone: switch to them
            end
        end
    else
        if not f and wantOpen then
            f = GetWindow(key, true)
        elseif f and incoming and not f:IsShown() and ns.DB.autoOpen then
            f:Show()
        end
    end
    -- remember the line for this session (after the window replayed old ones)
    local lines = s.lines
    lines[#lines + 1] = entry
    for _ = 1, #lines - SESSION_LINES do table.remove(lines, 1) end
    LogEntry(key, entry)
    if ns.DB.logEnabled and ns.hist and ns.hist:IsShown() then ns.hist:Refresh() end
    -- seen in the normal chat already (battleground pause, or read back
    -- later): saved, but not counted as new, so nothing flashes
    local seen = paused or ns.lateAdding
    if not f then
        -- no window (auto-open is off): still count it as unread so the
        -- minimap badge/list show it; the window picks this up when opened
        if incoming and not seen then s.unread = (s.unread or 0) + 1 end
        ns.UpdateSessionUI()
        return entry
    end

    f.lastActivity = GetTime() -- keeps the window from fading (Settings > General)
    local wasAtBottom = f.msg:AtBottom()
    if f.searchQuery then
        FillMessages(f) -- searching the window: redo the filtered list
    else
        ns.DayBreak(f, entry.t) -- divider if this is the first message of a new day
        f.msg:AddMessage(FormatEntry(key, entry))
    end

    if incoming then
        if not wasAtBottom then f.jump:Show() end
        local visible = f:IsVisible()
        if not seen and (not visible or (not f.edit:HasFocus() and not (MouseIsOver and MouseIsOver(f)))) then
            f.unread = f.unread + 1
            if visible then StartFlash(f) end
        end
        UpdateTitle(f)
    else
        f.msg:ScrollToBottom()
        f.jump:Hide()
    end
    if ns.DB.tabbed then ns.RefreshTabs() end
    ns.UpdateSessionUI()
    return entry
end

-- Redraw a conversation after a line in it changed, without moving the view
-- if you scrolled up to read.
local function RedrawLines(key)
    local f = windows[key]
    if f then
        f.lastActivity = GetTime()
        local msg = f.msg
        local offset = not msg:AtBottom() and msg.GetScrollOffset and msg:GetScrollOffset()
        FillMessages(f)
        if offset and msg.SetScrollOffset then msg:SetScrollOffset(offset) end
    end
    if ns.DB.logEnabled and ns.hist and ns.hist:IsShown() then ns.hist:Refresh() end
    ns.UpdateSessionUI()
end

-- A whisper came in or went out. The next part of a long message is added to
-- the line its first part made: returns true (no new line, sound or unread).
local function AddOrJoin(key, text, incoming, guid, censoredLine)
    local g, n
    -- (a censored line gets its real text later: never joined)
    if not censoredLine then g, n = ns.MatchPart(key, incoming, text) end
    if g and n > 1 and g.entry then
        local s = ns.session[key]
        for _, e in ipairs(s and s.lines or {}) do
            if e == g.entry then
                e.m = ns.JoinText(g, n, e.m, text)
                s.t, s.text, s.incoming = time(), e.m, incoming
                RedrawLines(key)
                return true
            end
        end
    end
    local entry = AddLine(key, text, incoming, guid, censoredLine)
    if g and n == 1 then
        g.entry = entry
        if not incoming then ns.SendHeader(key, g) end
    end
    return false
end

-- Their DMme says which of their whispers are one long message.
local joinEvents = CreateFrame("Frame")
joinEvents:RegisterEvent("CHAT_MSG_ADDON")
pcall(joinEvents.RegisterEvent, joinEvents, "BN_CHAT_MSG_ADDON")
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix("DMme")
end
joinEvents:SetScript("OnEvent", function(_, event, prefix, text, channel, sender)
    if not ns.DB or AnySecret(prefix, text, channel, sender) or prefix ~= "DMme" then return end
    local key
    if event == "BN_CHAT_MSG_ADDON" then
        key = ns.HeaderKeyBN(sender)
    elseif channel == "WHISPER" then
        key = ns.HeaderKey(sender)
    end
    if not key then return end
    local s = ns.session[key]
    local joined, entry = ns.ReadHeader(key, text, s and s.lines)
    if not joined or not next(joined) then return end
    -- those lines are part of an earlier one now
    if joined[s.lines[#s.lines]] then s.text = entry.m end -- whisper list preview
    local log = ns.DB.log[key]
    for _, list in ipairs({ s.lines, log and log.entries or {} }) do
        for i = #list, math.max(1, #list - 120), -1 do
            if joined[list[i]] then table.remove(list, i) end
        end
    end
    RedrawLines(key)
end)

-- "Message from X is potentially inappropriate. [Show Message]": clicking
-- Show Message makes the game re-draw that line in its own chat windows only,
-- so a whisper hidden from the main chat would stay hidden. Swap the real
-- text into every DMme line the game no longer hides, then redraw.
local function Reveal(e, changed, key)
    if not e.cl then return end
    local id = e.cl
    if C_ChatInfo.IsChatLineCensored(id) then return end
    local real = C_ChatInfo.GetChatLineText(id)
    if IsSecret(real) or type(real) ~= "string" or real == "" then return end
    local s = ns.session[key]
    if s and s.text == e.m then s.text = real end -- whisper list preview
    e.m, e.cl = real, nil
    changed[key] = true
end

function ns.RevealCensored()
    if not (ns.DB and C_ChatInfo and C_ChatInfo.IsChatLineCensored and C_ChatInfo.GetChatLineText) then return end
    local changed = {}
    for key, s in pairs(ns.session) do
        for _, e in ipairs(s.lines or {}) do Reveal(e, changed, key) end
    end
    -- saved history holds its own copy of the line after a /reload
    for key, log in pairs(ns.DB.log) do
        for _, e in ipairs(log.entries or {}) do Reveal(e, changed, key) end
    end
    for key in pairs(changed) do
        local f = windows[key]
        if f then FillMessages(f) end
    end
    if next(changed) and ns.hist and ns.hist:IsShown() then ns.hist:Refresh() end
end

-- A grey line from the game in a conversation: "not delivered", away/busy
-- replies, came online / went offline. Only for people you already have a
-- conversation with; the same notice isn't repeated within 2 minutes.
local lastNotice = {}
local function AddNotice(key, text)
    if not (ns.DB and ns.DB.notices and key) then return end
    local s, f = ns.session[key], windows[key]
    if not (s or f) then return end
    local now = time()
    local last = lastNotice[key]
    if last and last.text == text and now - last.t < 120 then return end
    lastNotice[key] = { text = text, t = now }
    local entry = { t = now, sys = true, m = text }
    if s then
        s.lines = s.lines or {}
        local lines = s.lines
        lines[#lines + 1] = entry
        for _ = 1, #lines - SESSION_LINES do table.remove(lines, 1) end
    end
    -- saved with the history too ("not delivered", away replies), but not
    -- came online / went offline: those would fill it up
    if not (text:find(" came online%.$") or text:find(" went offline%.$")) then
        LogEntry(key, entry)
        if ns.hist and ns.hist:IsShown() then ns.hist:Refresh() end
    end
    if f then
        f.lastActivity = GetTime()
        if f.searchQuery then
            FillMessages(f) -- searching: redo the filtered list
        else
            local wasAtBottom = f.msg:AtBottom()
            ns.DayBreak(f, now)
            f.msg:AddMessage(FormatEntry(key, entry))
            if wasAtBottom then f.msg:ScrollToBottom() end
        end
    end
end
ns.AddNotice = AddNotice

----------------------------------------------------------------------
-- /who results -> player profile (level, race, class, guild, zone)
----------------------------------------------------------------------
ns.StoreProfile = function(name, data)
    if IsSecret(name) or AnySecret(data.level, data.race, data.class, data.guild, data.zone) then return end
    local key = FullName(name)
    if not key or not ns.DB then return end
    -- a /who for a Battle.net friend's character: fill in their Battle.net
    -- conversation too (guild, and level/race if Battle.net left them out)
    local alias = whoAlias[key] and whoAlias[key].key
    if alias then
        whoAlias[key] = nil
        local merged = {}
        for k, v in pairs(ns.DB.profiles[alias] or {}) do merged[k] = v end
        for k, v in pairs(data) do merged[k] = v end
        merged.character = merged.character or ShortName(key)
        merged.classFile = nil -- recomputed from the class name
        ns.StoreProfile(alias, merged)
    end
    -- only keep profiles for people we talk to (or just /who'd from a window)
    if not (windows[key] or ns.session[key] or ns.DB.log[key] or ns.DB.profiles[key] or whoPending[key]) then return end
    whoPending[key] = nil
    data.t = time()
    data.classFile = data.classFile or ClassFileFromName(data.class)
    local hadClass = (KeyInfo(key)) ~= nil
    ns.DB.profiles[key] = data
    local f = windows[key]
    if f then
        -- class just learned: redraw so their messages get the class colour
        if not hadClass and data.classFile then FillMessages(f) end
        UpdateTitle(f)
    end
    if ns.DB.tabbed then ns.RefreshTabs() end
    ns.UpdateSessionUI()
    if ns.hist and ns.hist:IsShown() then ns.hist:Refresh() end
end

-- Read the who list the game keeps (filled for every /who).
local function ReadWhoResults()
    local n = 0
    if C_FriendList and C_FriendList.GetNumWhoResults then
        n = C_FriendList.GetNumWhoResults() or 0
    elseif GetNumWhoResults then
        n = GetNumWhoResults() or 0
    end
    for i = 1, n do
        if C_FriendList and C_FriendList.GetWhoInfo then
            local w = C_FriendList.GetWhoInfo(i)
            if w and w.fullName then
                ns.StoreProfile(w.fullName, { level = w.level, race = w.raceStr, class = w.classStr,
                    classFile = w.filename, guild = w.fullGuildName, zone = w.area })
            end
        elseif GetWhoInfo then
            local name, guild, level, race, class, zone, classFile = GetWhoInfo(i)
            if name then
                ns.StoreProfile(name, { level = level, race = race, class = class,
                    classFile = classFile, guild = guild, zone = zone })
            end
        end
    end
end

-- Small /who results are printed in chat instead, e.g.
-- "[Bob]: Level 60 Night Elf Warrior <Guild> - Darnassus"
local whoPrefix = (WHO_LIST_FORMAT and WHO_LIST_FORMAT:match("|h:%s*(.-)%%d")) or "Level "
local function ParseWhoLine(msg)
    local name, rest = msg:match("|Hplayer:([^|:]+)[^|]*|h.-|h:%s*(.+)$")
    if not name or rest:sub(1, #whoPrefix) ~= whoPrefix then return false end
    rest = rest:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local level = tonumber(rest:match("(%d+)"))
    if not level then return false end
    local guild = rest:match("<(.-)>")
    local zone = rest:match("%s%-%s(.-)$")
    local mid = rest:match("%d+%s+(.-)%s*<") or rest:match("%d+%s+(.-)%s+%-%s") or ""
    -- split "Night Elf Warrior" into race + class using the localized class names
    local words = {}
    for w in mid:gmatch("%S+") do words[#words + 1] = w end
    local race, class, classFile
    for k = 1, #words do
        local cand = table.concat(words, " ", k)
        local file = ClassFileFromName(cand)
        if file then
            class, classFile = cand, file
            race = k > 1 and table.concat(words, " ", 1, k - 1) or nil
            break
        end
    end
    ns.StoreProfile(name, { level = level, race = race, class = class or mid,
        classFile = classFile, guild = guild, zone = zone })
    return true
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("WHO_LIST_UPDATE")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("CHAT_MSG_SYSTEM")
events:RegisterEvent("CHAT_MSG_WHISPER")
events:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
events:RegisterEvent("PLAYER_REGEN_ENABLED") -- combat ended: open held-back windows
pcall(events.RegisterEvent, events, "CAUTIONARY_CHAT_MESSAGE") -- a hidden ("inappropriate") line was revealed
pcall(events.RegisterEvent, events, "ADDON_RESTRICTION_STATE_CHANGED") -- addon chat locked or unlocked
pcall(events.RegisterEvent, events, "CHAT_MSG_BN_WHISPER")
pcall(events.RegisterEvent, events, "CHAT_MSG_BN_WHISPER_INFORM")

events:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        DMmeDB = DMmeDB or {}
        for k, v in pairs(defaults) do
            if type(v) == "table" then
                if type(DMmeDB[k]) ~= "table" then DMmeDB[k] = {} end
                -- fill in missing sub-options (buttons, menu)
                for sk, sv in pairs(v) do
                    if DMmeDB[k][sk] == nil then DMmeDB[k][sk] = sv end
                end
            elseif DMmeDB[k] == nil then
                DMmeDB[k] = v
            end
        end
        ns.DB = DMmeDB
        if not ns.IsGameStyle() then ns.DB.theme = "modern" end
        LoadPalette(ns.DB.theme)
        RunThemeHooks() -- anything built before the saved settings were loaded
        ApplyFontSize()
        ns.DB.history = nil -- old always-on history from v1.0 (replaced by opt-in log)
        ns.guidStore = function(key, guid) ns.DB.guids[key] = guid end
        -- session list survives /reload (wiped on a fresh login, see PLAYER_ENTERING_WORLD)
        if type(ns.DB.session) ~= "table" then ns.DB.session = {} end
        ns.session = ns.DB.session
        -- quick replies: a plain list, so it is not merged with defaults
        -- (that would bring back replies the player deleted)
        if type(ns.DB.replies) ~= "table" then
            ns.DB.replies = {}
            for i, r in ipairs(DEFAULT_REPLIES) do ns.DB.replies[i] = r end
        end
        -- spam words: same reason (deleted words must stay deleted)
        if type(ns.DB.spamWords) ~= "table" then
            ns.DB.spamWords = {}
            for i, w in ipairs(DEFAULT_SPAM_WORDS) do ns.DB.spamWords[i] = w end
        end
        -- blocked whispers from earlier sessions (see PruneSpamLog)
        for _, e in ipairs(ns.DB.spamLog) do
            if type(e) == "table" and e.t and e.key then spamLog[#spamLog + 1] = e end
        end
        ns.DB.spamLog = spamLog
        self:UnregisterEvent("ADDON_LOADED")
        return
    elseif event == "PLAYER_ENTERING_WORLD" then
        local isInitialLogin = ...
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        if ns.DB and isInitialLogin then
            -- fresh login (not a /reload): start a new session, but keep any
            -- whispers that already arrived while the game was loading
            local now = time()
            for key, s in pairs(ns.session) do
                if not s.t or now - s.t > 60 then ns.session[key] = nil end
            end
        end
        if ns.DB and ns.ResumeLate then ns.ResumeLate(isInitialLogin) end
        ns.UpdateSessionUI()
        return
    elseif event == "PLAYER_LOGOUT" then
        -- remember unread counts for the next /reload
        if ns.DB then
            for key, f in pairs(windows) do
                if ns.session[key] then ns.session[key].unread = (f.unread or 0) > 0 and f.unread or nil end
            end
        end
        return
    elseif event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
        -- the game blocked something DMme (or code it touched) tried to do:
        -- say exactly what, so it can be reported and fixed
        local addon, func = ...
        if addon == ADDON and ns.sending then
            -- a whisper the game refused (battleground); SendPart handles it
            ns.sendBlocked = true
        elseif addon == ADDON then
            Print("|cffff5555The game blocked|r " .. tostring(func) ..
                " |cff9a9aa8(" .. event .. ")|r - please report this line.")
        end
        return
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
        -- addons can whisper again: explain the next refusal (WhisperByHand)
        local kind, state = ...
        local kinds, states = Enum and Enum.AddOnRestrictionType, Enum and Enum.AddOnRestrictionState
        if kinds and states and kind == kinds.Chat and state == states.Inactive then ns.lockedTold = nil end
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- combat over: open the windows that were held back
        if ns.DB and next(heldOpen) then
            for key in pairs(heldOpen) do
                if ns.DB.autoOpen and ns.session[key] then
                    if ns.DB.tabbed then
                        AddTab(key)
                    else
                        local f = GetWindow(key, true)
                        if f.unread > 0 and not f.minimized then StartFlash(f) end
                    end
                end
            end
            wipe(heldOpen)
            if ns.DB.tabbed then ns.RefreshTabs() end
            ns.UpdateSessionUI()
        end
        return
    elseif event == "WHO_LIST_UPDATE" then
        ReadWhoResults()
        return
    elseif event == "CAUTIONARY_CHAT_MESSAGE" then
        ns.RevealCensored()
        return
    elseif event == "CHAT_MSG_SYSTEM" then
        local msg = ...
        if ns.DB and not IsSecret(msg) and type(msg) == "string" and msg:find("|Hplayer:", 1, true) then
            if ParseWhoLine(msg) then
                -- the who list usually has the exact class too; read it next frame
                C_Timer.After(0, ReadWhoResults)
            end
        end
        return
    elseif event == "PLAYER_LOGIN" then
        if ns.DB and not ns.DB.minimap.hide then ns.CreateMinimapButton() end
        if ns.DB and ns.DB.floatButton.show then ns.CreateFloatButton() end
        if ns.DB then -- drop history older than "Keep history for" (timed for /dm stats)
            local t0 = debugprofilestop and debugprofilestop()
            local removed = PruneHistory()
            ns.pruneStats = { removed = removed, ms = t0 and (debugprofilestop() - t0) }
        end
        if ns.DB then PruneMutes() end   -- drop mutes that ran out
        -- Re-key data saved by older versions as "Name-<own realm>"
        if ns.DB then
            for _, tbl in ipairs({ ns.DB.log, ns.DB.guids, ns.DB.positions }) do
                local moves = {}
                for k in pairs(tbl) do
                    local nk = FullName(k)
                    if nk and nk ~= k then moves[k] = nk end
                end
                for old, new in pairs(moves) do
                    if tbl[new] == nil then tbl[new] = tbl[old] end
                    tbl[old] = nil
                end
            end
            PruneStale()
            PruneSpamLog()
        end
        return
    end
    if not ns.DB then return end

    local text, sender = ...
    local guid = select(12, ...)
    -- hidden from addons (e.g. in a battleground): the normal chat frame
    -- still shows it; DMme reads it back later (see "Whispers read later")
    if AnySecret(text, sender, guid, (select(13, ...))) then
        if not ns.lateAdding then ns.ReadLater(event, ...) end
        return
    end
    local key
    local isBN = event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM"
    if isBN then
        -- arg13 = Battle.net account ID of the other person
        key = BNKeyFromID(select(13, ...))
        guid = nil -- BNKeyFromID stores their character GUID if they are in WoW
    else
        key = FullName(sender)
    end
    if not key then return end

    if (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER") and IsMuted(key) then
        RecordSpam(key, text, nil, true)
        return -- muted: no window, no sound
    end

    if event == "CHAT_MSG_WHISPER" then
        local spam, word = IsSpam(key, text, guid, (select(6, ...)))
        if spam then RecordSpam(key, text, word); return end -- no window, no sound
    end

    if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER" then
        local lineID = select(11, ...)
        local censored = C_ChatInfo and C_ChatInfo.IsChatLineCensored and not IsSecret(lineID)
            and type(lineID) == "number" and C_ChatInfo.IsChatLineCensored(lineID)
        if AddOrJoin(key, text, true, guid, censored and lineID or nil) then return end
        -- the normal chat had it already: no sound, no auto-reply
        if ns.Paused() or ns.lateAdding then return end
        PlayWhisperSound(false, isBN)
        if ns.OnIncoming then ns.OnIncoming(key) end -- taskbar flash, busy auto-reply (Extras.lua)
        if not ns.DB.logEnabled and not ns.DB.hintShown then
            ns.DB.hintShown = true
            Print("Tip: type |cffffd100/dm log|r to save whisper history, and |cffffd100/dm history|r to browse it.")
        end
    else -- *_WHISPER_INFORM (you whispered someone)
        AddOrJoin(key, text, false, guid)
    end
end)

----------------------------------------------------------------------
-- Whispers read later. In a battleground (and maybe elsewhere) the game
-- hides whisper text and names from addons, but each chat line still has a
-- number. When the game stops hiding chat, C_ChatInfo can say what that
-- line was. So DMme writes the number down now and adds the whisper to the
-- conversation afterwards, quietly: no window, no sound.
----------------------------------------------------------------------
local LATE_MAX = 100       -- lines remembered at most (the oldest are dropped)
local LATE_GIVE_UP = 3600  -- seconds: a line still hidden after this is dropped
local LATE_EVERY = 2       -- seconds between tries while something waits
local lateTicker
local OnEvent = events:GetScript("OnEvent")

-- The lines waiting to be read are kept with the saved settings, so a
-- /reload in the middle of a match doesn't lose them.
local function LateList()
    if type(ns.DB.late) ~= "table" then ns.DB.late = {} end
    return ns.DB.late
end

local function ChatHidden()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
        local ok, on = pcall(C_ChatInfo.InChatMessagingLockdown)
        if ok and on == true then return true end
    end
    return false
end

local function Plain(v)
    if IsSecret(v) then return nil end
    return v
end

-- What the game says line n was: text, sender, guid. nil = still hidden,
-- false = it can't be used (give up on it).
local function ReadLine(n)
    local ok1, text = pcall(C_ChatInfo.GetChatLineText, n.line)
    local ok2, sender = pcall(C_ChatInfo.GetChatLineSenderName, n.line)
    if not (ok1 and ok2) then return false end
    if IsSecret(text) or IsSecret(sender) then return nil end
    if type(text) ~= "string" or text == "" or type(sender) ~= "string" or sender == "" then return false end
    -- a whisper you sent must name the other person, never you
    if n.event:find("_INFORM$") and FullName(sender) == FullName(playerName) then return false end
    local guid
    if C_ChatInfo.GetChatLineSenderGUID then
        local ok3, g = pcall(C_ChatInfo.GetChatLineSenderGUID, n.line)
        if ok3 and type(g) == "string" then guid = Plain(g) end
    end
    return text, sender, guid
end

local function AddLate()
    local lateList = LateList()
    if #lateList == 0 or ChatHidden() then return end
    local waiting, now = {}, time()
    for _, n in ipairs(lateList) do
        local text, sender, guid = ReadLine(n)
        if text then
            -- the same arguments the chat event has, as far as DMme uses them
            local args = {}
            args[1], args[2], args[6] = text, sender, n.flags
            args[11], args[12], args[13] = n.line, guid, n.bnID
            ns.lateAdding, ns.lateTime = true, n.t
            pcall(OnEvent, events, n.event, unpack(args, 1, 13))
            ns.lateAdding, ns.lateTime = nil, nil
        elseif text == nil and now - n.t < LATE_GIVE_UP then
            waiting[#waiting + 1] = n
        end
    end
    ns.DB.late, lateList = waiting, waiting
    if #lateList == 0 and lateTicker then
        lateTicker:Cancel()
        lateTicker = nil
    end
    local names, total = {}, 0
    for key, count in pairs(ns.lateFrom) do
        names[#names + 1] = ShortName(key)
        total = total + count
    end
    wipe(ns.lateFrom)
    if total > 0 then
        table.sort(names)
        Print("Added " .. total .. (total == 1 and " whisper" or " whispers") ..
            " the game hid from DMme at the time, from " .. table.concat(names, ", ") .. ".")
    end
end

function ns.ReadLater(event, ...)
    if not (C_ChatInfo and C_ChatInfo.GetChatLineText and C_ChatInfo.GetChatLineSenderName) then return end
    local line = Plain((select(11, ...)))
    if type(line) ~= "number" or line <= 0 then return end
    local bnID = Plain((select(13, ...)))
    -- a Battle.net whisper needs the account number to find the conversation
    if event:find("^CHAT_MSG_BN_") and type(bnID) ~= "number" then return end
    local lateList = LateList()
    for _, n in ipairs(lateList) do
        if n.line == line and n.event == event then return end
    end
    lateList[#lateList + 1] = { event = event, line = line, t = time(), flags = Plain((select(6, ...))), bnID = bnID }
    if #lateList > LATE_MAX then table.remove(lateList, 1) end
    if not lateTicker and C_Timer and C_Timer.NewTicker then
        lateTicker = C_Timer.NewTicker(LATE_EVERY, AddLate)
    end
end

-- After loading: a /reload keeps waiting for the saved lines. A fresh login
-- drops them, since line numbers only mean something in the same game session.
function ns.ResumeLate(isInitialLogin)
    if isInitialLogin then ns.DB.late = {}; return end
    if #LateList() > 0 and not lateTicker and C_Timer and C_Timer.NewTicker then
        lateTicker = C_Timer.NewTicker(LATE_EVERY, AddLate)
    end
end

-- Optionally hide whispers from the regular chat frames
if AddFilter then
    -- never hide a whisper DMme couldn't read (secret value): it would be lost
    local function filter(_, event, msg, sender, ...)
        if AnySecret(msg, sender) then return false end
        if not ns.DB then return false end
        -- muted people: hidden from the main chat too
        if event == "CHAT_MSG_WHISPER" and IsMuted(FullName(sender)) then return true end
        if event == "CHAT_MSG_BN_WHISPER" and next(ns.DB.mutes) then
            local id = select(11, ...) -- arg13 = Battle.net account ID
            if not AnySecret(id) and IsMuted((BNKeyFromID(id))) then return true end
        end
        if event == "CHAT_MSG_WHISPER" and ns.DB.spamFilter then
            -- ... starts at arg3: flags = arg6, guid = arg12
            local flags, guid = select(4, ...), select(10, ...)
            if not AnySecret(guid) and IsSpam(FullName(sender), msg, guid, flags) then return true end
        end
        -- paused in a battleground or arena: the normal chat is where you read them
        if ns.Paused() then return false end
        -- in combat: let them through to the main chat too, so they're seen
        -- while windows are held back. Only returns false: nothing protected.
        if ns.DB.combatChat and InCombatLockdown and InCombatLockdown() then return false end
        return ns.DB.hideFromChat
    end
    AddFilter("CHAT_MSG_WHISPER", filter)
    AddFilter("CHAT_MSG_WHISPER_INFORM", filter)
    AddFilter("CHAT_MSG_BN_WHISPER", filter)
    AddFilter("CHAT_MSG_BN_WHISPER_INFORM", filter)
end

----------------------------------------------------------------------
-- Right-click "Guild Invite" on player names in chat
----------------------------------------------------------------------
function ns.ShowArmoryLink(url)
    ns.ShowCopyBox(url, "Press |cffffd100Ctrl+C|r to copy the Armory link, then paste it in your browser.",
        "Link copied - paste it in your browser with |cffffd100Ctrl+V|r.")
end

if Menu and Menu.ModifyMenu then
    -- Modern menu system

    -- A menu DMme opened runs as "DMme", so the game's "Copy Character Name"
    -- would fail (CopyToClipboard() is protected). Point that entry at our own
    -- copy box instead: the name shows selected, ready for Ctrl+C.
    local COPY_LABEL = COPY_CHARACTER_NAME or "Copy Character Name"
    local function FixCopyName(desc, name)
        if not desc.EnumerateElementDescriptions then return end
        for _, child in desc:EnumerateElementDescriptions() do
            local ok, text = pcall(MenuUtil.GetElementText, child)
            if ok and text == COPY_LABEL and child.SetResponder then
                child:SetResponder(function()
                    ns.ShowCopyBox(name, "Press |cffffd100Ctrl+C|r to copy the name.",
                        "Name copied - paste it with |cffffd100Ctrl+V|r.")
                    return MenuResponse and MenuResponse.Close
                end)
            else
                FixCopyName(child, name) -- also look inside submenus
            end
        end
    end

    local function addEntries(_owner, root, contextData)
        if ns.menuCopyName and MenuUtil and MenuUtil.GetElementText then
            FixCopyName(root, ns.menuCopyName)
        end
        if not contextData then return end
        -- Never in menus opened from the Friends list. Menu items an addon adds
        -- carry its taint, and Blizzard closes menus without protection: the close
        -- re-enables scrolling on the Friends list under the menu as "DMme", which
        -- leaves tainted entries in the list's row-size cache. Its next refresh
        -- (any friend update) then fails: "DMme tried to call SearchFriends()".
        -- (Found with /console taintLog 2: wipe() of that cache, then the block.)
        if contextData.friendsList then return end
        local name
        if contextData.bnetIDAccount then
            name = BNKeyFromID(contextData.bnetIDAccount) -- Battle.net friend
        elseif contextData.unit then
            -- portraits / unit frames: the menu only gives the first part of the
            -- name, so ask the game for the whole thing ("Mrs Karma" on Forever,
            -- "Name-Realm" on Retail). NPCs give nil: nothing to add.
            name = ns.UnitWhisperName(contextData.unit)
            if not name then return end
        elseif contextData.name then
            name = contextData.name
            local server = contextData.server and contextData.server:gsub("[%s%-]", "")
            if server and server ~= "" then
                name = name .. "-" .. server
            end
        end
        if not name then return end
        if not ns.DB then return end
        local armory = ns.DB.menu.armory and ns.ArmoryURL(name)
        if not (ns.DB.menu.guild or ns.DB.menu.open or ns.DB.menu.mute or armory) then return end
        root:CreateDivider()
        root:CreateTitle("DMme")
        if ns.DB.menu.guild then
            root:CreateButton("Guild Invite", function() GuildInviteName(FullName(name)) end)
        end
        if ns.DB.menu.open then
            root:CreateButton("Open Whisper Window", function() ns.OpenWindow(name) end)
            local key = FullName(name)
            if key and ns.TogglePin then
                root:CreateButton(ns.DB.pinned[key] and "Unpin" or "Pin to top of list", function() ns.TogglePin(key) end)
            end
        end
        if ns.DB.menu.mute and FullName(name) ~= FullName(playerName) then
            local left = MuteLeftText(FullName(name))
            if left then
                root:CreateButton("Unmute (" .. (left == "forever" and "muted forever" or (left .. " left")) .. ")",
                    function() UnmuteName(name) end)
            else
                local sub = root:CreateButton("Mute whispers")
                for _, o in ipairs(MUTE_OPTIONS) do
                    sub:CreateButton(o.label, function() MuteName(name, o.id) end)
                end
            end
        end
        if armory then
            root:CreateButton("Copy Armory Link", function() ns.ShowArmoryLink(armory) end)
        end
    end
    for _, tag in ipairs({ "MENU_UNIT_FRIEND", "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY",
                           "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_TARGET", "MENU_UNIT_BN_FRIEND" }) do
        Menu.ModifyMenu(tag, addEntries)
    end
elseif UnitPopup_ShowMenu then
    -- Legacy UIDropDownMenu fallback
    local allowed = { FRIEND = true, PLAYER = true, PARTY = true, RAID_PLAYER = true, TARGET = true }
    hooksecurefunc("UnitPopup_ShowMenu", function(dropdown, which, unit, name, _userData)
        if not allowed[which] or UIDROPDOWNMENU_MENU_LEVEL ~= 1 then return end
        -- a unit (portrait) knows the whole name; the bare `name` may not
        local fromUnit = unit and ns.UnitWhisperName(unit)
        local target = fromUnit or name
        if not target or target == playerName then return end
        local server = dropdown and dropdown.server
        server = server and server:gsub("[%s%-]", "")
        if not fromUnit and server and server ~= "" and not target:find("-", 1, true) then
            target = target .. "-" .. server
        end

        if not ns.DB then return end
        if ns.DB.menu.guild then
            local info = UIDropDownMenu_CreateInfo()
            info.text = "Guild Invite"
            info.notCheckable = true
            info.func = function() GuildInviteName(FullName(target)) end
            UIDropDownMenu_AddButton(info, 1)
        end
        if ns.DB.menu.open then
            local info = UIDropDownMenu_CreateInfo()
            info.text = "Open Whisper Window"
            info.notCheckable = true
            info.func = function() ns.OpenWindow(target) end
            UIDropDownMenu_AddButton(info, 1)
            local key = FullName(target)
            if key and ns.TogglePin then
                local pin = UIDropDownMenu_CreateInfo()
                pin.text = ns.DB.pinned[key] and "Unpin" or "Pin to top of list"
                pin.notCheckable = true
                pin.func = function() ns.TogglePin(key) end
                UIDropDownMenu_AddButton(pin, 1)
            end
        end
        if ns.DB.menu.mute then
            -- no submenu here: 24 hours (other lengths: /dm mute <name> <time>)
            local info = UIDropDownMenu_CreateInfo()
            info.notCheckable = true
            if IsMuted(FullName(target)) then
                info.text = "Unmute Whispers"
                info.func = function() UnmuteName(target) end
            else
                info.text = "Mute Whispers (24 hours)"
                info.func = function() MuteName(target, "24h") end
            end
            UIDropDownMenu_AddButton(info, 1)
        end
        local armory = ns.DB.menu.armory and ns.ArmoryURL(target)
        if armory then
            local info = UIDropDownMenu_CreateInfo()
            info.text = "Copy Armory Link"
            info.notCheckable = true
            info.func = function() ns.ShowArmoryLink(armory) end
            UIDropDownMenu_AddButton(info, 1)
        end
    end)
end

----------------------------------------------------------------------
-- Shift-click item links into a focused DMme edit box
----------------------------------------------------------------------
do
    -- Retail moved ChatEdit_InsertLink to ChatFrameUtil.InsertLink; hook
    -- whichever exist, and ignore the same link twice in one frame in case
    -- one calls the other.
    local lastLink, lastTime
    local function InsertIntoDMme(link)
        if type(link) ~= "string" then return end
        local now = GetTime()
        if link == lastLink and now == lastTime then return end
        for _, f in pairs(windows) do
            if f:IsShown() and f.edit:HasFocus() then
                lastLink, lastTime = link, now
                f.edit:Insert(link)
                return
            end
        end
    end
    if ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", InsertIntoDMme)
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", InsertIntoDMme)
    end
end

-- shared with the files after this one (see their 'from earlier files')
ns.spamLog = spamLog
ns.ParseWhoLine = ParseWhoLine -- (also for tests/run.lua)
ns.PruneStale = PruneStale
ns.SpamLogText = SpamLogText
ns.ShowSpamEditor = ShowSpamEditor
ns.MUTE_OPTIONS = MUTE_OPTIONS
ns.MuteOption = MuteOption
ns.IsMuted = IsMuted
ns.MuteLeftText = MuteLeftText
ns.MuteName = MuteName
ns.UnmuteName = UnmuteName
ns.PruneMutes = PruneMutes
ns.ShowMutedList = ShowMutedList
