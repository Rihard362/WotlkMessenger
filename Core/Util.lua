local ADDON, ns = ...

local Util = {}
ns.Util = Util

---------------------------------------------------------------- UTF-8 aware case mapping (Latin + Cyrillic)
function Util.Lower(s)
	s = s:lower()
	s = s:gsub("\208([\144-\159])", function(c)
		return "\208" .. string.char(c:byte() + 32)
	end)
	s = s:gsub("\208([\160-\175])", function(c)
		return "\209" .. string.char(c:byte() - 32)
	end)
	s = s:gsub("\208\129", "\209\145")
	return s
end

function Util.Capitalize(s)
	local b = s:byte(1)
	if not b then
		return s
	end
	if b < 128 then
		return s:sub(1, 1):upper() .. s:sub(2)
	end
	local b2 = s:byte(2)
	if b == 208 and b2 and b2 >= 176 and b2 <= 191 then
		return "\208" .. string.char(b2 - 32) .. s:sub(3)
	elseif b == 209 and b2 and b2 >= 128 and b2 <= 143 then
		return "\208" .. string.char(b2 + 32) .. s:sub(3)
	elseif b == 209 and b2 == 145 then
		return "\208\129" .. s:sub(3)
	end
	return s
end

function Util.Trim(s)
	return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

---------------------------------------------------------------- time
function Util.DayKey(t)
	return date("%Y%m%d", t)
end

function Util.Clock(t)
	if ns.db and ns.db.time24 == false then
		local h = tonumber(date("%H", t)) or 0
		local suffix = h >= 12 and "PM" or "AM"
		h = h % 12
		if h == 0 then
			h = 12
		end
		return string.format("%d:%s %s", h, date("%M", t), suffix)
	end
	return date("%H:%M", t)
end

function Util.ListTime(t, L)
	if not t or t == 0 then
		return ""
	end
	local now = time()
	if Util.DayKey(t) == Util.DayKey(now) then
		return Util.Clock(t)
	elseif Util.DayKey(t) == Util.DayKey(now - 86400) then
		return L.yesterday
	end
	return date("%d.%m", t)
end

function Util.DayLabel(t, L)
	local now = time()
	if Util.DayKey(t) == Util.DayKey(now) then
		return L.today
	elseif Util.DayKey(t) == Util.DayKey(now - 86400) then
		return L.yesterday
	end
	return date("%d.%m.%Y", t)
end

---------------------------------------------------------------- colours
function Util.ClassColor(classFile)
	local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
	if c then
		return c.r, c.g, c.b
	end
	return 1, 0.82, 0 -- gold, like stock names
end

function Util.Hex(r, g, b)
	return string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

---------------------------------------------------------------- message splitting (255 byte limit)
local function insideLink(s, cut)
	-- returns start index of an unfinished hyperlink that crosses `cut`, or nil
	local head = s:sub(1, cut)
	local pos, openStart = 1, nil
	while true do
		local a = head:find("|c", pos, true)
		if not a then
			break
		end
		local closeAt = head:find("|r", a + 2, true)
		if not closeAt then
			openStart = a
			break
		end
		pos = closeAt + 2
	end
	return openStart
end

function Util.SplitMessage(msg, limit)
	limit = limit or 255
	local out = {}
	msg = Util.Trim(msg)
	while #msg > limit do
		local cut = limit
		local sp
		for i = limit + 1, math.floor(limit / 2), -1 do
			if msg:byte(i) == 32 then
				sp = i - 1
				break
			end
		end
		if sp then
			cut = sp
		end
		local linkStart = insideLink(msg, cut)
		if linkStart and linkStart > 1 then
			cut = linkStart - 1
		end
		-- do not cut inside a UTF-8 sequence
		while cut > 1 do
			local nb = msg:byte(cut + 1)
			if nb and nb >= 128 and nb < 192 then
				cut = cut - 1
			else
				break
			end
		end
		out[#out + 1] = Util.Trim(msg:sub(1, cut))
		msg = Util.Trim(msg:sub(cut + 1))
	end
	if msg ~= "" then
		out[#out + 1] = msg
	end
	return out
end

-- Single-line preview for the contact list (strip links/colours/newlines).
function Util.Preview(text)
	text = tostring(text or "")
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	text = text:gsub("|H.-|h(.-)|h", "%1")
	text = text:gsub("|T.-|t", ""):gsub("[\r\n]+", " ")
	return text
end
