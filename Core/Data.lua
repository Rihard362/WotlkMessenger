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

-- "@group" / "@guild": saved with the character. "#name": global and custom chat channels (General,
-- Trade, your own channels...). Those live only in memory: nothing about them is saved, the history
-- is gone when the game is left.
local rt = { chans = {}, hist = {} }
local RT_MAX = 500 -- messages kept in memory per global channel

function Data.IsChannel(key)
	if type(key) ~= "string" then
		return false
	end
	local p = key:sub(1, 1)
	return p == "@" or p == "#"
end

function Data.IsArchive(key)
	return type(key) == "string" and key:sub(1, 1) == "$"
end

function Data.IsGlobal(key)
	return type(key) == "string" and key:sub(1, 1) == "#"
end

local function store(key)
	if key and key:sub(1, 1) == "#" then
		return rt.chans
	end
	return contacts()
end

function Data.ChannelName(key)
	if key == "@group" then
		return ns.L.chan_group
	elseif key == "@guild" then
		return ns.L.chan_guild
	end
	local c = rt.chans[key]
	if c then
		return (c.index and c.index > 0) and (c.index .. ". " .. c.name) or c.name
	end
end

function Data.ChannelEnabled(key)
	if key == "@group" then
		return ns.db.chanGroup and true or false
	elseif key == "@guild" then
		return ns.db.chanGuild and true or false
	elseif Data.IsGlobal(key) then
		return ns.db.chanGlobal and true or false
	end
	return false
end

function Data.EnsureChannel(key)
	local s = store(key)
	local c = s[key]
	if not c then
		c = { name = Data.ChannelName(key) or key, channel = true, last = 0, preview = "", unread = 0 }
		s[key] = c
	end
	return c
end

---------------------------------------------------------------- global channels (runtime)
local function baseChannelName(full)
	return full:match("^(.-) %- ") or full
end

function Data.ChannelKey(name)
	-- spaces are dropped: the chat event may say "Поиск спутников", the list "ПоискСпутников"
	return "#" .. (Util.Lower(baseChannelName(Util.Trim(name or ""))):gsub("%s+", ""))
end

-- finds the runtime channel a chat event belongs to: by number first, then by name
function Data.FindChannel(index, name)
	index = tonumber(index)
	if index and index > 0 then
		for key, c in pairs(rt.chans) do
			if c.index == index then
				return key
			end
		end
	end
	if type(name) == "string" and name ~= "" then
		local key = Data.ChannelKey(name)
		if rt.chans[key] then
			return key
		end
	end
end

-- reads the channels the player is in; adds new ones, drops the ones that were left
function Data.SyncChannels()
	if not GetChannelList then
		return
	end
	local list = { GetChannelList() }
	local step = (type(list[3]) == "boolean") and 3 or 2
	local seen, changed, selectionLost = {}, false, false
	for i = 1, #list, step do
		local id, full = list[i], list[i + 1]
		if type(id) == "number" and type(full) == "string" and full ~= "" then
			local key = Data.ChannelKey(full)
			seen[key] = true
			local c = rt.chans[key]
			if not c then
				c = { name = baseChannelName(full), channel = true, global = true, last = 0, preview = "", unread = 0 }
				rt.chans[key] = c
				changed = true
			end
			if c.index ~= id or c.full ~= full then
				c.index, c.full, changed = id, full, true
			end
		end
	end
	for key in pairs(rt.chans) do
		if not seen[key] then
			rt.chans[key] = nil
			rt.hist[key] = nil
			if ns.cdb and ns.cdb.selected == key then
				ns.cdb.selected = nil
				ns.activeKey = nil
				selectionLost = true
			end
			changed = true
		end
	end
	if changed then
		ns.Fire("CHANNELS_CHANGED")
		ns.Fire("UNREAD_CHANGED", "#")
	end
	if selectionLost then
		ns.Fire("SELECTION_CHANGED", nil)
	end
end

