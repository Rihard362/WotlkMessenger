local ADDON, ns = ...

-- The archive: deleted dialogs and cleared group / guild chats are moved here instead of being lost.
-- It lives in its own saved-variables file (WotlkMessengerArchiveDB), shared by the whole account:
--   dialogs[key] = { name, class, archived, history }   (a dialog deleted again is merged into the old one)
--   guilds[realm|guild] = { name, realm, archived, history }   (one history per guild)
--   groups = { { id, t, leader, history }, ... }          (every cleared group chat is a separate record)
local Data, Util = ns.Data, ns.Util

local Arc = {}
ns.Archive = Arc

local function db()
	if type(WotlkMessengerArchiveDB) ~= "table" then
		WotlkMessengerArchiveDB = {}
	end
	local d = WotlkMessengerArchiveDB
	d.version = d.version or 1
	d.dialogs = d.dialogs or {}
	d.guilds = d.guilds or {}
	d.groups = d.groups or {}
	return d
end
Arc.DB = db

---------------------------------------------------------------- merging
local function sig(e)
	return (e.t or 0) .. "\1" .. (e.d or "") .. "\1" .. (e.s or "") .. "\1" .. (e.m or "")
end

-- two histories into one, in time order; an entry present in both is kept once
function Arc.Merge(a, b)
	local out, seen = {}, {}
	local n = 0
	for _, list in ipairs({ a or {}, b or {} }) do
		for _, e in ipairs(list) do
			local s = sig(e)
			if not seen[s] then
				seen[s] = true
				n = n + 1
				out[n] = { e = e, i = n }
			end
		end
	end
	table.sort(out, function(x, y)
		local tx, ty = x.e.t or 0, y.e.t or 0
		if tx ~= ty then
			return tx < ty
		end
		return x.i < y.i
	end)
	local res = {}
	for i, w in ipairs(out) do
		res[i] = w.e
	end
	return res
end

local function nonEmpty(h)
	return type(h) == "table" and #h > 0
end

---------------------------------------------------------------- guild / group identity
local function realm()
	return GetRealmName and GetRealmName() or ""
end

function Arc.GuildKey(name, realmName)
	return (realmName or realm()) .. "|" .. (name or "?")
end

-- the guild the player is in now, else the last one seen
function Arc.CurrentGuild()
	local name = GetGuildInfo and GetGuildInfo("player")
	if name and name ~= "" then
		return name
	end
	return ns.cdb and ns.cdb.guildName or nil
end

function Arc.CurrentLeader()
	local leader
	if GetNumRaidMembers and GetNumRaidMembers() > 0 and GetRaidRosterInfo then
		for i = 1, GetNumRaidMembers() do
			local name, rank = GetRaidRosterInfo(i)
			if rank == 2 then
				leader = name
				break
			end
		end
	elseif GetNumPartyMembers and GetNumPartyMembers() > 0 then
		if IsPartyLeader and IsPartyLeader() then
			leader = UnitName("player")
		elseif GetPartyLeaderIndex and GetPartyLeaderIndex() and GetPartyLeaderIndex() > 0 then
			leader = UnitName("party" .. GetPartyLeaderIndex())
		end
	end
	if leader and leader ~= "" then
		if ns.cdb then
			ns.cdb.lastLeader = leader
		end
		return leader
	end
	return ns.cdb and ns.cdb.lastLeader or nil
end

---------------------------------------------------------------- adding
function Arc.AddDialog(key, contact, history)
	if ns.db.archiveEnabled == false or not nonEmpty(history) then
		return
	end
	local d = db()
	local e = d.dialogs[key]
	if e then
		e.history = Arc.Merge(e.history, history)
		e.name = (contact and contact.name) or e.name
		e.class = (contact and contact.class) or e.class
	else
		e = { name = contact and contact.name or key, class = contact and contact.class, history = history }
		d.dialogs[key] = e
	end
	e.archived = time()
	e.count = #e.history
	ns.Fire("ARCHIVE_CHANGED")
end

