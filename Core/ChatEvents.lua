local ADDON, ns = ...

local Data, Util, L = ns.Data, ns.Util, ns.L

---------------------------------------------------------------- helpers
local function toPattern(fmt)
	if type(fmt) ~= "string" then
		return nil
	end
	fmt = fmt:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
	fmt = fmt:gsub("%%s", "(.+)")
	return "^" .. fmt .. "$"
end

local notFoundPattern = toPattern(_G.ERR_CHAT_PLAYER_NOT_FOUND_S)

local function classFromGUID(guid)
	if guid and guid ~= "" and GetPlayerInfoByGUID then
		local _, classFile = GetPlayerInfoByGUID(guid)
		return classFile
	end
end

local function cleanName(name)
	name = Util.Trim(name or "")
	-- same-realm cross-realm suffix is noise on 3.3.5 private servers
	return name
end

---------------------------------------------------------------- chat filter (hide whispers from chat frames)
-- word filter ---------------------------------------------------------
local wordCache, wordSource
local function words()
	local src = ns.db.filterWords or ""
	if src ~= wordSource then
		wordSource = src
		wordCache = {}
		for w in src:gmatch("[^,;\n]+") do
			w = Util.Lower(Util.Trim(w))
			if w ~= "" then
				wordCache[#wordCache + 1] = w
			end
		end
	end
	return wordCache
end

function ns.IsBlocked(text)
	if not ns.db or not ns.db.filterEnabled or type(text) ~= "string" then
		return false
	end
	local list = words()
	if #list == 0 then
		return false
	end
	local low = Util.Lower(text)
	for i = 1, #list do
		if low:find(list[i], 1, true) then
			return true
		end
	end
	return false
end

local function filter(_, event, msg)
	if ns.db and ns.db.hideFromChat then
		return true
	end
	if event == "CHAT_MSG_WHISPER" and ns.IsBlocked(msg) then
		return true
	end
	return false
end

local FILTERED = { "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_AFK", "CHAT_MSG_DND" }

ns.On("DB_READY", function()
	if ChatFrame_AddMessageEventFilter then
		for i = 1, #FILTERED do
			ChatFrame_AddMessageEventFilter(FILTERED[i], filter)
		end
	end
end)

---------------------------------------------------------------- events
local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_WHISPER")
f:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
f:RegisterEvent("CHAT_MSG_AFK")
f:RegisterEvent("CHAT_MSG_DND")
f:RegisterEvent("CHAT_MSG_SYSTEM")

local function notifyHidden()
	if ns.db.hideFromChat and ns.db.sound then
		ns.PlaySound(ns.db.soundName or "TellMessage")
	end
end

f:SetScript("OnEvent", function(_, event, msg, sender, _, _, target, _, _, _, _, _, _, guid)
	if not ns.ready then
		return
	end
	if event == "CHAT_MSG_WHISPER" then
		sender = cleanName(sender)
		if sender == "" then
			return
		end
		if ns.IsBlocked(msg) then
			ns.db.blockedCount = (ns.db.blockedCount or 0) + 1
			return
		end
		Data.AddMessage(sender, "in", msg, classFromGUID(guid), sender)
		if ns.Presence then ns.Presence.Set(sender, "on") end
		if ChatEdit_SetLastTellTarget then
			pcall(ChatEdit_SetLastTellTarget, sender)
		end
		notifyHidden()
	elseif event == "CHAT_MSG_WHISPER_INFORM" then
		local to = cleanName(sender)
		if to == "" then
			to = cleanName(target)
		end
		if to == "" then
			return
		end
		Data.AddMessage(to, "out", msg, classFromGUID(guid))
		if ns.db.soundOnSend then
			ns.PlaySound("UChatScrollButton")
		end
	elseif event == "CHAT_MSG_AFK" or event == "CHAT_MSG_DND" then
		sender = cleanName(sender)
		if sender == "" or ns.db.showAutoReplies == false then
			return
		end
		if ns.Presence then ns.Presence.Set(sender, event == "CHAT_MSG_AFK" and "afk" or "dnd") end
		local tag = event == "CHAT_MSG_AFK" and L.afk or L.dnd
		Data.AddMessage(sender, "in", "|cffaaaaaa<" .. tag .. ">|r " .. tostring(msg), classFromGUID(guid), sender)
		notifyHidden()
	elseif event == "CHAT_MSG_SYSTEM" then
		if notFoundPattern and type(msg) == "string" then
			local who = msg:match(notFoundPattern)
			if who and ns.Presence then ns.Presence.Set(who, "off") end
			if who and ns.db.showOfflineNotice ~= false and Data.GetContact(who) then
				Data.AddMessage(who, "sys", L.offline)
			end
		end
	end
end)

---------------------------------------------------------------- sending
function ns.Send(name, text)
	name = Util.Trim(name or "")
	if name == "" then
		return false
	end
	local parts = Util.SplitMessage(text or "", 255)
	if #parts == 0 then
		return false
	end
	Data.EnsureContact(name)
	for i = 1, #parts do
		SendChatMessage(parts[i], "WHISPER", nil, name)
	end
	return true
end

---------------------------------------------------------------- channels: group/raid and guild tabs
local CHANNEL_EVENTS = {
	CHAT_MSG_PARTY = "@group", CHAT_MSG_PARTY_LEADER = "@group", CHAT_MSG_RAID = "@group",
	CHAT_MSG_RAID_LEADER = "@group", CHAT_MSG_RAID_WARNING = "@group",
	CHAT_MSG_BATTLEGROUND = "@group", CHAT_MSG_BATTLEGROUND_LEADER = "@group",
	CHAT_MSG_GUILD = "@guild",
}
local cf = CreateFrame("Frame")
for ev in pairs(CHANNEL_EVENTS) do
	pcall(cf.RegisterEvent, cf, ev)
end
cf:SetScript("OnEvent", function(_, event, msg, sender, _, _, _, _, _, _, _, _, _, guid)
	local key = CHANNEL_EVENTS[event]
	if not ns.ready or not key or not Data.ChannelEnabled(key) or type(msg) ~= "string" then
		return
	end
	sender = cleanName(sender)
	if sender == "" then
		return
	end
	local mine = sender == UnitName("player")
	local text = msg
	if event == "CHAT_MSG_RAID_WARNING" then
		text = "|cffff7f3f" .. msg .. "|r"
	end
	Data.AddChannelMessage(key, sender, mine and "out" or "in", text, classFromGUID(guid))
end)

-- returns true when the message was sent
function ns.SendChannel(key, text)
	local parts = Util.SplitMessage(text or "", 255)
	if #parts == 0 then
		return false
	end
	local chat
	if key == "@group" then
		if GetNumRaidMembers and GetNumRaidMembers() > 0 then
			chat = "RAID"
		elseif GetNumPartyMembers and GetNumPartyMembers() > 0 then
			chat = "PARTY"
		else
			Data.AddChannelMessage(key, nil, "sys", L.chan_not_in_group)
			return false
		end
	elseif key == "@guild" then
		if IsInGuild and not IsInGuild() then
			Data.AddChannelMessage(key, nil, "sys", L.chan_not_in_guild)
			return false
		end
		chat = "GUILD"
	else
		return false
	end
	for i = 1, #parts do
		SendChatMessage(parts[i], chat)
	end
	return true
end
