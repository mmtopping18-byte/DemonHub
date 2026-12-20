-- ===== CONFIG =====
local LOADER_URL  = "https://cdn.luaprotect.dev/u/1e1cc5/lAuMLb6Dzu88p4Bj"
-- LuaProtect's own key checker for this script: says if a key is real, never uses it up
local CHECK_URL   = "https://cdn.luaprotect.dev/sdk/lAuMLb6Dzu88p4Bj/check"
local GET_KEY_URL = "https://discord.gg/jZJEsQfuhs"
local HUB_NAME    = "Demonic Hub"
local SAVE_FILE   = "DemonicHub_Key.txt"
local CHRISTMAS   = true -- lights, mistletoe, snow and the Santa hat (false = the normal look)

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
--   DemonicHub_KeyOK       key accepted: the script is running
--   DemonicHub_Go          loader is done; the script may open its window
local function resetFlags()
	local env = getgenv()
	env.DemonicHub_FromLoader = true
	env.DemonicHub_Checking = nil
	env.DemonicHub_KeyOK = nil
	env.DemonicHub_Go = nil
end

-- Returns nil, or what went wrong
local function runHub(key)
	getgenv().script_key = key
	-- Auto Farm's server hop starts the script again in the new server from this address
	getgenv().DemonicHub_ScriptUrl = LOADER_URL
	local ok, err = pcall(function()
		loadstring(game:HttpGet(LOADER_URL))()
	end)
	if ok then return nil end
	warn("[" .. HUB_NAME .. "] Failed to load: " .. tostring(err))
	return tostring(err)
end

