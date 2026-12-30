local ADDON, ns = ...

_G.WotlkMessenger = ns
ns.name = ADDON
-- Copying (message copy button, clickable addresses) is switched off for now: the 3.3.5a client puts
-- Cyrillic text on the clipboard in the wrong encoding. The code stays, set to true to enable it again.
ns.FEATURE_COPY = true
ns.version = (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "0.1.0"

---------------------------------------------------------------- event bus
local handlers = {}
local reported, reportedCount = {}, 0

-- errors are also printed to chat (a few, once each) so they are visible without /console scriptErrors 1
function ns.ReportError(err)
	err = tostring(err)
	if not reported[err] and reportedCount < 5 then
		reported[err] = true
		reportedCount = reportedCount + 1
		DEFAULT_CHAT_FRAME:AddMessage("|cffff5555Wotlk Messenger error:|r " .. err:sub(1, 300))
	end
	geterrorhandler()(err)
end

function ns.On(event, fn)
	local list = handlers[event]
	if not list then
		list = {}
		handlers[event] = list
	end
	list[#list + 1] = fn
end

function ns.Fire(event, ...)
	local list = handlers[event]
	if not list then
		return
	end
	for i = 1, #list do
		local ok, err = pcall(list[i], ...)
		if not ok then
			ns.ReportError(err)
		end
	end
end

---------------------------------------------------------------- saved variables
local DEFAULTS_GLOBAL = {
	-- whispers
	hideFromChat = false, -- hide whispers from the default chat frames
	menuWhisper = true, -- "Whisper" in the game menus opens the messenger
	autoOpenIncoming = false,
	autoOpenOutgoing = false,
	showAutoReplies = true,
	showOfflineNotice = true,
	friendsToContacts = true, -- friends are added to the contacts once
	archiveGroupOnLeave = false, -- the group chat goes to the archive when the group is left
	archiveEnabled = true, -- deleted chats go to the archive (otherwise they are deleted at once)
	mergeMessages = true, -- lines sent within a moment form one bubble
	addonComm = true, -- hidden messages to players who also use the messenger (listed under "Experimental")
	sendTyping = true,
	sendRead = true,
	showReadMarks = true,
	showInviteLink = true,
	-- channels (extra tabs under the dialog list)
	chanGroup = true,
	chanGuild = true,
	chanGlobal = false, -- global and custom channels (tab "Channels"), off by default
	experimentalCopy = true, -- copy button on bubbles and clickable links
	copyNoticeShown = false, -- the one-time Windows UTF-8 warning has been shown
	guildOnlyOnline = true, -- guild tab lists only members that are online
	-- notifications
	sound = true, -- our own sound for whispers hidden from chat
	soundName = "TellMessage",
	soundOnSend = false,
	chatNotice = false,
	flashTaskbar = false,
	-- general
	maxHistory = 0, -- messages kept per conversation, 0 = all of them
	maxConversations = 500,
	clearOnLogout = false,
	time24 = true,
	language = "auto",
	-- appearance
	theme = "default",
	scale = 1,
	windowAlpha = 1,
	fontSize = 13,
	bubbleWidth = 74, -- % of the transcript width
	showTimestamps = true,
	showAvatars = true,
	bubblesLeft = false, -- all bubbles on the left side, also the own ones
	messageIcons = false, -- class icon next to a series of messages
	showPresence = true,
	animations = true,
	-- behaviour
	autoFocus = true,
	escapeCloses = true,
	hideInCombat = false,
	dimWhenMoving = false,
	deselectOnSend = false,
	lockWindow = false,
	-- launcher icon
	showIcon = true,
	iconScale = 1,
	showBadge = true,
	iconPulse = true,
	lockIcon = false,
	-- filters
	filterEnabled = false,
	filterWords = "",
	blockedCount = 0,
	dbVersion = 0,
	window = { w = 700, h = 470 },
}

local DEFAULTS_CHAR = {
	contacts = {},
	history = {},
	selected = nil,
}

local function merge(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then
				dst[k] = {}
			end
			merge(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		WotlkMessengerDB = merge(type(WotlkMessengerDB) == "table" and WotlkMessengerDB or {}, DEFAULTS_GLOBAL)
		WotlkMessengerCharDB = merge(type(WotlkMessengerCharDB) == "table" and WotlkMessengerCharDB or {}, DEFAULTS_CHAR)
		ns.db = WotlkMessengerDB
		ns.cdb = WotlkMessengerCharDB
		-- 0.8.0: channel tabs are on by default now (they used to be saved as "off" by older versions)
		if (ns.db.dbVersion or 0) < 1 then
			ns.db.chanGroup, ns.db.chanGuild = true, true
			ns.db.dbVersion = 1
		end
		-- 0.8.0: the whole history is kept and more conversations are allowed (the old defaults were 300 / 100)
		if (ns.db.dbVersion or 0) < 2 then
			if ns.db.maxHistory == 300 then ns.db.maxHistory = 0 end
			if ns.db.maxConversations == 100 then ns.db.maxConversations = 500 end
			ns.db.dbVersion = 2
		end
		-- 0.11.0: copying works (the garbled text came from the Windows UTF-8 beta option) and is on by default
		if (ns.db.dbVersion or 0) < 3 then
			ns.db.experimentalCopy = true
			ns.db.dbVersion = 3
		end
		-- 0.8.0: conversations that never had a message (opened from the rosters) are not contacts
		for key, c in pairs(ns.cdb.contacts) do
			local h = ns.cdb.history[key]
			if key:sub(1, 1) ~= "@" and not c.friend and (not h or #h == 0) then
				ns.cdb.contacts[key] = nil
				ns.cdb.history[key] = nil
			end
		end
		if ns.cdb.selected and not ns.cdb.contacts[ns.cdb.selected] and ns.cdb.selected:sub(1, 1) ~= "@" or (ns.cdb.selected or ""):sub(1, 1) == "#" then
			ns.cdb.selected = nil
		end
		ns.ready = true
		ns.FEATURE_COPY = ns.db.experimentalCopy ~= false
		ns.Fire("DB_READY")
	elseif event == "PLAYER_LOGIN" then
		ns.Fire("LOGIN")
	end
end)

function ns.Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff5ec8ffWotlk Messenger|r: " .. tostring(msg))
end

function ns.Get(key)
	return ns.db and ns.db[key]
end

function ns.Set(key, value)
	ns.db[key] = value
	if key == "experimentalCopy" then
		ns.FEATURE_COPY = value and true or false
	end
	ns.Fire("SETTING_CHANGED", key, value)
end
