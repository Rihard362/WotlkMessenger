local ADDON, ns = ...

local Util = ns.Util
local Data = {}
ns.Data = Data

function Data.Key(name)
	return Util.Lower(Util.Trim(name))
end

local function contacts()
	return ns.cdb.contacts
end

-- chat channels live in the same tables under keys that can never be a player name
Data.CHANNELS = { "@group", "@guild" }

function Data.IsChannel(key)
	return type(key) == "string" and key:sub(1, 1) == "@"
end

function Data.ChannelName(key)
	if key == "@group" then
		return ns.L.chan_group
	elseif key == "@guild" then
		return ns.L.chan_guild
	end
end

function Data.ChannelEnabled(key)
	if key == "@group" then
		return ns.db.chanGroup and true or false
	elseif key == "@guild" then
		return ns.db.chanGuild and true or false
	end
	return false
end

function Data.EnsureChannel(key)
	local c = contacts()[key]
	if not c then
		c = { name = Data.ChannelName(key), channel = true, last = 0, preview = "", unread = 0 }
		contacts()[key] = c
	end
	return c
end

-- dir: "in" | "out" | "sys"; sender = name of the author (shown inside the bubble)
function Data.AddChannelMessage(key, sender, dir, text, classFile)
	local c = Data.EnsureChannel(key)
	local entry = { t = time(), d = dir, m = text, s = sender, cl = classFile }
	local h = Data.GetHistory(key)
	h[#h + 1] = entry
	-- 0 = keep everything
	local max = ns.db.maxHistory or 0
	if max > 0 and #h > max then
		table.remove(h, 1)
		while #h > max do
			table.remove(h, 1)
		end
	end
	if dir ~= "sys" then
		c.last = entry.t
		c.preview = Util.Preview(text)
		c.lastDir = dir
	end
	if dir == "in" and ns.activeKey ~= key then
		c.unread = (c.unread or 0) + 1
		ns.Fire("UNREAD_CHANGED", key)
	end
	ns.Fire("MESSAGE", key, entry, c)
	return entry
end

function Data.ClearChannel(key)
	local c = contacts()[key]
	ns.cdb.history[key] = {}
	if c then
		c.preview, c.last, c.unread, c.lastDir = "", nil, 0, nil
	end
	ns.Fire("CONTACT_REMOVED", key)
	ns.Fire("UNREAD_CHANGED", key)
end

function Data.ChannelUnread(key)
	local c = contacts()[key]
	return c and c.unread or 0
end

function Data.GetContact(name)
	return contacts()[Data.Key(name)]
end

-- A conversation that was opened but has no message yet is a draft: it lives only in memory and
-- becomes a real contact (saved, listed) with the first message sent or received.
local drafts = {}

function Data.Draft(name, classFile)
	local key = Data.Key(name)
	if key == "" then
		return nil
	end
	local c = contacts()[key]
	if c then
		return c, key
	end
	c = drafts[key]
	if not c then
		c = { name = Util.Capitalize(Util.Trim(name)), class = classFile, last = 0, preview = "", unread = 0, draft = true }
		drafts[key] = c
	elseif classFile and not c.class then
		c.class = classFile
	end
	return c, key
end

-- contact or draft for a key (channels included)
function Data.Lookup(key)
	return key and (contacts()[key] or drafts[key]) or nil
end

-- drop the least recently active conversations above the configured limit
function Data.Prune(keep)
	local max = ns.db.maxConversations or 500
	if Data.Count() <= max then
		return
	end
	local list = Data.GetContacts()
	for i = #list, max + 1, -1 do
		local key = list[i].key
		if key ~= keep and key ~= ns.cdb.selected then
			Data.Delete(key)
		end
	end
end

function Data.EnsureContact(name, classFile)
	local key = Data.Key(name)
	if key == "" then
		return nil
	end
	local c = contacts()[key]
	if not c then
		local d = drafts[key]
		drafts[key] = nil
		c = { name = d and d.name or Util.Capitalize(Util.Trim(name)), class = classFile or (d and d.class), last = 0, preview = "", unread = 0 }
		contacts()[key] = c
		ns.Fire("CONTACT_ADDED", key, c)
		Data.Prune(key)
	elseif classFile and c.class ~= classFile then
		c.class = classFile
		ns.Fire("CONTACT_CHANGED", key, c)
	end
	return c, key
end

function Data.GetHistory(key)
	local h = ns.cdb.history[key]
	if not h then
		h = {}
		ns.cdb.history[key] = h
	end
	return h
end

-- dir: "in" | "out" | "sys"
function Data.AddMessage(name, dir, text, classFile, canonicalName)
	local c, key = Data.EnsureContact(name, classFile)
	if not c then
		return
	end
	if canonicalName and canonicalName ~= "" and dir == "in" and c.name ~= canonicalName then
		c.name = canonicalName
	end
	local entry = { t = time(), d = dir, m = text }
	local h = Data.GetHistory(key)
	h[#h + 1] = entry
	-- 0 = keep everything
	local max = ns.db.maxHistory or 0
	if max > 0 and #h > max then
		table.remove(h, 1)
		while #h > max do
			table.remove(h, 1)
		end
	end
	if dir ~= "sys" then
		c.last = entry.t
		c.preview = Util.Preview(text)
		c.lastDir = dir
	end
	if dir == "in" and ns.activeKey ~= key then
		c.unread = (c.unread or 0) + 1
		ns.Fire("UNREAD_CHANGED", key)
	end
	ns.Fire("MESSAGE", key, entry, c)
	return entry, key
end

function Data.GetContacts()
	local list = {}
	for key, c in pairs(contacts()) do
		if not Data.IsChannel(key) then
			list[#list + 1] = { key = key, c = c }
		end
	end
	table.sort(list, function(a, b)
		local ta, tb = a.c.last or 0, b.c.last or 0
		if ta ~= tb then
			return ta > tb
		end
		return a.key < b.key
	end)
	return list
end

function Data.MarkRead(key)
	local c = contacts()[key]
	if c and (c.unread or 0) > 0 then
		c.unread = 0
		ns.Fire("UNREAD_CHANGED", key)
	end
end

function Data.TotalUnread()
	local n = 0
	for key, c in pairs(contacts()) do
		if not Data.IsChannel(key) then
			n = n + (c.unread or 0)
		end
	end
	return n
end

function Data.Delete(key)
	if contacts()[key] then
		contacts()[key] = nil
		ns.cdb.history[key] = nil
		if ns.cdb.selected == key then
			ns.cdb.selected = nil
		end
		ns.Fire("CONTACT_REMOVED", key)
		ns.Fire("UNREAD_CHANGED", key)
	end
end

function Data.Count()
	local n = 0
	for key in pairs(contacts()) do
		if not Data.IsChannel(key) then
			n = n + 1
		end
	end
	return n
end

function Data.Wipe()
	for key in pairs(contacts()) do
		contacts()[key] = nil
	end
	for key in pairs(ns.cdb.history) do
		ns.cdb.history[key] = nil
	end
	ns.cdb.selected = nil
	ns.Fire("CONTACT_REMOVED")
	ns.Fire("UNREAD_CHANGED")
end
