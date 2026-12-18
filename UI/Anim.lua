local ADDON, ns = ...

-- Tiny tween driver. One OnUpdate frame, hidden while nothing is animating.
local Anim = {}
ns.Anim = Anim

local list = {}
local driver = CreateFrame("Frame")
driver:Hide()

local function outCubic(p)
	local q = 1 - p
	return 1 - q * q * q
end
Anim.outCubic = outCubic

local function inOut(p)
	return p * p * (3 - 2 * p)
end
Anim.inOut = inOut

local function call(fn, ...)
	if fn then
		local ok, err = pcall(fn, ...)
		if not ok then
			ns.ReportError(err)
			return false
		end
	end
	return true
end

driver:SetScript("OnUpdate", function(self, elapsed)
	for i = #list, 1, -1 do
		local a = list[i]
		if a.dead then
			table.remove(list, i)
		else
			a.t = a.t + elapsed
			if a.loop then
				if not call(a.fn, (a.t % a.dur) / a.dur) then
					a.dead = true
				end
			else
				local p = a.t >= a.dur and 1 or a.t / a.dur
				local ok = call(a.fn, a.ease(p))
				if p >= 1 or not ok then
					a.dead = true
					if ok then
						call(a.done)
					end
				end
			end
			if a.dead then
				table.remove(list, i)
			end
		end
	end
	if #list == 0 then
		self:Hide()
	end
end)

local function find(owner, id)
	for i = 1, #list do
		local a = list[i]
		if a.owner == owner and a.id == id and not a.dead then
			return a, i
		end
	end
end

function Anim.Cancel(owner, id)
	local a = find(owner, id)
	if a then
		a.dead = true
	end
end

function Anim.Enabled()
	return not ns.db or ns.db.animations ~= false
end

-- fn(progress 0..1 eased). Finishes immediately when animations are disabled.
function Anim.Run(owner, id, duration, fn, done, ease)
	Anim.Cancel(owner, id)
	if not Anim.Enabled() or not duration or duration <= 0 then
		call(fn, 1)
		call(done)
		return
	end
	list[#list + 1] = { owner = owner, id = id, dur = duration, t = 0, fn = fn, done = done, ease = ease or outCubic }
	driver:Show()
end

-- fn(phase 0..1) forever until cancelled
function Anim.Loop(owner, id, period, fn)
	Anim.Cancel(owner, id)
	if not Anim.Enabled() then
		return
	end
	list[#list + 1] = { owner = owner, id = id, dur = period, t = 0, fn = fn, loop = true }
	driver:Show()
end

function Anim.Fade(frame, toAlpha, duration, done)
	local from = frame:GetAlpha() or 1
	Anim.Run(frame, "fade", duration, function(p)
		frame:SetAlpha(from + (toAlpha - from) * p)
	end, done)
end

function Anim.FadeIn(frame, duration)
	frame:SetAlpha(0)
	frame:Show()
	Anim.Fade(frame, 1, duration)
end

function Anim.FadeOut(frame, duration, hideAtEnd)
	Anim.Fade(frame, 0, duration, function()
		if hideAtEnd then
			frame:Hide()
		end
	end)
end

-- Hover highlights: the colour lives in tex.hc, progress 0..1 scales its alpha.
-- SetAlpha is deliberately not used on these textures (it interacts with the
-- vertex-colour alpha and left highlights stuck visible).
local function paintHover(tex)
	local c = tex.hc or { 1, 1, 1, 1 }
	tex:SetVertexColor(c[1], c[2], c[3], (c[4] or 1) * (tex.hp or 0))
end

function Anim.SetHoverColor(tex, c)
	tex.hc = c
	paintHover(tex)
end

function Anim.Hover(tex, on, duration)
	local from, to = tex.hp or 0, on and 1 or 0
	Anim.Run(tex, "hov", duration, function(p)
		tex.hp = from + (to - from) * p
		paintHover(tex)
	end, function()
		tex.hp = to
		paintHover(tex)
	end)
end
