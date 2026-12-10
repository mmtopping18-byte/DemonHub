-- ===== CONFIG =====
local LOADER_URL  = "https://cdn.luaprotect.dev/u/1e1cc5/lAuMLb6Dzu88p4Bj"
local GET_KEY_URL = "https://discord.gg/jZJEsQfuhs"
local HUB_NAME    = "Demonic Hub"
local SAVE_FILE   = "DemonicHub_Key.txt"

local THEME = {
	Bg1     = Color3.fromRGB(22, 10, 16),   -- card top
	Bg2     = Color3.fromRGB(8, 6, 12),     -- card bottom
	Accent1 = Color3.fromRGB(255, 40, 70),  -- demon red
	Accent2 = Color3.fromRGB(150, 40, 255), -- purple
	Accent3 = Color3.fromRGB(255, 140, 40), -- ember orange
	Text    = Color3.fromRGB(245, 238, 245),
	SubText = Color3.fromRGB(150, 138, 155),
	Field   = Color3.fromRGB(26, 18, 28),
	Line    = Color3.fromRGB(62, 44, 66),
	Error   = Color3.fromRGB(255, 90, 90),
	Success = Color3.fromRGB(90, 255, 140),
}
-- ==================

local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local LogService = game:GetService("LogService")

-- Opens the Discord invite in the player's Discord app (they still click "Join").
-- Returns true if Discord picked it up.
local function openDiscordInvite()
	local req = request or http_request or (syn and syn.request) or (http and http.request)
	if not req then return false end
	local code = GET_KEY_URL:match("discord%.gg/([%w%-]+)") or GET_KEY_URL:match("invite/([%w%-]+)")
	if not code then return false end
	local body = HttpService:JSONEncode({
		cmd = "INVITE_BROWSER",
		nonce = HttpService:GenerateGUID(false),
		args = { code = code },
	})
	for port = 6463, 6472 do
		local ok, res = pcall(req, {
			Url = "http://127.0.0.1:" .. port .. "/rpc?v=1",
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json", ["Origin"] = "https://discord.com" },
			Body = body,
		})
		if ok and res and res.StatusCode == 200 then return true end
	end
	return false
end

-- Messages between this loader and the protected script (all in getgenv()):
--   DemonicHub_FromLoader  loader is showing the messages, so the script shows no pop-ups
--   DemonicHub_Checking    script has started checking the key
--   DemonicHub_KeyOK       key accepted        DemonicHub_KeyInvalid  key refused
--   DemonicHub_Go          loader is done; the script may open its window
local function resetFlags()
	local env = getgenv()
	env.DemonicHub_FromLoader = true
	env.DemonicHub_Checking = nil
	env.DemonicHub_KeyOK = nil
	env.DemonicHub_KeyInvalid = nil
	env.DemonicHub_Go = nil
end

local function runHub(key)
	getgenv().script_key = key
	local ok, err = pcall(function()
		loadstring(game:HttpGet(LOADER_URL))()
	end)
	if not ok then warn("[" .. HUB_NAME .. "] Failed to load: " .. tostring(err)) end
end

-- LuaProtect prints why it refused a run ("[LuaProtect] ..."). These turn that
-- message into the text shown on the key box. keyProblem = the key itself is bad.
local ALREADY_LOADED = "Already loaded in this server. Rejoin the game to load it again."
local LP_REASONS = {
	{ "already executed",          ALREADY_LOADED, false },
	{ "newer executor run",        ALREADY_LOADED, false },
	{ "key has expired",           "Key Expired", true },
	{ "revoked",                   "Key Revoked", true },
	{ "key was paused",            "Key Paused (used on too many accounts)", true },
	{ "locked to another device",  "Key is locked to another device", true },
	{ "not valid for this script", "Key Invalid", true },
	{ "not valid for this service", "Key Invalid", true },
	{ "needs a key",               "Key Invalid", true },
	{ "invalid key",               "Key Invalid", true },
	{ "does not exist",            "Key Invalid", true },
	{ "no key set",                "Key Invalid", true },
	{ "too many key attempts",     "Too many tries. Wait a few minutes.", false },
	{ "under maintenance",         "Script is under maintenance", false },
	{ "banned",                    "You are banned from this script", false },
	{ "could not connect",         "Couldn't reach the key server. Try again.", false },
	{ "no response",               "Couldn't reach the key server. Try again.", false },
	{ "could not be reached",      "Couldn't reach the key server. Try again.", false },
	{ "missing features",          "Your executor isn't supported", false },
}
local function lpReason(msg)
	local m = string.lower(tostring(msg))
	if not m:find("luaprotect", 1, true) then return nil end
	for _, r in ipairs(LP_REASONS) do
		if m:find(r[1], 1, true) then return r[2], r[3] end
	end
	return nil
