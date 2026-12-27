local ADDON, ns = ...

-- Hidden messages between two players that both run the messenger (addon whispers):
--   H<ver>  hello (the other side answers with A)      A<ver>  answer to hello
--   T       "is typing"                                 R<age>  "read": the newest message I got was read <age> s ago
local Data, Util = ns.Data, ns.Util

local Comm = {}
ns.Comm = Comm

local PREFIX = "WMSG"
local HELLO_RETRY = 45
local HELLO_EVERY = 300 -- do not probe the same player more often than every 5 minutes
local TYPING_EVERY = 3
local TYPING_TTL = 5
local PROBE_WAIT = 4 -- no answer after this long: the player has no messenger

local peers = {} -- key -> true (answered or sent something)
local probed = {} -- key -> GetTime() of the last hello
local sentAt = {} -- key -> GetTime() of the last addon message to the player (for the "not found" filter)
local typingUntil = {} -- key -> GetTime() until which the player counts as typing
local typingSent = {} -- key -> GetTime()
local readSent = {} -- key -> t of the newest incoming message already reported as read

local function now()
	return GetTime and GetTime() or 0
end

local function key(name)
	return Data.Key(name or "")
end

local function enabled()
	return ns.db and ns.db.addonComm ~= false and SendAddonMessage ~= nil
end

local function offline(name)
	return ns.Presence and ns.Presence.Get(name) == "off"
end

function Comm.HasAddon(name)
	return peers[key(name)] == true
end

-- the player did not answer our hello in time (so an invitation makes sense)
function Comm.NoAnswer(name)
	local k = key(name)
	if peers[k] then
		return false
	end
	local at = probed[k]
	return (at == nil and offline(name)) or (at ~= nil and now() - at >= PROBE_WAIT)
end

-- true for a moment after we sent something: a "player not found" answer belongs to it
function Comm.IsProbing(name)
	local at = sentAt[key(name)]
	return at ~= nil and now() - at < 3
end

local function send(name, payload)
	-- no check of the cached "offline" status here: it can be stale (a guild roster read earlier), and a
	-- message to a player who really is offline only gives an error that is hidden by the filter below
	if not enabled() or not name or name == "" then
		return false
	end
	sentAt[key(name)] = now()
	local ok = pcall(SendAddonMessage, PREFIX, payload, "WHISPER", name)
	return ok
end

function Comm.ClearProbe(name)
	sentAt[key(name)] = nil
end

function Comm.Hello(name, force)
	if not enabled() or not name or name == "" then
		return
	end
	local k = key(name)
	-- a player who has not answered is asked again sooner than one who is known to use the messenger
	if not force and probed[k] and now() - probed[k] < (peers[k] and HELLO_EVERY or HELLO_RETRY) then
		return
	end
	probed[k] = now()
	send(name, "H" .. (ns.version or ""))
end

function Comm.Typing(name)
	if not enabled() or ns.db.sendTyping == false or not Comm.HasAddon(name) then
		return
	end
	local k = key(name)
	if typingSent[k] and now() - typingSent[k] < TYPING_EVERY then
		return
	end
	typingSent[k] = now()
	send(name, "T")
end

function Comm.IsTyping(name)
	local u = typingUntil[key(name)]
	return u ~= nil and u > now()
end

-- the newest incoming message of the open conversation is on screen: tell the other side once
function Comm.Read(name)
	if not enabled() or ns.db.sendRead == false or not Comm.HasAddon(name) then
		return
	end
	local k = key(name)
	local h = Data.GetHistory(k)
	for i = #h, 1, -1 do
		local m = h[i]
		if m.d == "in" then
			if readSent[k] == m.t and readSent[k .. "#"] == i then
				return
			end
			readSent[k], readSent[k .. "#"] = m.t, i
			send(name, "R" .. math.max(0, time() - m.t))
			return
		end
	end
end

---------------------------------------------------------------- receiving
local function onAddon(prefix, msg, channel, sender)
	if prefix ~= PREFIX or channel ~= "WHISPER" or type(msg) ~= "string" or not ns.ready then
		return
	end
	if ns.db.addonComm == false then
		return
	end
	local name = Util.Trim(sender or "")
	if name == "" or name == UnitName("player") then
		return
	end
	local k = key(name)
	local first = not peers[k]
	peers[k] = true
	local kind, rest = msg:sub(1, 1), msg:sub(2)
	if kind == "H" then
		send(name, "A" .. (ns.version or ""))
	elseif kind == "T" then
		typingUntil[k] = now() + TYPING_TTL
		ns.Fire("COMM_TYPING", k)
	elseif kind == "R" then
		local age = tonumber(rest)
		local c = Data.GetContact(name)
		if age and c then
			local upTo = time() - age
			if not c.peerRead or upTo > c.peerRead then
				c.peerRead = upTo
				ns.Fire("COMM_READ", k)
			end
		end
	end
	if first then
		ns.Fire("COMM_PEER", k)
	end
end

local f = CreateFrame("Frame")
pcall(f.RegisterEvent, f, "CHAT_MSG_ADDON")
f:SetScript("OnEvent", function(_, event, ...)
	if event == "CHAT_MSG_ADDON" then
		onAddon(...)
	end
end)

-- typing expires, a hello without an answer turns into the invitation link
local pending = {}
f:SetScript("OnUpdate", function(self, elapsed)
	self.acc = (self.acc or 0) + elapsed
	if self.acc < 0.5 then
		return
	end
	self.acc = 0
	local t = now()
	for k, u in pairs(typingUntil) do
		if u <= t then
			typingUntil[k] = nil
			ns.Fire("COMM_TYPING", k)
		end
	end
	for k, at in pairs(probed) do
		if not peers[k] and not pending[k] and t - at >= PROBE_WAIT then
			pending[k] = true
			ns.Fire("COMM_PEER", k)
		elseif peers[k] or t - at < PROBE_WAIT then
			pending[k] = nil
		end
	end
end)

ns.On("MESSAGE", function(k, entry)
	if not entry or Data.IsChannel(k) then
		return
	end
	if entry.d == "in" then
		if typingUntil[k] then
			typingUntil[k] = nil
			ns.Fire("COMM_TYPING", k)
		end
		local c = Data.Lookup(k)
		if c and c.name then
			Comm.Hello(c.name)
			if ns.activeKey == k then
				Comm.Read(c.name)
			end
		end
	end
end)

local function openConversation()
	local k = ns.cdb and ns.cdb.selected
	if not k or Data.IsChannel(k) or Data.IsArchive(k) then
		return
	end
	local c = Data.Lookup(k)
	if c and c.name then
		Comm.Hello(c.name)
		if ns.activeKey == k then
			Comm.Read(c.name)
		end
	end
end
ns.On("SELECTION_CHANGED", openConversation)
ns.On("WINDOW_SHOWN", openConversation)

-- an answer "player not found" to our own addon message must not reach the chat or the dialog
ns.On("DB_READY", function()
	if ChatFrame_AddMessageEventFilter and _G.ERR_CHAT_PLAYER_NOT_FOUND_S then
		local fmt = _G.ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1"):gsub("%%s", "(.+)")
		ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
			if type(msg) == "string" then
				local who = msg:match("^" .. fmt .. "$")
				if who and Comm.IsProbing(who) then
					return true
				end
			end
			return false
		end)
	end
end)
