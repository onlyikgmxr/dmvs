local BASE = "https://raw.githubusercontent.com/IodineProject/Argon-UI/main/"

local function httpGet(url)
	local ok, res = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(res) == "string" and #res > 50 then return res end
	return nil
end

local function loadArgon(path)
	local cache = "Argon/" .. path
	if isfile and isfile(cache) and readfile then
		local ok, data = pcall(readfile, cache)
		if ok and type(data) == "string" and #data > 50 then
			local fn = loadstring(data)
			if fn then
				local ok2, mod = pcall(fn)
				if ok2 and mod then return mod end
			end
		end
	end
	local body = httpGet(BASE .. path)
	if not body then
		error("[Luau Vanguard] No se pudo descargar Argon: " .. path)
	end
	if writefile and makefolder then
		pcall(function()
			if isfolder and not isfolder("Argon") then makefolder("Argon") end
			if isfolder and not isfolder("Argon/addons") then makefolder("Argon/addons") end
			writefile(cache, body)
		end)
	end
	local fn, err = loadstring(body)
	if not fn then
		error("[Luau Vanguard] loadstring falló: " .. tostring(err))
	end
	local ok, mod = pcall(fn)
	if not ok or not mod then
		error("[Luau Vanguard] Argon init falló: " .. tostring(mod))
	end
	return mod
end

local Library = loadArgon("Library.lua")
local ThemeManager = loadArgon("addons/ThemeManager.lua")
local SaveManager = loadArgon("addons/SaveManager.lua")

local Options = Library.Options
local Toggles = Library.Toggles

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local genv = (type(getgenv) == "function" and getgenv()) or _G

if genv.__LUAU_VANGUARD_STOP then pcall(genv.__LUAU_VANGUARD_STOP) end