end

-- Runs the protected script with this key and waits for the answer.
-- Returns true, or false + the text to show + whether the key itself is bad.
-- (The script sets DemonicHub_KeyOK for a real key and DemonicHub_KeyInvalid for a
-- made-up one. If LuaProtect refuses the key, the script never starts, so we read
-- LuaProtect's message instead, or give up after a while.)
-- Every try is written to DemonicHub_LoaderLog.txt (the key is shortened, never
-- written in full): LuaProtect's own messages and what the script answered.
local LOG_FILE = "DemonicHub_LoaderLog.txt"
local function writeLog(lines)
	pcall(function()
		if writefile then writefile(LOG_FILE, table.concat(lines, "\n")) end
	end)
end

local function tryKey(key, openRightAway)
	resetFlags()
	local env = getgenv()
	if openRightAway then env.DemonicHub_Go = true end
	local reason, keyProblem
	local t0 = os.clock()
	local shortKey = #key > 7 and (key:sub(1, 5) .. "..." .. key:sub(-2)) or "(short key)"
	local lines = { os.date("%Y-%m-%d %H:%M:%S") .. "  trying key " .. shortKey
		.. (openRightAway and " (saved key)" or " (typed)") }
	local function note(text)
		table.insert(lines, string.format("[%5.2fs] %s", os.clock() - t0, text))
		writeLog(lines)
	end
	local conn = LogService.MessageOut:Connect(function(msg)
		msg = tostring(msg)
		local low = string.lower(msg)
		if low:find("luaprotect", 1, true) or low:find("demonic", 1, true) then
			note(msg:sub(1, 300))
		end
		if not reason then reason, keyProblem = lpReason(msg) end
	end)
	local finished = false
	task.spawn(function()
		runHub(key)
		finished = true
	end)
	local waited, sinceFinished = 0, 0
	local started = false
	while not env.DemonicHub_KeyOK and not env.DemonicHub_KeyInvalid and not reason do
		local dt = task.wait(0.1)
		waited += dt
		if env.DemonicHub_Checking and not started then
			started = true
			note("the script started its key check")
		end
		if finished then sinceFinished += dt end
		if waited > 60 then break end
		-- LuaProtect has finished and the script never started its check: refused
		if sinceFinished > 25 and not env.DemonicHub_Checking then break end
	end
	conn:Disconnect()
	if env.DemonicHub_KeyOK then
		env.DemonicHub_Ran = true -- loaded once in this server
		note("RESULT: accepted (the script started)")
		return true
	end
	if env.DemonicHub_KeyInvalid then
		note("RESULT: Key Invalid (the script itself refused the key)")
		return false, "Key Invalid", true
	end
	if not reason and env.DemonicHub_Ran then
		note("RESULT: already loaded in this server")
		return false, ALREADY_LOADED, false
	end
	note("RESULT: " .. (reason and ("LuaProtect refused: " .. reason)
		or "Key Invalid (the script never started, and LuaProtect gave no reason I recognise)")
		.. string.format(" - waited %.0fs", waited))
	return false, reason or "Key Invalid", reason == nil or keyProblem
end

-- Auto-load ONLY if a lifetime key was saved.
-- (Your protected script saves the key itself, and only when LuaProtect says it's lifetime.)
local startMessage = ""
if isfile and isfile(SAVE_FILE) then
	local saved = readfile(SAVE_FILE)
	if saved and #saved > 0 then
		local ok, why, keyProblem = tryKey(saved, true) -- no key box to wait for
		if ok then return end
		if keyProblem then
			-- Saved key no longer works (revoked/deleted): forget it and ask for a new one.
			pcall(delfile, SAVE_FILE)
			startMessage = "Your saved key stopped working. Enter a new key."
		else
			startMessage = why
		end
	end
end

-- ================= UI =================
local function tween(obj, time, props, style, dir)
	local t = TweenService:Create(obj, TweenInfo.new(time, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = obj
	return c
end

local function accentSequence()
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, THEME.Accent1),
		ColorSequenceKeypoint.new(0.35, THEME.Accent2),
		ColorSequenceKeypoint.new(0.7, THEME.Accent3),
		ColorSequenceKeypoint.new(1, THEME.Accent1),
	})
end

local parent = (gethui and gethui()) or game:GetService("CoreGui")
local old = parent:FindFirstChild(HUB_NAME .. "_KeySystem")
if old then old:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = HUB_NAME .. "_KeySystem"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 999
gui.Parent = parent

local alive = true
local connections = {}
local function bind(c) table.insert(connections, c) return c end

-- Dark backdrop behind the box
local dim = Instance.new("Frame")
dim.Size = UDim2.fromScale(1, 1)
dim.BackgroundColor3 = Color3.new(0, 0, 0)
dim.BackgroundTransparency = 1
dim.BorderSizePixel = 0
dim.Parent = gui

-- Holder (dragged + scaled) -> glow layers + card
local holder = Instance.new("Frame")
holder.AnchorPoint = Vector2.new(0.5, 0.5)
holder.Position = UDim2.fromScale(0.5, 0.5)
holder.Size = UDim2.fromOffset(370, 226)
holder.BackgroundTransparency = 1
holder.Parent = gui
local holderScale = Instance.new("UIScale")
holderScale.Scale = 0.6
holderScale.Parent = holder

-- Smooth animated glow: many thin, very faint layers stacked so the light
-- fades out evenly from the border (no visible steps).
local GLOW_LAYERS = 6
local GLOW_SIZE = 6 -- how far the glow reaches, in pixels
local spinners = {}
local glowLayers = {}
for i = 1, GLOW_LAYERS do
	local pad = math.floor(i * GLOW_SIZE / GLOW_LAYERS + 0.5)
	local g = Instance.new("Frame")
	g.Size = UDim2.new(1, pad * 2, 1, pad * 2)
	g.Position = UDim2.fromOffset(-pad, -pad)
	g.BackgroundColor3 = Color3.new(1, 1, 1)
	g.BackgroundTransparency = 1
	g.BorderSizePixel = 0
	g.ZIndex = 1
	g.Parent = holder
	corner(g, 14 + pad)
	local grad = Instance.new("UIGradient")
	grad.Color = accentSequence()
	grad.Parent = g
	table.insert(spinners, grad)
	table.insert(glowLayers, g)
end

-- Card
local card = Instance.new("Frame")
card.Size = UDim2.fromScale(1, 1)
card.BackgroundColor3 = Color3.new(1, 1, 1)
card.BorderSizePixel = 0
card.ZIndex = 2
card.ClipsDescendants = true
card.Parent = holder
corner(card, 14)
local bgGrad = Instance.new("UIGradient")
bgGrad.Color = ColorSequence.new(THEME.Bg1, THEME.Bg2)
bgGrad.Rotation = 90
bgGrad.Parent = card

-- Animated gradient border
local stroke = Instance.new("UIStroke")
stroke.Thickness = 1.5
stroke.Color = Color3.new(1, 1, 1)
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
stroke.Parent = card
local strokeGrad = Instance.new("UIGradient")
strokeGrad.Color = accentSequence()
strokeGrad.Parent = stroke
table.insert(spinners, strokeGrad)

-- Bright light streaks racing around the border (sits on top of the card's edge)
local shine = Instance.new("Frame")
shine.Size = UDim2.fromScale(1, 1)
shine.BackgroundTransparency = 1
shine.ZIndex = 3
shine.Parent = holder
corner(shine, 14)
local shineStroke = Instance.new("UIStroke")
shineStroke.Thickness = 1.5
shineStroke.Color = Color3.new(1, 1, 1)
shineStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
shineStroke.Parent = shine
local shineGrad = Instance.new("UIGradient")
shineGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, THEME.Accent3),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 235, 220)),
	ColorSequenceKeypoint.new(1, THEME.Accent1),
})
-- Only a narrow band is visible: it crosses the border at two points = two streaks
shineGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.43, 1),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.57, 1),
	NumberSequenceKeypoint.new(1, 1),
})
shineGrad.Parent = shineStroke