function Arc.AddGuild(guildName, history)
	if ns.db.archiveEnabled == false or not nonEmpty(history) then
		return
	end
	local d = db()
	guildName = guildName or "?"
	local k = Arc.GuildKey(guildName)
	local e = d.guilds[k]
	if e then
		e.history = Arc.Merge(e.history, history)
	else
		e = { name = guildName, realm = realm(), history = history }
		d.guilds[k] = e
	end
	e.archived = time()
	e.count = #e.history
	ns.Fire("ARCHIVE_CHANGED")
end

function Arc.AddGroup(history, leader)
	if ns.db.archiveEnabled == false or not nonEmpty(history) then
		return
	end
	local d = db()
	d.groups[#d.groups + 1] = { t = time(), leader = leader, history = history, count = #history }
	ns.Fire("ARCHIVE_CHANGED")
end

---------------------------------------------------------------- reading
local function sorted(map)
	local list = {}
	for k, e in pairs(map) do
		list[#list + 1] = { key = k, e = e }
	end
	table.sort(list, function(a, b)
		local ta, tb = a.e.archived or 0, b.e.archived or 0
		if ta ~= tb then
			return ta > tb
		end
		return tostring(a.key) < tostring(b.key)
	end)
	return list
end

function Arc.Dialogs()
	return sorted(db().dialogs)
end

function Arc.Guilds()
	return sorted(db().guilds)
end

function Arc.Groups()
	local list = {}
	for i, e in ipairs(db().groups) do
		list[#list + 1] = { key = i, e = e }
	end
	table.sort(list, function(a, b)
		return (a.e.t or 0) > (b.e.t or 0)
	end)
	return list
end

function Arc.Count()
	local d = db()
	local n = #d.groups
	for _ in pairs(d.dialogs) do n = n + 1 end
	for _ in pairs(d.guilds) do n = n + 1 end
	return n
end

function Arc.GroupTitle(e)
	return string.format(ns.L.arc_group_title, date("%d.%m.%Y %H:%M", e.t or 0), e.leader or ns.L.arc_unknown)
end

---------------------------------------------------------------- deleting for good
function Arc.DeleteDialog(key)
	db().dialogs[key] = nil
	ns.Fire("ARCHIVE_CHANGED")
end

function Arc.DeleteGuild(key)
	db().guilds[key] = nil
	ns.Fire("ARCHIVE_CHANGED")
end

function Arc.DeleteGroup(id)
	local g = db().groups
	if g[id] then
		table.remove(g, id)
	end
	ns.Fire("ARCHIVE_CHANGED")
end

function Arc.Clear()
	local d = db()
	d.dialogs, d.guilds, d.groups = {}, {}, {}
	ns.Fire("ARCHIVE_CHANGED")
end

---------------------------------------------------------------- restoring
local function touchChannel(key, c, h)
	local last = h[#h]
	if last then
		c.preview, c.last, c.lastDir = Util.Preview(last.m), last.t, last.d
	end
	c.seen = nil
	if ns.Conversation and ns.Conversation.Invalidate then
		ns.Conversation.Invalidate()
	end
	ns.Fire("CONTACT_CHANGED", key, c)
end

function Arc.RestoreDialog(key)
	local e = db().dialogs[key]
	if not e then
		return false
	end
	local c = Data.EnsureContact(e.name or key, e.class)
	if not c then
		return false
	end
	local h = Data.GetHistory(key)
	local merged = Arc.Merge(h, e.history)
	ns.cdb.history[key] = merged
	touchChannel(key, c, merged)
	db().dialogs[key] = nil
	ns.Fire("ARCHIVE_CHANGED")
	return true
end

function Arc.RestoreGuild(key)
	local e = db().guilds[key]
	if not e then
		return false
	end
	local c = Data.EnsureChannel("@guild")
	local merged = Arc.Merge(Data.GetHistory("@guild"), e.history)
	ns.cdb.history["@guild"] = merged
	touchChannel("@guild", c, merged)
	db().guilds[key] = nil
	ns.Fire("ARCHIVE_CHANGED")
	return true
end

function Arc.RestoreGroup(id)
	local e = db().groups[id]
	if not e then
		return false
	end
	local c = Data.EnsureChannel("@group")
	local merged = Arc.Merge(Data.GetHistory("@group"), e.history)
	ns.cdb.history["@group"] = merged
	touchChannel("@group", c, merged)
	table.remove(db().groups, id)
	ns.Fire("ARCHIVE_CHANGED")
	return true
end

---------------------------------------------------------------- viewing (read-only chat of an archived record)
-- An archive record is opened in the normal conversation view under a virtual key:
--   $d:<dialog key>, $g:<guild key>, $p:<group index>
-- text for a confirmation: the "_off" variant warns that nothing is kept
function Arc.Text(key)
	return ns.db.archiveEnabled == false and rawget(ns.L, key .. "_off") or ns.L[key]
end

function Arc.ViewKey(kind, id)
	return "$" .. kind .. ":" .. tostring(id)
end

function Arc.Parse(key)
	local kind, id = tostring(key):match("^%$(%a):(.+)$")
	if kind == "p" then
		id = tonumber(id)
	end
	return kind, id
end

local function record(key)
	local kind, id = Arc.Parse(key)
	local d = db()
	if kind == "d" then
		return d.dialogs[id], kind, id
	elseif kind == "g" then
		return d.guilds[id], kind, id
	elseif kind == "p" and id then
		return d.groups[id], kind, id
	end
end

local views, EMPTY = {}, {}

-- a contact-like object for the conversation view (nil when the record is gone)
function Arc.View(key)
	local e, kind, id = record(key)
	if not e then
		views[key] = nil
		return nil
	end
	local v = views[key]
	if not v or v.record ~= e then
		v = { archive = true, record = e, kind = kind, class = e.class }
		if kind == "d" then
			v.name = e.name or id
		elseif kind == "g" then
			v.name = e.name or id
			v.sub = e.realm
		else
			v.name = string.format(ns.L.arc_group_head, date("%d.%m.%Y %H:%M", e.t or 0))
			v.sub = string.format(ns.L.arc_leader, e.leader or ns.L.arc_unknown)
		end
		views[key] = v
	end
	return v
end

function Arc.ResetView(key)
	views[key] = nil
end

function Arc.ViewHistory(key)
	local e = record(key)
	return e and e.history or EMPTY
end

function Arc.RestoreView(key)
	local _, kind, id = record(key)
	if kind == "d" then
		return Arc.RestoreDialog(id)
	elseif kind == "g" then
		return Arc.RestoreGuild(id)
	elseif kind == "p" then
		return Arc.RestoreGroup(id)
	end
	return false
end

---------------------------------------------------------------- guild changed: the old guild chat goes to the archive
local function checkGuild()
	if not ns.ready or not ns.cdb then
		return
	end
	local name = GetGuildInfo and GetGuildInfo("player")
	if not name or name == "" then
		return
	end
	local old = ns.cdb.guildName
	if old and old ~= name then
		local h = ns.cdb.history["@guild"]
		if nonEmpty(h) then
			Arc.AddGuild(old, h)
			ns.cdb.history["@guild"] = {}
			local c = ns.cdb.contacts["@guild"]
			if c then
				c.preview, c.last, c.unread, c.lastDir, c.seen = "", nil, 0, nil, nil
			end
			if ns.Conversation and ns.Conversation.Invalidate then
				ns.Conversation.Invalidate()
			end
			ns.Fire("CONTACT_CHANGED", "@guild", c)
		end
	end
	ns.cdb.guildName = name
end

local f = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "PARTY_LEADER_CHANGED" }) do
	pcall(f.RegisterEvent, f, ev)
end
f:SetScript("OnEvent", function(_, event)
	if event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED" then
		if ns.ready then
			Arc.CurrentLeader() -- remembers the leader while the group exists
		end
	else
		checkGuild()
	end
end)
ns.On("DB_READY", checkGuild)
