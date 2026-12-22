local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local VIM = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")
local lp = Players.LocalPlayer
local genv = (type(getgenv) == "function" and getgenv()) or _G

if genv.__LV_SILENT_ESP_STOP then pcall(genv.__LV_SILENT_ESP_STOP) end

local CFG = {
	SilentAim = true,
	AutoShot = false,
	ESP = true,
	TrackBots = true,
	TargetPart = "Head",
	FOV = 150,
	ShowFOV = true,
	ShotDelay = 0.07,
	lastShot = 0,
	FillColor = Color3.fromRGB(255, 65, 65),
	OutlineColor = Color3.fromRGB(255, 255, 255),
}

local ActiveTargets = {}
local conns = {}
local function C(sig, fn)
	local ok, c = pcall(function() return sig:Connect(fn) end)
	if ok and c then conns[#conns + 1] = c end
	return c
end

local function isEnemyCharacter(model)
	local player = Players:GetPlayerFromCharacter(model)
	if player then
		return player ~= lp
	end
	return CFG.TrackBots
end

local running = true
genv.__LV_SILENT_ESP_STOP = function()
	running = false
	CFG.SilentAim = false
	CFG.AutoShot = false
	CFG.ESP = false
	if _G.CharacterOverlay and _G.CharacterOverlay.Stop then
		pcall(_G.CharacterOverlay.Stop)
	end
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	pcall(function() if genv.__LV_UI then genv.__LV_UI:Destroy() end end)
	pcall(function() if genv.__LV_FOV then genv.__LV_FOV:Destroy() end end)
	genv.__LV_SILENT_ESP_STOP = nil
end

-- restart scan with running flag
task.spawn(function()
	while running do
		local targets = {}
		local localChar = lp.Character
		for _, child in ipairs(Workspace:GetChildren()) do
			if child:IsA("Model") and child ~= localChar then
				local humanoid = child:FindFirstChildOfClass("Humanoid")
				local targetPart = child:FindFirstChild(CFG.TargetPart)
					or child:FindFirstChild("Head")
					or child:FindFirstChild("HumanoidRootPart")
				if humanoid and humanoid.Health > 0 and targetPart and targetPart:IsA("BasePart") then
					if isEnemyCharacter(child) then
						targets[#targets + 1] = targetPart
					end
				end
			end
		end
		ActiveTargets = targets
		task.wait(0.25)
	end
end)

local function getClosestTarget()
	if not CFG.SilentAim and not CFG.AutoShot then
		return nil, nil
	end
	local camera = Workspace.CurrentCamera
	if not camera then return nil, nil end

	local closestDist = CFG.FOV
	local closestPos, closestPart = nil, nil
	local screenCenter = Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)

	for _, part in ipairs(ActiveTargets) do
		if part and part.Parent then
			local screenPos, onScreen = camera:WorldToViewportPoint(part.Position)
			if onScreen and screenPos.Z > 0 then
				local dist = (Vector2.new(screenPos.X, screenPos.Y) - screenCenter).Magnitude
				if dist < closestDist then
					closestDist = dist
					closestPos = part.Position
					closestPart = part
				end
			end
		end
	end
	return closestPos, closestPart
end

-- Silent Aim hooks
local okBall, WeaponBallistics = pcall(function()
	return require(RS:WaitForChild("Modules", 5):WaitForChild("WeaponBallistics", 5))
end)

if okBall and WeaponBallistics and hookfunction and newcclosure then
	if WeaponBallistics.Directions then
		local o1
		o1 = hookfunction(WeaponBallistics.Directions, newcclosure(function(weaponCfg, aimCFrame, spread, rng)
			if CFG.SilentAim and aimCFrame then
				local targetPos = getClosestTarget()
				if targetPos then
					local origin = aimCFrame.Position
					local delta = targetPos - origin
					if delta.Magnitude > 1e-4 then
						local aimedCFrame = CFrame.lookAt(origin, targetPos)
						return o1(weaponCfg, aimedCFrame, 0, rng)
					end
				end
			end
			return o1(weaponCfg, aimCFrame, spread, rng)
		end))
	end
	if WeaponBallistics.Trace then
		local o2
		o2 = hookfunction(WeaponBallistics.Trace, newcclosure(function(origin, direction, weaponCfg, ignoreList, options)
			if CFG.SilentAim and origin and direction then
				local isVisualOnly = options and options.ignoreCharacters == true
				if not isVisualOnly then
					local targetPos = getClosestTarget()
					if targetPos then
						local delta = targetPos - origin
						if delta.Magnitude > 1e-4 then
							local mag = direction.Magnitude > 1e-4 and direction.Magnitude or 1
							return o2(origin, delta.Unit * mag, weaponCfg, ignoreList, options)
						end
					end
				end
			end
			return o2(origin, direction, weaponCfg, ignoreList, options)
		end))
	end
	print("[LV] WeaponBallistics hooked")
else
	warn("[LV] WeaponBallistics no disponible / sin hookfunction")
end

-- Auto shot
local function fireClick()
	pcall(function()
		if mouse1click then mouse1click() end
	end)
	pcall(function()
		local cam = Workspace.CurrentCamera
		if not cam then return end
		local vp = cam.ViewportSize
		VIM:SendMouseButtonEvent(vp.X / 2, vp.Y / 2, 0, true, game, 1)
		task.delay(0.03, function()
			pcall(function()
				VIM:SendMouseButtonEvent(vp.X / 2, vp.Y / 2, 0, false, game, 1)
			end)
		end)
	end)
	pcall(function()
		local tool = lp.Character and lp.Character:FindFirstChildOfClass("Tool")
		if tool then tool:Activate() end
	end)
end

C(RunService.Heartbeat, function()
	if not CFG.AutoShot or not running then return end
	local pos = getClosestTarget()
	if not pos then return end
	local now = os.clock()
	if now - CFG.lastShot < CFG.ShotDelay then return end
	CFG.lastShot = now
	fireClick()
end)

-- ESP Highlight
if _G.CharacterOverlay and _G.CharacterOverlay.Stop then
	pcall(_G.CharacterOverlay.Stop)
end

local highlightRegistry = {}
local overlay = { Enabled = true }
_G.CharacterOverlay = overlay

function overlay.Stop()
	overlay.Enabled = false
	for model, hl in pairs(highlightRegistry) do
		pcall(function() hl:Destroy() end)
		highlightRegistry[model] = nil
	end
	if _G.CharacterOverlay == overlay then
		_G.CharacterOverlay = nil
	end
end

local function reconcileHighlight(characterModel, activeCharacters)
	if not CFG.ESP then return end
	if not characterModel or not characterModel:IsDescendantOf(Workspace) then return end
	local hum = characterModel:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or not characterModel:FindFirstChild("HumanoidRootPart") then return end

	activeCharacters[characterModel] = true
	local hl = highlightRegistry[characterModel]
	if not hl or hl.Parent ~= characterModel then
		if hl then pcall(function() hl:Destroy() end) end
		hl = Instance.new("Highlight")
		hl.Name = "CharacterHighlight"
		hl.Adornee = characterModel
		hl.FillColor = CFG.FillColor
		hl.OutlineColor = CFG.OutlineColor
		hl.FillTransparency = 0.65
		hl.OutlineTransparency = 0
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Parent = characterModel
		highlightRegistry[characterModel] = hl
	else
		hl.Enabled = true
		hl.FillColor = CFG.FillColor
		hl.OutlineColor = CFG.OutlineColor
	end
end

task.spawn(function()
	while running do
		local active = {}
		if CFG.ESP then
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= lp then
					reconcileHighlight(plr.Character, active)
				end
			end
			if CFG.TrackBots then
				for _, m in ipairs(Workspace:GetChildren()) do
					if m:IsA("Model") and m ~= lp.Character then
						local isBot = m:GetAttribute("IsBot") == true
							or (not Players:GetPlayerFromCharacter(m) and m:FindFirstChildOfClass("Humanoid"))
						if isBot then
							reconcileHighlight(m, active)
						end
					end
				end
			end
		end
		for model, hl in pairs(highlightRegistry) do
			if not active[model] then
				pcall(function() hl:Destroy() end)
				highlightRegistry[model] = nil
			end
		end
		task.wait(0.25)
	end
end)

-- FOV circle
local fovGui = Instance.new("ScreenGui")
fovGui.Name = "LV_FOV"
fovGui.IgnoreGuiInset = true
fovGui.ResetOnSpawn = false
pcall(function()
	if gethui then fovGui.Parent = gethui() else fovGui.Parent = CoreGui end
end)
if not fovGui.Parent then fovGui.Parent = lp:WaitForChild("PlayerGui") end
genv.__LV_FOV = fovGui

local fovFrame = Instance.new("Frame")
fovFrame.AnchorPoint = Vector2.new(0.5, 0.5)
fovFrame.BackgroundTransparency = 1
fovFrame.Parent = fovGui
Instance.new("UICorner", fovFrame).CornerRadius = UDim.new(1, 0)
local fovStroke = Instance.new("UIStroke")
fovStroke.Thickness = 1.5
fovStroke.Color = Color3.fromRGB(255, 255, 255)
fovStroke.Parent = fovFrame

C(RunService.RenderStepped, function()
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local show = CFG.ShowFOV and (CFG.SilentAim or CFG.AutoShot)
	fovFrame.Visible = show
	if show then
		local c = cam.ViewportSize / 2
		fovFrame.Position = UDim2.fromOffset(c.X, c.Y)
		fovFrame.Size = UDim2.fromOffset(CFG.FOV * 2, CFG.FOV * 2)
		local _, part = getClosestTarget()
		fovStroke.Color = part and Color3.fromRGB(80, 255, 120) or Color3.fromRGB(255, 255, 255)
	end
end)

-- Simple UI
local function parentGui(gui)
	pcall(function()
		if gethui then gui.Parent = gethui() else gui.Parent = CoreGui end
	end)
	if not gui.Parent then gui.Parent = lp:WaitForChild("PlayerGui") end
end

local gui = Instance.new("ScreenGui")
gui.Name = "LV_SilentESP_UI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
parentGui(gui)
genv.__LV_UI = gui

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(240, 280)
main.Position = UDim2.fromOffset(20, 120)
main.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
main.BorderSizePixel = 0
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Size = UDim2.new(1, -36, 0, 32)
title.Position = UDim2.fromOffset(12, 4)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextColor3 = Color3.fromRGB(235, 199, 246)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "Luau Vanguard"
title.Parent = main

local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(24, 24)
close.Position = UDim2.new(1, -30, 0, 8)
close.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
close.Text = "X"
close.TextColor3 = Color3.fromRGB(200, 200, 210)
close.Font = Enum.Font.GothamBold
close.TextSize = 11
close.Parent = main
Instance.new("UICorner", close).CornerRadius = UDim.new(0, 6)
close.MouseButton1Click:Connect(function()
	if genv.__LV_SILENT_ESP_STOP then genv.__LV_SILENT_ESP_STOP() end
end)

local list = Instance.new("Frame")
list.Position = UDim2.fromOffset(10, 40)
list.Size = UDim2.new(1, -20, 1, -50)
list.BackgroundTransparency = 1
list.Parent = main
local lay = Instance.new("UIListLayout")
lay.Padding = UDim.new(0, 6)
lay.Parent = list

local function addToggle(text, key, default)
	CFG[key] = default
	local row = Instance.new("TextButton")
	row.Size = UDim2.new(1, 0, 0, 30)
	row.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	row.Text = ""
	row.AutoButtonColor = false
	row.Parent = list
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
	local lab = Instance.new("TextLabel")
	lab.BackgroundTransparency = 1
	lab.Position = UDim2.fromOffset(10, 0)
	lab.Size = UDim2.new(1, -50, 1, 0)
	lab.Font = Enum.Font.Gotham
	lab.TextSize = 12
	lab.TextColor3 = Color3.fromRGB(230, 230, 235)
	lab.TextXAlignment = Enum.TextXAlignment.Left
	lab.Text = text
	lab.Parent = row
	local ind = Instance.new("Frame")
	ind.Size = UDim2.fromOffset(14, 14)
	ind.Position = UDim2.new(1, -26, 0.5, -7)
	ind.BackgroundColor3 = default and Color3.fromRGB(100, 220, 140) or Color3.fromRGB(70, 70, 80)
	ind.Parent = row
	Instance.new("UICorner", ind).CornerRadius = UDim.new(1, 0)
	row.MouseButton1Click:Connect(function()
		CFG[key] = not CFG[key]
		ind.BackgroundColor3 = CFG[key] and Color3.fromRGB(100, 220, 140) or Color3.fromRGB(70, 70, 80)
	end)
end

addToggle("Silent Aim", "SilentAim", true)
addToggle("Auto Shot", "AutoShot", false)
addToggle("ESP", "ESP", true)
addToggle("Track Bots", "TrackBots", true)
addToggle("Show FOV", "ShowFOV", true)

-- drag
do
	local dragging, start, startPos
	title.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			start = input.Position
			startPos = main.Position
		end
	end)
	UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - start
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
end

UIS.InputBegan:Connect(function(input, gp)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.RightShift then
		main.Visible = not main.Visible
	end
end)

print("[Luau Vanguard] Silent Aim + ESP + AutoShot · RightShift")
