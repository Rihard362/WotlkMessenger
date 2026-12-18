local ADDON, ns = ...

-- Optional themes that borrow the window frame art of the DragonUI addon
-- (https://github.com/NeticSoul/DragonUI). They are registered only when DragonUI is loaded;
-- its textures are referenced by their installed path and are never bundled with this addon.
local Theme = ns.Theme

local function loaded()
	if IsAddOnLoaded and IsAddOnLoaded("DragonUI") then
		return true
	end
	return false
end

ns.HasDragonUI = loaded()
if not ns.HasDragonUI then
	return
end

local DIR = "Interface\\AddOns\\DragonUI\\Textures\\"

---------------------------------------------------------------- shared widget art
-- three-slice red button: { cap = {l,r,t,b}, mid = {l,r,t,b} } per state, texture coords in sheet pixels
local function buttonSpec(file, size, st, hl)
	local function n(a)
		return { a[1] / size, a[2] / size, a[3] / size, a[4] / size }
	end
	local spec = { file = file, capW = 114, artH = 128, hl = n(hl) }
	for k, v in pairs(st) do
		spec[k] = { cap = n(v[1]), mid = n(v[2]) }
	end
	return spec
end

-- the minimal check box of DragonUI (30x29 cells on a 64x64 sheet)
local CHECKBOX = {
	file = DIR .. "UI\\checkbox-minimal",
	box = { 1 / 64, 31 / 64, 1 / 64, 30 / 64 },
	check = { 1 / 64, 31 / 64, 32 / 64, 61 / 64 },
}

---------------------------------------------------------------- WoW Forever
local FOREVER = DIR .. "ForeverUI\\chrome-frame"
local function F(w, h, l, r, t, b, x, y)
	return { FOREVER, w, h, l / 1024, r / 1024, t / 512, b / 512, x, y }
end

Theme.Register("dragonui_forever", {
	name = "DragonUI Forever",
	style = "blizzard",
	layout = { padX = 13, top = 34, bottom = 16, topbar = 0, rowH = 48 },
	chrome = {
		titleY = -3, btnSize = 20, closeX = -5, closeY = -3, backX = 8,
		corners = {
			TopLeft = F(95, 95, 466, 656, 268, 458, -8, 16),
			TopRight = F(95, 95, 664, 854, 268, 458, 2, 16),
			BottomLeft = F(95, 100, 664, 854, 4, 204, -8, -8),
			BottomRight = F(95, 100, 4, 194, 268, 468, 2, -8),
		},
		edges = {
			Top = F(128, 95, 202, 458, 268, 458),
			Bottom = F(128, 100, 400, 656, 4, 204),
			Left = F(95, 128, 4, 194, 4, 260),
			Right = F(95, 128, 202, 392, 4, 260),
		},
		bg = { color = { 0.1216, 0.1176, 0.1294, 0.95 }, l = 7, t = -18, r = -3, b = 3 },
		button = buttonSpec(DIR .. "ForeverUI\\chrome-buttons", 512, {
			normal = { { 76, 133, 220, 284 }, { 274, 306, 220, 284 } },
			pressed = { { 208, 265, 220, 284 }, { 354, 386, 220, 284 } },
			disabled = { { 142, 199, 220, 284 }, { 314, 346, 220, 284 } },
		}, { 4, 224, 4, 68 }),
		checkbox = CHECKBOX,
	},
	c = {
		panelBg = { 0, 0, 0, 0.30 }, panelBorder = { 0.55, 0.42, 0.18, 1 },
		fieldBg = { 0, 0, 0, 0.55 }, fieldBorder = { 0.55, 0.42, 0.18, 1 },
		btnBg = { 0.16, 0.14, 0.12, 0.95 }, btnBorder = { 0.62, 0.48, 0.2, 1 },
		bubbleIn = { 0.20, 0.19, 0.20, 0.96 }, bubbleInBorder = { 0.5, 0.4, 0.2, 1 },
		bubbleOut = { 0.36, 0.14, 0.10, 0.96 }, bubbleOutBorder = { 0.75, 0.55, 0.2, 1 },
		rowSelected = { 1, 0.82, 0, 0.16 }, navActive = { 1, 0.82, 0, 0.16 },
		accent = { 1, 0.82, 0, 1 }, accentText = { 0.1, 0.08, 0.02, 1 },
		toggleOn = { 0.85, 0.65, 0.1, 1 },
	},
})

---------------------------------------------------------------- Retail
local METAL = DIR .. "UI\\uiframemetal2x"
local METAL_H = DIR .. "UI\\uiframemetalhorizontal2x"
local METAL_V = DIR .. "UI\\uiframemetalvertical2x"

Theme.Register("dragonui_retail", {
	name = "DragonUI Retail",
	style = "blizzard",
	layout = { padX = 12, top = 30, bottom = 12, topbar = 0, rowH = 48 },
	chrome = {
		titleY = -5, btnSize = 20, closeX = -3, closeY = -1, backX = 8,
		corners = {
			TopLeft = { METAL, 75, 75, 0.00195312, 0.294922, 0.00195312, 0.294922, -13, 16 },
			TopRight = { METAL, 75, 75, 0.298828, 0.591797, 0.00195312, 0.294922, 4, 16 },
			BottomLeft = { METAL, 32, 32, 0.298828, 0.423828, 0.298828, 0.423828, -13, -3 },
			BottomRight = { METAL, 32, 32, 0.427734, 0.552734, 0.298828, 0.423828, 4, -3 },
		},
		edges = {
			Top = { METAL_H, 32, 75, 0, 1, 0.00390625, 0.589844 },
			Bottom = { METAL_H, 16, 32, 0, 0.5, 0.597656, 0.847656 },
			Left = { METAL_V, 75, 16, 0.00195312, 0.294922, 0, 1 },
			Right = { METAL_V, 75, 16, 0.298828, 0.591797, 0, 1 },
		},
		bg = { color = { 0.09, 0.09, 0.10, 0.96 }, l = 2, t = -21, r = -2, b = 3 },
		button = buttonSpec(DIR .. "UI\\redbutton3slice", 256, {
			normal = { { 4, 61, 76, 140 }, { 4, 36, 148, 212 } },
			pressed = { { 136, 193, 76, 140 }, { 84, 116, 148, 212 } },
			disabled = { { 70, 127, 76, 140 }, { 44, 76, 148, 212 } },
		}, { 4, 225, 4, 68 }),
		checkbox = CHECKBOX,
	},
	c = {
		panelBg = { 0, 0, 0, 0.28 }, panelBorder = { 0.42, 0.42, 0.46, 1 },
		fieldBg = { 0, 0, 0, 0.55 }, fieldBorder = { 0.42, 0.42, 0.46, 1 },
		btnBg = { 0.30, 0.08, 0.08, 0.95 }, btnBorder = { 0.55, 0.45, 0.35, 1 },
		btnText = { 1, 0.82, 0, 1 },
		bubbleIn = { 0.19, 0.19, 0.21, 0.96 }, bubbleInBorder = { 0.42, 0.42, 0.46, 1 },
		bubbleOut = { 0.30, 0.10, 0.10, 0.96 }, bubbleOutBorder = { 0.6, 0.35, 0.3, 1 },
		rowSelected = { 1, 0.82, 0, 0.14 }, navActive = { 1, 0.82, 0, 0.14 },
		accent = { 1, 0.82, 0, 1 }, accentText = { 0.1, 0.08, 0.02, 1 },
		toggleOn = { 0.8, 0.2, 0.15, 1 },
	},
})
