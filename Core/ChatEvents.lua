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
			if who and ns.db.showOfflineNotice ~= false and Data.GetContact(who) and not (ns.Comm and ns.Comm.IsProbing(who)) then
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
	if ns.Comm then ns.Comm.ClearProbe(name) end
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

---------------------------------------------------------------- global / custom channels (memory only)
local gf = CreateFrame("Frame")
for _, ev in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHANNEL_UI_UPDATE", "PLAYER_ENTERING_WORLD" }) do
	pcall(gf.RegisterEvent, gf, ev)
end
local syncIn
gf:SetScript("OnEvent", function(_, event, msg, sender, _, channelString, _, _, _, channelIndex, baseName, _, _, guid)
	if not ns.ready then
		return
	end
	if event ~= "CHAT_MSG_CHANNEL" then
		syncIn = 0.5 -- channel list changed: read it again shortly (several events come in a row)
		if event == "CHAT_MSG_CHANNEL_NOTICE" and msg == "YOU_LEFT" then
			-- left on purpose (menu or /leave): do not join it again on the next login
			local name = baseName
			if type(name) ~= "string" or name == "" then
				name = type(channelString) == "string" and channelString:match("^%d+%.%s*(.+)$")
			end
			if name and ns.cdb then
				ns.ForgetChannel(name)
			end
		end
		return
	end
	if not ns.db.chanGlobal or type(msg) ~= "string" then
		return
	end
	if ns.chanDebug then
		ns.Print(("chan: idx=%s str=%s base=%s from=%s"):format(tostring(channelIndex), tostring(channelString), tostring(baseName), tostring(sender)))
	end
	local idx = tonumber(channelIndex)
	if (not idx or idx == 0) and type(channelString) == "string" then
		idx = tonumber(channelString:match("^(%d+)%."))
	end
	local name = baseName
	if type(name) ~= "string" or name == "" then
		name = type(channelString) == "string" and channelString:match("^%d+%.%s*(.+)$") or channelString
	end
	local key = Data.FindChannel(idx, name)
	if not key then
		Data.SyncChannels() -- joined a channel we do not know yet
		key = Data.FindChannel(idx, name)
		if not key then
			return
		end
	end
	sender = cleanName(sender)
	if sender == "" then
		return
	end
	local mine = sender == UnitName("player")
	Data.AddChannelMessage(key, sender, mine and "out" or "in", msg, classFromGUID(guid))
end)
-- joins a channel and opens it as soon as the server confirms
local join
function ns.JoinChannel(name, pass)
	name = Util.Trim(name or "")
	if name == "" or not JoinChannelByName then
		return
	end
	local frameId = DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.GetID and DEFAULT_CHAT_FRAME:GetID() or 1
	local ok = pcall(JoinChannelByName, name, pass, frameId)
	if not ok then
		ns.Print(L.chan_join_failed:format(name))
		return
	end
	join = { name = name, pass = pass, t = 0, step = 1 }
end

-- channels joined with the "+" button are remembered per character and joined again on login
-- (only their history is temporary)
local function savedList()
	ns.cdb.joined = ns.cdb.joined or {}
	return ns.cdb.joined
end
function ns.RememberChannel(name, pass)
	local key = Data.ChannelKey(name)
	for _, e in ipairs(savedList()) do
		if Data.ChannelKey(e.name) == key then
			e.pass = pass
			return
		end
	end
	table.insert(savedList(), { name = name, pass = pass })
end
function ns.ForgetChannel(name)
	local key = Data.ChannelKey(name)
	local list = savedList()
	for i = #list, 1, -1 do
		if Data.ChannelKey(list[i].name) == key then
			table.remove(list, i)
		end
	end
end
function ns.LeaveChannel(key)
	local c = Data.Lookup(key)
	if not c then
		return
	end
	ns.ForgetChannel(c.name or "")
	if LeaveChannelByName and c.full then
		LeaveChannelByName(c.full)
	end
end
local rejoinIn, rejoined
local function rejoinSaved()
	rejoined = true
	if not ns.db.chanGlobal then
		return
	end
	Data.SyncChannels()
	local frameId = DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.GetID and DEFAULT_CHAT_FRAME:GetID() or 1
	for _, e in ipairs(savedList()) do
		if not Data.FindChannel(nil, e.name) and JoinChannelByName then
			pcall(JoinChannelByName, e.name, e.pass, frameId)
		end
	end
	syncIn = 1
end
ns.RejoinChannels = rejoinSaved
local JOIN_CHECKS = { 0.6, 1.5, 3 }
gf:SetScript("OnUpdate", function(_, elapsed)
	if rejoinIn then
		rejoinIn = rejoinIn - elapsed
		if rejoinIn <= 0 then
			rejoinIn = nil
			rejoinSaved()
		end
	end
	if join then
		join.t = join.t + elapsed
		if join.t >= JOIN_CHECKS[join.step] then
			Data.SyncChannels()
			local key = Data.FindChannel(nil, join.name)
			if key then
				ns.RememberChannel(join.name, join.pass)
				join = nil
				ns.Window.Select(key)
			elseif join.step >= #JOIN_CHECKS then
				ns.Print(L.chan_join_failed:format(join.name))
				join = nil
			else
				join.step = join.step + 1
			end
		end
	end
	if syncIn then
		syncIn = syncIn - elapsed
		if syncIn <= 0 then
			syncIn = nil
			Data.SyncChannels()
		end
	end
end)
ns.On("DB_READY", function()
	syncIn = 2
	if not rejoined then
		rejoinIn = 6 -- after the default channels have been joined by the server
	end
end)

-- returns true when the message was sent
function ns.SendChannel(key, text)
	local parts = Util.SplitMessage(text or "", 255)
	if #parts == 0 then
		return false
	end
	if Data.IsGlobal(key) then
		Data.SyncChannels() -- channel numbers can shift when channels are joined / left
		local c = Data.Lookup(key)
		-- the number comes straight from the channel list; GetChannelName(name)
		-- is only a fallback (it fails for some localized global channel names)
		local id = c and c.index
		if not id or id == 0 then
			id = c and c.full and GetChannelName and GetChannelName(c.full)
		end
		if not id or id == 0 then
			Data.AddChannelMessage(key, nil, "sys", L.chan_left)
			Data.SyncChannels()
			return false
		end
		for i = 1, #parts do
			SendChatMessage(parts[i], "CHANNEL", nil, id)
		end
		return true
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