-- Asks LuaProtect if this key is real. Returns true (real), false + the text to
-- show (not real / expired / ...), or nil (couldn't ask); then the answer's code.
local NEW_KEY = " Type /free key in our Discord for a new one."
local BAD_KEY = {
	not_found = "This key doesn't exist. Copy it again exactly.",
	expired   = "Key Expired." .. NEW_KEY,
	revoked   = "Key Revoked." .. NEW_KEY,
	paused    = "Key Paused (used on too many accounts)." .. NEW_KEY,
}
local function askServer(key)
	local body, done
	task.spawn(function()
		local ok, got = pcall(function()
			return game:HttpGet(CHECK_URL .. "?key=" .. HttpService:UrlEncode(key))
		end)
		body, done = ok and got or nil, true
	end)
	local waited = 0
	while not done and waited < 10 do
		waited += task.wait(0.1)
	end
	local ok, reply = pcall(function() return HttpService:JSONDecode(body) end)
	if not ok or type(reply) ~= "table" then return nil, nil, "no answer" end
	local code = tostring(reply.code)
	if reply.valid == true then return true, nil, code end
	if BAD_KEY[code] then return false, BAD_KEY[code], code end
	return nil, nil, code -- (anything else: LuaProtect decides when the script loads)
end

-- LuaProtect prints why it refused a run ("[LuaProtect] ..."). These turn that
-- message into the text shown on the key box.
local ALREADY_LOADED = "Already loaded in this server. Rejoin the game to load it again."
local NO_SERVER = "Couldn't reach the key server. Press Submit to try again."
local TRY_AGAIN = "The script didn't load. Press Submit to try again."
local INVALID = "Key Invalid"
local LP_REASONS = {
	{ "already executed",          ALREADY_LOADED },
	{ "key has expired",           "Key Expired." .. NEW_KEY },
	{ "revoked",                   "Key Revoked." .. NEW_KEY },
	{ "key was paused",            "Key Paused (used on too many accounts)" },
	{ "locked to another device",  "Key is locked to another device" },
	{ "different network",         "Key was made on a different network" },
	{ "trial on this device",      "Your trial on this device has ended" },
	{ "not valid for this",        INVALID },
	{ "needs a key",               INVALID },
	{ "invalid key",               INVALID },
	{ "invalid access key",        INVALID },
	{ "does not exist",            INVALID },
	{ "no key set",                INVALID },
	{ "too many key attempts",     "Too many tries. Wait a few minutes." },
	{ "under maintenance",         "Script is under maintenance" },
	{ "banned",                    "You are banned from this script" },
	{ "vpn",                       "Turn off your VPN, then press Submit again." },
	{ "does not show this account", "Roblox is still joining. Wait a bit, then press Submit again." },
	{ "verify your roblox",        "Couldn't verify your Roblox account. Rejoin the game." },
	{ "different game",            "This script is for Lumber Tycoon 2 only" },
	{ "could not connect",         NO_SERVER },
	{ "no response",               NO_SERVER },
	{ "could not be reached",      NO_SERVER },
	{ "could not download",        NO_SERVER },
	{ "never delivered",           TRY_AGAIN },
	{ "download was incomplete",   TRY_AGAIN },
	{ "could not be decrypted",    TRY_AGAIN },
	{ "missing features",          "Your executor isn't supported" },
	{ "not approved",              "Your executor isn't supported" },
	{ "hooks loadstring",          "Restart your executor without other scripts, then try again." },
}
local function lpReason(msg)
	local m = string.lower(tostring(msg))
	if not m:find("luaprotect", 1, true) then return nil end
	-- it's trying again by itself: not an answer yet
	if m:find("reconnecting", 1, true) or m:find("retrying", 1, true) then return nil end
	for _, r in ipairs(LP_REASONS) do
		if m:find(r[1], 1, true) then return r[2] end
	end
	return nil
end

-- Checks the key, runs the protected script with it and waits until it starts.
-- Returns true, or false + the text to show. The script sets DemonicHub_KeyOK the
-- moment it starts. Slow phones can need a minute for that, so a slow start is
-- never called an invalid key: only LuaProtect itself can say that.
-- Every try is added to DemonicHub_LoaderLog.txt (the key is shortened, never
-- written in full): LuaProtect's own messages and what the script answered.
local LOG_FILE = "DemonicHub_LoaderLog.txt"
local LONGEST_WAIT = 180 -- seconds for the script to start
local oldLog = ""
pcall(function()
	if isfile and isfile(LOG_FILE) then oldLog = readfile(LOG_FILE):sub(-6000) .. "\n\n" end
end)
local function writeLog(lines)
	pcall(function()
		if writefile then writefile(LOG_FILE, oldLog .. table.concat(lines, "\n")) end
	end)
end

local lastLines
local function tryKey(key, say)
	resetFlags()
	local env = getgenv()
	local t0 = os.clock()
	local shortKey = #key > 7 and (key:sub(1, 5) .. "..." .. key:sub(-2)) or "(short key)"
	if lastLines then oldLog = oldLog .. table.concat(lastLines, "\n") .. "\n\n" end
	local executor = "unknown"
	pcall(function() executor = tostring((identifyexecutor())) end)
	local lines = { os.date("%Y-%m-%d %H:%M:%S") .. "  trying key " .. shortKey .. " in " .. executor }
	lastLines = lines
	local function note(text)
		table.insert(lines, string.format("[%5.2fs] %s", os.clock() - t0, text))
		writeLog(lines)
	end

	local real, badText, code = askServer(key)
	note("LuaProtect's key checker: " .. code)
	if real == false and not env.DemonicHub_KeyOK then
		note("RESULT: refused - " .. badText)
		return false, badText
	end
	if real then say("Key is real! Loading the script...") end

	local reason, doubt
	local waited, sinceFinished, finished = 0, 0, false
	local conn = LogService.MessageOut:Connect(function(msg)
		msg = tostring(msg)
		local low = string.lower(msg)
		if low:find("luaprotect", 1, true) or low:find("demonic", 1, true) then
			note(msg:sub(1, 300))
		end
		local why = lpReason(msg)
		if why == ALREADY_LOADED and not env.DemonicHub_Ran then
			why = nil -- an earlier try is still loading: wait for that one
		elseif why == INVALID and real then
			why, doubt = nil, doubt or waited -- (the checker says it's real: give it a chance)
		end
		reason = reason or why
	end)
	task.spawn(function()
		local err = runHub(key)
		if err then
			note("error: " .. err:sub(1, 300))
			reason = reason or lpReason(err) or TRY_AGAIN
		end
		finished = true
	end)
	local told = 0
	while not env.DemonicHub_KeyOK and not reason do
		local dt = task.wait(0.1)
		waited += dt
		if finished then sinceFinished += dt end
		if waited > LONGEST_WAIT or sinceFinished > 90 or (doubt and waited - doubt > 20) then break end
		if told == 0 and waited > 12 then
			told = 1
			say("Still loading... the first time can take a minute.")
		elseif told == 1 and waited > 60 then
			told = 2
			say("Still loading... slow connection or device, please wait.")
		end
	end
	conn:Disconnect()
	if env.DemonicHub_KeyOK then
		env.DemonicHub_Ran = true -- loaded once in this server
		note("RESULT: accepted (the script started)")
		return true
	end
	if not reason then
		reason = env.DemonicHub_Ran and ALREADY_LOADED or TRY_AGAIN
	end
	note("RESULT: not started - " .. reason .. string.format(" (waited %.0fs)", waited))
	return false, reason
end
local startMessage = ""
-- Keys are never remembered: every player types their key each time.
-- (Older versions saved lifetime keys here; delete any such file.)
pcall(function()
	if isfile and isfile(SAVE_FILE) then delfile(SAVE_FILE) end
end)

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

-- Title with moving gradient (further right at Christmas: the logo is beside it)
local title = label({
	Size = CHRISTMAS and UDim2.new(1, -128, 0, 30) or UDim2.new(1, -60, 0, 30),
	Position = UDim2.fromOffset(CHRISTMAS and 84 or 20, 16),
	Text = string.upper(HUB_NAME),
	Font = Enum.Font.GothamBlack,
	TextSize = CHRISTMAS and 23 or 24,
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
	Size = CHRISTMAS and UDim2.new(1, -96, 0, 16) or UDim2.new(1, -40, 0, 16),
	Position = UDim2.fromOffset(CHRISTMAS and 84 or 20, 46),
	Text = "KEY SYSTEM  •  Enter your key to continue",
	TextSize = CHRISTMAS and 11 or 12,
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
	Text = (startMessage == "" and CHRISTMAS) and "Merry Christmas from Demonic Hub" or startMessage,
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

-- ===== Christmas decorations =====
-- Lights on a wire and mistletoe round a window's edges, a Santa hat for the
-- DH logo, and snow. All drawn from plain frames, so there's nothing to
-- download and it works on every executor. (The loader and the script have
-- the same copy of this.)
local function makeXmas()
	local X = { bulbs = {} }
	local function rgb(r, g, b)
		return Color3.fromRGB(r, g, b)
	end
	local LIGHTS = { rgb(255, 50, 70), rgb(255, 200, 60), rgb(60, 230, 120), rgb(70, 170, 255), rgb(255, 90, 210) }
	local LEAVES = { rgb(47, 143, 70), rgb(67, 171, 88), rgb(37, 122, 58), rgb(92, 191, 104) }
	local WIRE = rgb(44, 112, 66)
	local UNIT = 100 -- pixels across a holder: the pieces in it use fractions of
	-- that, because offsets are rounded to whole pixels

	-- An invisible holder whose middle is at `position`; pieces are placed from there
	function X.holder(parent, position, z, rotation)
		local f = Instance.new("Frame")
		f.Name = "Xmas"
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = position
		f.Size = UDim2.fromOffset(UNIT, UNIT)
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.Rotation = rotation or 0
		f.ZIndex = z or 1
		f.Parent = parent
		return f
	end

	-- A rounded piece, its middle at x, y
	local function piece(holder, x, y, w, h, colour, rotation, z, clear, square)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5 + x / UNIT, 0.5 + y / UNIT)
		f.Size = UDim2.fromScale(w / UNIT, h / UNIT)
		f.BackgroundColor3 = colour
		f.BackgroundTransparency = clear or 0
		f.BorderSizePixel = 0
		f.Rotation = rotation or 0
		f.ZIndex = z or 1
		f:SetAttribute("KeepColour", true)
		if not square then
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(1, 0)
			c.Parent = f
		end
		f.Parent = holder
		return f
	end

	-- One bulb hanging off the wire at x, y. angle 0 = pointing down
	local function bulb(holder, x, y, angle)
		local colour = LIGHTS[#X.bulbs % #LIGHTS + 1]
		local s, c = math.sin(math.rad(angle)), math.cos(math.rad(angle))
		local function at(lx, ly)
			return x + lx * c - ly * s, y + lx * s + ly * c
		end
		local gx, gy = at(0, 6)
		local far = piece(holder, gx, gy, 21, 21, colour, 0, 1, 0.88)
		local near = piece(holder, gx, gy, 14, 14, colour, 0, 1, 0.75)
		local cx, cy = at(0, 0.8)
		piece(holder, cx, cy, 4, 4, rgb(28, 58, 38), angle, 3, 0, true)
		local body = piece(holder, gx, gy, 6.4, 9.6, colour, angle, 4)
		local hx, hy = at(-1, 4.6)
		piece(holder, hx, hy, 1.7, 3.2, rgb(255, 255, 255), angle, 5, 0.2)
		table.insert(X.bulbs, { far = far, near = near, body = body })
	end

	-- A wire from (x0, y0) to (x1, y1) in `count` loops that hang out by
	-- `sag` towards (nx, ny), a bulb on each. skip = the loop with no bulb
	local function lights(holder, x0, y0, x1, y1, count, nx, ny, sag, angle, skip)
		for i = 0, count - 1 do
			local ax, ay = x0 + (x1 - x0) * i / count, y0 + (y1 - y0) * i / count
			local bx, by = x0 + (x1 - x0) * (i + 1) / count, y0 + (y1 - y0) * (i + 1) / count
			local px, py = ax, ay
			for step = 1, 4 do
				local t = step / 4
				local out = 4 * t * (1 - t) * sag
				local qx, qy = ax + (bx - ax) * t + nx * out, ay + (by - ay) * t + ny * out
				local dx, dy = qx - px, qy - py
				piece(holder, (px + qx) / 2, (py + qy) / 2, math.sqrt(dx * dx + dy * dy) + 1, 2.2, WIRE,
					math.deg(math.atan2(dy, dx)), 2)
				px, py = qx, qy
			end
			if i + 1 ~= skip then
				bulb(holder, (ax + bx) / 2 + nx * sag, (ay + by) / 2 + ny * sag, angle + (i % 2 == 0 and -9 or 9))
			end
		end
	end

	-- A leaf from x, y outwards: three rounded pieces make the pointed shape
	local function leaf(holder, x, y, angle, length, colour, z)
		local s, c = math.sin(math.rad(angle)), math.cos(math.rad(angle))
		local function layer(middle, long, wide, shade, zed)
			piece(holder, x + c * length * middle, y + s * length * middle, length * long, length * wide, shade, angle, zed)
		end
		layer(0.5, 1.06, 0.2, rgb(18, 70, 36), z)
		layer(0.5, 0.8, 0.4, rgb(18, 70, 36), z)
		layer(0.5, 0.98, 0.14, colour, z + 1)
		layer(0.5, 0.82, 0.25, colour, z + 1)
		layer(0.5, 0.62, 0.34, colour, z + 1)
		layer(0.5, 0.84, 0.035, rgb(180, 230, 160), z + 2)
	end

	local function berry(holder, x, y, size, red, z)
		piece(holder, x, y, size + 1.2, size + 1.2, red and rgb(120, 10, 24) or rgb(160, 172, 144), 0, z)
		piece(holder, x, y, size, size, red and rgb(230, 30, 50) or rgb(246, 248, 238), 0, z + 1)
		piece(holder, x - size * 0.16, y - size * 0.16, size * 0.34, size * 0.34,
			red and rgb(255, 160, 168) or rgb(255, 255, 255), 0, z + 2)
	end

	-- A sprig of mistletoe pointing `angle`; reds = places for red berries
	function X.sprig(parent, position, angle, size, reds, z)
		local holder = X.holder(parent, position, z or 8)
		for i, turn in ipairs({ -72, 72, -38, 38, 0 }) do
			leaf(holder, 0, 0, angle + turn, (turn == 0 and 27 or 23) * size, LEAVES[i % 4 + 1], i * 3)
		end
		leaf(holder, 0, 0, angle - 20, 16 * size, LEAVES[4], 18)
		leaf(holder, 0, 0, angle + 22, 16 * size, LEAVES[2], 18)
		for i, spot in ipairs({ { -2, -2 }, { 3.6, 0.8 }, { -0.8, 4.2 } }) do
			berry(holder, spot[1] * size, spot[2] * size, 6.4 * size, false, 22 + i * 3)
		end
		for _, spot in ipairs(reds or {}) do
			berry(holder, spot[1], spot[2], 6, true, 34)
		end
		return holder
	end

	-- Everything round a window of w x h. parent: a frame exactly over it.
	-- Returns the parts that have to hide while only its title bar shows.
	function X.frame(parent, w, h, gap)
		local across = math.max(3, math.floor((w - 20) / gap / 2) * 2 + 1) -- (odd: one in the middle)
		local down = math.max(2, math.floor((h - 24) / gap + 0.5))
		local middle = (across + 1) / 2
		local low = {}
		local top = X.holder(parent, UDim2.fromOffset(0, 0), 6)
		lights(top, 10, -1, w - 10, -1, across, 0, -1, 2.4, 180, middle)
		local right = X.holder(parent, UDim2.new(1, 0, 0, 0), 6)
		lights(right, 1, 12, 1, h - 12, down, 1, 0, 3.6, -90)
		local bottom = X.holder(parent, UDim2.new(0, 0, 1, 0), 6)
		lights(bottom, w - 10, 1, 10, 1, across, 0, 1, 3.6, 0, middle)
		local left = X.holder(parent, UDim2.fromOffset(0, 0), 6)
		lights(left, -1, h - 12, -1, 12, down, -1, 0, 3.6, 90)
		X.sprig(parent, UDim2.fromOffset(1, 3), -135, 0.95)
		X.sprig(parent, UDim2.new(1, -2, 0, 2), -45, 1.15, { { -11, -5 }, { 7, 11 } })
		X.sprig(parent, UDim2.new(0.5, 0, 0, -3), -90, 0.8)
		table.insert(low, right)
		table.insert(low, bottom)
		table.insert(low, left)
		table.insert(low, X.sprig(parent, UDim2.new(1, -3, 1, -2), 45, 1.05, { { -10, 7 } }))
		table.insert(low, X.sprig(parent, UDim2.new(0, 3, 1, -3), 135, 1.15, { { 11, 8 }, { -8, -11 } }))
		table.insert(low, X.sprig(parent, UDim2.new(0.5, 0, 1, 3), 90, 0.8))
		return low
	end

	-- A Santa hat; `position` is where the middle of its fur band goes
	function X.hat(parent, position, size, z)
		local holder = X.holder(parent, position, z or 20, -13)
		-- the red part's outline (four curves), cut into thin rows
		local points = {}
		for _, b in ipairs({
			{ -17, 1, -15, -16, -4, -27, 10, -25 },
			{ 10, -25, 20, -23, 25, -14, 25, -5 },
			{ 25, -5, 20, -11, 16, -13, 12, -11 },
			{ 12, -11, 15, -7, 16, -3, 16, 1 },
		}) do
			for step = 0, 11 do
				local t = step / 12
				local u = 1 - t
				table.insert(points, {
					u * u * u * b[1] + 3 * u * u * t * b[3] + 3 * u * t * t * b[5] + t * t * t * b[7],
					u * u * u * b[2] + 3 * u * u * t * b[4] + 3 * u * t * t * b[6] + t * t * t * b[8],
				})
			end
		end
		table.insert(points, { 16, 1 })
		local ROW = 0.7
		for y = -25.2, 0.6, ROW do
			local cuts = {}
			for i = 1, #points do
				local p, q = points[i], points[i % #points + 1]
				if (p[2] <= y) ~= (q[2] <= y) then
					table.insert(cuts, p[1] + (y - p[2]) / (q[2] - p[2]) * (q[1] - p[1]))
				end
			end
			table.sort(cuts)
			for i = 1, #cuts - 1, 2 do
				-- darker towards the brim, and the hanging tip darker than the rest
				local dark = math.min(1, (y + 25) / 34 + (i > 1 and 0.3 or 0))
				piece(holder, (cuts[i] + cuts[i + 1]) / 2 * size, y * size, (cuts[i + 1] - cuts[i] + 0.4) * size,
					(ROW + 0.6) * size, rgb(255, 62, 82):Lerp(rgb(170, 12, 36), dark), 0, 1, 0, true)
			end
		end
		piece(holder, -0.75 * size, 0.8 * size, 39.5 * size, 8.8 * size, rgb(255, 255, 255), 0, 3)
		piece(holder, -0.75 * size, 3 * size, 34.5 * size, 2.8 * size, rgb(214, 220, 234), 0, 4)
		piece(holder, 25.5 * size, -3 * size, 9.4 * size, 9.4 * size, rgb(255, 255, 255), 0, 5)
		piece(holder, 26.8 * size, -1.5 * size, 4 * size, 4 * size, rgb(220, 225, 238), 0, 6)
		return holder
	end

	-- The lights twinkle: call now and then with the time
	function X.twinkle(t)
		for i, b in ipairs(X.bulbs) do
			local level = 0.5 + 0.5 * math.sin(t * 2.4 + i * 2.1)
			b.far.BackgroundTransparency = 0.96 - 0.12 * level
			b.near.BackgroundTransparency = 0.9 - 0.22 * level
			b.body.BackgroundTransparency = 0.35 * (1 - level)
		end
	end

	-- One snowflake falling down `layer`
	function X.flake(layer, z)
		local size = math.random(2, 4)
		local x = math.random()
		local f = Instance.new("Frame")
		f.Size = UDim2.fromOffset(size, size)
		f.Position = UDim2.new(x, 0, 0, -6)
		f.BackgroundColor3 = rgb(255, 255, 255)
		f.BackgroundTransparency = math.random(45, 75) / 100
		f.BorderSizePixel = 0
		f.ZIndex = z or 1
		f:SetAttribute("KeepColour", true)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
		f.Parent = layer
		local seconds = math.random(45, 80) / 10
		TweenService:Create(f, TweenInfo.new(seconds, Enum.EasingStyle.Linear), {
			Position = UDim2.new(x + (math.random() - 0.5) * 0.12, 0, 1, 6),
		}):Play()
		task.delay(seconds, function()
			f:Destroy()
		end)
	end

	return X
end
-- =================================

-- (in a pcall: if anything in here ever fails, the key box still works)
if CHRISTMAS then
	local ok, err = pcall(function()
		local X = makeXmas()
		-- over the card, not inside it (the card cuts off anything past its edges)
		local layer = Instance.new("Frame")
		layer.Size = UDim2.fromScale(1, 1)
		layer.BackgroundTransparency = 1
		layer.ZIndex = 4
		layer.Parent = holder
		X.frame(layer, 370, 226, 33)

		-- The DH logo, and its hat
		local disc = Instance.new("Frame")
		disc.AnchorPoint = Vector2.new(0.5, 0.5)
		disc.Position = UDim2.fromOffset(47, 40)
		disc.Size = UDim2.fromOffset(50, 50)
		disc.BackgroundColor3 = Color3.fromRGB(20, 9, 13)
		disc.BorderSizePixel = 0
		disc.ZIndex = 3
		disc.Parent = card
		corner(disc, 25)
		local ring = Instance.new("UIStroke")
		ring.Thickness = 2
		ring.Color = Color3.new(1, 1, 1)
		ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ring.Parent = disc
		local ringGrad = Instance.new("UIGradient")
		ringGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 150, 40)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(240, 45, 75)),
			ColorSequenceKeypoint.new(0.8, Color3.fromRGB(215, 40, 140)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 40, 235)),
		})
		ringGrad.Rotation = -45
		ringGrad.Parent = ring
		local letters = label({
			Parent = disc,
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromOffset(0, 1),
			Text = "DH",
			Font = Enum.Font.GothamBlack,
			TextSize = 21,
			TextColor3 = Color3.new(1, 1, 1),
			ZIndex = 4,
		})
		local lettersGrad = Instance.new("UIGradient")
		lettersGrad.Color = ColorSequence.new(Color3.fromRGB(255, 95, 115), Color3.fromRGB(220, 25, 55))
		lettersGrad.Rotation = 90
		lettersGrad.Parent = letters
		X.hat(layer, UDim2.fromOffset(42, 20), 0.86, 20)

		local t, last = 0, -1
		bind(RunService.RenderStepped:Connect(function(dt)
			t = t + dt
			if t - last > 0.07 then
				last = t
				X.twinkle(t)
			end
		end))
		task.spawn(function()
			while alive do
				X.flake(embers, 2)
				task.wait(0.25)
			end
		end)
	end)
	if not ok then warn("[" .. HUB_NAME .. "] Christmas decorations: " .. tostring(err)) end
