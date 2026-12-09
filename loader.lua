-- ===== CONFIG =====
local LOADER_URL  = "https://cdn.luaprotect.dev/u/1e1cc5/lAuMLb6Dzu88p4Bj"
local GET_KEY_URL = "https://discord.gg/jZJEsQfuhs"
local HUB_NAME    = "Demonic Hub"
local SAVE_FILE   = "DemonicHub_Key.txt"
-- ==================

local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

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

local function runHub(key)
	getgenv().script_key = key
	local ok, err = pcall(function()
		loadstring(game:HttpGet(LOADER_URL))()
	end)
	if not ok then warn("[" .. HUB_NAME .. "] Failed to load: " .. tostring(err)) end
end

-- Auto-load ONLY if a lifetime key was saved.
-- (Your protected script saves the key itself, and only when LuaProtect says it's lifetime.)
local startMessage = ""
if isfile and isfile(SAVE_FILE) then
	local saved = readfile(SAVE_FILE)
	if saved and #saved > 0 then
		getgenv().DemonicHub_KeyOK = nil
		task.spawn(runHub, saved)
		-- The protected script sets DemonicHub_KeyOK as soon as LuaProtect accepts the key.
		local waited = 0
		while not getgenv().DemonicHub_KeyOK and waited < 20 do
			waited += task.wait(0.25)
		end
		if getgenv().DemonicHub_KeyOK then return end
		-- Saved key no longer works (revoked/deleted): forget it and ask for a new one.
		pcall(delfile, SAVE_FILE)
		startMessage = "Your saved key stopped working. Enter a new key."
	end
end

-- ===== UI =====
local parent = (gethui and gethui()) or game:GetService("CoreGui")
local gui = Instance.new("ScreenGui")
gui.Name = HUB_NAME .. "_KeySystem"
gui.ResetOnSpawn = false
gui.Parent = parent

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(320, 170)
frame.Position = UDim2.new(0.5, -160, 0.5, -85)
frame.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
frame.BorderSizePixel = 0
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local stroke = Instance.new("UIStroke", frame)
stroke.Color = Color3.fromRGB(170, 40, 40)
stroke.Thickness = 1.5

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 36)
title.BackgroundTransparency = 1
title.Text = HUB_NAME .. " | Key System"
title.Font = Enum.Font.GothamBold
title.TextSize = 16
title.TextColor3 = Color3.fromRGB(230, 230, 230)
title.Parent = frame

local box = Instance.new("TextBox")
box.Size = UDim2.new(1, -30, 0, 34)
box.Position = UDim2.fromOffset(15, 44)
box.BackgroundColor3 = Color3.fromRGB(32, 32, 38)
box.BorderSizePixel = 0
box.PlaceholderText = "Paste your key here..."
box.Text = ""
box.ClearTextOnFocus = false
box.Font = Enum.Font.Gotham
box.TextSize = 14
box.TextColor3 = Color3.fromRGB(240, 240, 240)
box.Parent = frame
Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)

local function makeButton(text, xOffset, color)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0.5, -22, 0, 32)
	b.Position = UDim2.new(xOffset, xOffset == 0 and 15 or 7, 0, 88)
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Text = text
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = Color3.new(1, 1, 1)
	b.AutoButtonColor = true
	b.Parent = frame
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	return b
end

local submit = makeButton("Submit", 0, Color3.fromRGB(170, 40, 40))
local getKey = makeButton("Get Key", 0.5, Color3.fromRGB(45, 45, 55))

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -30, 0, 30)
status.Position = UDim2.fromOffset(15, 130)
status.BackgroundTransparency = 1
status.Text = startMessage
status.Font = Enum.Font.Gotham
status.TextSize = 13
status.TextColor3 = startMessage ~= "" and Color3.fromRGB(255, 90, 90) or Color3.fromRGB(200, 200, 200)
status.TextWrapped = true
status.Parent = frame

-- Dragging
do
	local dragging, startPos, startInput
	frame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging, startInput, startPos = true, input.Position, frame.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then dragging = false end
			end)
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			local d = input.Position - startInput
			frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
end

getKey.MouseButton1Click:Connect(function()
	status.TextColor3 = Color3.fromRGB(200, 200, 200)
	status.Text = "Opening Discord..."
	task.spawn(function()
		if openDiscordInvite() then
			status.Text = "Check Discord and click Join!"
		elseif setclipboard then
			setclipboard(GET_KEY_URL)
			status.Text = "Discord link copied! Join to get a key."
		else
			status.Text = GET_KEY_URL
		end
	end)
end)

submit.MouseButton1Click:Connect(function()
	local key = box.Text:gsub("%s+", "")
	if #key == 0 then
		status.TextColor3 = Color3.fromRGB(255, 90, 90)
		status.Text = "Please enter a key."
		return
	end
	-- Not saved here: the protected script saves it only if it's a lifetime key.
	status.TextColor3 = Color3.fromRGB(90, 255, 120)
	status.Text = "Loading..."
	task.wait(0.3)
	gui:Destroy()
	runHub(key)
end)
