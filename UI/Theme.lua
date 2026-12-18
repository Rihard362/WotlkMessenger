local ADDON, ns = ...

-- Theme registry. A theme is a plain table of tokens:
--   style  "blizzard" | "flat"  (how widgets/chrome are drawn)
--   c      colours,  bd  backdrops,  size  font sizes,  anim  timings,  icons  texture paths
-- ns.Theme.Register("id", {...}) merges the given tokens over the default theme,
-- so a new theme only has to list what differs.
local Theme = { themes = {}, binds = {} }
ns.Theme = Theme

local WHITE = "Interface\\Buttons\\WHITE8X8"
local MEDIA = "Interface\\AddOns\\WotlkMessenger\\Media\\"
Theme.WHITE = WHITE
Theme.MEDIA = MEDIA

local function copyInto(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then
				dst[k] = {}
			end
			copyInto(dst[k], v)
		else
			dst[k] = v
		end
	end
	return dst
end

function Theme.Register(id, def)
	local merged = {}
	local base = Theme.themes.default
	if base and id ~= "default" then
		copyInto(merged, base)
	end
	copyInto(merged, def)
	merged.id = id
	Theme.themes[id] = merged
end

function Theme.Get()
	return Theme.current or Theme.themes.default
end

function Theme.Set(id)
	local t = Theme.themes[id] or Theme.themes.default
	Theme.current = t
	-- a saved theme that is unavailable right now (e.g. DragonUI disabled) is kept for later
	if ns.db and (Theme.themes[id] or not ns.db.theme) then
		ns.db.theme = t.id
	end
	for i = 1, #Theme.binds do
		local ok, err = pcall(Theme.binds[i], t)
		if not ok then
			ns.ReportError(err)
		end
	end
	ns.Fire("THEME_CHANGED", t)
end

-- fn(theme) is called now and on every theme change
function Theme.Bind(fn)
	Theme.binds[#Theme.binds + 1] = fn
	fn(Theme.Get())
end

function Theme.List()
	local out = {}
	for id, t in pairs(Theme.themes) do
		out[#out + 1] = { id = id, name = t.name or id }
	end
	table.sort(out, function(a, b)
		return a.id < b.id
	end)
	return out
end

---------------------------------------------------------------- helpers
function Theme.Fill(tex, c, alphaMul)
	tex:SetTexture(WHITE)
	tex:SetVertexColor(c[1], c[2], c[3], (c[4] or 1) * (alphaMul or 1))
end

function Theme.Backdrop(frame, bd, color, border)
	frame:SetBackdrop({
		bgFile = bd.bgFile,
		edgeFile = bd.edgeFile,
		tile = bd.tile,
		tileSize = bd.tileSize,
		edgeSize = bd.edgeSize,
		insets = { left = bd.insets[1], right = bd.insets[2], top = bd.insets[3], bottom = bd.insets[4] },
	})
	local c = color or { 1, 1, 1, 1 }
	frame:SetBackdropColor(c[1], c[2], c[3], c[4] or 1)
	local b = border or { 1, 1, 1, 1 }
	frame:SetBackdropBorderColor(b[1], b[2], b[3], b[4] or 1)
end

-- kind: "text" | "small" | "name" | "title"; the "text" size follows the user's font size setting
function Theme.FontSize(kind)
	local t = Theme.Get()
	if kind == "text" and ns.db and ns.db.fontSize then
		return ns.db.fontSize
	end
	if kind == "small" and ns.db and ns.db.fontSize then
		return math.max(9, ns.db.fontSize - 2)
	end
	return t.size[kind or "text"]
end

-- FontStrings created without a template have no font; SetText would raise "Font not set"
function Theme.Text(parent, layer)
	local fs = parent:CreateFontString(nil, layer)
	fs:SetFont(Theme.Get().font, 13, "")
	return fs
end

function Theme.Font(fs, kind, flags)
	fs:SetFont(Theme.Get().font, Theme.FontSize(kind), flags or "")
end

function Theme.Mix(a, b, f)
	return { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f, (a[4] or 1) + ((b[4] or 1) - (a[4] or 1)) * f }
end

---------------------------------------------------------------- default theme: stock Blizzard look
local TOOLTIP_BG = "Interface\\Tooltips\\UI-Tooltip-Background"
local TOOLTIP_EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"

Theme.Register("default", {
	name = "Blizzard",
	style = "blizzard",
	font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
	size = { text = 13, small = 11, name = 13, title = 14 },
	layout = { padX = 16, top = 36, bottom = 18, topbar = 0, rowH = 48 },

	bd = {
		window = {
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
			tile = true, tileSize = 32, edgeSize = 32, insets = { 11, 12, 12, 11 },
		},
		panel = { bgFile = TOOLTIP_BG, edgeFile = TOOLTIP_EDGE, tile = true, tileSize = 16, edgeSize = 14, insets = { 3, 3, 3, 3 } },
		bubble = { bgFile = TOOLTIP_BG, edgeFile = TOOLTIP_EDGE, tile = true, tileSize = 16, edgeSize = 12, insets = { 3, 3, 3, 3 } },
		field = { bgFile = TOOLTIP_BG, edgeFile = TOOLTIP_EDGE, tile = true, tileSize = 16, edgeSize = 12, insets = { 3, 3, 3, 3 } },
		badge = { bgFile = TOOLTIP_BG, edgeFile = TOOLTIP_EDGE, tile = true, tileSize = 16, edgeSize = 10, insets = { 2, 2, 2, 2 } },
		button = { bgFile = TOOLTIP_BG, edgeFile = TOOLTIP_EDGE, tile = true, tileSize = 16, edgeSize = 12, insets = { 3, 3, 3, 3 } },
	},

	c = {
		windowBg = { 1, 1, 1, 1 }, windowBorder = { 1, 1, 1, 1 },
		panelBg = { 0.03, 0.03, 0.05, 0.85 }, panelBorder = { 0.6, 0.6, 0.65, 1 },
		fieldBg = { 0, 0, 0, 0.7 }, fieldBorder = { 0.6, 0.6, 0.65, 1 },
		text = { 0.96, 0.96, 0.96, 1 }, textSoft = { 0.82, 0.82, 0.86, 1 }, title = { 1, 0.82, 0, 1 },
		muted = { 0.6, 0.6, 0.65, 1 }, timestamp = { 0.62, 0.62, 0.68, 1 }, system = { 0.75, 0.7, 0.45, 1 },
		accent = { 0.37, 0.78, 1, 1 }, accentText = { 1, 1, 1, 1 },
		bubbleIn = { 0.20, 0.20, 0.26, 0.95 }, bubbleInBorder = { 0.55, 0.55, 0.65, 1 },
		bubbleOut = { 0.10, 0.30, 0.50, 0.95 }, bubbleOutBorder = { 0.45, 0.65, 0.9, 1 },
		bubbleText = { 0.96, 0.96, 0.96, 1 },
		rowHover = { 1, 1, 1, 0.09 }, rowSelected = { 0.25, 0.5, 0.9, 0.30 }, separator = { 1, 1, 1, 0.12 },
		badge = { 0.85, 0.12, 0.12, 1 }, badgeBorder = { 1, 0.7, 0.7, 1 }, badgeText = { 1, 1, 1, 1 },
		toggleOn = { 0.2, 0.8, 0.3, 1 }, toggleOff = { 0.4, 0.4, 0.45, 1 }, knob = { 1, 1, 1, 1 },
		scrollTrack = { 1, 1, 1, 0.06 }, scrollThumb = { 1, 0.82, 0, 0.45 }, scrollThumbHover = { 1, 0.82, 0, 0.8 },
		btnBg = { 0.1, 0.1, 0.12, 0.9 }, btnBorder = { 0.6, 0.6, 0.65, 1 }, btnHover = { 1, 1, 1, 0.12 },
		btnText = { 1, 0.82, 0, 1 }, btnTextDisabled = { 0.5, 0.5, 0.5, 1 },
		danger = { 0.7, 0.15, 0.15, 1 },
		online = { 0.3, 0.82, 0.4, 1 },
		navActive = { 0.25, 0.5, 0.9, 0.30 }, navText = { 0.85, 0.85, 0.88, 1 }, navTextActive = { 1, 0.82, 0, 1 },
		icon = { 1, 1, 1, 1 },
	},
	bubble = { padX = 9, padY = 6 },
	anim = { window = 0.20, bubble = 0.22, hover = 0.12, badge = 0.30, slide = 14, toggle = 0.14 },
})

---------------------------------------------------------------- modern theme (palette and icons of the original Whisper Messenger)
local FLAT_EDGE = { bgFile = WHITE, edgeFile = WHITE, tile = false, tileSize = 0, edgeSize = 1, insets = { 1, 1, 1, 1 } }
-- the tooltip border tinted to the fill colour gives softly rounded bubbles
local ROUND = { bgFile = WHITE, edgeFile = TOOLTIP_EDGE, tile = false, tileSize = 0, edgeSize = 10, insets = { 3, 3, 3, 3 } }

Theme.Register("modern", {
	name = "Modern",
	style = "flat",
	layout = { padX = 10, top = 42, bottom = 10, topbar = 34, rowH = 52 },
	bd = {
		window = FLAT_EDGE,
		panel = FLAT_EDGE,
		bubble = ROUND,
		field = FLAT_EDGE,
		badge = ROUND,
		button = FLAT_EDGE,
	},
	c = {
		windowBg = { 0.07, 0.07, 0.10, 0.97 }, windowBorder = { 1, 1, 1, 0.10 },
		panelBg = { 0.10, 0.10, 0.14, 0.60 }, panelBorder = { 1, 1, 1, 0.08 },
		fieldBg = { 0.17, 0.19, 0.26, 1 }, fieldBorder = { 1, 1, 1, 0.08 },
		text = { 0.92, 0.92, 0.95, 1 }, textSoft = { 0.84, 0.86, 0.92, 1 }, title = { 0.98, 0.99, 1, 1 },
		muted = { 1, 1, 1, 0.55 }, timestamp = { 1, 1, 1, 0.40 }, system = { 0.65, 0.58, 0.40, 1 },
		accent = { 0.12, 0.72, 0.96, 1 }, accentText = { 0.07, 0.07, 0.10, 1 },
		bubbleIn = { 0.20, 0.24, 0.34, 0.95 }, bubbleInBorder = { 0.20, 0.24, 0.34, 0.95 },
		bubbleOut = { 0.05, 0.30, 0.40, 0.90 }, bubbleOutBorder = { 0.05, 0.30, 0.40, 0.90 },
		bubbleText = { 0.92, 0.92, 0.95, 1 },
		rowHover = { 1, 1, 1, 0.05 }, rowSelected = { 0.12, 0.72, 0.96, 0.16 }, separator = { 1, 1, 1, 0.08 },
		badge = { 0.12, 0.72, 0.96, 1 }, badgeBorder = { 0.12, 0.72, 0.96, 1 }, badgeText = { 0.07, 0.07, 0.10, 1 },
		toggleOn = { 0.12, 0.72, 0.96, 1 }, toggleOff = { 0.32, 0.33, 0.40, 0.95 }, knob = { 0.98, 0.99, 1, 1 },
		scrollTrack = { 1, 1, 1, 0.05 }, scrollThumb = { 1, 1, 1, 0.14 }, scrollThumbHover = { 1, 1, 1, 0.32 },
		btnBg = { 0.12, 0.13, 0.18, 0.90 }, btnBorder = { 1, 1, 1, 0.10 }, btnHover = { 1, 1, 1, 0.08 },
		btnText = { 0.84, 0.86, 0.92, 1 }, btnTextDisabled = { 1, 1, 1, 0.3 },
		danger = { 0.45, 0.12, 0.12, 0.80 },
		online = { 0.30, 0.82, 0.40, 1 },
		navActive = { 0.12, 0.72, 0.96, 0.16 }, navText = { 0.84, 0.86, 0.92, 1 }, navTextActive = { 0.98, 0.99, 1, 1 },
		icon = { 0.84, 0.86, 0.92, 1 },
	},
	bubble = { padX = 10, padY = 7 },
})

-- Texture-piece frame (theme.chrome): 4 corners, 4 edges stretched between them, flat background.
-- Piece = { file, w, h, left, right, top, bottom [, offX, offY] }; textures are referenced, never copied.
-- scale shrinks the whole frame art (used for small dialogs). ch == nil hides the skin.
function Theme.ApplySkin(f, ch, scale)
	scale = scale or 1
	local sk = f.__skin
	if not sk then
		sk = {}
		f.__skin = sk
		sk.bg = f:CreateTexture(nil, "BACKGROUND")
		for _, k in ipairs({ "TopLeft", "TopRight", "BottomLeft", "BottomRight", "Top", "Bottom", "Left", "Right" }) do
			sk[k] = f:CreateTexture(nil, "BORDER")
		end
	end
	if not ch then
		for _, tex in pairs(sk) do
			tex:Hide()
		end
		return
	end
	local function put(tex, p)
		tex:SetTexture(p[1])
		tex:SetTexCoord(p[4], p[5], p[6], p[7])
		tex:Show()
	end
	local c, e = ch.corners, ch.edges
	local function corner(k, point)
		local p = c[k]
		put(sk[k], p)
		sk[k]:SetSize(p[2] * scale, p[3] * scale)
		sk[k]:ClearAllPoints()
		sk[k]:SetPoint(point, f, point, (p[8] or 0) * scale, (p[9] or 0) * scale)
	end
	corner("TopLeft", "TOPLEFT")
	corner("TopRight", "TOPRIGHT")
	corner("BottomLeft", "BOTTOMLEFT")
	corner("BottomRight", "BOTTOMRIGHT")
	put(sk.Top, e.Top)
	sk.Top:SetHeight(e.Top[3] * scale)
	sk.Top:ClearAllPoints()
	sk.Top:SetPoint("TOPLEFT", sk.TopLeft, "TOPRIGHT", 0, 0)
	sk.Top:SetPoint("TOPRIGHT", sk.TopRight, "TOPLEFT", 0, 0)
	put(sk.Bottom, e.Bottom)
	sk.Bottom:SetHeight(e.Bottom[3] * scale)
	sk.Bottom:ClearAllPoints()
	sk.Bottom:SetPoint("BOTTOMLEFT", sk.BottomLeft, "BOTTOMRIGHT", 0, 0)
	sk.Bottom:SetPoint("BOTTOMRIGHT", sk.BottomRight, "BOTTOMLEFT", 0, 0)
	put(sk.Left, e.Left)
	sk.Left:SetWidth(e.Left[2] * scale)
	sk.Left:ClearAllPoints()
	sk.Left:SetPoint("TOPLEFT", sk.TopLeft, "BOTTOMLEFT", 0, 0)
	sk.Left:SetPoint("BOTTOMLEFT", sk.BottomLeft, "TOPLEFT", 0, 0)
	put(sk.Right, e.Right)
	sk.Right:SetWidth(e.Right[2] * scale)
	sk.Right:ClearAllPoints()
	sk.Right:SetPoint("TOPRIGHT", sk.TopRight, "BOTTOMRIGHT", 0, 0)
	sk.Right:SetPoint("BOTTOMRIGHT", sk.BottomRight, "TOPRIGHT", 0, 0)
	local bg = ch.bg
	sk.bg:SetTexture(Theme.WHITE)
	sk.bg:SetVertexColor(bg.color[1], bg.color[2], bg.color[3], bg.color[4] or 1)
	sk.bg:ClearAllPoints()
	sk.bg:SetPoint("TOPLEFT", f, "TOPLEFT", bg.l * scale, bg.t * scale)
	sk.bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", bg.r * scale, bg.b * scale)
	sk.bg:Show()
end

ns.On("DB_READY", function()
	Theme.Set(ns.db.theme)
end)