end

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

-- The script has started: say so, close the key box, then the script opens its window
local function accepted()
	if alive then
		setStatus("Key Accepted", THEME.Success)
		tween(fieldStroke, 0.15, { Color = THEME.Success })
		task.wait(0.8)
		setStatus("Executing Script...", THEME.Accent3)
		task.wait(0.9)
		closeUI()
	end
	getgenv().DemonicHub_Go = true
end

local function doSubmit()
	if busy then return end
	-- (no spaces, and nothing invisible or ` * " copied along from Discord)
	local key = box.Text:gsub("[%s`*\"\128-\255]+", "")
	if #key == 0 then
		setStatus("Please enter a key.", THEME.Error)
		tween(fieldStroke, 0.15, { Color = THEME.Error })
		task.spawn(shake)
		return
	end
	busy = true
	setStatus("Checking Key...", THEME.SubText)
	tween(fieldStroke, 0.15, { Color = THEME.Accent2 })

	local ok, why = tryKey(key, function(text)
		if alive then setStatus(text, THEME.SubText) end
	end)
	if ok then
		accepted()
		return
	end
	busy = false
	if alive then
		setStatus(why, THEME.Error)
		tween(fieldStroke, 0.15, { Color = THEME.Error })
		task.spawn(shake)
	end
	-- Still starts after all? Then the key was fine: never leave the error up.
	task.spawn(function()
		local env = getgenv()
		for _ = 1, 1200 do -- (5 minutes)
			task.wait(0.25)
			if busy then return end -- another try is watching now
			if env.DemonicHub_KeyOK then
				busy = true
				env.DemonicHub_Ran = true
				accepted()
				return
			end
		end
	end)
end
bind(submit.MouseButton1Click:Connect(doSubmit))
bind(box.FocusLost:Connect(function(enterPressed)
	if enterPressed then doSubmit() end
end))
