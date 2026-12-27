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
	if type(flag) == "number" then
		return (flag == 1 and "afk") or (flag == 2 and "dnd") or "on"
	end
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

local lastRequest = 0
function P.Request(force)
	local now = GetTime()
	if not force and now - lastRequest < 15 then
		return
	end
	lastRequest = now
	if ShowFriends then pcall(ShowFriends) end
	if IsInGuild and IsInGuild() and GuildRoster then pcall(GuildRoster) end
end

---------------------------------------------------------------- rosters (group / guild members for the left list)
local classByName
local function classFile(localized)
	if not localized then
		return nil
	end
	if not classByName then
		classByName = {}
		for _, tbl in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
			for file, name in pairs(tbl) do
				classByName[name] = file
			end
		end
	end
	return classByName[localized]
end

local function windowShown()
	return ns.Window and ns.Window.frame and ns.Window.frame:IsShown()
end

---------------------------------------------------------------- group / raid roster (small: rebuilt on scan)
local group = { list = {}, online = 0, sig = "" }

local function buildGroup()
	local L = ns.L
	local out, online, sig = {}, 0, {}
	local function unit(u)
		if UnitExists(u) and not UnitIsUnit(u, "player") then
			local name = UnitName(u)
			if name then
				local _, file = UnitClass(u)
				local on = UnitIsConnected(u) and true or false
				if on then online = online + 1 end
				local level = UnitLevel(u)
				out[#out + 1] = {
					key = Data.Key(name), name = name, class = file, online = on, roster = true,
					preview = (level and level > 0) and string.format(L.roster_level, level) or "",
				}
				sig[#sig + 1] = name .. (on and "+" or "-") .. (level or 0)
			end
		end
	end
	if GetNumRaidMembers and GetNumRaidMembers() > 0 then
		for i = 1, 40 do unit("raid" .. i) end
	else
		for i = 1, 4 do unit("party" .. i) end
	end
	local s = table.concat(sig, ",")
	if s ~= group.sig then
		group.sig, group.list, group.online = s, out, online
		return true
	end
	return false
end

---------------------------------------------------------------- guild roster (up to thousands of members)
-- The roster is read in small slices over several frames into a cache that is reused between rebuilds,
-- so opening the window never stalls. Members are split into "on" (sorted by rank, then name) and
-- "off" (sorted only when somebody asks for them).
local G = {
	on = {}, off = {}, online = 0, total = 0, ready = false,
	byKey = {}, dirty = true, lastStart = -100, progress = 0, offSorted = true, stamp = 0,
}
local SLICE = 120
local MIN_REBUILD = 4
local build

local function byRank(a, b)
	if a.rankIndex ~= b.rankIndex then return a.rankIndex < b.rankIndex end
	return a.key < b.key
end

local function guildStep()
	if not build then
		if not G.dirty or not IsInGuild or not IsInGuild() or not GetNumGuildMembers or not windowShown() then
			return
		end
		local now = GetTime()
		if now - G.lastStart < MIN_REBUILD then
			return
		end
		local n = GetNumGuildMembers(true) or 0
		if n == 0 then
			-- the server has not sent the roster yet: ask again and wait for GUILD_ROSTER_UPDATE
			G.lastStart = now
			P.Request()
			return
		end
		G.stamp = G.stamp + 1
		build = { i = 1, n = n, on = {}, off = {}, online = 0, me = UnitName("player"), stamp = G.stamp }
		G.lastStart, G.dirty, G.progress = now, false, 0
	end
	local b = build
	local last = math.min(b.i + SLICE - 1, b.n)
	local byKey = G.byKey
	for i = b.i, last do
		local name, rank, rankIndex, level, class, zone, _, _, on, status, file = GetGuildRosterInfo(i)
		if name then
			name = name:match("^[^%-]+") or name
			if name ~= b.me then
				local k = Data.Key(name)
				local m = byKey[k]
				if not m then
					m = { key = k, name = name, roster = true }
					byKey[k] = m
				end
				on = on and true or false
				local parts = {}
				if level and level > 0 then parts[#parts + 1] = string.format(ns.L.roster_level, level) end
				if on and zone and zone ~= "" then parts[#parts + 1] = zone end
				m.online, m.rankIndex, m.level = on, rankIndex or 99, level
				m.class = file or classFile(class) or m.class
				m.preview = table.concat(parts, " - ")
				m.stamp = b.stamp
				set(name, on and statusFromFlag(status) or "off", true)
				if on then
					b.online = b.online + 1
					b.on[#b.on + 1] = m
				else
					b.off[#b.off + 1] = m
				end
			end
		end
	end
	b.i = last + 1
	G.progress = b.i > b.n and 1 or (b.i - 1) / b.n
	if b.i > b.n then
		table.sort(b.on, byRank)
		for k, m in pairs(byKey) do
			if m.stamp ~= b.stamp then
				byKey[k] = nil
			end
		end
		G.on, G.off, G.online, G.total = b.on, b.off, b.online, #b.on + #b.off
		G.offSorted, G.ready, build = false, true, nil
		ns.Fire("PRESENCE_CHANGED")
		ns.Fire("ROSTER_CHANGED")
	end
end

-- offline members, sorted on first use
function P.GuildOffline()
	if not G.offSorted then
		table.sort(G.off, byRank)
		G.offSorted = true
	end
	return G.off
end

-- returns on-list, online count (with the player), total (with the player), ready, progress 0..1
function P.Guild()
	if not (IsInGuild and IsInGuild()) then
		return {}, 0, 0, true, 1, false
	end
	return G.on, G.online + 1, G.total + 1, G.ready, G.progress, true
end

function P.Group()
	return group.list, group.online, #group.list
end

---------------------------------------------------------------- scan: friends + group (cheap)
local function scan()
	if not ns.ready then
		return
	end
	local changed = false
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
	if buildGroup() then
		ns.Fire("ROSTER_CHANGED")
	end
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

-- Friends become contacts once. A contact the player removes later does not come back
-- (the names already offered are remembered per character).
function P.SyncFriends()
	if not ns.ready or not ns.cdb or ns.db.friendsToContacts == false or not GetNumFriends then
		return
	end
	local seen = ns.cdb.friendsSeen
	if not seen then
		seen = {}
		ns.cdb.friendsSeen = seen
	end
	for i = 1, GetNumFriends() or 0 do
		local name, _, class = GetFriendInfo(i)
		if name and name ~= "" then
			local k = Data.Key(name)
			if not seen[k] then
				seen[k] = true
				if not Data.GetContact(name) then
					local c = Data.EnsureContact(name, classFile(class))
					if c then c.friend = true end -- kept without history (see the clean-up at login)
				end
			end
		end
	end
end

local f = CreateFrame("Frame")
for _, ev in ipairs({ "FRIENDLIST_UPDATE", "GUILD_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "CHAT_MSG_SYSTEM" }) do
	pcall(f.RegisterEvent, f, ev)
end
local dirty, acc = false, 0
f:SetScript("OnEvent", function(_, event, msg)
	if event == "FRIENDLIST_UPDATE" then
		P.SyncFriends()
	end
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
	if event == "GUILD_ROSTER_UPDATE" then
		G.dirty = true
	else
		dirty = true
	end
end)
f:SetScript("OnUpdate", function(_, elapsed)
	if build or G.dirty then
		guildStep()
	end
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
	dirty = true
	if not G.ready then
		G.dirty = true
	end
end)
ns.On("SETTING_CHANGED", function(k)
	if k == "showPresence" then
		ns.Fire("PRESENCE_CHANGED")
	end
end)