-- joined channels ordered by their number
function Data.GlobalChannels()
	local list = {}
	for key, c in pairs(rt.chans) do
		list[#list + 1] = { key = key, c = c, channel = true }
	end
	table.sort(list, function(a, b)
		local ia, ib = a.c.index or 99, b.c.index or 99
		if ia ~= ib then
			return ia < ib
		end
		return a.key < b.key
	end)
	return list
end

function Data.GlobalUnread()
	local n = 0
	for _, c in pairs(rt.chans) do
		n = n + (c.unread or 0)
	end
	return n
end

-- dir: "in" | "out" | "sys"; sender = name of the author (shown inside the bubble)
-- Lines sent one after another within a moment (a pasted DPS / heal meter, say) become one bubble:
-- the new text is appended to the previous message of the same sender and direction.
local MERGE_GAP, MERGE_LINES, MERGE_CHARS = 2, 25, 2000

local function tryMerge(key, h, dir, sender, text)
	if ns.db.mergeMessages == false or dir == "sys" then
		return nil
	end
	local last = h[#h]
	if not last or last.d ~= dir or last.s ~= sender then
		return nil
	end
	local t = time()
	if t - (last.l or last.t) > MERGE_GAP or (last.n or 1) >= MERGE_LINES or #last.m + #text > MERGE_CHARS then
		return nil
	end
	last.m = last.m .. "\n" .. text
	last.n = (last.n or 1) + 1
	last.l = t
	return last
end

function Data.AddChannelMessage(key, sender, dir, text, classFile)
	local c = Data.EnsureChannel(key)
	local h = Data.GetHistory(key)
	local merged = tryMerge(key, h, dir, sender, text)
	if merged then
		c.preview = Util.Preview(merged.m)
		ns.Fire("MESSAGE_MERGED", key, merged, c)
		return merged
	end
	local entry = { t = time(), d = dir, m = text, s = sender, cl = classFile }
	h[#h + 1] = entry
	-- 0 = keep everything (global channels: only the latest RT_MAX, they are never saved)
	local max = Data.IsGlobal(key) and RT_MAX or (ns.db.maxHistory or 0)
	if max > 0 and #h > max then
		local before = #h
		table.remove(h, 1)
		while #h > max do
			table.remove(h, 1)
		end
		if c.seen then c.seen = math.max(0, c.seen - (before - #h)) end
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

function Data.ClearChannel(key, noArchive)
	local c = store(key)[key]
	if not noArchive and ns.Archive and not Data.IsGlobal(key) then
		local h = ns.cdb.history[key]
		if key == "@group" then
			ns.Archive.AddGroup(h, ns.Archive.CurrentLeader())
		elseif key == "@guild" then
			ns.Archive.AddGuild(ns.Archive.CurrentGuild(), h)
		end
	end
	if Data.IsGlobal(key) then
		rt.hist[key] = {}
	else
		ns.cdb.history[key] = {}
	end
	if c then
		c.preview, c.last, c.unread, c.lastDir, c.seen = "", nil, 0, nil, nil
	end
	ns.Fire("CONTACT_REMOVED", key)
	ns.Fire("UNREAD_CHANGED", key)
end

function Data.ChannelUnread(key)
	local c = store(key)[key]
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
	if Data.IsArchive(key) then
		return ns.Archive and ns.Archive.View(key)
	end
	return key and (store(key)[key] or drafts[key]) or nil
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
	if Data.IsArchive(key) then
		return ns.Archive.ViewHistory(key)
	end
	if Data.IsGlobal(key) then
		local h = rt.hist[key]
		if not h then
			h = {}
			rt.hist[key] = h
		end
		return h
	end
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
	local h = Data.GetHistory(key)
	local merged = tryMerge(key, h, dir, nil, text)
	if merged then
		c.preview = Util.Preview(merged.m)
		ns.Fire("MESSAGE_MERGED", key, merged, c)
		return merged, key
	end
	local entry = { t = time(), d = dir, m = text }
	h[#h + 1] = entry
	-- 0 = keep everything
	local max = ns.db.maxHistory or 0
	if max > 0 and #h > max then
		local before = #h
		table.remove(h, 1)
		while #h > max do
			table.remove(h, 1)
		end
		if c.seen then c.seen = math.max(0, c.seen - (before - #h)) end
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

-- index of the first unread incoming message (counted back from the end of the history)
function Data.FirstUnread(key)
	local c = store(key)[key]
	local unread = c and c.unread or 0
	if unread <= 0 then
		return nil
	end
	local h = Data.GetHistory(key)
	local left = unread
	for i = #h, 1, -1 do
		if h[i].d == "in" then
			left = left - 1
			if left == 0 then
				return i
			end
		end
	end
	return (#h > 0) and 1 or nil
end
-- where the unread messages started, kept for the conversation view that is about to open
Data.unreadFrom = {}

function Data.MarkRead(key)
	local c = store(key)[key]
	if c and (c.unread or 0) > 0 then
		Data.unreadFrom[key] = Data.FirstUnread(key)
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

function Data.Delete(key, noArchive)
	if contacts()[key] then
		if not noArchive and ns.Archive then
			ns.Archive.AddDialog(key, contacts()[key], ns.cdb.history[key])
		end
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
	if ns.Archive then
		for key, c in pairs(contacts()) do
			local h = ns.cdb.history[key]
			if key == "@group" then
				ns.Archive.AddGroup(h, ns.Archive.CurrentLeader())
			elseif key == "@guild" then
				ns.Archive.AddGuild(ns.Archive.CurrentGuild(), h)
			else
				ns.Archive.AddDialog(key, c, h)
			end
		end
	end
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
