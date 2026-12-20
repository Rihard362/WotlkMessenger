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

-- message as plain text: no colour codes, links become their [Name], textures are dropped
function Util.PlainText(s)
	s = (s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	s = s:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "")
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


---------------------------------------------------------------- URL detection
-- Wraps web addresses in a custom |Hurl:...|h link (existing |H links are left alone).
local TLDS = {}
for t in ("com ru net org io gg tv su ua by kz info xyz club online site pro app dev ly gl cc us uk de fr pl me edu gov"):gmatch("%a+") do
	TLDS[t] = true
end

local function isUrl(core)
	if core:match("^[Hh][Tt][Tt][Pp][Ss]?://[%w]") or core:match("^[Ww][Ww][Ww]%.[%w%-]+%.%a%a") then
		return true
	end
	local host = core:match("^([%w%-%.]+)")
	if not host or host:find("%.%.") or not host:find(".", 1, true) or host:find("^[%.%-]") then
		return false
	end
	local rest = core:sub(#host + 1)
	local tld = host:match("%.(%a+)$")
	return tld ~= nil and TLDS[tld:lower()] == true and (rest == "" or rest:match("^[/:?#]") ~= nil)
end

local function linkifyPiece(piece)
	return (piece:gsub("%S+", function(tok)
		if tok:find("|", 1, true) then
			return nil
		end
		local lead, core, trail = tok:match("^([%(%[<\"']*)(.-)([%)%]>\"'%.,;:!%?]*)$")
		if not core or #core < 4 or not isUrl(core) then
			return nil
		end
		local shown = core
		if #shown > 48 then
			shown = shown:sub(1, 45) .. "..."
		end
		return lead .. "|cff5aa9ff|Hurl:" .. core .. "|h" .. shown .. "|h|r" .. trail
	end))
end

-- raid target markers: {star} {skull} {rt1}..{rt8} (and the names of the client language) become icons.
-- The text itself stays as typed, the replacement happens only when it is drawn.
local ICON_FALLBACK = { star = 1, circle = 2, diamond = 3, triangle = 4, moon = 5, square = 6, cross = 7, x = 7, skull = 8 }

function Util.ReplaceIcons(text)
	if not text or not text:find("{", 1, true) then
		return text
	end
	return (text:gsub("%b{}", function(tag)
		local term = tag:sub(2, -2):lower()
		local idx = tonumber(term:match("^rt([1-8])$"))
		if not idx then
			local list = type(ICON_TAG_LIST) == "table" and ICON_TAG_LIST or nil
			idx = (list and tonumber(list[term])) or ICON_FALLBACK[term]
		end
		if idx and idx >= 1 and idx <= 8 then
			return "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. idx .. ":0|t"
		end
		return tag
	end))
end

local function linkifyUrls(text)
	if not text or not text:find("[%./]") then
		return text
	end
	local out, pos = {}, 1
	while true do
		local s, e = text:find("|H.-|h.-|h", pos)
		out[#out + 1] = linkifyPiece(text:sub(pos, (s or (#text + 1)) - 1))
		if not s then
			break
		end
		out[#out + 1] = text:sub(s, e)
		pos = e + 1
	end
	return table.concat(out)
end

function Util.Linkify(text)
	-- copying is switched off (ns.FEATURE_COPY), so addresses are not turned into clickable links either
	return Util.ReplaceIcons(ns.FEATURE_COPY and linkifyUrls(text) or text)
end