-- Rising embers layer
local embers = Instance.new("Frame")
embers.Size = UDim2.fromScale(1, 1)
embers.BackgroundTransparency = 1
embers.ZIndex = 2
embers.Parent = card

-- Faint diagonal light sweep across the card
local sweep = Instance.new("Frame")
sweep.Size = UDim2.new(0, 70, 2, 0)
sweep.Position = UDim2.new(-0.4, 0, -0.5, 0)
sweep.Rotation = 20
sweep.BackgroundColor3 = Color3.new(1, 1, 1)
sweep.BorderSizePixel = 0
sweep.ZIndex = 2
sweep.Parent = card
local sweepGrad = Instance.new("UIGradient")
sweepGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5, 0.94),
	NumberSequenceKeypoint.new(1, 1),
})
sweepGrad.Parent = sweep

local function label(props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.ZIndex = 3
	l.Font = Enum.Font.Gotham
	l.TextColor3 = THEME.Text
	for k, v in pairs(props) do l[k] = v end
	l.Parent = props.Parent or card
	return l
end

-- Title with moving gradient
local title = label({
	Size = UDim2.new(1, -60, 0, 30),
	Position = UDim2.fromOffset(20, 16),
	Text = string.upper(HUB_NAME),
	Font = Enum.Font.GothamBlack,
	TextSize = 24,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextColor3 = Color3.new(1, 1, 1),
})
local titleGrad = Instance.new("UIGradient")
titleGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, THEME.Accent1),
	ColorSequenceKeypoint.new(0.5, THEME.Accent3),
	ColorSequenceKeypoint.new(1, THEME.Accent1),
})
titleGrad.Parent = title

