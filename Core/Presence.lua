local ADDON, ns = ...

-- Online / offline state of contacts. 3.3.5a has no API for arbitrary players, so the state comes from
-- what the client already knows: friends list, guild roster, group members, whispers and system messages.
local Data, Util = ns.Data, ns.Util
local P = {}
ns.Presence = P

local state = {} -- lowercase name -> { s = "on"|"afk"|"dnd"|"off", t = time, list = bool }
local EVENT_TTL = 600 -- seconds a non-list observation (whisper, "player not found") stays trusted

local function key(name)
	return Util.Lower(Util.Trim(name or ""))
end

local function set(name, s, fromList)
	local k = key(name)
	if k == "" then
		return false
	end
	local e = state[k]
	if e and e.s == s then
		e.t, e.list = GetTime(), fromList or false
		return false
	end
	state[k] = { s = s, t = GetTime(), list = fromList or false }
	return true
end

-- "on" / "afk" / "dnd" / "off" / nil (unknown)
function P.Get(name)
	if ns.db and ns.db.showPresence == false then
		return nil
	end
	local e = state[key(name)]
	if not e then
		return nil
	end
	if not e.list and (GetTime() - e.t) > EVENT_TTL then
		return nil
	end
	return e.s
end

function P.Set(name, s)
	if set(name, s, false) then
		ns.Fire("PRESENCE_CHANGED", key(name))
	end
end

local function statusFromFlag(flag)
	if type(flag) ~= "string" then
		return "on"
	end
	local f = flag:lower()
	if f:find("afk", 1, true) or f:find("away", 1, true) or f:find("отсут", 1, true) then
		return "afk"
	elseif f:find("dnd", 1, true) or f:find("busy", 1, true) or f:find("не беспок", 1, true) then
		return "dnd"
	end
	return "on"
end

local function scan()
	if not ns.ready then
		return
	end
	local changed = false
	-- friends list
	if GetNumFriends then
		for i = 1, GetNumFriends() do
			local name, _, _, _, connected, flag = GetFriendInfo(i)
			if name then
				if set(name, connected and statusFromFlag(flag) or "off", true) then
					changed = true
				end
			end
		end
	end
	-- guild roster (includes offline members when "show offline" is on)
	if IsInGuild and IsInGuild() and GetNumGuildMembers then
		for i = 1, GetNumGuildMembers(true) do
			local name, _, _, _, _, _, _, _, online, status = GetGuildRosterInfo(i)
			if name then
				name = name:match("^[^%-]+") or name
				local s = "off"
				if online then
					s = (status == 1 and "afk") or (status == 2 and "dnd") or "on"
				end
				if set(name, s, true) then
					changed = true
				end
			end
		end
	end
	-- group / raid
	local function unit(u)
		if UnitExists(u) then
			local name = UnitName(u)
			if name and not UnitIsUnit(u, "player") then
				local s = "off"
				if UnitIsConnected(u) then
					s = (UnitIsAFK and UnitIsAFK(u) and "afk") or (UnitIsDND and UnitIsDND(u) and "dnd") or "on"
				end
				if set(name, s, true) then
					changed = true
				end
			end
		end
	end
	for i = 1, 4 do unit("party" .. i) end
	for i = 1, 40 do unit("raid" .. i) end
	if changed then
		ns.Fire("PRESENCE_CHANGED")
	end
end

local lastRequest = 0
function P.Request()
	local now = GetTime()
	if now - lastRequest < 15 then
		return
	end
	lastRequest = now
	if ShowFriends then pcall(ShowFriends) end
	if IsInGuild and IsInGuild() and GuildRoster then pcall(GuildRoster) end
end

---------------------------------------------------------------- events
local function toPattern(fmt)
	if type(fmt) ~= "string" then
		return nil
	end
	fmt = fmt:gsub("|H.-|h(.-)|h", "%1"):gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1"):gsub("%%s", "(.-)")
	return "^" .. fmt .. "$"
end
local onlineP = toPattern(rawget(_G, "ERR_FRIEND_ONLINE_SS") or "|Hplayer:%s|h[%s]|h has come online.")
local offlineP = toPattern(rawget(_G, "ERR_FRIEND_OFFLINE_S") or "%s has gone offline.")

local f = CreateFrame("Frame")
for _, ev in ipairs({ "FRIENDLIST_UPDATE", "GUILD_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "CHAT_MSG_SYSTEM" }) do
	pcall(f.RegisterEvent, f, ev)
end
local dirty, acc = false, 0
f:SetScript("OnEvent", function(_, event, msg)
	if event == "CHAT_MSG_SYSTEM" then
		if type(msg) == "string" then
			local plain = msg:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
			if onlineP then
				local who = plain:match(onlineP)
				if who then
					who = who:gsub("[%[%]]", "")
					P.Set(who, "on")
					return
				end
			end
			if offlineP then
				local who = plain:match(offlineP)
				if who then
					P.Set((who:gsub("[%[%]]", "")), "off")
					return
				end
			end
		end
		return
	end
	dirty = true
end)
f:SetScript("OnUpdate", function(_, elapsed)
	if not dirty then
		return
	end
	acc = acc + elapsed
	if acc >= 0.5 then
		acc, dirty = 0, false
		scan()
	end
end)

ns.On("WINDOW_SHOWN", function()
	P.Request()
	scan()
end)
ns.On("SETTING_CHANGED", function(k)
	if k == "showPresence" then
		ns.Fire("PRESENCE_CHANGED")
	end
end)
