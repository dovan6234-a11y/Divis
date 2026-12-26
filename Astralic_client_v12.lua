-- Astralic client | settings GUI (Astralic Premium v8 style)
-- RightShift: show/hide, End: reset size and position
local KEY = "key_astralic123"
local KEY_LINK = "https://t.me/newscriptFTAP"
-- v8: full-plate constellations (faster), snow, background blur, no nebulae. v7: cosmos background, size range fit..PC, thinner top bar. v6: opaque, slight window corners + round controls, crosshair mark, minimal top bar. v5: square corners, 10% glass, plain black/white buttons. v4: Misc tab, Local Player menu, typed numeric values, angular geometry, thin top bar, scale control, author-only settings
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local env = (typeof(getgenv) == "function" and getgenv()) or _G
if env.astralic_ui then
	pcall(env.astralic_ui.destroy)
end

local WIN_W, WIN_H = 800, 560
local SIDEBAR_W = 172
local ROW_H = 40
local CONFIG_DIR = "AstralicPremium"
local OWNER = "zoxamo"
local VERSION = "1.0"

local THEME = {
	window = Color3.fromRGB(5, 5, 7), -- smoked black glass
	sidebar = Color3.fromRGB(7, 7, 9),
	card = Color3.fromRGB(12, 12, 15),
	field = Color3.fromRGB(19, 19, 23),
	stroke = Color3.fromRGB(48, 48, 56),
	text = Color3.fromRGB(246, 246, 248), -- white
	sub = Color3.fromRGB(134, 134, 144), -- secondary grey
	accent = Color3.fromRGB(250, 250, 252), -- white (controls)
	accent2 = Color3.fromRGB(196, 196, 204), -- light grey (controls)
	accent_dark = Color3.fromRGB(120, 120, 130),
	neon = Color3.fromRGB(232, 234, 246), -- cool white glow, decorative only
	off = Color3.fromRGB(38, 38, 46),
	danger = Color3.fromRGB(235, 87, 87),
	font = Enum.Font.GothamMedium,
	bold = Enum.Font.GothamBold,
	mono = Enum.Font.RobotoMono,
}

-- glass tint: 0 = opaque, 1 = fully clear (raise for more transparency)
local GLASS = 0 -- window body: fully opaque
local PANEL_GLASS = 0.3 -- sidebar / cards: let the cosmos background show through softly

-- button / highlight sequence: pink -> white -> cyan (kept soft on purpose)
local PINK = Color3.fromRGB(190, 190, 196)
local WHITE = Color3.fromRGB(250, 250, 252)
local CYAN = Color3.fromRGB(190, 190, 196)
local TRI = ColorSequence.new({
	ColorSequenceKeypoint.new(0, PINK),
	ColorSequenceKeypoint.new(0.5, WHITE),
	ColorSequenceKeypoint.new(1, CYAN),
})

local LEFT_CLICK = Enum.UserInputType.MouseButton1
local TOUCH = Enum.UserInputType.Touch
local MOUSE_MOVE = Enum.UserInputType.MouseMovement

-- ---------------------------------------------------------------- small helpers
local THEMABLE = { "window", "sidebar", "card", "field", "stroke", "text", "sub" }
local themed = {}
local function new(class, props, parent)
	local obj = Instance.new(class)
	for key, value in pairs(props) do
				obj[key] = value
		if typeof(value) == "Color3" then
			for _, name in ipairs(THEMABLE) do
				if value == THEME[name] then
					table.insert(themed, { obj, key, name })
					break
				end
			end
		end
	end
	obj.Parent = parent
	return obj
end

local function set_theme(name, color)
	local old = THEME[name]
	THEME[name] = color
	for i = #themed, 1, -1 do
		local obj, prop, key = table.unpack(themed[i])
		if obj.Parent == nil then
			table.remove(themed, i)
		elseif key == name and obj[prop] == old then
			obj[prop] = color
		end
	end
end

local function corner(obj, radius)
	radius = radius or 8
	if radius >= 11 then
		-- window, panels, cards: only slightly rounded
		return new("UICorner", { CornerRadius = UDim.new(0, 4) }, obj)
	elseif radius >= 6 then
		-- buttons, switches, knobs, inputs: fully round
		return new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, obj)
	end
	return new("UICorner", { CornerRadius = UDim.new(0, radius) }, obj) -- tiny hairline radii
end

local function border(obj, color, thickness, transparency)
	return new("UIStroke", {
		Color = color,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, obj)
end

local function tween(obj, props, dur)
	if not dur or dur <= 0 then
		for key, value in pairs(props) do
			obj[key] = value
		end
		return
	end
	TweenService:Create(obj, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

-- gradient cyan -> violet stroke; returns the stroke and its gradient (rotate it to animate)
local FLOW = {} -- gradients that shimmer
local function neon_border(obj, thickness, transparency)
	local stroke = border(obj, Color3.new(1, 1, 1), thickness, transparency)
	local grad = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, PINK),
			ColorSequenceKeypoint.new(0.33, WHITE),
			ColorSequenceKeypoint.new(0.66, CYAN),
			ColorSequenceKeypoint.new(1, PINK),
		}),
		}, stroke)
	table.insert(FLOW, grad)
	return stroke, grad
end

-- static pink -> white -> cyan outline
local function tri_stroke(obj, thickness, transparency)
	local stroke = border(obj, Color3.new(1, 1, 1), thickness, transparency)
	table.insert(FLOW, new("UIGradient", { Color = TRI }, stroke))
	return stroke
end

-- soft vertical glass sheen on a translucent surface
local function sheen(obj, top, bottom)
	return new("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(196, 196, 202)),
		Transparency = NumberSequence.new(top or 0, bottom or 0.25),
		Rotation = 90,
	}, obj)
end

-- "A" mark drawn from frames: two leaning legs + crossbar, double neon outline and a soft halo
local function same_move(start, input)
	if start.UserInputType == Enum.UserInputType.Touch then
		return input == start
	end
	return input.UserInputType == Enum.UserInputType.MouseMovement
end
local function same_end(start, input)
	return input == start or (start.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == start.UserInputType)
end
local held_bubble

local function make_logo(parent, size)
	local box = new("Frame", { Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1 }, parent)
	new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = "rbxassetid://5028857084",
		ImageColor3 = THEME.neon,
		ImageTransparency = 0.8,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(24, 24, 276, 276),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size * 1.9, size * 1.9),
		ZIndex = 1,
	}, box)
	local function bar(w, h, cx, cy, rot)
		local function layer(z, fill, stroke_t, stroke_a)
			local f = new("Frame", {
				Size = UDim2.fromOffset(w, h),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(cx, cy),
				Rotation = rot,
				BackgroundColor3 = THEME.text,
				BackgroundTransparency = fill and 0 or 1,
				BorderSizePixel = 0,
				ZIndex = z,
			}, box)
			corner(f, math.min(w, h) / 2)
			if stroke_t then
				border(f, THEME.neon, stroke_t, stroke_a)
			end
		end
		layer(2, false, math.max(4, size * 0.16), 0.84) -- wide soft glow
		layer(3, false, math.max(1.5, size * 0.06), 0.4) -- tight neon edge
		layer(4, true)
	end
	local lw = size * 0.13
	bar(lw, size * 0.84, size * 0.345, size * 0.5, 20)
	bar(lw, size * 0.84, size * 0.655, size * 0.5, -20)
	bar(size * 0.32, size * 0.1, size * 0.5, size * 0.64, 0)
	return box
end

-- crosshair mark: ring + four ticks + centre dot, soft halo behind
-- planet-with-rings logos; loaded from a file when the executor allows it, drawn otherwise
local LOGO_ORDER = { "Black hole", "Saturn", "Planet" }
local LOGO_DATA = { ["Black hole"] = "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", ["Saturn"] = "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", ["Planet"] = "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" }
local logo_name, logo_images, logo_cache = "Black hole", {}, {}
local function base64_decode(data)
	local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local out, acc, bits = {}, 0, 0
	for i = 1, #data do
		local at = string.find(chars, string.sub(data, i, i), 1, true)
		if at then
			acc = acc * 64 + at - 1
			bits += 6
			if bits >= 8 then
				bits -= 8
				table.insert(out, string.char(math.floor(acc / 2 ^ bits)))
				acc %= 2 ^ bits
			end
		end
	end
	return table.concat(out)
end
local function logo_asset(name)
	if logo_cache[name] == nil then
		logo_cache[name] = false
		local load_asset = getcustomasset or getsynasset
		if load_asset and writefile then
			pcall(function()
				local path = "Astralic_logo_" .. string.gsub(name, " ", "_") .. ".png"
				writefile(path, base64_decode(LOGO_DATA[name]))
				logo_cache[name] = load_asset(path)
			end)
		end
	end
	return logo_cache[name]
end
local function make_crosshair(parent, size) -- the brand mark
	local box = new("Frame", { Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1 }, parent)
	local center = Vector2.new(0.5, 0.5)
	if logo_asset(logo_name) then
		local image = new("ImageLabel", { Size = UDim2.fromScale(1.3, 1.3), AnchorPoint = center, Position = UDim2.fromScale(0.5, 0.5),
			BackgroundTransparency = 1, Image = logo_asset(logo_name), ScaleType = Enum.ScaleType.Fit }, box)
		table.insert(logo_images, image)
	else
		local white = Color3.new(1, 1, 1)
		local function part(w, h, turn, filled)
			local f = new("Frame", { Size = UDim2.fromScale(w, h), AnchorPoint = center, Position = UDim2.fromScale(0.5, 0.5),
				Rotation = turn, BackgroundColor3 = white, BackgroundTransparency = filled and 0 or 1, BorderSizePixel = 0 }, box)
			new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
			return f
		end
		part(1.3, 0.05, -50, true)
		part(0.48, 0.48, 0, true)
		new("UIStroke", { Color = white, Thickness = math.max(1.2, size / 18) }, part(1, 0.34, 20, false))
	end
	return box
end
local function set_logo(name)
	if LOGO_DATA[name] and logo_asset(name) then
		logo_name = name
		for _, image in ipairs(logo_images) do
			image.Image = logo_asset(name)
		end
	end
end

local function glass_edge(obj, thickness)
	local stroke = border(obj, Color3.new(1, 1, 1), thickness or 1, 0)
	new("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(108, 108, 120), Color3.fromRGB(26, 26, 32)),
		Transparency = NumberSequence.new(0.15, 0.6),
		Rotation = 90,
	}, stroke)
	return stroke
end