label({
	Size = UDim2.new(1, -40, 0, 16),
	Position = UDim2.fromOffset(20, 46),
	Text = "KEY SYSTEM  •  Enter your key to continue",
	TextSize = 12,
	TextColor3 = THEME.SubText,
	TextXAlignment = Enum.TextXAlignment.Left,
})

-- Divider that fades out at the edges
local divider = Instance.new("Frame")
divider.Size = UDim2.new(1, -40, 0, 1)
divider.Position = UDim2.fromOffset(20, 72)
divider.BackgroundColor3 = THEME.Accent1
divider.BorderSizePixel = 0
divider.ZIndex = 3
divider.Parent = card
local divGrad = Instance.new("UIGradient")
divGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5, 0.2),
	NumberSequenceKeypoint.new(1, 1),
})
divGrad.Parent = divider

-- Close button
local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(28, 28)
close.Position = UDim2.new(1, -40, 0, 14)
close.BackgroundColor3 = THEME.Field
close.BackgroundTransparency = 0.3
close.Text = "×"
close.Font = Enum.Font.GothamBold
close.TextSize = 20
close.TextColor3 = THEME.SubText
close.AutoButtonColor = false
close.ZIndex = 3
close.Parent = card
corner(close, 8)

-- Key input field
local field = Instance.new("Frame")
field.Size = UDim2.new(1, -40, 0, 42)
field.Position = UDim2.fromOffset(20, 86)
field.BackgroundColor3 = THEME.Field
field.BorderSizePixel = 0
field.ZIndex = 3
field.Parent = card
corner(field, 9)
local fieldStroke = Instance.new("UIStroke")
fieldStroke.Color = THEME.Line
fieldStroke.Thickness = 1.2
fieldStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
fieldStroke.Parent = field

label({
	Parent = field,
	Size = UDim2.fromOffset(38, 42),
	Text = "🔑",
	TextSize = 16,
	ZIndex = 4,
})