local conns = {}
local function C(sig, fn)
	local ok, c = pcall(function() return sig:Connect(fn) end)
	if ok and c then conns[#conns + 1] = c end
	return c
end

local function safeRequire(pathFn)
	local ok, mod = pcall(pathFn)
	return (ok and type(mod) == "table") and mod or nil
end

local MatchStateClient = safeRequire(function()
	return require(ReplicatedStorage:WaitForChild("Modules", 5):WaitForChild("Match", 5):WaitForChild("MatchStateClient", 5))
end)

local ShiftLockService = safeRequire(function()
	local modules = ReplicatedStorage:FindFirstChild("Modules")
	if not modules then return nil end
	local sls = modules:FindFirstChild("ShiftLockService", true)
	if sls then return require(sls) end
	return nil
end)

local ESP = {
	box = false, skeleton = false, health = false, tracers = false, name = true, selfEsp = false,
	streamer = true, thickness = 1,
	boxColor = Color3.fromRGB(255, 60, 60),
	skeletonColor = Color3.fromRGB(255, 255, 255),
	tracerColor = Color3.fromRGB(255, 255, 255),
}

local AIM = {
	cam = false, fovMode = false, fov = 120, showFov = true,
	mouseAim = false, mouseSmooth = 0.35,
	trigger = false, triggerDelay = 0, lastTrigger = 0,
	wallcheck = true, teamCheck = true,
	part = "Head",
	holdRMB = false,
}

local MOVE = {
	speed = false, speedVal = 28,
	infJump = false,
	noclip = false,
	fly = false, flySpeed = 50,
}

local MACRO = { enabled = false, clickThreshold = 20, startPos = Vector2.new(), startTime = 0 }

local function inGame()
	local gameId = LocalPlayer:GetAttribute("Game")
	if type(gameId) ~= "string" or gameId == "" then return false end
	if not MatchStateClient then return true end
	local state = MatchStateClient.Get(gameId)
	if not state or state.currentRound <= 0 or state.roundEnded then return false end
	return true
end

local function isEnemy(targetPlayer)
	if not targetPlayer or targetPlayer == LocalPlayer then return false end
	if not AIM.teamCheck then return true end
	local gameId = LocalPlayer:GetAttribute("Game")
	if type(gameId) ~= "string" or gameId == "" then return false end
	if not MatchStateClient then return true end
	local state = MatchStateClient.Get(gameId)
	if not state or type(state.teams) ~= "table" then return false end

	local myTeam
	for _, team in ipairs(state.teams) do
		for _, member in ipairs(team.members or {}) do
			if tonumber(member.userId) == LocalPlayer.UserId then
				myTeam = team.team
				break
			end
		end
		if myTeam then break end
	end
	if not myTeam then return false end

	for _, team in ipairs(state.teams) do
		if team.team ~= myTeam then
			for _, member in ipairs(team.members or {}) do
				if tonumber(member.userId) == targetPlayer.UserId then return true end
			end
		end
	end
	return false
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function isVisible(targetPart)
	if not AIM.wallcheck then return true end
	if not targetPart or not targetPart.Parent then return false end
	local char = LocalPlayer.Character
	if not char then return false end
	local origin = Camera.CFrame.Position
	local targetPos = targetPart.Position
	local direction = targetPos - origin
	local mag = direction.Magnitude
	if mag < 0.15 then return true end

	local ignore = { char }
	if Camera then table.insert(ignore, Camera) end
	rayParams.FilterDescendantsInstances = ignore

	local result = workspace:Raycast(origin, direction, rayParams)
	if not result then return true end

	local hit = result.Instance
	local model = targetPart:FindFirstAncestorOfClass("Model") or targetPart.Parent
	if model and hit:IsDescendantOf(model) then return true end

	-- accesorio del mismo personaje cuenta como visible
	local hitModel = hit:FindFirstAncestorOfClass("Model")
	if hitModel and model and hitModel == model then return true end

	return false
end

local function getAimPart(ch)
	if not ch then return nil end
	if AIM.part == "Torso" then
		return ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso") or ch:FindFirstChild("HumanoidRootPart")
	elseif AIM.part == "Root" then
		return ch:FindFirstChild("HumanoidRootPart") or ch:FindFirstChild("Head")
	end
	return ch:FindFirstChild("Head") or ch:FindFirstChild("HumanoidRootPart")
end

local function getValidTarget(plr, useFOV)
	if not plr or plr == LocalPlayer or not isEnemy(plr) or not plr.Character then return nil end
	local hum = plr.Character:FindFirstChildOfClass("Humanoid")
	local part = getAimPart(plr.Character)
	if not hum or hum.Health <= 0 or not part then return nil end
	if not isVisible(part) then return nil end
	local pos, onScreen = Camera:WorldToViewportPoint(part.Position)
	if not onScreen or pos.Z <= 0 then return nil end
	local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
	local dist = (Vector2.new(pos.X, pos.Y) - center).Magnitude
	if useFOV and dist > AIM.fov then return nil end
	return part, dist, Vector2.new(pos.X, pos.Y)
end

local function getClosest(useFOV)
	local bestPart, bestDist, bestScreen = nil, math.huge, nil
	local bestPlr = nil
	for _, plr in ipairs(Players:GetPlayers()) do
		local part, dist, screen = getValidTarget(plr, useFOV)
		if part and dist < bestDist then
			bestDist = dist
			bestPart = part
			bestScreen = screen
			bestPlr = plr
		end
	end
	return bestPart, bestDist, bestScreen, bestPlr
end

local function fireClick(screenPos)
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(800, 600)
	local x = screenPos and screenPos.X or (vp.X / 2)
	local y = screenPos and screenPos.Y or (vp.Y / 2)
	pcall(function()
		if mouse1click then
			mouse1click()
			return
		end
		if mouse1press and mouse1release then
			mouse1press()
			task.delay(0.03, function() pcall(mouse1release) end)
			return
		end
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
		task.delay(0.03, function()
			pcall(function()
				VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
			end)
		end)
	end)
end

local function moveMouseTo(screenX, screenY)
	local cur = UserInputService:GetMouseLocation()
	local alpha = math.clamp(AIM.mouseSmooth, 0.08, 1)
	local nx = cur.X + (screenX - cur.X) * alpha
	local ny = cur.Y + (screenY - cur.Y) * alpha
	local dx = nx - cur.X
	local dy = ny - cur.Y
	if math.abs(dx) < 0.5 and math.abs(dy) < 0.5 then return end
	local ok = false
	if mousemoverel then
		ok = pcall(function() mousemoverel(dx, dy) end)
	end
	if not ok and mousemoveabs then
		pcall(function() mousemoveabs(nx, ny) end)
	end
end

local HoldingRMB = false
C(UserInputService.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then HoldingRMB = true end
end)
C(UserInputService.InputEnded, function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then HoldingRMB = false end
end)

local Window = Library:CreateWindow({
	Title = "Luau Vanguard",
	Footer = "v1.4 · Wallcheck real · RightShift",
	Icon = "crosshair",
	NotifySide = "Right",
})

local Tabs = {
	Combat = Window:AddTab("Combat", "swords"),
	Visuals = Window:AddTab("Visuals", "eye"),
	Player = Window:AddTab("Player", "user"),
	Macro = Window:AddTab("Macro", "mouse-pointer"),
	["UI Settings"] = Window:AddTab("UI Settings", "settings"),
}

local AimBox = Tabs.Combat:AddLeftGroupbox("Aimbot", "crosshair")
AimBox:AddToggle("TeamCheck", {
	Text = "Team Check (Match)",
	Default = true,
	Callback = function(v) AIM.teamCheck = v end,
})
AimBox:AddToggle("WallCheck", {
	Text = "Wall Check",
	Default = true,
	Callback = function(v) AIM.wallcheck = v end,
})
AimBox:AddDropdown("AimPart", {
	Values = { "Head", "Torso", "Root" },
	Default = 1,
	Text = "Hit Part",
	Callback = function(v) AIM.part = tostring(v or "Head") end,
})
AimBox:AddToggle("CamAim", {
	Text = "Camera Aimbot",
	Default = false,
	Callback = function(v)
		AIM.cam = v
		if v and AIM.fovMode then AIM.fovMode = false end
	end,
})
AimBox:AddToggle("FovAim", {
	Text = "Camera Aimbot FOV",
	Default = false,
	Callback = function(v)
		AIM.fovMode = v
		if v and AIM.cam then AIM.cam = false end
	end,
})
AimBox:AddToggle("HoldRMB", {
	Text = "Aim solo con RMB",
	Default = false,
	Callback = function(v) AIM.holdRMB = v end,
})
AimBox:AddToggle("ShowFOV", {
	Text = "Show FOV Circle",
	Default = true,
	Callback = function(v) AIM.showFov = v end,
})
AimBox:AddSlider("FOVSize", {
	Text = "FOV Size",
	Default = 120,
	Min = 30,
	Max = 400,
	Rounding = 0,
	Callback = function(v) AIM.fov = v end,
})
AimBox:AddToggle("MouseAim", {
	Text = "Mouse Auto Aim",
	Default = false,
	Callback = function(v) AIM.mouseAim = v end,
})
AimBox:AddSlider("MouseSmooth", {
	Text = "Mouse Smooth %",
	Default = 35,
	Min = 8,
	Max = 100,
	Rounding = 0,
	Callback = function(v) AIM.mouseSmooth = v / 100 end,
})

local TrigBox = Tabs.Combat:AddRightGroupbox("Trigger Bot", "zap")
TrigBox:AddToggle("TriggerOn", {
	Text = "Trigger Bot",
	Default = false,
	Callback = function(v) AIM.trigger = v end,
})
TrigBox:AddSlider("TrigDelay", {
	Text = "Delay (ms)",
	Default = 0,
	Min = 0,
	Max = 200,
	Rounding = 0,
	Callback = function(v) AIM.triggerDelay = v / 1000 end,
})
TrigBox:AddLabel("Solo dispara si VE al enemigo (wallcheck)")
TrigBox:AddLabel("Mouse sobre enemigo visible → click")

local EspBox = Tabs.Visuals:AddLeftGroupbox("ESP", "eye")
EspBox:AddToggle("StreamMode", {
	Text = "Streamer Mode",
	Default = true,
	Callback = function(v) ESP.streamer = v end,
})
EspBox:AddToggle("EspBox", {
	Text = "Box",
	Default = false,
	Callback = function(v) ESP.box = v end,
})
EspBox:AddToggle("EspSkel", {
	Text = "Skeleton",
	Default = false,
	Callback = function(v) ESP.skeleton = v end,
})
EspBox:AddToggle("EspHP", {
	Text = "Health",
	Default = false,
	Callback = function(v) ESP.health = v end,
})
EspBox:AddToggle("EspTracer", {
	Text = "Tracers",
	Default = false,
	Callback = function(v) ESP.tracers = v end,
})
EspBox:AddToggle("EspName", {
	Text = "Name + Distance",
	Default = true,
	Callback = function(v) ESP.name = v end,
})
EspBox:AddToggle("EspSelf", {
	Text = "Self ESP",
	Default = false,
	Callback = function(v) ESP.selfEsp = v end,
})
EspBox:AddLabel("Box Color"):AddColorPicker("BoxCol", {
	Default = Color3.fromRGB(255, 60, 60),
	Title = "Box",
	Callback = function(v) ESP.boxColor = v end,
})
EspBox:AddLabel("Skeleton Color"):AddColorPicker("SkelCol", {
	Default = Color3.fromRGB(255, 255, 255),
	Title = "Skeleton",
	Callback = function(v) ESP.skeletonColor = v end,
})

local InfoBox = Tabs.Visuals:AddRightGroupbox("Info", "info")
InfoBox:AddLabel("Teamcheck = MatchStateClient")
InfoBox:AddLabel("Wallcheck bloquea aim/trigger tras pared")
InfoBox:AddButton({
	Text = "Dump match state",
	Func = function()
		local gid = LocalPlayer:GetAttribute("Game")
		print("[LV] Game=", gid, "inGame=", inGame())
		if MatchStateClient and type(gid) == "string" then
			print(MatchStateClient.Get(gid))
		end
		Library:Notify({ Title = "Match", Description = "Ver F9", Time = 2 })
	end,
})

local PlBox = Tabs.Player:AddLeftGroupbox("Movement", "person-running")
PlBox:AddToggle("SpeedOn", {
	Text = "Speed",
	Default = false,
	Callback = function(v) MOVE.speed = v end,
})
PlBox:AddSlider("WalkSpeed", {
	Text = "WalkSpeed",
	Default = 28,
	Min = 16,
	Max = 80,
	Rounding = 0,
	Callback = function(v) MOVE.speedVal = v end,
})
PlBox:AddToggle("InfJump", {
	Text = "Infinite Jump",
	Default = false,
	Callback = function(v) MOVE.infJump = v end,
})
PlBox:AddToggle("Noclip", {
	Text = "Noclip",
	Default = false,
	Callback = function(v) MOVE.noclip = v end,
})
PlBox:AddToggle("FlyOn", {
	Text = "Fly",
	Default = false,
	Callback = function(v)
		MOVE.fly = v
		if not v then
			local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
			if hum then hum.PlatformStand = false end
		end
	end,
})
PlBox:AddSlider("FlySpeed", {
	Text = "Fly Speed",
	Default = 50,
	Min = 20,
	Max = 120,
	Rounding = 0,
	Callback = function(v) MOVE.flySpeed = v end,
})

local MacroBox = Tabs.Macro:AddLeftGroupbox("Auto Equip / Shoot", "mouse-pointer")
MacroBox:AddToggle("MacroOn", {
	Text = "Enable Macro",
	Default = false,
	Callback = function(v) MACRO.enabled = v end,
})
MacroBox:AddLabel("Click = saca arma y dispara")

local espHolder = Instance.new("ScreenGui")
espHolder.Name = "LV_ESP"
espHolder.ResetOnSpawn = false
espHolder.IgnoreGuiInset = true
espHolder.DisplayOrder = 50
pcall(function()
	if gethui then espHolder.Parent = gethui() else espHolder.Parent = CoreGui end
end)
if not espHolder.Parent then espHolder.Parent = LocalPlayer:WaitForChild("PlayerGui") end

local drawings = {}
local bones = {
	{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
	{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" }, { "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}

local function makeLine(parent, color)
	local out = Instance.new("Frame")
	out.AnchorPoint = Vector2.new(0.5, 0.5)
	out.BorderSizePixel = 0
	out.BackgroundColor3 = Color3.new(0, 0, 0)
	out.Visible = false
	out.ZIndex = 4
	out.Parent = parent
	local line = Instance.new("Frame")
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.BorderSizePixel = 0
	line.BackgroundColor3 = color
	line.Visible = false
	line.ZIndex = 5
	line.Parent = parent
	return { Outline = out, Line = line }
end

local function drawLine(obj, a, b, color)
	local mag = (a - b).Magnitude
	local ang = math.deg(math.atan2(b.Y - a.Y, b.X - a.X))
	local mid = (a + b) / 2
	obj.Outline.Size = UDim2.fromOffset(mag + 2, ESP.thickness + 2)
	obj.Outline.Position = UDim2.fromOffset(mid.X, mid.Y)
	obj.Outline.Rotation = ang
	obj.Outline.Visible = true
	obj.Line.BackgroundColor3 = color
	obj.Line.Size = UDim2.fromOffset(mag, ESP.thickness)
	obj.Line.Position = UDim2.fromOffset(mid.X, mid.Y)
	obj.Line.Rotation = ang
	obj.Line.Visible = true
end

local function hideLine(obj)
	obj.Line.Visible = false
	obj.Outline.Visible = false
end

local function ensureEsp(plr)
	if drawings[plr] then return drawings[plr] end
	local folder = Instance.new("Folder")
	folder.Name = plr.Name
	folder.Parent = espHolder
	local d = { Folder = folder, Box = {}, Skeleton = {} }
	for i = 1, 8 do d.Box[i] = makeLine(folder, ESP.boxColor) end
	for i = 1, #bones do d.Skeleton[i] = makeLine(folder, ESP.skeletonColor) end
	local function mkText(size, col)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.GothamBold
		t.TextColor3 = col
		t.TextStrokeTransparency = 0
		t.TextSize = size
		t.Visible = false
		t.ZIndex = 6
		t.Parent = folder
		return t
	end
	d.Name = mkText(11, Color3.new(1, 1, 1))
	d.Distance = mkText(9, Color3.fromRGB(200, 200, 200))
	d.HealthBG = Instance.new("Frame")
	d.HealthBG.BorderSizePixel = 0
	d.HealthBG.BackgroundColor3 = Color3.new(0, 0, 0)
	d.HealthBG.Visible = false
	d.HealthBG.Parent = folder
	d.HealthFill = Instance.new("Frame")
	d.HealthFill.BorderSizePixel = 0
	d.HealthFill.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
	d.HealthFill.Parent = d.HealthBG
	d.Tracer = makeLine(folder, ESP.tracerColor)
	drawings[plr] = d
	return d
end

local function hideEsp(d)
	for _, v in pairs(d.Box) do hideLine(v) end
	for _, v in pairs(d.Skeleton) do hideLine(v) end
	hideLine(d.Tracer)
	d.Name.Visible = false
	d.Distance.Visible = false
	d.HealthBG.Visible = false
end

C(Players.PlayerRemoving, function(plr)
	local d = drawings[plr]
	if d then
		pcall(function() d.Folder:Destroy() end)
		drawings[plr] = nil
	end
end)
for _, p in ipairs(Players:GetPlayers()) do ensureEsp(p) end
C(Players.PlayerAdded, function(p) ensureEsp(p) end)

local fovGui = Instance.new("ScreenGui")
fovGui.Name = "LV_FOV"
fovGui.IgnoreGuiInset = true
fovGui.ResetOnSpawn = false
fovGui.DisplayOrder = 60
pcall(function()
	if gethui then fovGui.Parent = gethui() else fovGui.Parent = CoreGui end
end)
if not fovGui.Parent then fovGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

local fovCircle = Instance.new("Frame")
fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
fovCircle.BackgroundTransparency = 1
fovCircle.BorderSizePixel = 0
fovCircle.Visible = false
fovCircle.Parent = fovGui
Instance.new("UICorner", fovCircle).CornerRadius = UDim.new(1, 0)
local fovStroke = Instance.new("UIStroke")
fovStroke.Color = Color3.fromRGB(255, 255, 255)
fovStroke.Thickness = 1.5
fovStroke.Parent = fovCircle

local oldShift = false
local function setShift(on)
	if ShiftLockService and type(ShiftLockService.SetEnabled) == "function" then
		if on then
			if type(ShiftLockService.IsEnabled) == "function" then
				oldShift = ShiftLockService.IsEnabled()
			end
			ShiftLockService.SetEnabled(true)
		else
			ShiftLockService.SetEnabled(oldShift)
		end
	end
end

C(UserInputService.JumpRequest, function()
	if not MOVE.infJump then return end
	local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end)

C(RunService.Heartbeat, function()
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if MOVE.speed and hum then
		hum.WalkSpeed = MOVE.speedVal
	end
	if MOVE.noclip and char then
		for _, p in ipairs(char:GetDescendants()) do
			if p:IsA("BasePart") then p.CanCollide = false end
		end
	end
	if MOVE.fly and hrp and hum then
		hum.PlatformStand = true
		local cam = workspace.CurrentCamera
		if cam then
			local dir = Vector3.zero
			if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += cam.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= cam.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= cam.CFrame.RightVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += cam.CFrame.RightVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end
			hrp.AssemblyLinearVelocity = dir.Magnitude > 0 and dir.Unit * MOVE.flySpeed or Vector3.zero
		end
	end
end)

C(RunService.RenderStepped, function()
	Camera = workspace.CurrentCamera
	if not Camera then return end

	local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
	local showFov = AIM.showFov and (AIM.fovMode or AIM.mouseAim or AIM.trigger)
	fovCircle.Visible = showFov
	if showFov then
		fovCircle.Position = UDim2.fromOffset(center.X, center.Y)
		fovCircle.Size = UDim2.fromOffset(AIM.fov * 2, AIM.fov * 2)
	end

	local needTarget = AIM.cam or AIM.fovMode or AIM.mouseAim
	local useFov = AIM.fovMode or AIM.mouseAim
	local part, dist, screen, plr = nil, nil, nil, nil
	if needTarget then
		part, dist, screen, plr = getClosest(useFov)
	end

	if showFov then
		fovStroke.Color = part and Color3.fromRGB(80, 255, 120) or Color3.fromRGB(255, 255, 255)
	end

	local canAim = inGame() and part and (not AIM.holdRMB or HoldingRMB)
	if (AIM.cam or AIM.fovMode) and canAim then
		setShift(true)
		Camera.CFrame = CFrame.lookAt(Camera.CFrame.Position, part.Position)
	end

	if AIM.mouseAim and canAim and screen then
		moveMouseTo(screen.X, screen.Y)
	end

	-- Trigger: SOLO si el mouse está sobre enemigo VISIBLE (no pared)
	if AIM.trigger and inGame() then
		local mouse = UserInputService:GetMouseLocation()
		local hit = false
		local under = nil
		pcall(function()
			under = LocalPlayer:GetMouse().Target
		end)
		if under and under:IsA("BasePart") then
			local model = under:FindFirstAncestorOfClass("Model")
			local victim = model and Players:GetPlayerFromCharacter(model)
			if victim and isEnemy(victim) then
				local hum = model:FindFirstChildOfClass("Humanoid")
				local aimP = getAimPart(model) or under
				if hum and hum.Health > 0 and isVisible(aimP) then
					hit = true
				end
			end
		end
		-- fallback: parte del enemigo cerca del mouse Y visible
		if not hit then
			for _, p in ipairs(Players:GetPlayers()) do
				if isEnemy(p) and p.Character then
					local hum = p.Character:FindFirstChildOfClass("Humanoid")
					if hum and hum.Health > 0 then
						local aimP = getAimPart(p.Character)
						if aimP and isVisible(aimP) then
							local pos, onScreen = Camera:WorldToViewportPoint(aimP.Position)
							if onScreen and pos.Z > 0 then
								if (Vector2.new(pos.X, pos.Y) - mouse).Magnitude <= 20 then
									hit = true
									break
								end
							end
						end
					end
				end
			end
		end
		if hit then
			local now = os.clock()
			if now - AIM.lastTrigger >= (AIM.triggerDelay or 0) then
				AIM.lastTrigger = now
				fireClick(mouse)
			end
		end
	end

	local anyEsp = ESP.box or ESP.skeleton or ESP.health or ESP.tracers or ESP.name
	if not anyEsp then
		for _, d in pairs(drawings) do hideEsp(d) end
		return
	end

	espHolder.Enabled = true
	if not inGame() then
		for _, d in pairs(drawings) do hideEsp(d) end
		return
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		local d = ensureEsp(plr)
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local headP = char and char:FindFirstChild("Head")
		local valid = (isEnemy(plr) or (plr == LocalPlayer and ESP.selfEsp))
			and char and hum and hrp and headP and hum.Health > 0

		if not valid then
			hideEsp(d)
		else
			local mid, onScreen = Camera:WorldToViewportPoint(hrp.Position)
			if not onScreen or mid.Z <= 0 then
				hideEsp(d)
			else
				local top = Camera:WorldToViewportPoint(headP.Position + Vector3.new(0, 0.5, 0))
				local bot = Camera:WorldToViewportPoint(hrp.Position - Vector3.new(0, 3, 0))
				local h = math.abs(top.Y - bot.Y)
				local w = h / 2
				local y1, y2 = top.Y, bot.Y
				local x1, x2 = mid.X - w / 2, mid.X + w / 2
				local col = ESP.boxColor

				if ESP.box then
					local c = math.clamp(w * 0.25, 6, 15)
					drawLine(d.Box[1], Vector2.new(x1, y1), Vector2.new(x1 + c, y1), col)
					drawLine(d.Box[2], Vector2.new(x1, y1), Vector2.new(x1, y1 + c), col)
					drawLine(d.Box[3], Vector2.new(x2, y1), Vector2.new(x2 - c, y1), col)
					drawLine(d.Box[4], Vector2.new(x2, y1), Vector2.new(x2, y1 + c), col)
					drawLine(d.Box[5], Vector2.new(x1, y2), Vector2.new(x1 + c, y2), col)
					drawLine(d.Box[6], Vector2.new(x1, y2), Vector2.new(x1, y2 - c), col)
					drawLine(d.Box[7], Vector2.new(x2, y2), Vector2.new(x2 - c, y2), col)
					drawLine(d.Box[8], Vector2.new(x2, y2), Vector2.new(x2, y2 - c), col)
				else
					for _, v in pairs(d.Box) do hideLine(v) end
				end

				if ESP.name then
					local ts = math.clamp(math.ceil(h / 15), 10, 16)
					d.Name.Text = plr.Name
					d.Name.TextSize = ts
					d.Name.Position = UDim2.fromOffset(mid.X - 100, y1 - ts - 2)
					d.Name.Size = UDim2.fromOffset(200, ts)
					d.Name.Visible = true
					local meters = math.floor((Camera.CFrame.Position - hrp.Position).Magnitude)
					d.Distance.Text = meters .. "m"
					d.Distance.TextSize = math.clamp(math.ceil(h / 20), 8, 14)
					d.Distance.Position = UDim2.fromOffset(mid.X - 100, y2 + 2)
					d.Distance.Size = UDim2.fromOffset(200, 12)
					d.Distance.Visible = true
				else
					d.Name.Visible = false
					d.Distance.Visible = false
				end

				if ESP.health then
					d.HealthBG.Position = UDim2.fromOffset(x1 - 6, y1)
					d.HealthBG.Size = UDim2.fromOffset(2, h)
					d.HealthBG.Visible = true
					local fill = h * math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
					d.HealthFill.Size = UDim2.new(1, 0, 0, fill)
					d.HealthFill.Position = UDim2.new(0, 0, 1, -fill)
				else
					d.HealthBG.Visible = false
				end

				if ESP.skeleton then
					for i, pair in ipairs(bones) do
						local a = char:FindFirstChild(pair[1])
						local b = char:FindFirstChild(pair[2])
						if a and b then
							local pa = Camera:WorldToViewportPoint(a.Position)
							local pb = Camera:WorldToViewportPoint(b.Position)
							if pa.Z > 0 and pb.Z > 0 then
								drawLine(d.Skeleton[i], Vector2.new(pa.X, pa.Y), Vector2.new(pb.X, pb.Y), ESP.skeletonColor)
							else
								hideLine(d.Skeleton[i])
							end
						else
							hideLine(d.Skeleton[i])
						end
					end
				else
					for _, v in pairs(d.Skeleton) do hideLine(v) end
				end

				if ESP.tracers then
					local from = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y)
					local myHead = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Head")
					if myHead then
						local p = Camera:WorldToViewportPoint(myHead.Position)
						from = Vector2.new(p.X, p.Y)
					end
					drawLine(d.Tracer, from, Vector2.new(mid.X, mid.Y), col)
				else
					hideLine(d.Tracer)
				end
			end
		end
	end
end)

local function isGun(tool)
	if not tool or not tool:IsA("Tool") then return false end
	local n = string.lower(tool.Name)
	if tool:FindFirstChild("KnifeScript") or n:find("knife") or n:find("cuchillo") then return false end
	return tool:FindFirstChild("GunScript") or n:find("gun") or n:find("pistol") or n:find("revolver")
end

local function findGun()
	local bp = LocalPlayer:FindFirstChild("Backpack")
	local char = LocalPlayer.Character
	if char then
		local t = char:FindFirstChildOfClass("Tool")
		if t and isGun(t) then return nil end
	end
	if bp then
		for _, tool in ipairs(bp:GetChildren()) do
			if isGun(tool) then return tool end
		end
	end
end

local function hasEnemyAlive()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer and isEnemy(p) then
			local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 then return true end
		end
	end
	return false
end

local function runMacro()
	if not inGame() or not hasEnemyAlive() then return end
	local char = LocalPlayer.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return end
	local gun = findGun()
	if gun then
		task.spawn(function()
			hum:EquipTool(gun)
			task.wait(0.04)
			gun:Activate()
			task.wait(0.1)
			local bp = LocalPlayer:FindFirstChild("Backpack")
			if bp and gun.Parent == char then gun.Parent = bp end
		end)
	end
end

C(UserInputService.InputBegan, function(input, gp)
	if gp or not MACRO.enabled or not inGame() then return end
	local char = LocalPlayer.Character
	if char then
		local tool = char:FindFirstChildOfClass("Tool")
		if tool and (tool:FindFirstChild("KnifeScript") or isGun(tool)) then return end
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		runMacro()
	elseif input.UserInputType == Enum.UserInputType.Touch then
		MACRO.startPos = input.Position
		MACRO.startTime = tick()
	end
end)

C(UserInputService.InputEnded, function(input, gp)
	if gp or not MACRO.enabled or input.UserInputType ~= Enum.UserInputType.Touch or not inGame() then return end
	if (input.Position - MACRO.startPos).Magnitude < MACRO.clickThreshold and tick() - MACRO.startTime < 0.25 then
		runMacro()
	end
end)

local function fullCleanup()
	AIM.cam = false
	AIM.fovMode = false
	AIM.mouseAim = false
	AIM.trigger = false
	MACRO.enabled = false
	MOVE.speed = false
	MOVE.infJump = false
	MOVE.noclip = false
	MOVE.fly = false
	setShift(false)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	pcall(function() espHolder:Destroy() end)
	pcall(function() fovGui:Destroy() end)
	genv.__LUAU_VANGUARD_STOP = nil
end

Library:OnUnload(function()
	fullCleanup()
end)

genv.__LUAU_VANGUARD_STOP = function()
	fullCleanup()
	pcall(function() Library:Unload() end)
end

local MenuGroup = Tabs["UI Settings"]:AddLeftGroupbox("Menu", "wrench")
MenuGroup:AddToggle("KeybindMenuOpen", {
	Default = Library.KeybindFrame and Library.KeybindFrame.Visible,
	Text = "Keybind list",
	Callback = function(v)
		if Library.KeybindFrame then Library.KeybindFrame.Visible = v end
	end,
})
MenuGroup:AddDropdown("NotificationSide", {
	Values = { "Left", "Right" },
	Default = "Right",
	Text = "Notification side",
	Callback = function(v) Library:SetNotifySide(v) end,
})
MenuGroup:AddDivider()
MenuGroup:AddLabel("Menu bind"):AddKeyPicker("MenuKeybind", {
	Default = "RightShift",
	NoUI = true,
	Text = "Menu keybind",
})
MenuGroup:AddButton({
	Text = "Unload",
	Risky = true,
	HoldToConfirm = 1,
	Func = function() Library:Unload() end,
})

Library.ToggleKeybind = Options.MenuKeybind

ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
ThemeManager:SetFolder("Argon")
SaveManager:SetFolder("Argon/Luau Vanguard")
SaveManager:BuildConfigSection(Tabs["UI Settings"])
ThemeManager:ApplyToTab(Tabs["UI Settings"])
SaveManager:LoadAutoloadConfig()

Library:Notify({
	Title = "Luau Vanguard",
	Description = "v1.4 Wallcheck + Player · RightShift",
	Time = 5,
})
print("[Luau Vanguard] v1.4 wallcheck fixed")