local function text_label(parent, props)
	local base = {
		BackgroundTransparency = 1,
		TextColor3 = THEME.text,
		Font = THEME.font,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for key, value in pairs(props) do
		base[key] = value
	end
	return new("TextLabel", base, parent)
end

local function is_press(input)
	return input.UserInputType == LEFT_CLICK or input.UserInputType == TOUCH
end

local function is_move(input)
	return input.UserInputType == MOUSE_MOVE or input.UserInputType == TOUCH
end

-- ---------------------------------------------------------------- icons drawn from frames
local function make_icon(kind, parent, color)
	local box = new("Frame", { Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1 }, parent)
	local strokes, fills = {}, {}

	local function ring(w, h, x, y, radius, thickness)
		local f = new("Frame", {
			Size = UDim2.fromOffset(w, h),
			Position = UDim2.fromOffset(x, y),
			BackgroundTransparency = 1,
		}, box)
		corner(f, radius)
		table.insert(strokes, border(f, color, thickness or 1.6))
	end

	local function solid(w, h, x, y, radius, rotation)
		local f = new("Frame", {
			Size = UDim2.fromOffset(w, h),
			Position = UDim2.fromOffset(x, y),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Rotation = rotation or 0,
		}, box)
		corner(f, radius)
		table.insert(fills, f)
	end

	if kind == "target" then
		ring(16, 16, 1, 1, 8)
		solid(6, 6, 6, 6, 3)
	elseif kind == "mouse" then
		ring(12, 17, 3, 0.5, 6)
		solid(1.6, 5, 8.2, 3, 1)
	elseif kind == "image" then
		ring(17, 14, 0.5, 2, 3)
		solid(4, 4, 4, 5, 2)
	elseif kind == "layers" then
		ring(11, 11, 1, 6, 3)
		ring(11, 11, 6, 1, 3)
	elseif kind == "gear" then
		ring(10, 10, 4, 4, 5, 2)
		for i = 0, 7 do
			local a = math.rad(i * 45)
			solid(2.2, 3.6, 9 + 7.4 * math.sin(a) - 1.1, 9 - 7.4 * math.cos(a) - 1.8, 1, i * 45)
		end
	elseif kind == "save" then
		ring(14, 14, 2, 2, 3)
		solid(8, 3, 5, 2.5, 1)
		ring(8, 5, 5, 9.5, 1)
	elseif kind == "search" then
		ring(11, 11, 1, 1, 6)
		solid(2, 6, 13, 11, 1, -45)
	elseif kind == "sliders" then
		for i, knob_x in ipairs({ 10, 3.5, 8 }) do
			local y = 2.5 + (i - 1) * 5.4
			solid(15, 1.6, 1.5, y + 1.2, 1)
			solid(4.4, 4.4, knob_x, y, 2.2)
		end
	end

	local api = { frame = box }
	function api.set_color(c)
		for _, s in ipairs(strokes) do
			s.Color = c
		end
		for _, f in ipairs(fills) do
			f.BackgroundColor3 = c
		end
	end
	return api
end

local function make_chevron(parent, color, rotation)
	local box = new("Frame", {
		Size = UDim2.fromOffset(10, 6),
		BackgroundTransparency = 1,
		Rotation = rotation or 0,
	}, parent)
	for _, spec in ipairs({ { x = -0.2, rot = 40 }, { x = 4.2, rot = -40 } }) do
		local bar = new("Frame", {
			Size = UDim2.fromOffset(6, 1.6),
			Position = UDim2.fromOffset(spec.x, 2.4),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Rotation = spec.rot,
		}, box)
		corner(bar, 1)
	end
	return box
end

local function make_dots(parent, color)
	local box = new("Frame", { Size = UDim2.fromOffset(15, 3), BackgroundTransparency = 1 }, parent)
	for i = 0, 2 do
		local d = new("Frame", {
			Size = UDim2.fromOffset(3, 3),
			Position = UDim2.fromOffset(i * 6, 0),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
		}, box)
		corner(d, 2)
	end
	return box
end

-- ---------------------------------------------------------------- window
local function create_window(opts)
	opts = opts or {}
	local window = {
		flags = {},
		binds = {},
		scope = "Global",
		config_name = "default",
		owner = opts.owner or OWNER,
		version = opts.version or VERSION,
		toggle_key = opts.toggle_key or Enum.KeyCode.RightShift,
	}
	local conns = {}
	local anims = {}
	local cleanup_cbs = {}
	local elements = {}
	window.elements = elements
	local rows = {}
	local sections = {}
	local tabs = {}
	local groups = {}
	local tab_order = 0
	local selected_tab
	local popup_frame
	local capture
	local toast_id = 0

	local function track(conn)
		table.insert(conns, conn)
		return conn
	end
	window.track = track

	function window.on_destroy(fn)
		table.insert(cleanup_cbs, fn)
	end

	local gui = new("ScreenGui", {
		Name = "AstralicPremium",
		ResetOnSpawn = false,
		DisplayOrder = 1000,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	do
		local ok_hui, hui = pcall(function()
			return type(gethui) == "function" and gethui() or nil
		end)
		local target = (ok_hui and hui) or CoreGui
		local ok = pcall(function()
			gui.Parent = target
		end)
		if not ok or not gui.Parent then
			gui.Parent = player:WaitForChild("PlayerGui")
		end
	end

	local root = new("Frame", {
		Name = "Window",
		Size = UDim2.fromOffset(WIN_W, WIN_H),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = THEME.window,
		BackgroundTransparency = GLASS,
		BorderSizePixel = 0,
	}, gui)
	corner(root, 16).CornerRadius = UDim.new(0, 10)
	window.root, window.gui = root, gui
	sheen(root, 0, 0)

	-- ------------------------------------------------------------ cosmos background
	-- constellations that melt from one into the next, plus drifting snowflakes (all inside the window)
	local cosmos = new("Frame", {
		Name = "Cosmos",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = THEME.window,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, root)
	corner(cosmos, 12).CornerRadius = UDim.new(0, 10)
	window.cosmos = cosmos
	local function loop_tween(obj, seconds, props)
		local tw = TweenService:Create(
			obj,
			TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			props
		)
		tw:Play()
		table.insert(anims, tw)
	end

	-- faint star dust
	do
		local rng = Random.new(7)
		for _ = 1, 18 do
			local sz = rng:NextInteger(1, 2)
			local dust = new("Frame", {
				Size = UDim2.fromOffset(sz, sz),
				Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber()),
				BackgroundColor3 = Color3.fromRGB(220, 226, 255),
				BackgroundTransparency = 0.65 + rng:NextNumber() * 0.2,
				BorderSizePixel = 0,
			}, cosmos)
			loop_tween(dust, 2 + rng:NextNumber() * 3, { BackgroundTransparency = 0.93 })
		end
	end

	-- constellations: 8 stars that glide from one pattern to the next, lines fade out / in around the move
	local CONSTELLATIONS = {
		{ -- Ursa Major (the Big Dipper)
			n = 7,
			pts = { { 0.02, 0.42 }, { 0.20, 0.30 }, { 0.36, 0.26 }, { 0.52, 0.28 }, { 0.54, 0.56 }, { 0.86, 0.52 }, { 0.88, 0.24 } },
			edges = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 }, { 5, 6 }, { 6, 7 }, { 7, 4 } },
		},
		{ -- Cassiopeia
			n = 5,
			pts = { { 0.05, 0.15 }, { 0.25, 0.50 }, { 0.48, 0.25 }, { 0.72, 0.52 }, { 0.95, 0.18 } },
			edges = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 } },
		},
		{ -- Orion
			n = 7,
			pts = { { 0.24, 0.08 }, { 0.70, 0.10 }, { 0.38, 0.34 }, { 0.50, 0.32 }, { 0.62, 0.30 }, { 0.30, 0.60 }, { 0.76, 0.58 } },
			edges = { { 1, 3 }, { 3, 4 }, { 4, 5 }, { 5, 2 }, { 3, 6 }, { 5, 7 } },
		},
		{ -- Cygnus (the Northern Cross)
			n = 5,
			pts = { { 0.50, 0.04 }, { 0.50, 0.32 }, { 0.50, 0.62 }, { 0.20, 0.30 }, { 0.80, 0.26 } },
			edges = { { 1, 2 }, { 2, 3 }, { 4, 2 }, { 2, 5 } },
		},
		{ -- Scorpius
			n = 8,
			pts = { { 0.10, 0.10 }, { 0.20, 0.22 }, { 0.30, 0.32 }, { 0.42, 0.40 }, { 0.55, 0.50 }, { 0.70, 0.54 }, { 0.84, 0.44 }, { 0.90, 0.28 } },
			edges = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 5 }, { 5, 6 }, { 6, 7 }, { 7, 8 } },
		},
	}
	for _, c in ipairs(CONSTELLATIONS) do
		c.dim = {}
		for i = 1, 8 do
			if i > c.n then
				-- spare stars rest as dim background points
				c.pts[i] = { 0.08 + ((i * 37) % 84) / 100, 0.06 + ((i * 23) % 52) / 100 }
				c.dim[i] = true
			end
		end
	end

	local CW, CH = WIN_W - 60, WIN_H - 80 -- the whole back plate
	local const_box = new("Frame", {
		Name = "Constellation",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(CW, CH),
		BackgroundTransparency = 1,
		Rotation = -1,
	}, cosmos)
	loop_tween(const_box, 22, { Position = UDim2.new(0.5, 10, 0.5, 8), Rotation = 1 }) -- gentle drift
	local star_frames, line_frames, star_pos = {}, {}, {}
	for i = 1, 8 do
		local sf = new("Frame", {
			Size = UDim2.fromOffset(3, 3),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.fromRGB(232, 236, 255),
			BorderSizePixel = 0,
		}, const_box)
		new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, sf)
		star_frames[i] = sf
		star_pos[i] = { 0, 0 }
	end
	for i = 1, 9 do
		line_frames[i] = new("Frame", {
			Size = UDim2.fromOffset(10, 1),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.fromRGB(190, 200, 235),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Visible = false,
		}, const_box)
	end

	local function lerp(a, b, t)
		return a + (b - a) * t
	end
	local cur, nxt, phase, timer, clock = 1, 2, "hold", 0, 0
	local lines_dirty = true
	local HOLD, MORPH = 4, 1.8 -- seconds: rest on a constellation / melt into the next one
	-- snowflakes: small dots plus a few six-armed flakes that drift down with a gentle sway
	local snow = {}
	function window.set_snow(on)
		for _, f in ipairs(snow) do
			f.frame.Visible = on
		end
	end
	do
		local rng = Random.new(21)
		for i = 1, 30 do
			local big = i <= 8
			local size = big and rng:NextInteger(7, 11) or rng:NextInteger(2, 4)
			local alpha = big and 0.35 or (0.4 + rng:NextNumber() * 0.35)
			local flake = new("Frame", {
				Size = UDim2.fromOffset(size, size),
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
			}, cosmos)
			if big then
				for k = 0, 2 do
					new("Frame", {
						Size = UDim2.fromOffset(size, 1),
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
						Rotation = k * 60,
						BackgroundColor3 = Color3.fromRGB(236, 242, 255),
						BackgroundTransparency = alpha,
						BorderSizePixel = 0,
					}, flake)
				end
			else
				flake.BackgroundColor3 = Color3.fromRGB(236, 242, 255)
				flake.BackgroundTransparency = alpha
				new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, flake)
			end
			snow[i] = {
				frame = flake,
				x = rng:NextNumber() * WIN_W,
				y = rng:NextNumber() * WIN_H,
				speed = (big and 10 or 14) + rng:NextNumber() * 16,
				amp = 4 + rng:NextNumber() * 14,
				freq = 0.4 + rng:NextNumber() * 0.8,
				phase = rng:NextNumber() * 6.28,
				spin = big and (rng:NextNumber() * 50 - 25) or 0,
			}
		end
	end
	local function update_snow(dt)
		for _, f in ipairs(snow) do
			f.y += f.speed * dt
			if f.y > WIN_H + 12 then
				f.y = -12
				f.x = math.random() * WIN_W
			end
			f.frame.Position = UDim2.fromOffset(f.x + math.sin(clock * f.freq + f.phase) * f.amp, f.y)
			if f.spin ~= 0 then
				f.frame.Rotation += f.spin * dt
			end
		end
	end
	local function draw(a, b, e, edges, line_alpha, with_lines)
		local pa, pb = CONSTELLATIONS[a], CONSTELLATIONS[b]
		for i = 1, 8 do
			local x = lerp(pa.pts[i][1], pb.pts[i][1], e) * CW
			local y = lerp(pa.pts[i][2], pb.pts[i][2], e) * CH * 1.55 -- patterns are ~0.6 tall: stretch to the plate
			star_pos[i][1], star_pos[i][2] = x, y
			local dim = lerp(pa.dim[i] and 1 or 0, pb.dim[i] and 1 or 0, e)
			local sz = 4 - dim
			local sf = star_frames[i]
			sf.Position = UDim2.fromOffset(x, y)
			sf.Size = UDim2.fromOffset(sz, sz)
			sf.BackgroundTransparency = math.clamp(0.2 + dim * 0.5 + 0.08 * math.sin(clock * 1.7 + i * 1.3), 0, 1)
		end
		if not with_lines then
			return
		end
		for i = 1, #line_frames do
			local edge, lf = edges[i], line_frames[i]
			if edge and line_alpha > 0 then
				local p1, p2 = star_pos[edge[1]], star_pos[edge[2]]
				local dx, dy = p2[1] - p1[1], p2[2] - p1[2]
				lf.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), 1)
				lf.Position = UDim2.fromOffset((p1[1] + p2[1]) / 2, (p1[2] + p2[2]) / 2)
				lf.Rotation = math.deg(math.atan2(dy, dx))
				lf.BackgroundTransparency = 1 - 0.3 * line_alpha
				lf.Visible = true
			else
				lf.Visible = false
			end
		end
	end
	track(RunService.RenderStepped:Connect(function(dt)
		if not root.Visible then
			return
		end
		clock += dt
		timer += dt
		update_snow(dt)
		if phase == "hold" then
			draw(cur, cur, 0, CONSTELLATIONS[cur].edges, 1, lines_dirty)
			lines_dirty = false
			if timer >= HOLD then
				phase, timer, nxt = "morph", 0, cur % #CONSTELLATIONS + 1
			end
		else
			local t = math.min(timer / MORPH, 1)
			local e = t * t * (3 - 2 * t)
			local edges = (t < 0.5 and CONSTELLATIONS[cur] or CONSTELLATIONS[nxt]).edges
			draw(cur, nxt, e, edges, math.abs(t - 0.5) * 2, true)
			if t >= 1 then
				cur, phase, timer, lines_dirty = nxt, "hold", 0, true
			end
		end
	end))

	local ui_scale = new("UIScale", { Scale = 1 }, root)
	local base_scale, pop = 1, 1 -- pop < 1 while the window fades in/out
	local PC_SCALE = 1 -- the size a PC user sees = the largest allowed size
	local scale_lo, scale_hi = 0.6, PC_SCALE
	local scale_abs -- size picked with the round control (nil = default)
	local on_scale_changed = function() end
	local function current_scale()
		return math.clamp(scale_abs or base_scale, 0.3, 2)
	end
	local function apply_scale()
		ui_scale.Scale = current_scale() * pop
		on_scale_changed()
		if window.on_scale then window.on_scale() end
	end
	local function update_scale()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local vp = camera.ViewportSize
		base_scale = math.clamp(math.min(vp.X / (WIN_W + 60), vp.Y / (WIN_H + 100)), 0.45, 1)
		scale_lo, scale_hi = 0.3, 2
		apply_scale()
	end
	update_scale()
	local scale_camera = Workspace.CurrentCamera
	if scale_camera then
		track(scale_camera:GetPropertyChangedSignal("ViewportSize"):Connect(update_scale))
	end

	-- soft neon glow behind the window (sibling of root, kept in sync)
	local halo = new("ImageLabel", {
		Name = "Halo",
		BackgroundTransparency = 1,
		Image = "rbxassetid://5028857084",
		ImageColor3 = THEME.neon,
		ImageTransparency = 0.94,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(24, 24, 276, 276),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(WIN_W + 76, WIN_H + 76),
		Position = root.Position,
		ZIndex = 0,
	}, gui)
	local halo_scale = new("UIScale", { Scale = ui_scale.Scale }, halo)
	local function sync_halo()
		halo.Position = root.Position
		halo_scale.Scale = ui_scale.Scale
		halo.Visible = root.Visible
	end
	track(root:GetPropertyChangedSignal("Position"):Connect(sync_halo))
	track(root:GetPropertyChangedSignal("Visible"):Connect(sync_halo))
	track(ui_scale:GetPropertyChangedSignal("Scale"):Connect(sync_halo))
	sync_halo()
	window.halo = halo

	-- position of a gui object inside the window, in window units
	local function local_pos(obj)
		return (obj.AbsolutePosition - root.AbsolutePosition) / ui_scale.Scale
	end

	-- ------------------------------------------------------------ sidebar
	local sidebar = new("Frame", {
		Name = "Sidebar",
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(0, SIDEBAR_W, 1, -32),
		BackgroundColor3 = THEME.sidebar,
		BackgroundTransparency = PANEL_GLASS,
		BorderSizePixel = 0,
	}, root)
	corner(sidebar, 12)
	sheen(sidebar, 0, 0)
	glass_edge(sidebar, 1)

	local brand = new("Frame", { Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1 }, sidebar)
	local logo = new("Frame", {
		Size = UDim2.fromOffset(38, 38),
		Position = UDim2.fromOffset(10, 11),
		BackgroundColor3 = THEME.field,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
	}, brand)
	corner(logo, 12)
	neon_border(logo, 1, 0.55)
	local logo_mark = make_crosshair(logo, 28)
	logo_mark.AnchorPoint = Vector2.new(0.5, 0.5)
	logo_mark.Position = UDim2.fromScale(0.5, 0.5)
	window.brand_title = text_label(brand, {
		Size = UDim2.fromOffset(104, 18),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(56, 12),
		Text = opts.title or "Astralic",
		Font = THEME.bold,
		TextSize = 15,
	})
	window.brand_sub = text_label(brand, {
		Size = UDim2.fromOffset(104, 14),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(56, 30),
		Text = opts.subtitle or "premium",
		TextSize = 11,
		TextColor3 = THEME.sub,
	})

	local tab_list = new("Frame", {
		Position = UDim2.fromOffset(10, 68),
		Size = UDim2.new(1, -20, 1, -134),
		BackgroundTransparency = 1,
	}, sidebar)
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, tab_list)

	local footer = new("Frame", {
		Position = UDim2.new(0, 10, 1, -58),
		Size = UDim2.new(1, -20, 0, 48),
		BackgroundTransparency = 1,
	}, sidebar)
	local avatar = new("ImageLabel", {
		Size = UDim2.fromOffset(32, 32),
		Position = UDim2.fromOffset(4, 8),
		BackgroundColor3 = THEME.field,
		BorderSizePixel = 0,
		Image = "",
	}, footer)
	corner(avatar, 8)
	border(avatar, THEME.accent, 1.5, 0.45)
	text_label(footer, {
		Size = UDim2.new(1, -70, 0, 16),
		Position = UDim2.fromOffset(44, 9),
		Text = opts.username or player.Name,
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	text_label(footer, {
		Size = UDim2.new(1, -70, 0, 14),
		Position = UDim2.fromOffset(44, 25),
		Text = opts.tag or "Lifetime",
		TextSize = 10,
		TextColor3 = THEME.sub,
	})
	local footer_arrow = make_chevron(footer, THEME.sub, -90)
	footer_arrow.AnchorPoint = Vector2.new(1, 0.5)
	footer_arrow.Position = UDim2.new(1, -6, 0.5, 0)
	task.spawn(function()
		local ok, url = pcall(function()
			return Players:GetUserThumbnailAsync(
				player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100
			)
		end)
		if ok and url and avatar.Parent then
			avatar.Image = url
		end
	end)

	-- ------------------------------------------------------------ top bar and content
	local content_x = SIDEBAR_W + 20
	local topbar = new("Frame", {
		Name = "Topbar",
		Position = UDim2.fromOffset(content_x, 10),
		Size = UDim2.new(1, -(content_x + 10), 0, 48),
		BackgroundTransparency = 1,
	}, root)

	local content = new("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(content_x, 66),
		Size = UDim2.new(1, -(content_x + 10), 1, -88),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
	}, root)

	-- overlay for dropdowns and popovers
	local overlay = new("Frame", {
		Name = "Overlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 100,
	}, root)
	local catcher = new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 1,
	}, overlay)

	local toast = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(230, 30),
		BackgroundColor3 = THEME.field,
		Font = THEME.font,
		TextSize = 12,
		TextColor3 = THEME.text,
		Text = "",
		Visible = false,
		ZIndex = 120,
	}, root)
	corner(toast, 12)
	border(toast, THEME.accent, 1.5, 0.35)

	function window.notify(text)
		toast_id += 1
		local id = toast_id
		toast.Text = text
		toast.Visible = true
		task.delay(1.8, function()
			if toast_id == id and toast.Parent then
				toast.Visible = false
			end
		end)
	end

	local function make_draggable(handle, target)
			local start, origin, held
	track(handle.InputBegan:Connect(function(input)
			if is_press(input) and not held then
			held = input
			start = input.Position
			origin = target.Position
			end
		end))
		track(UserInputService.InputChanged:Connect(function(input)
			if held and same_move(held, input) then
			local delta = input.Position - start
			target.Position = UDim2.new(
					origin.X.Scale, origin.X.Offset + delta.X,
					origin.Y.Scale, origin.Y.Offset + delta.Y
				)
			end
		end))
		track(UserInputService.InputEnded:Connect(function(input)
			if held and same_end(held, input) then
			held, start = nil, nil
		end
		end))
	end
	window.make_draggable = make_draggable
	make_draggable(topbar, root)
	make_draggable(brand, root)

	-- ------------------------------------------------------------ bottom scale control (round knob on a hairline)
	local SCALE_PX = 110 -- pixels of drag across the whole size range
	local scale_driver = Instance.new("NumberValue")
	scale_driver.Value = 1
	local scale_tween
	local scale_bar = new("Frame", {
		Name = "ScaleControl",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.fromOffset(136, 14),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, root)
	local function scale_glyph(text, side)
		return new("TextButton", {
			Size = UDim2.fromOffset(16, 14),
			AnchorPoint = Vector2.new(side, 0),
			Position = UDim2.fromScale(side, 0),
			BackgroundTransparency = 1,
			Text = text,
			TextColor3 = THEME.sub,
			Font = THEME.bold,
			TextSize = 13,
			AutoButtonColor = false,
			ZIndex = 5,
		}, scale_bar)
	end
	local minus_btn = scale_glyph("-", 0)
	local plus_btn = scale_glyph("+", 1)
	local scale_track = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -48, 0, 2),
		BackgroundColor3 = THEME.off,
		BorderSizePixel = 0,
		ZIndex = 5,
	}, scale_bar)
	local scale_knob = new("Frame", {
		Size = UDim2.fromOffset(12, 12),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = THEME.text,
		BorderSizePixel = 0,
		ZIndex = 6,
	}, scale_track)
	corner(scale_knob, 8)
	border(scale_knob, THEME.neon, 3, 0.78)
	local scale_hit = new("TextButton", {
		Size = UDim2.new(1, 12, 0, 22),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 7,
	}, scale_track)

	local function render_scale_knob()
		scale_knob.Position = UDim2.fromScale(
			math.clamp((current_scale() - scale_lo) / math.max(scale_hi - scale_lo, 0.01), 0, 1),
			0.5
		)
	end
	on_scale_changed = render_scale_knob
	track(scale_driver.Changed:Connect(function(v)
		scale_abs = v
		apply_scale()
	end))
	local function set_user_scale(v, animate)
		v = math.clamp(math.floor(v * 100 + 0.5) / 100, scale_lo, scale_hi)
		if scale_tween then
			scale_tween:Cancel()
		end
		if scale_driver.Value ~= current_scale() then
			scale_driver.Value = current_scale()
		end
		if animate then
			scale_tween = TweenService:Create(
				scale_driver,
				TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Value = v }
			)
			scale_tween:Play()
		else
			scale_driver.Value = v
		end
	end
	-- drag is measured in screen pixels (not against the scaled track) so resizing never feeds back into itself
	function window.set_scale(pct)
		if scale_tween then scale_tween:Cancel() end
		scale_driver.Value = current_scale()
		scale_tween = TweenService:Create(scale_driver, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = pct / 100 })
		scale_tween:Play()
	end
	function window.get_scale()
		return math.floor(current_scale() * 100 + 0.5)
	end
	local scale_drag_x, scale_drag_from, scale_held
	track(scale_hit.InputBegan:Connect(function(input)
		if is_press(input) then
			scale_held = input
			scale_drag_x = input.Position.X
			scale_drag_from = current_scale()
		end
	end))
	track(UserInputService.InputChanged:Connect(function(input)
		if scale_drag_x and same_move(scale_held, input) then
			set_user_scale(scale_drag_from + (input.Position.X - scale_drag_x) / SCALE_PX * (scale_hi - scale_lo), false)
		end
	end))
	track(UserInputService.InputEnded:Connect(function(input)
		if scale_drag_x and same_end(scale_held, input) then
			scale_drag_x = nil
		end
	end))
	track(minus_btn.MouseButton1Click:Connect(function()
		set_user_scale(current_scale() - 0.25, true)
	end))
	track(plus_btn.MouseButton1Click:Connect(function()
		set_user_scale(current_scale() + 0.25, true)
	end))
	render_scale_knob()

	-- ------------------------------------------------------------ popups
	local function close_popup()
		capture = nil
		if popup_frame then
			popup_frame:Destroy()
			popup_frame = nil
		end
		overlay.Visible = false
	end
	track(catcher.MouseButton1Click:Connect(close_popup))

	-- build(frame) fills the popup and returns its height
	window.close_popup = close_popup
	local function open_popup(anchor, width, align_right, build)
		close_popup()
		local pos = local_pos(anchor)
		local anchor_w = anchor.AbsoluteSize.X / ui_scale.Scale
		local anchor_h = anchor.AbsoluteSize.Y / ui_scale.Scale
		local frame = new("Frame", {
			BackgroundColor3 = THEME.field,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(width, 10),
			ZIndex = 2,
		}, overlay)
		corner(frame, 12)
		frame.BackgroundTransparency = 0
		border(frame, THEME.accent, 1, 0.65)
		local height = build(frame)
		local x = align_right and (pos.X + anchor_w - width) or pos.X
		local y = pos.Y + anchor_h + 4
		if y + height > WIN_H - 8 then
			y = pos.Y - height - 4
		end
		x = math.clamp(x, 8, WIN_W - width - 8)
		y = math.clamp(y, 8, WIN_H - height - 8)
		frame.Position = UDim2.fromOffset(x, y)
		frame.Size = UDim2.fromOffset(width, height)
		popup_frame = frame
		overlay.Visible = true
	end

	local function list_popup(anchor, width, items, is_selected, on_pick)
		open_popup(anchor, width, false, function(frame)
			local visible_count = math.min(#items, 7)
			local scroller = new("ScrollingFrame", {
				Size = UDim2.new(1, -8, 0, visible_count * 28),
				Position = UDim2.fromOffset(4, 4),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScrollBarThickness = 2,
				ScrollBarImageColor3 = THEME.stroke,
				CanvasSize = UDim2.fromOffset(0, #items * 28),
			}, frame)
			for i, item in ipairs(items) do
				local selected = is_selected(item)
				local btn = new("TextButton", {
					Size = UDim2.new(1, -4, 0, 26),
					Position = UDim2.fromOffset(0, (i - 1) * 28),
					BackgroundColor3 = THEME.card,
					BackgroundTransparency = selected and 0 or 1,
					Text = "",
					AutoButtonColor = false,
				}, scroller)
				corner(btn, 6)
				text_label(btn, {
					Size = UDim2.new(1, -16, 1, 0),
					Position = UDim2.fromOffset(10, 0),
					Text = item,
					TextSize = 12,
					TextColor3 = selected and THEME.accent or THEME.text,
					TextTruncate = Enum.TextTruncate.AtEnd,
				})
				btn.MouseButton1Click:Connect(function()
					on_pick(item)
				end)
			end
			return visible_count * 28 + 8
		end)
	end

	-- dots popover: keybind + mode (toggles only) and reset (everything)
	local function open_settings(anchor, element)
		open_popup(anchor, 180, true, function(frame)
			local y = 6
			local function popover_row(title, value_text, on_click)
				text_label(frame, {
					Size = UDim2.fromOffset(70, 30),
					Position = UDim2.fromOffset(12, y),
					Text = title,
					TextSize = 12,
					TextColor3 = THEME.sub,
				})
				local btn = new("TextButton", {
					Size = UDim2.fromOffset(82, 22),
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -10, 0, y + 4),
					BackgroundColor3 = THEME.card,
					Text = value_text,
					TextColor3 = THEME.text,
					Font = THEME.font,
					TextSize = 12,
					AutoButtonColor = false,
				}, frame)
				corner(btn, 6)
				btn.MouseButton1Click:Connect(function()
					on_click(btn)
				end)
				y += 30
				return btn
			end

			if element.kind == "toggle" then
				local bind = window.binds[element.flag]
				popover_row("Keybind", bind and bind.key or "none", function(btn)
					btn.Text = "press key..."
					capture = function(input)
						if input.UserInputType ~= Enum.UserInputType.Keyboard then
							return false
						end
						if input.KeyCode == Enum.KeyCode.Escape then
							window.binds[element.flag] = nil
							btn.Text = "none"
						else
							local current = window.binds[element.flag]
							window.binds[element.flag] = {
								key = input.KeyCode.Name,
								mode = current and current.mode or "Toggle",
							}
							btn.Text = input.KeyCode.Name
						end
						return true
					end
				end)
				popover_row("Mode", bind and bind.mode or "Toggle", function(btn)
					local current = window.binds[element.flag]
					if not current then
						window.notify("set a key first")
						return
					end
					current.mode = (current.mode == "Toggle") and "Hold" or "Toggle"
					btn.Text = current.mode
				end)
			end
			popover_row("Value", "reset", function()
				element.set(element.default)
				close_popup()
			end)
			return y + 6
		end)
	end

	-- ------------------------------------------------------------ rows and elements
	local function add_plain_row(section, search_text)
		section.count += 1
		local row = new("Frame", {
			Size = UDim2.new(1, 0, 0, ROW_H),
			BackgroundTransparency = 1,
			LayoutOrder = section.count,
		}, section.card)
		table.insert(rows, { frame = row, text = string.lower(search_text), section = section })
		return row
	end

	local function add_row(section, text, reserve)
		local row = add_plain_row(section, text)
		text_label(row, {
			Size = UDim2.new(1, -(14 + reserve), 1, 0),
			Position = UDim2.fromOffset(14, 0),
			Text = text,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		return row
	end

	local function add_dots(row, x_offset, element)
		local btn = new("TextButton", {
			Size = UDim2.fromOffset(22, 22),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, x_offset, 0.5, 0),
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
		}, row)
		local dots = make_dots(btn, THEME.sub)
		dots.AnchorPoint = Vector2.new(0.5, 0.5)
		dots.Position = UDim2.fromScale(0.5, 0.5)
		track(btn.MouseButton1Click:Connect(function()
			open_settings(btn, element)
		end))
	end

	local function make_toggle(section, text, o)
		local flag = o.flag or section.flag_for(text)
		local value = o.default == true
		local row = add_row(section, text, o.dots and 82 or 54)
		local switch = new("TextButton", {
			Size = UDim2.fromOffset(34, 20),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			BackgroundColor3 = THEME.off,
			Text = "",
			AutoButtonColor = false,
		}, row)
		corner(switch, 10)
		local switch_grad = new("UIGradient", {
			Color = TRI,
			Enabled = false,
		}, switch)
		local switch_glow = border(switch, THEME.neon, 3, 1)
		local knob = new("Frame", {
			Size = UDim2.fromOffset(14, 14),
			Position = UDim2.fromOffset(3, 3),
			BackgroundColor3 = THEME.text,
			BorderSizePixel = 0,
		}, switch)
		corner(knob, 7)

		local element = { kind = "toggle", flag = flag, default = o.default == true }
		local rendered = false
		local function render()
			local d = rendered and 0.2 or 0
			rendered = true
			switch_grad.Enabled = value
			tween(switch, { BackgroundColor3 = value and Color3.new(1, 1, 1) or THEME.off }, d)
			tween(switch_glow, { Transparency = value and 0.7 or 1 }, d)
			tween(knob, {
				Position = value and UDim2.fromOffset(17, 3) or UDim2.fromOffset(3, 3),
				BackgroundColor3 = value and Color3.fromRGB(16, 16, 22) or THEME.sub,
			}, d)
		end
		function element.get()
			return value
		end
		function element.set(v, silent)
			value = v == true
			if not o.transient then
				window.flags[flag] = value
			end
			render()
			if o.callback and not silent then
				task.spawn(o.callback, value)
			end
		end
		track(switch.MouseButton1Click:Connect(function()
			element.set(not value)
		end))
		if o.dots then
			add_dots(row, -52, element)
		end
		elements[flag] = element
		element.set(value, true)
		return element
	end

	local function make_slider(section, text, o)
		local flag = o.flag or section.flag_for(text)
		local min_v, max_v = o.min or 0, o.max or 100
		local step = o.step or 1
		local decimals = o.decimals or 0
		local suffix = o.suffix or ""
		local value = math.clamp(o.default or min_v, min_v, max_v)

		local row = add_row(section, text, o.dots and 194 or 166)
		local box = new("Frame", {
			Size = UDim2.fromOffset(48, 24),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			BackgroundColor3 = THEME.field,
			BorderSizePixel = 0,
		}, row)
		corner(box, 8)
		border(box, THEME.stroke, 1, 0.5) -- hints that the number is editable
		local box_text = new("TextBox", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			TextXAlignment = Enum.TextXAlignment.Center,
			Font = THEME.mono,
			TextSize = 11,
			TextColor3 = THEME.text,
			ClearTextOnFocus = false,
		}, box)
		local bar = new("Frame", {
			Size = UDim2.fromOffset(88, 4),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -70, 0.5, 0),
			BackgroundColor3 = THEME.off,
			BorderSizePixel = 0,
		}, row)
		corner(bar, 2)
		local fill = new("Frame", {
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
		}, bar)
		corner(fill, 2)
		new("UIGradient", { Color = TRI }, fill)
		local knob = new("Frame", {
			Size = UDim2.fromOffset(12, 12),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
		}, bar)
		corner(knob, 6)
		border(knob, THEME.neon, 3, 0.72)
		local hit = new("TextButton", {
			Size = UDim2.new(1, 12, 0, 24),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
		}, bar)

		local element = { kind = "slider", flag = flag, default = value }
		local function snap(v)
			v = math.clamp(v, min_v, max_v)
			v = min_v + math.floor((v - min_v) / step + 0.5) * step
			v = math.clamp(v, min_v, max_v)
			return tonumber(string.format("%.6f", v))
		end
		local function render()
			local alpha = (max_v > min_v) and (value - min_v) / (max_v - min_v) or 0
			fill.Size = UDim2.fromScale(alpha, 1)
			knob.Position = UDim2.fromScale(alpha, 0.5)
			if o.zero_text and value <= min_v then
				box_text.Text = o.zero_text
			else
				box_text.Text = string.format("%." .. decimals .. "f", value) .. suffix
			end
		end
		function element.get()
			return value
		end
		function element.set(v, silent)
			if type(v) ~= "number" then
				return
			end
			value = snap(v)
			window.flags[flag] = value
			render()
			if o.callback and not silent then
				task.spawn(o.callback, value)
			end
		end

		local dragging = false
		local function from_input(input)
			local width = bar.AbsoluteSize.X
			if width <= 0 then
				return
			end
			local alpha = math.clamp((input.Position.X - bar.AbsolutePosition.X) / width, 0, 1)
			element.set(min_v + (max_v - min_v) * alpha, o.release)
		end
		track(hit.InputBegan:Connect(function(input)
			if is_press(input) then
				dragging = input
			section.page.ScrollingEnabled = false
				from_input(input)
			end
		end))
		track(UserInputService.InputChanged:Connect(function(input)
			if dragging and same_move(dragging, input) then
			from_input(input)
			end
		end))
		track(UserInputService.InputEnded:Connect(function(input)
			if dragging and same_end(dragging, input) then
			dragging = false
			section.page.ScrollingEnabled = true
			if o.release and o.callback then
				task.spawn(o.callback, value)
			end
			end
		end))

		-- tap the number to type an exact value
		track(box_text.Focused:Connect(function()
			box_text.Text = string.format("%." .. decimals .. "f", value)
		end))
		track(box_text.FocusLost:Connect(function()
			local typed = tonumber((box_text.Text:gsub("[^%d%.]", "")))
			if typed then
				element.set(typed)
			else
				render()
			end
		end))
		if o.hidden then
			-- value holder only: the control lives in a menu elsewhere
			row.Visible = false
			row.Size = UDim2.new(1, 0, 0, 0)
			table.remove(rows)
		end
		if o.dots then
			add_dots(row, -164, element)
		end
		elements[flag] = element
		element.set(value, true)
		return element
	end

	local function make_dropdown(section, text, items, o)
		local flag = o.flag or section.flag_for(text)
		local multi = o.multi == true
		local row = add_row(section, text, o.dots and 174 or 146)
		local box = new("TextButton", {
			Size = UDim2.fromOffset(126, 28),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			BackgroundColor3 = THEME.field,
			Text = "",
			AutoButtonColor = false,
		}, row)
		corner(box, 8)
		local box_text = text_label(box, {
			Size = UDim2.new(1, -30, 1, 0),
			Position = UDim2.fromOffset(10, 0),
			TextSize = 12,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local chevron = make_chevron(box, THEME.sub)
		chevron.AnchorPoint = Vector2.new(1, 0.5)
		chevron.Position = UDim2.new(1, -10, 0.5, 0)

		local function in_items(name)
			for _, item in ipairs(items) do
				if item == name then
					return true
				end
			end
			return false
		end

		local selected, current = {}, nil
		if multi then
			for _, name in ipairs(o.default or {}) do
				if in_items(name) then
					selected[name] = true
				end
			end
		elseif o.default ~= nil and in_items(o.default) then
			current = o.default
		end

		local function as_list()
			local list = {}
			for _, item in ipairs(items) do
				if selected[item] then
					table.insert(list, item)
				end
			end
			return list
		end

		local element = { kind = "dropdown", flag = flag }
		function element.get()
			if multi then
				return as_list()
			end
			return current
		end
		local function render()
			if multi then
				local list = as_list()
				box_text.Text = #list > 0 and table.concat(list, ", ") or (o.placeholder or "None")
				box_text.TextColor3 = #list > 0 and THEME.text or THEME.sub
			else
				box_text.Text = current or (o.placeholder or "Select")
				box_text.TextColor3 = current and THEME.text or THEME.sub
			end
		end
		function element.set(v, silent)
			if multi then
				if type(v) ~= "table" then
					return
				end
				selected = {}
				for _, name in ipairs(v) do
					if type(name) == "string" and in_items(name) then
						selected[name] = true
					end
				end
			else
				if v ~= nil and (type(v) ~= "string" or not in_items(v)) then
					return
				end
				current = v
			end
			window.flags[flag] = element.get()
			render()
			if o.callback and not silent then
				task.spawn(o.callback, element.get())
			end
		end

		local function open_list()
			list_popup(box, 126, items, function(item)
				if multi then
					return selected[item] == true
				end
				return current == item
			end, function(item)
				if multi then
					selected[item] = (not selected[item]) or nil
					window.flags[flag] = as_list()
					render()
					if o.callback then
						task.spawn(o.callback, as_list())
					end
					open_list()
				else
					element.set(item)
					close_popup()
				end
			end)
		end
		track(box.MouseButton1Click:Connect(open_list))

		if o.dots then
			add_dots(row, -144, element)
		end
		element.default = element.get()
		elements[flag] = element
		element.set(element.default, true)
		return element
	end

	local function make_info(section, text, value)
		local row = add_row(section, text, 150)
		local label = text_label(row, {
			Size = UDim2.fromOffset(130, ROW_H),
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -14, 0, 0),
			Text = tostring(value),
			Font = THEME.bold,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		return {
			set = function(v)
				label.Text = tostring(v)
			end,
		}
	end

	local function make_input(section, text, o)
		local row = add_row(section, text, 170)
		local box = new("TextBox", {
			Size = UDim2.fromOffset(150, 28),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			BackgroundColor3 = THEME.field,
			Text = "",
			PlaceholderText = o.placeholder or "",
			PlaceholderColor3 = THEME.sub,
			TextColor3 = THEME.text,
			Font = THEME.font,
			TextSize = 12,
			ClearTextOnFocus = false,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
		corner(box, 8)
		new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, box)
		local max_length = o.max_length or 24
		if o.callback then
			track(box.FocusLost:Connect(function() o.callback(box.Text) end))
		end
		track(box:GetPropertyChangedSignal("Text"):Connect(function()
			local ok, cut = pcall(utf8.offset, box.Text, max_length + 1)
			if ok and cut then
				box.Text = string.sub(box.Text, 1, cut - 1)
			end
		end))
		return {
			get = function()
				return box.Text
			end,
			set = function(v)
				box.Text = tostring(v or "")
			end,
		}
	end

	-- dropdown whose items are produced when it opens (used for configs)
	local function make_picker(section, text, o)
		local row = add_row(section, text, 170)
		local box = new("TextButton", {
			Size = UDim2.fromOffset(150, 28),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			BackgroundColor3 = THEME.field,
			Text = "",
			AutoButtonColor = false,
		}, row)
		corner(box, 8)
		local box_text = text_label(box, {
			Size = UDim2.new(1, -30, 1, 0),
			Position = UDim2.fromOffset(10, 0),
			TextSize = 12,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local chevron = make_chevron(box, THEME.sub)
		chevron.AnchorPoint = Vector2.new(1, 0.5)
		chevron.Position = UDim2.new(1, -10, 0.5, 0)
		local function refresh()
			box_text.Text = o.get_text()
		end
		track(box.MouseButton1Click:Connect(function()
			list_popup(box, 150, o.get_items(), function(item)
				return item == o.get_text()
			end, function(item)
				close_popup()
				o.on_pick(item)
			end)
		end))
		refresh()
		return { refresh = refresh }
	end

	local function make_key(section, text, o)
		local row = add_row(section, text, 130)
		local btn = new("TextButton", {
			Size = UDim2.fromOffset(104, 28),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			BackgroundColor3 = THEME.field,
			Text = o.get(),
			TextColor3 = THEME.text,
			Font = THEME.font,
			TextSize = 12,
			AutoButtonColor = false,
		}, row)
		corner(btn, 8)
		track(btn.MouseButton1Click:Connect(function()
			btn.Text = "press key..."
			capture = function(input)
				if input.UserInputType ~= Enum.UserInputType.Keyboard then
					if is_press(input) then
						btn.Text = o.get()
						return true
					end
					return false
				end
				if input.KeyCode ~= Enum.KeyCode.Escape then
					o.set(input.KeyCode)
				end
				btn.Text = o.get()
				return true
			end
		end))
		return btn
	end

	-- row with a "⋮" button on the far side; opens a small menu of typed numeric fields
	-- o.fields = { { label = "Speed", element = slider_element, presets = { 16, 50, 100 } }, ... }
	local function make_menu(section, text, o)
		local row = add_row(section, text, 54)
		local btn = new("TextButton", {
			Size = UDim2.fromOffset(30, 26),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			BackgroundColor3 = Color3.new(0, 0, 0),
			Text = "",
			AutoButtonColor = false,
		}, row)
		corner(btn, 8)
		border(btn, Color3.new(1, 1, 1), 1, 0.2)
		local dots = make_dots(btn, Color3.new(1, 1, 1))
		dots.AnchorPoint = Vector2.new(0.5, 0.5)
		dots.Position = UDim2.fromScale(0.5, 0.5)
		dots.Rotation = 90 -- vertical "⋮"

		local MENU_W = 236
		track(btn.MouseButton1Click:Connect(function()
			open_popup(btn, MENU_W, true, function(frame)
				local y = 10
				for _, field in ipairs(o.fields) do
					local el = field.element
					text_label(frame, {
						Size = UDim2.fromOffset(110, 26),
						Position = UDim2.fromOffset(12, y),
						Text = field.label,
						TextSize = 12,
						TextColor3 = THEME.sub,
					})
					local input = new("TextBox", {
						Size = UDim2.fromOffset(76, 26),
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.new(1, -12, 0, y),
						BackgroundColor3 = THEME.card,
						Text = tostring(el.get()),
						TextColor3 = THEME.text,
						Font = THEME.mono,
						TextSize = 12,
						ClearTextOnFocus = false,
					}, frame)
					corner(input, 8)
					border(input, THEME.text, 1, 0.7)
					local function commit(final)
						local typed = tonumber((input.Text:gsub("[^%d%.]", "")))
						if typed then
							el.set(typed)
						end
						if final then
							input.Text = tostring(el.get())
						end
					end
					input.FocusLost:Connect(function()
						commit(true)
					end)
					input:GetPropertyChangedSignal("Text"):Connect(function()
						if input:IsFocused() then
							commit(false)
						end
					end)
					y += 32
					if field.presets then
						local count, gap = #field.presets, 6
						local bw = (MENU_W - 24 - gap * (count - 1)) / count
						for i, v in ipairs(field.presets) do
							local pb = new("TextButton", {
								Size = UDim2.fromOffset(bw, 24),
								Position = UDim2.fromOffset(12 + (i - 1) * (bw + gap), y),
								BackgroundColor3 = Color3.new(0, 0, 0),
								Text = tostring(v),
								TextColor3 = Color3.new(1, 1, 1),
								Font = THEME.mono,
								TextSize = 12,
								AutoButtonColor = false,
							}, frame)
							corner(pb, 8)
							border(pb, Color3.new(1, 1, 1), 1, 0.2)
							pb.MouseButton1Click:Connect(function()
								el.set(v)
								input.Text = tostring(el.get())
							end)
						end
						y += 30
					end
					y += 8
				end
				return y + 2
			end)
		end))
		return { row = row, button = btn }
	end

	-- one row of equal buttons; spec = { text, callback, confirm }
	local function make_buttons(section, specs)
		local labels = {}
		for _, spec in ipairs(specs) do
			table.insert(labels, spec.text)
		end
		local row = add_plain_row(section, table.concat(labels, " "))
		local count = #specs
		local gap = 6
		local pad = 12
		local shrink = (pad * 2 + gap * (count - 1)) / count
		for i, spec in ipairs(specs) do
			local btn = new("TextButton", {
				Size = UDim2.new(1 / count, -shrink, 0, 28),
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new((i - 1) / count, pad + (i - 1) * (gap - shrink), 0.5, 0),
				BackgroundColor3 = Color3.new(0, 0, 0),
				Text = spec.text,
				TextColor3 = Color3.new(1, 1, 1),
				Font = THEME.font,
				TextSize = 12,
				AutoButtonColor = false,
			}, row)
			corner(btn, 8)
			border(btn, Color3.new(1, 1, 1), 1, 0.2)
			local token = 0
			local armed = false
			track(btn.MouseButton1Click:Connect(function()
				if spec.confirm and not armed then
					armed = true
					token += 1
					local mine = token
					btn.Text = "Sure?"
					btn.TextColor3 = THEME.danger
					task.delay(2.5, function()
						if armed and token == mine and btn.Parent then
							armed = false
							btn.Text = spec.text
							btn.TextColor3 = THEME.text
						end
					end)
					return
				end
				armed = false
				btn.Text = spec.text
				btn.TextColor3 = THEME.text
				if spec.callback then
					task.spawn(spec.callback)
				end
			end))
		end
		return row
	end

	local function make_color(section, text, o)
		local flag, value = o.flag, o.default
		local row = add_row(section, text, 60)
		local swatch = new("TextButton", { Size = UDim2.fromOffset(34, 20), AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0), BackgroundColor3 = value, Text = "", AutoButtonColor = false }, row)
		corner(swatch, 8)
		border(swatch, THEME.sub, 1, 0.3)
		local element = { kind = "color", flag = flag, default = "#" .. value:ToHex() }
		function element.get()
			return "#" .. value:ToHex()
		end
		function element.set(v, silent)
			local ok, color = pcall(Color3.fromHex, v)
			if not ok then return end
			value = color
			swatch.BackgroundColor3 = color
			window.flags[flag] = element.get()
			if not silent then o.callback(color) end
		end
		track(swatch.MouseButton1Click:Connect(function()
			open_popup(swatch, 170, true, function(frame)
				local h, s, v = value:ToHSV()
				local white = Color3.new(1, 1, 1)
				local area = new("TextButton", { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(154, 100), Text = "",
					AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = Color3.fromHSV(h, 1, 1) }, frame)
				local tint = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = white, BorderSizePixel = 0 }, area)
				new("UIGradient", { Transparency = NumberSequence.new(0, 1) }, tint)
				local dark = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 }, area)
				new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }, dark)
				local hue = new("TextButton", { Position = UDim2.fromOffset(8, 116), Size = UDim2.fromOffset(154, 12), Text = "",
					AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = white }, frame)
				local keys = {}
				for k = 0, 6 do
					table.insert(keys, ColorSequenceKeypoint.new(k / 6, Color3.fromHSV(k / 6, 1, 1)))
				end
				new("UIGradient", { Color = ColorSequence.new(keys) }, hue)
				local dot = new("Frame", { Size = UDim2.fromOffset(8, 8), AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(s, 1 - v), BackgroundTransparency = 1, ZIndex = 3 }, area)
				corner(dot, 8)
				border(dot, white, 2, 0)
				local mark = new("Frame", { Size = UDim2.new(0, 3, 1, 4), AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(h, 0.5), BackgroundColor3 = white, ZIndex = 3 }, hue)
				local drag, finger
				local rgb_box
				local function as_rgb(c)
					return string.format("%d %d %d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
				end
				local function pick(input)
					local x = math.clamp((input.Position.X - drag.AbsolutePosition.X) / math.max(drag.AbsoluteSize.X, 1), 0, 1)
					if drag == area then
						local y = math.clamp((input.Position.Y - area.AbsolutePosition.Y) / math.max(area.AbsoluteSize.Y, 1), 0, 1)
						s, v = x, 1 - y
					else
						h = x
					end
					dot.Position = UDim2.fromScale(s, 1 - v)
					mark.Position = UDim2.fromScale(h, 0.5)
					area.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
					element.set("#" .. Color3.fromHSV(h, s, v):ToHex())
					if rgb_box then rgb_box.Text = as_rgb(value) end
				end
				for _, target in ipairs({ area, hue }) do
					target.InputBegan:Connect(function(input)
						if is_press(input) and not drag then
							drag, finger = target, input
							section.page.ScrollingEnabled = false
							pick(input)
						end
					end)
				end
				local moved = UserInputService.InputChanged:Connect(function(input)
					if drag and same_move(finger, input) then pick(input) end
				end)
				local ended = UserInputService.InputEnded:Connect(function(input)
					if drag and same_end(finger, input) then
						drag = nil
						section.page.ScrollingEnabled = true
					end
				end)
				frame.Destroying:Connect(function()
					moved:Disconnect()
					ended:Disconnect()
					section.page.ScrollingEnabled = true
				end)
				new("TextLabel", { Position = UDim2.fromOffset(8, 136), Size = UDim2.fromOffset(34, 24), BackgroundTransparency = 1, Text = "RGB",
					Font = THEME.bold, TextSize = 11, TextColor3 = THEME.sub }, frame)
				rgb_box = new("TextBox", { Position = UDim2.fromOffset(46, 136), Size = UDim2.fromOffset(116, 24), BackgroundColor3 = THEME.window,
					BorderSizePixel = 0, Text = as_rgb(value), PlaceholderText = "129 129 139", Font = THEME.mono, TextSize = 12,
					TextColor3 = THEME.text, ClearTextOnFocus = false }, frame)
				corner(rgb_box, 8)
				rgb_box.FocusLost:Connect(function()
					local r, g, b = rgb_box.Text:match("(%d+)%D+(%d+)%D+(%d+)")
					if r then
						local c = Color3.fromRGB(math.min(tonumber(r), 255), math.min(tonumber(g), 255), math.min(tonumber(b), 255))
						h, s, v = c:ToHSV()
						dot.Position = UDim2.fromScale(s, 1 - v)
						mark.Position = UDim2.fromScale(h, 0.5)
						area.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
						element.set("#" .. c:ToHex())
					end
					rgb_box.Text = as_rgb(value)
				end)
				return 168
			end)
		end))
		elements[flag] = element
		window.flags[flag] = element.get()
		return element
	end

	local function make_section(tab, title, side)
		local side_key = side == "right" and "right" or "left"
		tab.order[side_key] += 1
		tab.empty.Visible = false
		local holder = new("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = tab.order[side_key],
		}, tab[side_key])
		new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
		local header = text_label(holder, {
			Size = UDim2.new(1, 0, 0, 18),
			Text = string.upper(title),
			TextColor3 = THEME.sub,
			Font = THEME.bold,
			TextSize = 11,
			LayoutOrder = 1,
		})
		new("UIPadding", { PaddingLeft = UDim.new(0, 15) }, header)
		local pill = new("Frame", {
			Size = UDim2.fromOffset(3, 11),
			Position = UDim2.new(0, -9, 0.5, -5),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
		}, header)
		corner(pill, 2)
		new("UIGradient", { Color = TRI, Rotation = 90 }, pill)
		local hairline = new("Frame", {
			Size = UDim2.new(1, 0, 0, 1),
			Position = UDim2.new(0, 0, 1, 0),
			BackgroundColor3 = THEME.text,
			BorderSizePixel = 0,
		}, header)
		new("UIGradient", { Transparency = NumberSequence.new(0.8, 1) }, hairline)
		local card = new("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = THEME.card,
			BackgroundTransparency = PANEL_GLASS,
			BorderSizePixel = 0,
			LayoutOrder = 2,
		}, holder)
		corner(card, 12)
		sheen(card, 0, 0)
		glass_edge(card, 1)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, card)
		new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, card)

		local section = { holder = holder, card = card, count = 0, page = tab.page }
		function section.flag_for(text)
			return (string.lower(tab.name .. "." .. title .. "." .. text):gsub("%s+", "_"))
		end
		function section.add_color(text, o)
			return make_color(section, text, o)
		end
		function section.add_toggle(text, o)
			return make_toggle(section, text, o or {})
		end
		function section.add_slider(text, o)
			return make_slider(section, text, o or {})
		end
		function section.add_dropdown(text, items, o)
			return make_dropdown(section, text, items, o or {})
		end
		function section.add_info(text, value)
			return make_info(section, text, value)
		end
		function section.add_input(text, o)
			return make_input(section, text, o or {})
		end
		function section.add_picker(text, o)
			return make_picker(section, text, o)
		end
		function section.add_key(text, o)
			return make_key(section, text, o)
		end
		function section.add_buttons(specs)
			return make_buttons(section, specs)
		end
		function section.add_menu(text, o)
			return make_menu(section, text, o or { fields = {} })
		end
		table.insert(sections, section)
		section.header = header
		return section
	end

	-- ------------------------------------------------------------ tabs
	local set_page_title = function() end
	local function select_tab(tab)
		close_popup()
		selected_tab = tab
		for _, t in ipairs(tabs) do
			local on = t == tab
			local lit = t == (tab.home or tab)
			if on then
				set_page_title(t.name)
			end
			t.page.Visible = on or t.floating == true
			tween(t.button, { BackgroundTransparency = lit and 0.8 or 1 }, 0.18)
			tween(t.stroke, { Transparency = lit and 0.6 or 1 }, 0.18)
			tween(t.bar, { BackgroundTransparency = lit and 0 or 1 }, 0.18)
			t.icon.set_color(lit and THEME.accent or THEME.sub)
			tween(t.label, { TextColor3 = lit and THEME.text or THEME.sub }, 0.18)
		end
		if window.on_tab then window.on_tab(tab) end
	end

	function window.add_tab(group, name, icon_kind)
		if not groups[group] then
			groups[group] = true
			tab_order += 1
			local group_label = text_label(tab_list, {
				Size = UDim2.new(1, 0, 0, 26),
				Text = string.upper(group),
				TextColor3 = THEME.sub,
				Font = THEME.bold,
				TextSize = 11,
				TextYAlignment = Enum.TextYAlignment.Bottom,
				LayoutOrder = tab_order,
			})
			new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingBottom = UDim.new(0, 4) }, group_label)
		end
		tab_order += 1

		local button = new("TextButton", {
			Size = UDim2.new(1, 0, 0, 38),
			BackgroundColor3 = THEME.accent_dark,
			BackgroundTransparency = 1,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = tab_order,
		}, tab_list)
		corner(button, 8)
		local tab_stroke = border(button, THEME.accent, 1, 1)
		local tab_bar = new("Frame", {
			Size = UDim2.fromOffset(3, 18),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, button)
		corner(tab_bar, 2)
		new("UIGradient", { Color = TRI, Rotation = 90 }, tab_bar)
		local icon = make_icon(icon_kind, button, THEME.sub)
		icon.frame.Position = UDim2.fromOffset(12, 10)
		local label = text_label(button, {
			Size = UDim2.new(1, -44, 1, 0),
			Position = UDim2.fromOffset(40, 0),
			Text = name,
			TextColor3 = THEME.sub,
			TextSize = 14,
		})

		local page = new("ScrollingFrame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = THEME.accent_dark,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			Visible = false,
		}, content)
		new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 12) }, page)
		local empty = new("Frame", {
			Size = UDim2.new(1, -8, 0, 250),
			BackgroundColor3 = THEME.card,
			BackgroundTransparency = PANEL_GLASS,
			BorderSizePixel = 0,
		}, page)
		corner(empty, 12)
		border(empty, THEME.stroke, 1, 0.5)
		text_label(empty, {
			Size = UDim2.new(1, 0, 0, 20),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 0, 0.5, -8),
			Text = string.upper(name),
			Font = THEME.bold,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		text_label(empty, {
			Size = UDim2.new(1, 0, 0, 16),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 0, 0.5, 14),
			Text = "nothing here yet",
			TextSize = 11,
			TextColor3 = THEME.sub,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		local cols = new("Frame", {
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, page)
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, cols)
		local function column(order)
			local col = new("Frame", {
				Size = UDim2.new(0.5, -6, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = order,
			}, cols)
			new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }, col)
			return col
		end

		local tab = {
			name = name,
			page = page,
			button = button,
			empty = empty,
			stroke = tab_stroke,
			bar = tab_bar,
			icon = icon,
			label = label,
			left = column(1),
			right = column(2),
			order = { left = 0, right = 0 },
		}
		function tab.add_section(title, side)
			return make_section(tab, title, side)
		end
		table.insert(tabs, tab)
		track(button.MouseButton1Click:Connect(function()
			select_tab(tab)
		end))
		track(button.MouseEnter:Connect(function()
			if not selected_tab or (selected_tab.home or selected_tab) ~= tab then
				tween(label, { TextColor3 = THEME.text }, 0.12)
			end
		end))
		track(button.MouseLeave:Connect(function()
			if not selected_tab or (selected_tab.home or selected_tab) ~= tab then
				tween(label, { TextColor3 = THEME.sub }, 0.12)
			end
		end))
		if not selected_tab then
			select_tab(tab)
		end
		return tab
	end

	-- ------------------------------------------------------------ search
	function window.apply_filter(query)
		query = string.lower(query or "")
		for _, r in ipairs(rows) do
			r.frame.Visible = query == "" or string.find(r.text, query, 1, true) ~= nil
		end
		for _, sec in ipairs(sections) do
			local any = false
			for _, r in ipairs(rows) do
				if r.section == sec and r.frame.Visible then
					any = true
					break
				end
			end
			sec.holder.Visible = any
		end
	end

	-- ------------------------------------------------------------ configs
	-- files in AstralicPremium/*.json; without a file api the configs live in memory until the executor is closed
	local files_ok = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
	local memory = env.astralic_configs or {}
	env.astralic_configs = memory
	local known = {}
	local config_listeners = {}
	local AUTOLOAD_FILE = CONFIG_DIR .. "/_autoload.txt"

	local function config_path(name)
		return CONFIG_DIR .. "/" .. name .. ".json"
	end

	local function sanitize(name)
		name = string.gsub(tostring(name or ""), "[^%w _%-\128-\255]", "")
		name = string.gsub(name, "^%s+", "")
		name = string.gsub(name, "%s+$", "")
		name = string.gsub(name, "%s+", "_")
		local cut = utf8.offset(name, 25)
		if cut then name = string.sub(name, 1, cut - 1) end
		if name == "" then
			return nil
		end
		return name
	end

	local function make_folder()
		pcall(function()
			if type(makefolder) == "function" and type(isfolder) == "function" and not isfolder(CONFIG_DIR) then
				makefolder(CONFIG_DIR)
			end
		end)
	end

	local function config_exists(name)
		if files_ok then
			local ok, found = pcall(isfile, config_path(name))
			return ok and found == true
		end
		return memory[name] ~= nil
	end

	local function config_read(name)
		if files_ok then
			local ok, text = pcall(readfile, config_path(name))
			if ok and type(text) == "string" then
				return text
			end
			return nil
		end
		return memory[name]
	end

	local function config_write(name, text)
		if files_ok then
			make_folder()
			local ok = pcall(writefile, config_path(name), text)
			if ok then
				known[name] = true
			end
			return ok
		end
		memory[name] = text
		return true
	end

	local function config_delete(name)
		if files_ok then
			if type(delfile) ~= "function" then
				return false
			end
			local ok = pcall(delfile, config_path(name))
			known[name] = nil
			return ok
		end
		memory[name] = nil
		return true
	end

	local function list_configs()
		local seen, names = {}, {}
		local function add(name)
			if name and not seen[name] then
				seen[name] = true
				table.insert(names, name)
			end
		end
		if files_ok then
			if type(listfiles) == "function" and type(isfolder) == "function" then
				pcall(function()
					if isfolder(CONFIG_DIR) then
						for _, path in ipairs(listfiles(CONFIG_DIR)) do
							add(string.match(path, "([^/\\]+)%.json$"))
						end
					end
				end)
			end
			for name in pairs(known) do
				add(name)
			end
		else
			for name in pairs(memory) do
				add(name)
			end
		end
		if #names == 0 then
			add(window.config_name)
		end
		table.sort(names)
		return names
	end

	local function get_autoload()
		local text
		if files_ok then
			local ok, res = pcall(function()
				if isfile(AUTOLOAD_FILE) then
					return readfile(AUTOLOAD_FILE)
				end
				return nil
			end)
			text = ok and res or nil
		else
			text = env.astralic_autoload
		end
		return text and sanitize(text) or nil
	end

	local function set_autoload(name)
		if files_ok then
			make_folder()
			pcall(writefile, AUTOLOAD_FILE, name or "")
		else
			env.astralic_autoload = name
		end
	end

	local function set_config_name(name)
		window.config_name = name
		for _, listener in ipairs(config_listeners) do
			listener()
		end
	end

	function window.on_config_change(listener)
		table.insert(config_listeners, listener)
	end

	function window.save_config(name)
		name = sanitize(name or window.config_name)
		if not name then
			window.notify("config: bad name")
			return false
		end
		local ok_json, text = pcall(function()
			return HttpService:JSONEncode({ version = window.version, flags = window.flags, binds = window.binds })
		end)
		if not ok_json or not config_write(name, text) then
			window.notify("config: save failed")
			return false
		end
		set_config_name(name)
		window.notify((files_ok and "saved: " or "saved in memory: ") .. name)
		return true
	end

	function window.load_config(name)
		name = sanitize(name or window.config_name)
		if not name then
			window.notify("config: bad name")
			return false
		end
		local text = config_read(name)
		if not text then
			window.notify("config: " .. name .. " not found")
			return false
		end
		local ok, data = pcall(function()
			return HttpService:JSONDecode(text)
		end)
		if not ok or type(data) ~= "table" then
			window.notify("config: " .. name .. " is broken")
			return false
		end
		if type(data.flags) == "table" then
			for flag, v in pairs(data.flags) do
				local element = elements[flag]
				if element then
					element.set(v)
				end
			end
		end
		window.binds = {}
		if type(data.binds) == "table" then
			for flag, bind in pairs(data.binds) do
				if elements[flag] and type(bind) == "table" and type(bind.key) == "string" then
					local valid = pcall(function()
						return Enum.KeyCode[bind.key]
					end)
					if valid then
						window.binds[flag] = {
							key = bind.key,
							mode = bind.mode == "Hold" and "Hold" or "Toggle",
						}
					end
				end
			end
		end
		set_config_name(name)
		window.notify("loaded: " .. name)
		return true
	end

	function window.create_config(name)
		name = sanitize(name)
		if not name then
			window.notify("config: enter a name")
			return false
		end
		if config_exists(name) then
			window.notify("config: " .. name .. " already exists")
			return false
		end
		return window.save_config(name)
	end

	function window.delete_config(name)
		name = sanitize(name or window.config_name)
		if not name or not config_exists(name) then
			window.notify("config: nothing to delete")
			return false
		end
		if not config_delete(name) then
			window.notify("config: delete is not supported here")
			return false
		end
		if get_autoload() == name then
			set_autoload(nil)
		end
		window.notify("deleted: " .. name)
		set_config_name(window.config_name == name and "default" or window.config_name)
		return true
	end

	-- picks a config from the list: loads it when it exists, otherwise just selects the new name
	function window.select_config(name)
		name = sanitize(name)
		if not name then
			return false
		end
		if config_exists(name) then
			return window.load_config(name)
		end
		set_config_name(name)
		window.notify("new config: " .. name .. " (not saved yet)")
		return true
	end

	function window.run_autoload()
		local name = get_autoload()
		if name and config_exists(name) then
			window.load_config(name)
		end
	end

	window.list_configs = list_configs
	window.config_exists = config_exists
	window.get_autoload = get_autoload
	window.set_autoload = set_autoload

	-- ------------------------------------------------------------ top bar title (current tab)
	local page_title = text_label(topbar, {
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.new(1, -230, 1, 0),
		Text = "",
		Font = THEME.bold,
		TextSize = 15,
	})
	set_page_title = function(name)
		page_title.Text = name
	end
	window.page_title, window.topbar, window.tabs, window.select_tab = page_title, topbar, tabs, select_tab

	local search_btn = new("TextButton", {
		Size = UDim2.fromOffset(34, 34),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 7),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
	}, topbar)
	local search_icon = make_icon("search", search_btn, THEME.sub)
	search_icon.frame.Position = UDim2.fromOffset(8, 8)
	local search_box = new("TextBox", {
		Size = UDim2.fromOffset(170, 30),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -40, 0, 9),
		BackgroundColor3 = THEME.card,
		Text = "",
		PlaceholderText = "search...",
		PlaceholderColor3 = THEME.sub,
		TextColor3 = THEME.text,
		Font = THEME.font,
		TextSize = 12,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
	}, topbar)
	corner(search_box, 8)
	border(search_box, THEME.stroke, 1, 0.3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 10) }, search_box)

	track(search_btn.MouseButton1Click:Connect(function()
		search_box.Visible = not search_box.Visible
		if search_box.Visible then
			search_box:CaptureFocus()
		else
			search_box.Text = ""
		end
	end))
	track(search_box:GetPropertyChangedSignal("Text"):Connect(function()
		window.apply_filter(search_box.Text)
	end))

	-- ------------------------------------------------------------ visibility (animated)
	local shown = true
	local on_visibility = {}
	local fade_alpha, fade_snapshot, fade_tween, fade_token = 0, nil, nil, 0 -- alpha: 0 shown, 1 hidden
	local driver = Instance.new("NumberValue")

	local function snapshot()
		local snap = { { obj = root, bg = root.BackgroundTransparency } }
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("GuiObject") then
				local e = { obj = d, bg = d.BackgroundTransparency }
				if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
					e.tx = d.TextTransparency
				elseif d:IsA("ImageLabel") or d:IsA("ImageButton") then
					e.im = d.ImageTransparency
				end
				table.insert(snap, e)
			elseif d:IsA("UIStroke") then
				table.insert(snap, { obj = d, st = d.Transparency })
			end
		end
		return snap
	end

	local function apply_fade(a)
		fade_alpha = a
		if fade_snapshot then
			for _, e in ipairs(fade_snapshot) do
				local obj = e.obj
				if obj.Parent then
					if e.bg then obj.BackgroundTransparency = e.bg + (1 - e.bg) * a end
					if e.tx then obj.TextTransparency = e.tx + (1 - e.tx) * a end
					if e.im then obj.ImageTransparency = e.im + (1 - e.im) * a end
					if e.st then obj.Transparency = e.st + (1 - e.st) * a end
				end
			end
		end
		halo.ImageTransparency = 0.94 + 0.06 * a
		pop = 1 - 0.06 * a
		apply_scale()
	end
	track(driver.Changed:Connect(apply_fade))

	function window.set_visible(v, instant)
		v = v and true or false
		if v == shown then
			return
		end
		shown = v
		fade_token += 1
		local token = fade_token
		if fade_tween then
			fade_tween:Cancel()
		end
		if not v then
			close_popup()
		end
		if fade_alpha == 0 or not fade_snapshot then
			fade_snapshot = snapshot()
		end
		if v then
			root.Visible = true
		end
		for _, fn in ipairs(on_visibility) do
			fn(v)
		end
		local target = v and 0 or 1
		if instant then
			driver.Value = target
			apply_fade(target)
			root.Visible = v
			return
		end
		fade_tween = TweenService:Create(
			driver,
			TweenInfo.new(v and 0.34 or 0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Value = target }
		)
		fade_tween.Completed:Connect(function()
			if token == fade_token and not shown then
				root.Visible = false
			end
		end)
		fade_tween:Play()
	end
	function window.toggle()
		if window.locked or (window.before_toggle and window.before_toggle()) then return end
		window.set_visible(not shown)
	end
	function window.is_visible()
		return shown
	end

	-- blur the game world behind the window while it is open
	local blur_on, blur_pct = true, 40
	local blur = new("BlurEffect", { Name = "AstralicBlur", Size = 0 }, Lighting)
	window.blur = blur
	local function blur_to(open, dur)
		tween(blur, { Size = (open and blur_on) and blur_pct * 0.56 or 0 }, dur)
	end
	table.insert(on_visibility, function(on)
		blur_to(on, on and 0.34 or 0.26)
	end)
	function window.set_blur(on, pct)
		blur_on, blur_pct = on, pct
		blur_to(window.is_visible(), 0.2)
	end
	window.on_destroy(function()
		blur:Destroy()
	end)

	-- ------------------------------------------------------------ top bar: A | Astralic premium | fps | ping
	local hud = new("Frame", {
		Name = "TopBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = THEME.window,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
	}, gui)
	corner(hud, 16)
	border(hud, THEME.stroke, 1, 0.3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, hud)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, hud)
	local hud_scale = new("UIScale", { Scale = 1 }, hud)
	window.hud = hud

	local hud_is_touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	if hud_is_touch then
		-- keep clear of Roblox's own top-left buttons on phones
		hud.AnchorPoint = Vector2.new(1, 0)
		hud.Position = UDim2.new(1, -12, 0, 8)
	end
	local function update_hud_scale()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local avail = camera.ViewportSize.X - 24 - (hud_is_touch and 300 or 0)
		hud_scale.Scale = math.clamp(avail / 300, 0.6, 1)
	end
	update_hud_scale()
	if Workspace.CurrentCamera then
		track(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(update_hud_scale))
	end

	local function divider(order)
		new("Frame", {
			Size = UDim2.fromOffset(1, 10),
			BackgroundColor3 = THEME.text,
			BackgroundTransparency = 0.85,
			BorderSizePixel = 0,
			LayoutOrder = order,
		}, hud)
	end
	-- the title is the show / hide button (RightShift works too)
	local hud_title = new("TextButton", {
		Size = UDim2.fromOffset(0, 14),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Text = "Astralic client",
		TextColor3 = THEME.text,
		Font = THEME.bold,
		TextSize = 11,
		AutoButtonColor = false,
		LayoutOrder = 3,
	}, hud)
	window.hud_title = hud_title
	local pressed_at
	track(hud_title.InputBegan:Connect(function(input)
		if is_press(input) then pressed_at = os.clock() end
	end))
	-- hold the title for 0.8 s to bring a lost window back
	track(hud_title.MouseButton1Click:Connect(function()
		local held_long = pressed_at and os.clock() - pressed_at > 0.8
		pressed_at = nil
		if held_long and window.reset_view then
			window.reset_view()
		else
			window.toggle()
		end
	end))
	divider(4)
	local CAP = "rgb(134,134,144)"
	local v_fps = text_label(hud, {
		Size = UDim2.fromOffset(56, 14),
		RichText = true,
		Text = string.format('<font color="%s">FPS</font> --', CAP),
		Font = THEME.mono,
		TextSize = 11,
		LayoutOrder = 5,
	})
	divider(6)
	local v_ping = text_label(hud, {
		Size = UDim2.fromOffset(86, 14),
		RichText = true,
		Text = string.format('<font color="%s">PING</font> --', CAP),
		Font = THEME.mono,
		TextSize = 11,
		LayoutOrder = 7,
	})

	make_draggable(v_fps, hud) -- drag the bar by its numbers
	make_draggable(v_ping, hud)

	local function read_ping()
		local ok, v = pcall(function()
			return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		if ok and type(v) == "number" and v > 0 then
			return v
		end
		local ok2, p = pcall(function()
			return player:GetNetworkPing() * 2000
		end)
		if ok2 and type(p) == "number" then
			return p
		end
		return nil
	end
	local frames, acc = 0, 0
	track(RunService.RenderStepped:Connect(function(dt)
		frames += 1
		acc += dt
		if acc < 0.5 then
			return
		end
		local fps = frames / acc
		frames, acc = 0, 0
		v_fps.Text = string.format('<font color="%s">FPS</font> %d', CAP, math.floor(fps + 0.5))
		local ping = read_ping()
		v_ping.Text = ping and string.format('<font color="%s">PING</font> %d ms', CAP, math.floor(ping + 0.5))
			or string.format('<font color="%s">PING</font> --', CAP)
	end))

	local bubble = new("TextButton", {
		Name = "Bubble",
		Size = UDim2.fromOffset(46, 46),
		Position = UDim2.new(0, 14, 0.5, -23),
		BackgroundColor3 = THEME.window,
		BackgroundTransparency = 0.08,
		Text = "",
		Visible = false,
		TextColor3 = THEME.accent,
		Font = THEME.bold,
		TextSize = 14,
		AutoButtonColor = false,
	}, gui)
	corner(bubble, 23)
	neon_border(bubble, 1.5, 0.15)
	do
		local start, origin, moved
		track(bubble.InputBegan:Connect(function(input)
			if is_press(input) then
				start = input.Position
				origin = bubble.Position
			held_bubble = input
				moved = false
			end
		end))
		track(UserInputService.InputChanged:Connect(function(input)
			if start and same_move(held_bubble, input) then
			local delta = input.Position - start
			if moved or delta.Magnitude > 6 then
					moved = true
					bubble.Position = UDim2.new(
						origin.X.Scale, origin.X.Offset + delta.X,
						origin.Y.Scale, origin.Y.Offset + delta.Y
					)
				end
			end
		end))
		track(UserInputService.InputEnded:Connect(function(input)
			if start and same_end(held_bubble, input) then
			if not moved then
					window.toggle()
				end
				start = nil
			end
		end))
	end

	track(UserInputService.InputBegan:Connect(function(input)
		if capture then
			if capture(input) then
				capture = nil
			end
			return
		end
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == window.toggle_key then
			window.toggle()
			return
		end
		local key_name = input.KeyCode.Name
		for flag, bind in pairs(window.binds) do
			local element = elements[flag]
			if element and bind.key == key_name then
				if bind.mode == "Hold" then
					element.set(true)
				else
					element.set(not element.get())
				end
			end
		end
	end))
	track(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		local key_name = input.KeyCode.Name
		for flag, bind in pairs(window.binds) do
			local element = elements[flag]
			if element and bind.mode == "Hold" and bind.key == key_name then
				element.set(false)
			end
		end
	end))

	function window.destroy()
		for _, fn in ipairs(cleanup_cbs) do
			pcall(fn)
		end
		for _, a in ipairs(anims) do
			pcall(function()
				a:Cancel()
			end)
		end
		for _, conn in ipairs(conns) do
			conn:Disconnect()
		end
		table.clear(conns)
		gui:Destroy()
		if env.astralic_ui == window then
			env.astralic_ui = nil
		end
	end

	env.astralic_ui = window
	return window
end

-- ================================================================ layout
if env.astralic_ui then
	pcall(env.astralic_ui.destroy)
end
for _, effect in ipairs(Lighting:GetChildren()) do
	if effect.Name == "AstralicBlur" then effect:Destroy() end
end

local TeleportService = game:GetService("TeleportService")
local DEFAULT_NAME = "Astralic client"
local window = create_window({
	title = "Astralic", subtitle = "client", logo = "As", tag = "Lifetime",
	owner = "zoxamo", version = "1.0", toggle_key = Enum.KeyCode.RightShift,
})
window.locked = true
window.root.Position = UDim2.new(0.5, 0, 0.5, 14) -- below the top bar
window.gui.Enabled = false

local look = { transparency = 0, style = "Normal", snow = true, blur = true, blur_pct = 40 }
local glow = { color = Color3.fromRGB(58, 96, 205), size = 50, power = 70 }

-- values that configs save but that have no library control of their own
local function add_value(flag, default, apply)
	local element = { flag = flag, default = default }
	function element.set(v)
		if type(v) == type(default) then
			window.flags[flag] = v
			apply(v)
		end
	end
	window.elements[flag] = element
	window.flags[flag] = default
	return element
end

-- ---------------------------------------------------------------- tabs
local ui_tab = window.add_tab("Menu", "Interface", "gear")
local server_tab = window.add_tab("Menu", "Server", "layers")
local config_tab = window.add_tab("Menu", "Configs", "save")
local visuals_tab = window.add_tab("Menu", "Cam", "image")
ui_tab.home, server_tab.home, config_tab.home, visuals_tab.home = ui_tab, ui_tab, ui_tab, visuals_tab

-- one "Settings" entry in the sidebar; its sections are buttons on top
window.page_title.Visible = false
local pills = new("Frame", { Size = UDim2.new(1, -230, 1, 0), BackgroundTransparency = 1 }, window.topbar)
new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8),
	VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, pills)
local pill_list, current_tab = {}, nil
local function paint_pills(tab)
	current_tab = tab or current_tab
	for _, p in ipairs(pill_list) do
		local on = p.tab == current_tab
		p.button.Visible = current_tab ~= nil and p.tab.home == current_tab.home
		tween(p.button, { BackgroundTransparency = on and 0 or 0.6, TextColor3 = on and THEME.text or THEME.sub }, 0.22)
		tween(p.stroke, { Transparency = on and 0.1 or 0.85 }, 0.22)
	end
end
for i, tab in ipairs(window.tabs) do
	tab.button.Visible = tab == tab.home
	local pill = new("TextButton", { Size = UDim2.fromOffset(104, 30), BackgroundColor3 = THEME.field, Text = tab.name, Font = THEME.bold,
		TextSize = 12, TextColor3 = THEME.sub, AutoButtonColor = false, LayoutOrder = i }, pills)
	corner(pill, 8)
	table.insert(pill_list, { tab = tab, button = pill, stroke = border(pill, Color3.new(1, 1, 1), 1.2, 0.85) })
	window.track(pill.MouseButton1Click:Connect(function() window.select_tab(tab) end))
end
window.tabs[1].label.Text = "Settings"
visuals_tab.label.Text = "Visuals"
window.on_tab = function(tab)
	if tab ~= current_tab then
		-- the new section slides in
		tab.page.Position = UDim2.fromOffset(28, 0)
		tween(tab.page, { Position = UDim2.new(0, 0, 0, 0) }, 0.3)
	end
	paint_pills(tab)
end
window.select_tab(window.tabs[1])

local main_sec = ui_tab.add_section("Window", "left")
local color_sec = ui_tab.add_section("UI", "right")
local fx_sec = ui_tab.add_section("Effects", "right")

-- ---------------------------------------------------------------- style
local glass_fx = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 8, Visible = false }, window.root)
corner(glass_fx, 16).CornerRadius = UDim.new(0, 10)
local glass_grad = new("UIGradient", {}, glass_fx)
local shade_fx = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 8, Visible = false }, window.root)
corner(shade_fx, 16).CornerRadius = UDim.new(0, 10)
new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 1), NumberSequenceKeypoint.new(1, 0.65) }) }, shade_fx)
-- steady soft glow around a window: a thin bright edge and wider faint layers
local function make_glow(parent, own)
	local cfg = own or glow
	local strokes = {}
	for i = 1, 5 do
		local layer = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 9 }, parent)
		corner(layer, 16).CornerRadius = UDim.new(0, 10)
		strokes[i] = border(layer, glow.color, 1, 1)
	end
	return function()
		local power = cfg.power / 100
		for i, stroke in ipairs(strokes) do
			local edge = i == 1
			tween(stroke, {
				Color = edge and cfg.color:Lerp(Color3.new(1, 1, 1), 0.15) or cfg.color,
				Thickness = edge and 1.3 or (i - 1) * cfg.size * 0.07,
				Transparency = 1 - power * (edge and 0.95 or 0.3),
			}, own and 0 or 0.25)
		end
	end
end
local window_glow = make_glow(window.root)
local function apply_glow()
	window_glow()
	tween(window.halo, {
		ImageColor3 = glow.color,
		ImageTransparency = 1 - glow.power / 100 * 0.75,
		Size = UDim2.fromOffset(window.root.Size.X.Offset + glow.size * 1.4, window.root.Size.Y.Offset + glow.size * 1.4),
	}, 0.25)
	local soft = glow.color:Lerp(Color3.new(1, 1, 1), 0.3)
	for _, gradient in ipairs(FLOW) do gradient.Color = ColorSequence.new(soft) end
	for _, p in ipairs(pill_list) do p.stroke.Color = soft end
	if window.on_glow then window.on_glow() end
end

local base_alpha = setmetatable({}, { __mode = "k" })
local function apply_look()
	local t = look.transparency / 100
	if look.style == "Glass" then t = math.max(t, 0.35) end
	for _, entry in ipairs(themed) do
		local obj, prop, name = entry[1], entry[2], entry[3]
		if prop == "BackgroundColor3" and (name == "window" or name == "sidebar" or name == "card") then
			base_alpha[obj] = base_alpha[obj] or obj.BackgroundTransparency
			local base = base_alpha[obj]
			if base < 0.99 then tween(obj, { BackgroundTransparency = base + (1 - base) * t }, 0.25) end
		end
	end
	local glass = look.style == "Glass"
	glass_fx.Visible = look.style ~= "Normal"
	shade_fx.Visible = look.style == "Realistic"
	glass_grad.Rotation = glass and 40 or 90
	glass_grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, glass and 0.88 or 0.91),
		NumberSequenceKeypoint.new(0.45, 1),
		NumberSequenceKeypoint.new(1, glass and 0.94 or 1),
	})
end

-- ---------------------------------------------------------------- name, size, style
local name_input
local function apply_name(v)
	v = v:gsub("[<>&]", ""):match("^%s*(.-)%s*$")
	if v == "" then v = DEFAULT_NAME end
	local first, rest = v:match("^(%S+)%s*(.*)$")
	window.brand_title.Text, window.brand_sub.Text = first, rest
	window.hud_title.Text = v
	if window.on_name then window.on_name(v) end
	window.flags.gui_name = v
	name_input.set(v)
end
local name_value = add_value("gui_name", DEFAULT_NAME, apply_name)
name_input = main_sec.add_input("GUI name", { placeholder = DEFAULT_NAME, max_length = 24, callback = name_value.set })
name_input.set(DEFAULT_NAME)

local fit_scale = window.get_scale()
local size_slider = main_sec.add_slider("Size", { flag = "size", min = 30, max = 200, step = 5, suffix = "%",
	default = fit_scale, release = true, callback = window.set_scale })
window.on_scale = function()
	size_slider.set(window.get_scale(), true)
end
main_sec.add_slider("Transparency", { flag = "transparency", min = 0, max = 90, step = 5, suffix = "%", default = 0,
	callback = function(v) look.transparency = v apply_look() end })
local style_picker
local style_value = add_value("style", "Normal", function(v)
	look.style = v
	apply_look()
	if style_picker then style_picker.refresh() end
end)
style_picker = main_sec.add_picker("Style", {
	get_items = function() return { "Normal", "Glass", "Realistic" } end,
	get_text = function() return window.flags.style end,
	on_pick = style_value.set,
})

function window.reset_view()
	window.root.Position = UDim2.new(0.5, 0, 0.5, 14)
	window.set_scale(fit_scale)
	window.set_visible(true)
end
-- a window that is too small to see comes back to normal size instead of hiding
window.before_toggle = function()
	if window.get_scale() < 20 then
		window.set_scale(fit_scale)
		return true
	end
end
window.track(UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and not window.locked and input.KeyCode == Enum.KeyCode.End then
		window.reset_view()
	end
end))

-- ---------------------------------------------------------------- colors + effects
color_sec.add_color("Background", { flag = "bg", default = THEME.window, callback = function(c)
	local to = (c.R * 0.3 + c.G * 0.6 + c.B * 0.1 > 0.5) and Color3.new(0, 0, 0) or Color3.new(1, 1, 1)
	set_theme("window", c)
	set_theme("sidebar", c:Lerp(to, 0.008))
	set_theme("card", c:Lerp(to, 0.03))
	set_theme("field", c:Lerp(to, 0.06))
	set_theme("stroke", c:Lerp(to, 0.13))
	paint_pills()
end })
color_sec.add_color("Text", { flag = "text_color", default = THEME.text, callback = function(c)
	set_theme("text", c)
	set_theme("sub", c:Lerp(THEME.window, 0.45))
	paint_pills()
end })
color_sec.add_color("Glow color", { flag = "glow", default = glow.color, callback = function(c)
	glow.color = c
	apply_glow()
end })
color_sec.add_slider("Glow size", { flag = "glow_size", min = 0, max = 100, step = 5, suffix = "%", default = 50,
	callback = function(v) glow.size = v apply_glow() end })
color_sec.add_slider("Glow power", { flag = "glow_power", min = 0, max = 100, step = 5, suffix = "%", default = 70,
	callback = function(v) glow.power = v apply_glow() end })

fx_sec.add_toggle("Snow", { flag = "snow", default = true, callback = function(v) look.snow = v window.set_snow(v) end })
local function apply_blur() window.set_blur(look.blur, look.blur_pct) end
fx_sec.add_toggle("Blur", { flag = "blur", default = true, callback = function(v) look.blur = v apply_blur() end })
fx_sec.add_slider("Blur power", { flag = "blur_pct", min = 0, max = 100, step = 5, suffix = "%", default = 40,
	callback = function(v) look.blur_pct = v apply_blur() end })


-- ================================================================ server
local SERVER_FILE = "AstralicServer.txt"
local files_ok = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
local store = env.astralic_server or {}
if files_ok then
	pcall(function()
		if isfile(SERVER_FILE) then store = HttpService:JSONDecode(readfile(SERVER_FILE)) end
	end)
end
if type(store) ~= "table" then store = {} end
env.astralic_server = store
local function persist()
	if files_ok then
		pcall(function() writefile(SERVER_FILE, HttpService:JSONEncode(store)) end)
	end
end

local server_sec = server_tab.add_section("Server", "left")
local region_sec = server_tab.add_section("Region", "right")
local ping_info = server_sec.add_info("Ping", "...")
local jitter_info = server_sec.add_info("Jitter", "...")
server_sec.add_info("Region", tostring(Workspace:GetAttribute("ServerRegion") or "hidden"))

local function teleport(job)
	window.notify("teleporting...")
	if not pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, job, player) end) then
		window.notify("teleport failed")
	end
end
local function hop()
	local ok, res = pcall(function()
		return HttpService:JSONDecode(game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId
			.. "/servers/Public?sortOrder=Desc&excludeFullGames=true&limit=100"))
	end)
	if not ok or type(res) ~= "table" or type(res.data) ~= "table" then
		window.notify("server list unavailable")
		return
	end
	local visited = type(store.visited) == "table" and store.visited or {}
	table.insert(visited, game.JobId)
	while #visited > 40 do table.remove(visited, 1) end
	local list = {}
	for _, s in ipairs(res.data) do
		if not table.find(visited, s.id) and (s.playing or 0) < (s.maxPlayers or 0) then
			table.insert(list, s)
		end
	end
	table.sort(list, function(a, b) return (a.ping or 9999) < (b.ping or 9999) end)
	store.visited = #list > 0 and visited or {}
	persist()
	if list[1] then
		teleport(list[math.random(math.min(#list, 5))].id)
	else
		window.notify("no new servers, press again")
	end
end
server_sec.add_buttons({
	{ text = "Server hop", callback = hop },
	{ text = "My best", callback = function()
		local best = store.best
		if type(best) ~= "table" or best.place ~= game.PlaceId then
			window.notify("no saved server yet")
		elseif best.job == game.JobId then
			window.notify("you are on your best server")
		else
			teleport(best.job)
		end
	end },
})
window.track(TeleportService.TeleportInitFailed:Connect(function(who)
	if who == player then window.notify("teleport failed, try again") end
end))

-- estimate only: times a request to an Amazon server in that area, not a Roblox server
local REGIONS = { { "EU Frankfurt", "eu-central-1" }, { "EU London", "eu-west-2" }, { "US East", "us-east-1" },
	{ "US West", "us-west-1" }, { "Asia Singapore", "ap-southeast-1" } }
local rows = {}
for i, r in ipairs(REGIONS) do rows[i] = region_sec.add_info(r[1], "--") end
local testing = false
region_sec.add_buttons({ { text = "Test ping", callback = function()
	if testing then return end
	testing = true
	for i, r in ipairs(REGIONS) do
		rows[i].set("...")
		local best
		for _ = 1, 3 do
			local t = os.clock()
			if pcall(function() game:HttpGet("https://dynamodb." .. r[2] .. ".amazonaws.com/ping") end) then
				best = math.min(best or math.huge, (os.clock() - t) * 1000)
			end
		end
		rows[i].set(best and ("~" .. math.floor(best) .. " ms") or "unavailable")
	end
	testing = false
end } })

-- measures the real ping here and remembers the fastest, steadiest server
task.spawn(function()
	local samples, recorded = {}, false
	while env.astralic_ui == window do
		task.wait(1)
		local ok, ms = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
		if ok then
			table.insert(samples, ms)
			if #samples > 20 then table.remove(samples, 1) end
			local sum, lo, hi = 0, math.huge, 0
			for _, v in ipairs(samples) do sum, lo, hi = sum + v, math.min(lo, v), math.max(hi, v) end
			local avg = sum / #samples
			ping_info.set(math.floor(avg) .. " ms")
			jitter_info.set(math.floor(hi - lo) .. " ms")
			if #samples == 20 and not recorded then
				recorded = true
				local score, best = avg + (hi - lo) * 0.5, store.best
				if type(best) ~= "table" or best.place ~= game.PlaceId or score < best.score then
					store.best = { place = game.PlaceId, job = game.JobId, score = score }
					persist()
				end
			end
		end
	end
end)

-- ================================================================ configs
local cfg_sec = config_tab.add_section("Config", "left")
local act_sec = config_tab.add_section("Actions", "right")
local cfg_input = cfg_sec.add_input("New name", { placeholder = "my config", max_length = 24 })
local cfg_picker = cfg_sec.add_picker("Saved", {
	get_items = function() return window.list_configs() end,
	get_text = function() return window.config_name end,
	on_pick = function(name) window.select_config(name) end,
})
local auto_toggle
auto_toggle = cfg_sec.add_toggle("Auto-load", { flag = "autoload", transient = true, default = false, callback = function(v)
	if v and not window.config_exists(window.config_name) then
		window.notify("save the config first")
		auto_toggle.set(false, true)
		return
	end
	window.set_autoload(v and window.config_name or nil)
end })
local function sync_config()
	cfg_picker.refresh()
	auto_toggle.set(window.get_autoload() == window.config_name, true)
end
window.on_config_change(sync_config)
act_sec.add_buttons({
	{ text = "Save", callback = function()
		local typed = cfg_input.get()
		if window.save_config(typed ~= "" and typed or nil) then
			cfg_input.set("")
			sync_config()
		end
	end },
	{ text = "Load", callback = function() window.load_config() end },
	{ text = "Delete", confirm = true, callback = function()
		window.delete_config()
		sync_config()
	end },
})
act_sec.add_buttons({ { text = "Reset all", confirm = true, callback = function()
	for flag, element in pairs(window.elements) do
		if flag ~= "autoload" and element.default ~= nil then element.set(element.default) end
	end
	window.reset_view()
end } })

-- ================================================================ menu key + logo
local key_button
local key_value = add_value("menu_key", "RightShift", function(v)
	local ok, code = pcall(function() return Enum.KeyCode[v] end)
	if ok and code then window.toggle_key = code end
	if key_button then key_button.Text = v end
end)
key_button = main_sec.add_key("Menu key", {
	get = function() return window.flags.menu_key end,
	set = function(code) key_value.set(code.Name) end,
})
local logo_picker
local logo_value = add_value("logo", "Black hole", function(v)
	set_logo(v)
	if logo_picker then logo_picker.refresh() end
end)
logo_picker = main_sec.add_picker("Logo", {
	get_items = function() return LOGO_ORDER end,
	get_text = function() return window.flags.logo end,
	on_pick = logo_value.set,
})

-- ================================================================ visuals
local cam_sec = visuals_tab.add_section("Camera", "left")
local game_fov = math.floor((Workspace.CurrentCamera and Workspace.CurrentCamera.FieldOfView or 70) + 0.5)
local camera_fx = { stretch = false, fov = game_fov } -- the game's FOV is left alone until changed
cam_sec.add_toggle("Stretch 4:3", { flag = "stretch", default = false, callback = function(v) camera_fx.stretch = v end })
cam_sec.add_slider("FOV", { flag = "cam_fov", min = 1, max = 120, step = 1, default = game_fov, callback = function(v)
	if v == game_fov and camera_fx.fov ~= game_fov then Workspace.CurrentCamera.FieldOfView = game_fov end
	camera_fx.fov = v
end })
pcall(function() RunService:UnbindFromRenderStep("AstralicCamera") end)
RunService:BindToRenderStep("AstralicCamera", Enum.RenderPriority.Camera.Value + 1, function()
	local camera = Workspace.CurrentCamera
	if not camera then return end
	if camera_fx.fov ~= game_fov then camera.FieldOfView = camera_fx.fov end
	if camera_fx.stretch and camera.CameraType ~= Enum.CameraType.Scriptable then
		local view = camera.ViewportSize
		local squash = math.clamp((4 / 3) / (view.X / math.max(view.Y, 1)), 0.5, 1)
		camera.CFrame = camera.CFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, squash, 0, 0, 0, 1)
	end
end)
window.on_destroy(function()
	pcall(function() RunService:UnbindFromRenderStep("AstralicCamera") end)
	if camera_fx.fov ~= game_fov then Workspace.CurrentCamera.FieldOfView = game_fov end
end)

-- PCLD: a box where the server most likely has you right now (your own position, delayed by half the ping)
local pcld_sec = visuals_tab.add_section("PCLD", "right")
local ghost = new("BoxHandleAdornment", { Name = "AstralicPCLD", Adornee = Workspace.Terrain, AlwaysOnTop = true, ZIndex = 5,
	Transparency = 0.65, Size = Vector3.new(4, 5.5, 1.5), Color3 = Color3.new(1, 1, 1), Visible = false }, Workspace)
local pcld_on, history = false, {}
pcld_sec.add_toggle("PCLD", { flag = "pcld", default = false, callback = function(v)
	pcld_on, history = v, {}
	ghost.Visible = false
end })
local pcld_info = pcld_sec.add_info("Delay", "--")
window.track(RunService.Heartbeat:Connect(function()
	if not pcld_on then return end
	local character = player.Character
	local part = character and character:FindFirstChild("HumanoidRootPart")
	if not part then
		history, ghost.Visible = {}, false
		return
	end
	local now = os.clock()
	table.insert(history, { now, part.CFrame })
	local ok, ping = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
	local delay = ok and ping / 2000 or 0.05
	while #history > 1 and history[2][1] <= now - delay do table.remove(history, 1) end
	ghost.CFrame = history[1][2] * CFrame.new(0, -0.25, 0)
	ghost.Color3 = glow.color:Lerp(Color3.new(1, 1, 1), 0.35)
	ghost.Visible = true
	pcld_info.set(math.floor(delay * 1000) .. " ms")
end))
window.on_destroy(function() ghost:Destroy() end)

-- ================================================================ gradients for GUI and text (the three dots next to UI)
local fx_tab = window.add_tab("Menu", "Gradient", "image")
fx_tab.floating, fx_tab.home = true, fx_tab
fx_tab.button.Visible = false
local panel = new("TextButton", { Name = "GradientPanel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(620, 460), BackgroundColor3 = THEME.window, BorderSizePixel = 0, Text = "", AutoButtonColor = false,
	ZIndex = 20, Visible = false }, window.root)
new("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)
border(panel, THEME.stroke, 1.3, 0)
new("TextLabel", { Position = UDim2.fromOffset(20, 12), Size = UDim2.fromOffset(300, 22), BackgroundTransparency = 1, Text = "UI gradient",
	Font = THEME.bold, TextSize = 14, TextColor3 = THEME.text, TextXAlignment = Enum.TextXAlignment.Left }, panel)
local panel_body = new("Frame", { Position = UDim2.fromOffset(10, 46), Size = UDim2.new(1, -20, 1, -54), BackgroundTransparency = 1, ClipsDescendants = true }, panel)
fx_tab.page.Parent = panel_body
fx_tab.page.Visible = true
local panel_scale = new("UIScale", {}, panel)
local function show_panel(on)
	window.close_popup()
	if on then
		panel.Visible = true
		panel_scale.Scale = 0.9
		tween(panel_scale, { Scale = 1 }, 0.2)
	else
		tween(panel_scale, { Scale = 0.9 }, 0.15)
		task.delay(0.15, function() panel.Visible = false end)
	end
end
-- close button drawn from two bars (the font has no cross symbol)
local panel_close = new("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10), Size = UDim2.fromOffset(28, 28),
	BackgroundColor3 = THEME.field, BorderSizePixel = 0, Text = "" }, panel)
new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, panel_close)
for _, turn in ipairs({ 45, -45 }) do
	new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(13, 2), Rotation = turn,
		BackgroundColor3 = THEME.text, BorderSizePixel = 0 }, panel_close)
end
window.track(panel_close.MouseButton1Click:Connect(function() show_panel(false) end))

local dots_button = new("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(30, 18),
	BackgroundTransparency = 1, Text = "" }, color_sec.header)
local dots = make_dots(dots_button, THEME.text)
dots.AnchorPoint = Vector2.new(0.5, 0.5)
dots.Position = UDim2.fromScale(0.5, 0.5)
dots.Rotation = 90
window.track(dots_button.MouseButton1Click:Connect(function() show_panel(not panel.Visible) end))

local ANGLE = { Down = 90, Diagonal = 45, Right = 0 }
local TEXT_CLASS = { TextLabel = true, TextButton = true, TextBox = true }
local painted, watched = {}, {}
local text_fx = { on = false, shimmer = false, speed = 100, count = 2, dir = "Down", phase = 0,
	colors = { Color3.fromRGB(120, 170, 255), Color3.fromRGB(190, 130, 255), Color3.fromRGB(255, 130, 200) } }
local gui_fx = { on = false, shimmer = false, speed = 100, count = 2, dir = "Down", phase = 0, power = 25,
	colors = { Color3.fromRGB(58, 96, 205), Color3.fromRGB(130, 60, 200), Color3.fromRGB(30, 170, 190) } }

local function mix(fx, t) -- color at t on the looping strip of chosen colors
	local n = fx.count
	if n == 1 then
		return fx.colors[1]:Lerp(Color3.new(1, 1, 1), 0.5 - 0.5 * math.cos(t * math.pi * 2))
	end
	local at = t * n
	local i = math.floor(at)
	return fx.colors[i % n + 1]:Lerp(fx.colors[(i + 1) % n + 1], at - i)
end
local function sequence(fx)
	local keys = {}
	if fx.shimmer then
		for k = 0, 6 do
			table.insert(keys, ColorSequenceKeypoint.new(k / 6, mix(fx, (k / 6 - fx.phase) % 1)))
		end
	else
		local n = math.max(fx.count, 2)
		for i = 1, n do
			table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (n - 1), fx.colors[math.min(i, fx.count)]))
		end
	end
	return ColorSequence.new(keys)
end

local gui_layer = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 0, Visible = false }, window.cosmos)
new("UICorner", { CornerRadius = UDim.new(0, 10) }, gui_layer)
local gui_gradient = new("UIGradient", {}, gui_layer)
local function refresh_gui()
	gui_layer.Visible = gui_fx.on
	gui_layer.BackgroundTransparency = 1 - gui_fx.power / 100
	gui_gradient.Color = sequence(gui_fx)
	gui_gradient.Rotation = ANGLE[gui_fx.dir]
end

local function refresh_text()
	local colors = sequence(text_fx)
	for obj, gradient in pairs(painted) do
		if gradient.Parent then
			gradient.Color = colors
			gradient.Rotation = ANGLE[text_fx.dir]
		else
			painted[obj] = nil
		end
	end
end
local function paint(obj)
	if not text_fx.on or painted[obj] then return end
	local is_text = TEXT_CLASS[obj.ClassName] and obj.BackgroundTransparency >= 0.99
	if (is_text or table.find(logo_images, obj)) and not obj:FindFirstChildOfClass("UIGradient") then
		painted[obj] = new("UIGradient", { Color = sequence(text_fx), Rotation = ANGLE[text_fx.dir] }, obj)
	end
end
local function paint_all()
	for _, container in ipairs(watched) do
		for _, obj in ipairs(container:GetDescendants()) do paint(obj) end
	end
end
function window.watch_text(container)
	table.insert(watched, container)
	window.track(container.DescendantAdded:Connect(paint))
	paint_all()
end
local function set_text(on)
	text_fx.on = on
	if on then
		paint_all()
		refresh_text()
	else
		for obj, gradient in pairs(painted) do
			gradient:Destroy()
			painted[obj] = nil
		end
	end
end

-- the same set of controls for both gradients
local function gradient_controls(title, side, fx, flags, refresh, set_on)
	local section = fx_tab.add_section(title, side)
	section.add_toggle(flags.on_label, { flag = flags.on, default = false, callback = set_on })
	section.add_slider("Colors", { flag = flags.count, min = 1, max = 3, step = 1, default = 2,
		callback = function(v) fx.count = v refresh() end })
	for i = 1, 3 do
		section.add_color("Color " .. i, { flag = flags.color .. i, default = fx.colors[i],
			callback = function(c) fx.colors[i] = c refresh() end })
	end
	section.add_toggle("Shimmer", { flag = flags.shimmer, default = false, callback = function(v)
		fx.shimmer = v
		if v and not fx.on then window.elements[flags.on].set(true) end
		refresh()
	end })
	section.add_slider("Speed", { flag = flags.speed, min = 0, max = 300, step = 5, suffix = "%", default = 100,
		callback = function(v) fx.speed = v end })
	local picker
	local value = add_value(flags.dir, "Down", function(v)
		if ANGLE[v] then
			fx.dir = v
			refresh()
			if picker then picker.refresh() end
		end
	end)
	picker = section.add_picker("Direction", {
		get_items = function() return { "Down", "Diagonal", "Right" } end,
		get_text = function() return window.flags[flags.dir] end,
		on_pick = value.set,
	})
	return section
end
gradient_controls("Text", "left", text_fx, { on_label = "Colored text", on = "text_fx", count = "color_count", color = "text_c",
	shimmer = "shimmer", speed = "shimmer_speed", dir = "text_dir" }, refresh_text, set_text)
local gui_section = gradient_controls("GUI", "right", gui_fx, { on_label = "GUI gradient", on = "gui_fx", count = "gui_count", color = "gui_c",
	shimmer = "gui_shimmer", speed = "gui_speed", dir = "gui_dir" }, refresh_gui, function(v) gui_fx.on = v refresh_gui() end)
gui_section.add_slider("Strength", { flag = "gui_power", min = 5, max = 80, step = 5, suffix = "%", default = 25,
	callback = function(v) gui_fx.power = v refresh_gui() end })

local since = 0
window.track(RunService.RenderStepped:Connect(function(dt)
	since += dt
	if since < 1 / 30 then return end
	for _, fx in ipairs({ text_fx, gui_fx }) do
		if fx.on and fx.shimmer then
			fx.phase = (fx.phase + since * 0.35 * fx.speed / 100) % 1
			if fx == text_fx then refresh_text() else refresh_gui() end
		end
	end
	since = 0
end))
window.watch_text(window.gui)

-- ================================================================ top bar
window.hud.Visible = false
local TextService = game:GetService("TextService")
local BAR_H = 30
local bar_glow = { color = glow.color, size = 25, power = glow.power }
local bar = new("Frame", { Name = "AstralicBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6),
	Size = UDim2.fromOffset(440, BAR_H), BackgroundColor3 = THEME.window, BackgroundTransparency = 0.05, BorderSizePixel = 0 }, window.gui)
new("UICorner", { CornerRadius = UDim.new(0, 10) }, bar)
local bar_glow_update = make_glow(bar, bar_glow)
local bar_mark = make_crosshair(bar, 18)
bar_mark.Position = UDim2.fromOffset(12, 6)
local bar_title = new("TextButton", { Position = UDim2.fromOffset(40, 0), Size = UDim2.fromOffset(110, BAR_H), BackgroundTransparency = 1,
	Text = DEFAULT_NAME, Font = THEME.bold, TextSize = 13, TextColor3 = THEME.text, TextXAlignment = Enum.TextXAlignment.Left }, bar)
local bar_line = new("Frame", { Size = UDim2.fromOffset(1, 16), BackgroundColor3 = THEME.stroke, BorderSizePixel = 0 }, bar)
local bar_stats = new("TextButton", { Size = UDim2.fromOffset(270, BAR_H), BackgroundTransparency = 1, RichText = true, AutoButtonColor = false,
	Text = "", Font = THEME.mono, TextSize = 11, TextColor3 = THEME.text }, bar)
local bar_scale = new("UIScale", {}, bar)
local bar_width = 440
local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
if touch then
	-- keep clear of Roblox's own buttons on phones
	bar.AnchorPoint = Vector2.new(1, 0)
	bar.Position = UDim2.new(1, -12, 0, 6)
end
function window.on_name(name)
	bar_title.Text = name
	local width = TextService:GetTextSize(name, 13, THEME.bold, Vector2.new(1000, 100)).X + 6
	bar_title.Size = UDim2.fromOffset(width, BAR_H)
	bar_line.Position = UDim2.fromOffset(40 + width + 8, 7)
	bar_stats.Position = UDim2.fromOffset(40 + width + 14, 0)
	bar_width = 40 + width + 14 + 270 + 6
	bar.Size = UDim2.fromOffset(bar_width, BAR_H)
	local view = Workspace.CurrentCamera.ViewportSize
	bar_scale.Scale = math.clamp((view.X - 24 - (touch and 300 or 0)) / bar_width, 0.6, 1)
end
window.on_name(DEFAULT_NAME)
function window.on_glow()
	bar_glow.color, bar_glow.power = glow.color, glow.power
	bar_glow_update()
end
window.make_draggable(bar_stats, bar)
local held_at
window.track(bar_title.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then held_at = os.clock() end
end))
-- tap the name: show or hide; hold 0.8 s: bring a lost window back
window.track(bar_title.MouseButton1Click:Connect(function()
	if held_at and os.clock() - held_at > 0.8 then window.reset_view() else window.toggle() end
	held_at = nil
end))
local frames, last = 0, os.clock()
window.track(RunService.RenderStepped:Connect(function()
	frames += 1
	local passed = os.clock() - last
	if passed < 0.5 then return end
	local fps = math.floor(frames / passed + 0.5)
	frames, last = 0, os.clock()
	local ok, ping = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
	bar_stats.Text = string.format('<font color="#86869a">SERVER</font> %d/%d   <font color="#86869a">PING</font> %s ms   <font color="#86869a">FPS</font> %d',
		#Players:GetPlayers(), Players.MaxPlayers, ok and tostring(math.floor(ping)) or "--", fps)
end))

act_sec.add_info("by: @zoxamo.", "")
apply_look()
apply_glow()
window.run_autoload()
sync_config()

-- ================================================================ key window (loader style, white glow, smooth animations)
local RED, GREEN = Color3.fromRGB(255, 92, 104), Color3.fromRGB(84, 220, 140)
local W = Color3.new(1, 1, 1)
local GATE_GLOW = { color = W, size = 20, power = 40 } -- the key window has its own white glow
window.blur.Size = 24
local gate_gui = new("ScreenGui", { Name = "AstralicKey", ResetOnSpawn = false, IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 1001 }, window.gui.Parent)
window.on_destroy(function() gate_gui:Destroy() end)
local backdrop = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0 }, gate_gui)
local gate = new("Frame", { Size = UDim2.fromOffset(540, 270), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1 }, gate_gui)
local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
local fit = math.clamp(math.min((viewport.X - 60) / 540, (viewport.Y - 80) / 270), 0.5, 1.15) * 0.85
local gate_scale = new("UIScale", { Scale = fit * 0.82 }, gate)
make_glow(gate, GATE_GLOW)()
local function round(obj, radius)
	new("UICorner", { CornerRadius = UDim.new(0, radius) }, obj)
end
local card = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = THEME.window, BorderSizePixel = 0, ClipsDescendants = true }, gate)
round(card, 10)
for _ = 1, 22 do
	local size = math.random(2, 4)
	local flake = new("Frame", { Size = UDim2.fromOffset(size, size), Position = UDim2.fromScale(math.random(), -0.05), BackgroundColor3 = W,
		BackgroundTransparency = 0.6, BorderSizePixel = 0 }, card)
	round(flake, 2)
	TweenService:Create(flake, TweenInfo.new(5 + math.random() * 5, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, math.random() * 4),
		{ Position = UDim2.fromScale(math.random(), 1.05) }):Play()
end
local function frame(parent, x, y, w, h, color, radius, alpha)
	local obj = new("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = color,
		BackgroundTransparency = alpha or 0, BorderSizePixel = 0 }, parent)
	if radius then round(obj, radius) end
	return obj
end
local function label(parent, text, x, y, w, h, size, color, font, align)
	return new("TextLabel", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, Text = text,
		TextSize = size, TextColor3 = color, Font = font or THEME.font, TextXAlignment = align or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd }, parent)
end
local function button(parent, text, x, y, w, h, back, color)
	local obj = new("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), BackgroundColor3 = back, Text = text,
		TextColor3 = color, Font = THEME.bold, TextSize = 13, AutoButtonColor = true, BorderSizePixel = 0 }, parent)
	round(obj, h / 2)
	-- grows a little under the cursor, sinks when pressed
	local scale = new("UIScale", {}, obj)
	local function to(value)
		tween(scale, { Scale = value }, 0.18)
	end
	window.track(obj.MouseEnter:Connect(function() to(1.03) end))
	window.track(obj.MouseLeave:Connect(function() to(1) end))
	window.track(obj.MouseButton1Down:Connect(function() to(0.95) end))
	window.track(obj.MouseButton1Up:Connect(function() to(1) end))
	return obj
end

-- fades a whole branch in or out, remembering each part's own transparency
local FADE = {
	Frame = { "BackgroundTransparency" },
	TextLabel = { "BackgroundTransparency", "TextTransparency" },
	TextButton = { "BackgroundTransparency", "TextTransparency" },
	TextBox = { "BackgroundTransparency", "TextTransparency" },
	ImageLabel = { "BackgroundTransparency", "ImageTransparency" },
	UIStroke = { "Transparency" },
}
local own_alpha = {}
local function fade(obj, show, duration, delay)
	local parts = obj:GetDescendants()
	table.insert(parts, obj)
	for _, part in ipairs(parts) do
		for _, prop in ipairs(FADE[part.ClassName] or {}) do
			own_alpha[part] = own_alpha[part] or {}
			if own_alpha[part][prop] == nil then own_alpha[part][prop] = part[prop] end
			local target = show and own_alpha[part][prop] or 1
			if show then part[prop] = 1 end
			TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay or 0),
				{ [prop] = target }):Play()
		end
	end
end

-- left panel: brand and player
local side = frame(card, 10, 10, 194, 250, THEME.card, 8, 0.2)
glass_edge(side, 1)
local ring = frame(side, 59, 34, 76, 76, THEME.field, 38)
border(ring, W, 2, 0.15)
local mark = make_crosshair(ring, 56)
mark.AnchorPoint = Vector2.new(0.5, 0.5)
mark.Position = UDim2.fromScale(0.5, 0.5)
TweenService:Create(mark, TweenInfo.new(2.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Position = UDim2.new(0.5, 0, 0.5, -4) }):Play()
local first, rest = window.flags.gui_name:match("^(%S+)%s*(.*)$")
label(side, first:upper(), 10, 122, 174, 26, 22, THEME.text, THEME.bold, Enum.TextXAlignment.Center)
label(side, rest, 10, 148, 174, 16, 12, THEME.sub, nil, Enum.TextXAlignment.Center)
label(side, "v" .. window.version .. "  •  Lifetime", 10, 172, 174, 16, 11, THEME.sub, nil, Enum.TextXAlignment.Center)
frame(side, 16, 194, 162, 1, THEME.stroke)
local avatar = new("ImageLabel", { Position = UDim2.fromOffset(16, 204), Size = UDim2.fromOffset(36, 36), BackgroundColor3 = THEME.field,
	Image = "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150", BorderSizePixel = 0 }, side)
round(avatar, 18)
label(side, player.DisplayName, 62, 206, 120, 16, 13, THEME.text, THEME.bold)
label(side, "@" .. player.Name, 62, 224, 120, 14, 11, THEME.sub)

-- right panel: key form
local close = button(card, "", 500, 12, 28, 28, THEME.field, THEME.sub)
for _, turn in ipairs({ 45, -45 }) do -- a drawn cross: the font has no cross symbol
	local bar_line = frame(close, 0, 0, 12, 2, THEME.text, 1)
	bar_line.AnchorPoint, bar_line.Position, bar_line.Rotation = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), turn
end
local title = label(card, "Приветствую!", 230, 24, 250, 30, 24, THEME.text, THEME.bold)
local welcome = label(card, "С возвращением, " .. player.DisplayName, 230, 54, 290, 18, 12, THEME.sub)
local field = frame(card, 230, 86, 290, 42, THEME.field, 21)
local field_stroke = border(field, THEME.stroke, 1.3, 0)
local head = frame(field, 18, 16, 10, 10, THEME.field, 5, 1)
border(head, THEME.sub, 2, 0)
frame(field, 30, 20, 13, 2, THEME.sub)
frame(field, 37, 22, 2, 4, THEME.sub)
frame(field, 41, 22, 2, 3, THEME.sub)
local key_box = new("TextBox", { Position = UDim2.fromOffset(54, 0), Size = UDim2.new(1, -68, 1, 0), BackgroundTransparency = 1, Text = "",
	PlaceholderText = "", PlaceholderColor3 = THEME.sub, TextColor3 = THEME.text, Font = THEME.font, TextSize = 14,
	ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left }, field)
local enter = button(card, "Войти", 230, 140, 290, 30, THEME.text, THEME.window)
local glows = {}
for _, layer in ipairs({ { 4, 0.86 }, { 9, 0.94 } }) do
	local halo = frame(card, 230, 180, 290, 28, W, 14, 1)
	border(halo, W, layer[1], layer[2])
	table.insert(glows, halo)
end
local get_key = button(card, "Получить ключ", 230, 180, 290, 28, Color3.new(0, 0, 0), W)
border(get_key, W, 1.4, 0.05)
local status = new("TextBox", { Position = UDim2.fromOffset(230, 216), Size = UDim2.fromOffset(290, 18), BackgroundTransparency = 1, Text = "",
	TextColor3 = THEME.sub, Font = THEME.font, TextSize = 11, TextEditable = false, ClearTextOnFocus = false }, card)
local bar = frame(card, 250, 244, 250, 3, THEME.field, 2)
bar.Visible = false
local fill = frame(bar, 0, 0, 0, 3, W, 2)

local function normalize(text)
	return (text:upper():gsub("%s", ""))
end
local function say(text, color)
	status.Text = text
	status.TextColor3 = color
	status.TextTransparency = 1
	tween(status, { TextTransparency = 0 }, 0.3)
end
local function paint_field(color)
	tween(field_stroke, { Color = color }, 0.25)
end
local busy = false
local function submit()
	if busy or not window.locked then return end
	if normalize(key_box.Text) ~= normalize(KEY) then
		say("Неверный ключ", RED)
		paint_field(RED)
		task.spawn(function()
			for _, dx in ipairs({ -10, 9, -6, 4, 0 }) do
				tween(field, { Position = UDim2.fromOffset(230 + dx, 86) }, 0.05)
				task.wait(0.05)
			end
		end)
		return
	end
	busy = true
	say("Ключ принят", GREEN)
	paint_field(GREEN)
	bar.Visible = true
	fade(bar, true, 0.3)
	tween(fill, { Size = UDim2.fromOffset(250, 3) }, 1.4)
	task.spawn(function()
		task.wait(0.6)
		say("Загрузка интерфейса…", THEME.sub)
		task.wait(0.9)
		fade(gate, false, 0.35)
		tween(gate_scale, { Scale = fit * 0.9 }, 0.35)
		tween(backdrop, { BackgroundTransparency = 1 }, 0.45)
		task.wait(0.45)
		gate_gui:Destroy()
		window.set_visible(false, true)
		window.locked = false
		window.gui.Enabled = true
		window.set_visible(true)
		apply_blur()
		window.notify("loaded")
	end)
end
window.track(enter.MouseButton1Click:Connect(submit))
window.track(close.MouseButton1Click:Connect(function()
	fade(gate, false, 0.25)
	tween(gate_scale, { Scale = fit * 0.9 }, 0.25)
	tween(backdrop, { BackgroundTransparency = 1 }, 0.25)
	task.delay(0.3, window.destroy)
end))
window.track(key_box.Focused:Connect(function() paint_field(W) end))
window.track(key_box.FocusLost:Connect(function(pressed_enter)
	paint_field(THEME.stroke)
	if pressed_enter then submit() end
end))
window.track(get_key.MouseButton1Click:Connect(function()
	local ok = pcall(function() setclipboard(KEY_LINK) end)
	say(ok and "Ссылка скопирована, открой в браузере" or KEY_LINK, THEME.sub)
end))

window.watch_text(gate_gui) -- before the fade, while backgrounds are solid

-- entrance: the card fades in, then its parts rise one after another
local function rise(obj, delay, dx, dy)
	local home = obj.Position
	obj.Position = home + UDim2.fromOffset(dx, dy)
	TweenService:Create(obj, TweenInfo.new(0.6, Enum.EasingStyle.Quart, Enum.EasingDirection.Out, 0, false, delay), { Position = home }):Play()
	fade(obj, true, 0.5, delay)
end
card.BackgroundTransparency = 1
tween(card, { BackgroundTransparency = 0 }, 0.6)
tween(backdrop, { BackgroundTransparency = 0.35 }, 1.2)
TweenService:Create(gate_scale, TweenInfo.new(0.9, Enum.EasingStyle.Quint), { Scale = fit }):Play()
for _, layer in ipairs(gate:GetChildren()) do
	if layer ~= card and layer.ClassName == "Frame" then fade(layer, true, 0.9, 0.2) end
end
rise(side, 0.2, -28, 0)
rise(close, 0.3, 0, -10)
for i, group in ipairs({ { title }, { welcome }, { field }, { enter }, { get_key, glows[1], glows[2] } }) do
	for _, obj in ipairs(group) do rise(obj, 0.3 + i * 0.1, 0, 16) end
end
task.spawn(function()
	task.wait(1.3)
	local prompt = "Введите ключ…"
	for i = 1, utf8.len(prompt) do
		if not window.locked or busy then return end
		key_box.PlaceholderText = prompt:sub(1, utf8.offset(prompt, i + 1) - 1) .. "|"
		task.wait(0.1 + math.random() * 0.14) -- uneven pace, like a person typing
	end
	local cursor = true
	while window.locked and env.astralic_ui == window do
		task.wait(0.5)
		cursor = not cursor
		key_box.PlaceholderText = prompt .. (cursor and "|" or " ")
	end
end)