local box = Instance.new("TextBox")
box.Size = UDim2.new(1, -48, 1, 0)
box.Position = UDim2.fromOffset(38, 0)
box.BackgroundTransparency = 1
box.PlaceholderText = "Paste your key here..."
box.PlaceholderColor3 = THEME.SubText
box.Text = ""
box.ClearTextOnFocus = false
box.Font = Enum.Font.GothamMedium
box.TextSize = 14
box.TextColor3 = THEME.Text
box.TextXAlignment = Enum.TextXAlignment.Left
box.ClipsDescendants = true
box.ZIndex = 4
box.Parent = field

-- Buttons
local function makeButton(text, xScale, xOffset, primary)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0.5, -25, 0, 38)
	b.Position = UDim2.new(xScale, xOffset, 0, 140)
	b.BackgroundColor3 = primary and Color3.new(1, 1, 1) or THEME.Field
	b.BorderSizePixel = 0
	b.Text = "" -- text lives in a child label so the button's gradient can't tint it
	b.AutoButtonColor = false
	b.ZIndex = 3
	b.Parent = card
	corner(b, 9)
	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.fromScale(1, 1)
	txt.BackgroundTransparency = 1
	txt.Text = text
	txt.Font = Enum.Font.GothamBold
	txt.TextSize = 14
	txt.TextColor3 = THEME.Text
	txt.TextStrokeTransparency = primary and 0.75 or 1
	txt.ZIndex = 4
	txt.Parent = b
	local s = Instance.new("UIScale")
	s.Parent = b
	local st = Instance.new("UIStroke")
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Thickness = 1.2
	st.Color = primary and THEME.Accent3 or THEME.Line
	st.Transparency = primary and 0.5 or 0
	st.Parent = b
	if primary then
		local g = Instance.new("UIGradient")
		g.Color = ColorSequence.new(THEME.Accent1, Color3.fromRGB(150, 15, 55))
		g.Rotation = 90
		g.Parent = b
	end
	bind(b.MouseEnter:Connect(function()
		tween(s, 0.2, { Scale = 1.04 })
		tween(st, 0.2, { Color = primary and THEME.Accent3 or THEME.Accent2, Transparency = 0 })
	end))
	bind(b.MouseLeave:Connect(function()
		tween(s, 0.2, { Scale = 1 })
		tween(st, 0.2, { Color = primary and THEME.Accent3 or THEME.Line, Transparency = primary and 0.5 or 0 })
	end))
	bind(b.MouseButton1Down:Connect(function() tween(s, 0.08, { Scale = 0.96 }) end))
	bind(b.MouseButton1Up:Connect(function() tween(s, 0.15, { Scale = 1.04 }) end))
	return b
end

local submit = makeButton("Submit Key", 0, 20, true)
local getKey = makeButton("Get Key", 0.5, 5, false)

-- Status line
local status = label({
	Size = UDim2.new(1, -40, 0, 30),
	Position = UDim2.fromOffset(20, 186),
	Text = startMessage,
	TextSize = 13,
	TextWrapped = true,
	TextColor3 = startMessage ~= "" and THEME.Error or THEME.SubText,
})

local function setStatus(text, color)
	status.Text = text
	status.TextColor3 = color or THEME.SubText
	status.TextTransparency = 1
	tween(status, 0.25, { TextTransparency = 0 })
end

local function shake()
	local base = holder.Position
	for i = 1, 7 do
		holder.Position = base + UDim2.fromOffset((i % 2 == 0 and 1 or -1) * (9 - i), 0)
		task.wait(0.03)
	end
	holder.Position = base
end

local function closeUI()
	if not alive then return end
	alive = false
	tween(holderScale, 0.25, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	tween(dim, 0.25, { BackgroundTransparency = 1 })
	task.wait(0.27)
	for _, c in ipairs(connections) do c:Disconnect() end
	gui:Destroy()
end

-- Field focus glow
bind(box.Focused:Connect(function()
	tween(fieldStroke, 0.2, { Color = THEME.Accent1, Thickness = 1.6 })
end))
bind(box.FocusLost:Connect(function()
	tween(fieldStroke, 0.2, { Color = THEME.Line, Thickness = 1.2 })
end))

-- Close button hover
bind(close.MouseEnter:Connect(function() tween(close, 0.15, { TextColor3 = THEME.Error }) end))
bind(close.MouseLeave:Connect(function() tween(close, 0.15, { TextColor3 = THEME.SubText }) end))
bind(close.MouseButton1Click:Connect(closeUI))

-- Dragging
do
	local dragging, startPos, startInput
	bind(card.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging, startInput, startPos = true, input.Position, holder.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then dragging = false end
			end)
		end
	end))
	bind(UIS.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - startInput
			holder.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end))
end

-- Animation loop: spinning border/glow, breathing background, moving title shine, light sweep
do
	local t = 0
	local intro = 0
	bind(RunService.RenderStepped:Connect(function(dt)
		t += dt
		intro = math.min(1, intro + dt * 1.5)
		local rot = (t * 50) % 360
		for _, g in ipairs(spinners) do g.Rotation = rot end
		-- Streaks race the opposite way, faster
		shineGrad.Rotation = (-t * 140) % 360
		-- Glow gently "breathes"
		local alpha = 0.08 * (1 + 0.35 * math.sin(t * 2.2)) * intro
		for _, g in ipairs(glowLayers) do g.BackgroundTransparency = 1 - alpha end
		bgGrad.Rotation = 90 + math.sin(t * 0.7) * 30
		titleGrad.Offset = Vector2.new(((t * 0.45) % 2) - 1, 0)
		local sweepX = ((t * 0.25) % 1.6) - 0.4
		sweep.Position = UDim2.new(sweepX, 0, -0.5, 0)
	end))
end

-- Embers drifting up
task.spawn(function()
	while alive do
		local size = math.random(2, 5)
		local p = Instance.new("Frame")
		p.Size = UDim2.fromOffset(size, size)
		p.Position = UDim2.new(math.random(), 0, 1, 4)
		p.BackgroundColor3 = (math.random() < 0.6) and THEME.Accent1 or THEME.Accent3
		p.BackgroundTransparency = 0.15
		p.BorderSizePixel = 0
		p.ZIndex = 2
		corner(p, size)
		p.Parent = embers
		local dur = math.random(25, 45) / 10
		tween(p, dur, {
			Position = UDim2.new(p.Position.X.Scale + (math.random() - 0.5) * 0.2, 0, -0.05, 0),
			BackgroundTransparency = 1,
		}, Enum.EasingStyle.Sine)
		task.delay(dur, function() p:Destroy() end)
		task.wait(0.12)
	end
end)

-- Open animation
tween(dim, 0.4, { BackgroundTransparency = 0.45 })
tween(holderScale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)

-- Actions
local busy = false

bind(getKey.MouseButton1Click:Connect(function()
	setStatus("Opening Discord...")
	task.spawn(function()
		if openDiscordInvite() then
			setStatus("Check Discord and click Join!", THEME.Accent3)
		elseif setclipboard then
			setclipboard(GET_KEY_URL)
			setStatus("Discord link copied! Join to get a key.", THEME.Accent3)
		else
			setStatus(GET_KEY_URL, THEME.Accent3)
		end
	end)
end))

local function doSubmit()
	if busy then return end
	local key = box.Text:gsub("%s+", "")
	if #key == 0 then
		setStatus("Please enter a key.", THEME.Error)
		tween(fieldStroke, 0.15, { Color = THEME.Error })
		task.spawn(shake)
		return
	end
	busy = true
	-- Not saved here: the protected script saves it only if it's a lifetime key.
	setStatus("Checking Key...", THEME.SubText)
	tween(fieldStroke, 0.15, { Color = THEME.Accent2 })

	local env = getgenv()
	local ok, why = tryKey(key, false)

	if ok then
		if alive then
			setStatus("Key Accepted", THEME.Success)
			tween(fieldStroke, 0.15, { Color = THEME.Success })
			task.wait(0.8)
			setStatus("Executing Script...", THEME.Accent3)
			task.wait(0.9)
			closeUI()
		end
		env.DemonicHub_Go = true -- the script opens its window now
	else
		env.DemonicHub_Go = true -- nothing left to wait for
		if alive then
			busy = false
			setStatus(why, THEME.Error)
			tween(fieldStroke, 0.15, { Color = THEME.Error })
			task.spawn(shake)
		end
	end
end

bind(submit.MouseButton1Click:Connect(doSubmit))
bind(box.FocusLost:Connect(function(enterPressed)
	if enterPressed then doSubmit() end
end))
