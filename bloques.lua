local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local VIM = game:GetService("VirtualInputManager")
local CoreGui = game:GetService("CoreGui")
local lp = Players.LocalPlayer
local cam = workspace.CurrentCamera
local genv = (type(getgenv) == "function" and getgenv()) or _G

if genv.__LV_VOXEL_STOP then pcall(genv.__LV_VOXEL_STOP) end

local conns = {}
local function C(sig, fn)
	local ok, c = pcall(function() return sig:Connect(fn) end)
	if ok and c then conns[#conns + 1] = c end
	return c
end

local CFG = {
	silent = true,
	aimbot = false,
	aimbotSmooth = 0.35,
	autoShot = false,
	esp = true,
	espBox = true,
	espName = true,
	espHP = true,
	espTracer = false,
	fov = 160,
	showFov = true,
	hitChance = 100,
	headChance = 70,
	wallcheck = true,
	players = true,
	bots = true,
	teamCheck = true,
	shotDelay = 0.06,
	lastShot = 0,
	espColor = Color3.fromRGB(255, 70, 90),
}

local FIRE = {}
local remotesFolder = RS:FindFirstChild("Voxel") and RS.Voxel:FindFirstChild("Remotes")
if remotesFolder then
	for _, n in ipairs({ "FireRifle", "FireSMG", "FireLMG", "FirePistol", "FireDMR", "FireSniper", "FireShotgun" }) do
		local r = remotesFolder:FindFirstChild(n)
		if r then FIRE[r] = n end
	end
end

local Ballistics
pcall(function()
	Ballistics = require(RS.Voxel.Ballistics)
end)

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local function alive(model)
	if not model then return false end
	local hum = model:FindFirstChildOfClass("Humanoid")
	return hum and hum.Health > 0 and model:GetAttribute("Alive") ~= false
end

local function isEnemyPlayer(pl)
	if not pl or pl == lp then return false end
	if not CFG.teamCheck then return true end
	if pl.Team == nil or lp.Team == nil then return true end
	return pl.Team ~= lp.Team
end

local function isEnemyBot(model)
	if not CFG.teamCheck then return true end
	local myTeam = tostring(lp.Team)
	local t = model:GetAttribute("Team")
	if t == nil then return true end
	return tostring(t) ~= myTeam
end

local function visible(model, root)
	if not CFG.wallcheck then return true end
	params.FilterDescendantsInstances = { lp.Character, model }
	local origin = cam.CFrame.Position
	local dir = root.Position - origin
	local hit = workspace:Raycast(origin, dir, params)
	if not hit then return true end
	return hit.Instance:IsDescendantOf(model)
end

local function pick()
	cam = workspace.CurrentCamera
	if not cam then return nil end
	local center = cam.ViewportSize / 2
	local best, bestDist = nil, CFG.fov

	local function consider(model)
		local root = model:FindFirstChild("UpperTorso") or model:FindFirstChild("HumanoidRootPart")
		if not root or not alive(model) then return end
		local p, on = cam:WorldToViewportPoint(root.Position)
		if not on or p.Z <= 0 then return end
		local d = (Vector2.new(p.X, p.Y) - center).Magnitude
		if d >= bestDist then return end
		if not visible(model, root) then return end
		best, bestDist = model, d
	end

	if CFG.players then
		for _, pl in ipairs(Players:GetPlayers()) do
			if isEnemyPlayer(pl) and pl.Character then
				consider(pl.Character)
			end
		end
	end

	if CFG.bots then
		local rigs = workspace:FindFirstChild("BotRigs")
		if rigs then
			for _, m in ipairs(rigs:GetChildren()) do
				if m:IsA("Model") and isEnemyBot(m) then
					consider(m)
				end
			end
		end
	end

	return best, bestDist
end

local function rewrite(name, a)
	if not CFG.silent then return end
	local muzzle = a[1]
	if typeof(muzzle) ~= "Vector3" or typeof(a[2]) ~= "Vector3" then return end
	if math.random(100) > CFG.hitChance then return end
	local model = pick()
	if not model then return end
	local partName = math.random(100) <= CFG.headChance and "Head" or "UpperTorso"
	local part = model:FindFirstChild(partName) or model:FindFirstChild("UpperTorso") or model:FindFirstChild("HumanoidRootPart")
	if not part then return end

	local speed, arc = (Ballistics and Ballistics.SPEED) or 1700, nil
	if name == "FireSniper" and Ballistics then
		local tool = lp.Character and lp.Character:FindFirstChildOfClass("Tool")
		speed = (Ballistics.RIFLE_SPEED or speed) * ((tool and tonumber(tool:GetAttribute("GsVelocity"))) or 1)
		arc = Ballistics.RIFLE_ARC
	end

	local point = part.Position + Vector3.new(math.random(-8, 8), math.random(-8, 8), math.random(-8, 8)) / 100
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root.AssemblyLinearVelocity.Magnitude > 0.5 and Ballistics and Ballistics.flightTime then
		local dist = (point - muzzle).Magnitude
		local ok, t = pcall(Ballistics.flightTime, dist, speed, arc)
		point = point + root.AssemblyLinearVelocity * (ok and t or dist / math.max(speed, 1))
	end

	local plain = (point - muzzle)
	if plain.Magnitude < 1e-4 then return end
	plain = plain.Unit
	local aim = plain
	if name == "FireSniper" and Ballistics and Ballistics.launch then
		local ok, v = pcall(Ballistics.launch, muzzle, point, speed, arc)
		if ok and typeof(v) == "Vector3" and v.Magnitude > 0.5 then aim = v.Unit end
	end

	if name == "FireShotgun" then
		for i = 3, #a do
			if typeof(a[i]) == "Vector3" then a[i] = plain end
		end
	else
		a[2] = aim
		if typeof(a[4]) == "Vector3" then a[4] = plain end
		if typeof(a[5]) == "number" then a[5] = 0 end
	end
end

-- Hook
local old
if hookmetamethod and newcclosure and getnamecallmethod and setnamecallmethod then
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		local method = getnamecallmethod()
		local name = (method == "FireServer") and FIRE[self]
		if name then
			local a = { ... }
			local n = select("#", ...)
			pcall(rewrite, name, a)
			setnamecallmethod(method)
			return old(self, table.unpack(a, 1, n))
		end
		return old(self, ...)
	end))
else
	warn("[LV Voxel] hookmetamethod no disponible")
end

-- Auto shot
local function hasGun()
	local char = lp.Character
	if not char then return false end
	local tool = char:FindFirstChildOfClass("Tool")
	return tool ~= nil
end

local function fireClick()
	pcall(function()
		if mouse1click then mouse1click() return end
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


-- ESP
local holder = Instance.new("ScreenGui")
holder.Name = "LV_Voxel_ESP"
holder.IgnoreGuiInset = true
holder.ResetOnSpawn = false
holder.DisplayOrder = 50
pcall(function()
	if gethui then holder.Parent = gethui() else holder.Parent = CoreGui end
end)
if not holder.Parent then holder.Parent = lp:WaitForChild("PlayerGui") end

local drawings = {}
local function mkLine(parent)
	local o = Instance.new("Frame")
	o.AnchorPoint = Vector2.new(0.5, 0.5)
	o.BorderSizePixel = 0
	o.BackgroundColor3 = Color3.new(0, 0, 0)
	o.Visible = false
	o.ZIndex = 4
	o.Parent = parent
	local l = Instance.new("Frame")
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.BorderSizePixel = 0
	l.BackgroundColor3 = CFG.espColor
	l.Visible = false
	l.ZIndex = 5
	l.Parent = parent
	return { O = o, L = l }
end
local function drawLine(obj, a, b, col)
	local mag = (a - b).Magnitude
	local ang = math.deg(math.atan2(b.Y - a.Y, b.X - a.X))
	local mid = (a + b) / 2
	obj.O.Size = UDim2.fromOffset(mag + 2, 3)
	obj.O.Position = UDim2.fromOffset(mid.X, mid.Y)
	obj.O.Rotation = ang
	obj.O.Visible = true
	obj.L.BackgroundColor3 = col or CFG.espColor
	obj.L.Size = UDim2.fromOffset(mag, 1)
	obj.L.Position = UDim2.fromOffset(mid.X, mid.Y)
	obj.L.Rotation = ang
	obj.L.Visible = true
end
local function hideLine(obj)
	obj.O.Visible = false
	obj.L.Visible = false
end

local function ensure(key)
	if drawings[key] then return drawings[key] end
	local f = Instance.new("Folder")
	f.Name = tostring(key)
	f.Parent = holder
	local d = { F = f, Box = {} }
	for i = 1, 8 do d.Box[i] = mkLine(f) end
	d.Tracer = mkLine(f)
	local function txt(sz)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.GothamBold
		t.TextStrokeTransparency = 0
		t.TextSize = sz
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Visible = false
		t.ZIndex = 6
		t.Parent = f
		return t
	end
	d.Name = txt(12)
	d.HP = txt(10)
	drawings[key] = d
	return d
end
local function hide(d)
	for _, v in pairs(d.Box) do hideLine(v) end
	hideLine(d.Tracer)
	d.Name.Visible = false
	d.HP.Visible = false
end

local function drawModel(key, model, label)
	local d = ensure(key)
	if not CFG.esp or not alive(model) then hide(d) return end
	local hrp = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("UpperTorso")
	local head = model:FindFirstChild("Head")
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hrp or not head then hide(d) return end
	cam = workspace.CurrentCamera
	local mid, on = cam:WorldToViewportPoint(hrp.Position)
	if not on or mid.Z <= 0 then hide(d) return end
	local top = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.5, 0))
	local bot = cam:WorldToViewportPoint(hrp.Position - Vector3.new(0, 3, 0))
	local h = math.abs(top.Y - bot.Y)
	local w = h / 2
	local x1, x2 = mid.X - w / 2, mid.X + w / 2
	local y1, y2 = top.Y, bot.Y
	local col = CFG.espColor
	if CFG.espBox then
		local c = math.clamp(w * 0.25, 6, 14)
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
	if CFG.espName then
		d.Name.Text = label or model.Name
		d.Name.Position = UDim2.fromOffset(mid.X - 80, y1 - 16)
		d.Name.Size = UDim2.fromOffset(160, 14)
		d.Name.Visible = true
	else
		d.Name.Visible = false
	end
	if CFG.espHP and hum then
		d.HP.Text = math.floor(hum.Health) .. " HP"
		d.HP.Position = UDim2.fromOffset(mid.X - 80, y2 + 2)
		d.HP.Size = UDim2.fromOffset(160, 12)
		d.HP.Visible = true
	else
		d.HP.Visible = false
	end
	if CFG.espTracer then
		local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y)
		drawLine(d.Tracer, center, Vector2.new(mid.X, mid.Y), col)
	else
		hideLine(d.Tracer)
	end
end

C(RunService.RenderStepped, function()
	if not CFG.esp then
		for _, d in pairs(drawings) do hide(d) end
		return
	end
	local seen = {}
	if CFG.players then
		for _, pl in ipairs(Players:GetPlayers()) do
			if isEnemyPlayer(pl) and pl.Character then
				seen[pl] = true
				drawModel(pl, pl.Character, pl.Name)
			end
		end
	end
	if CFG.bots then
		local rigs = workspace:FindFirstChild("BotRigs")
		if rigs then
			for _, m in ipairs(rigs:GetChildren()) do
				if m:IsA("Model") and isEnemyBot(m) then
					seen[m] = true
					drawModel(m, m, m.Name)
				end
			end
		end
	end
	for k, d in pairs(drawings) do
		if not seen[k] then hide(d) end
	end
end)

-- FOV circle
local fovGui = Instance.new("ScreenGui")
fovGui.Name = "LV_Voxel_FOV"
fovGui.IgnoreGuiInset = true
fovGui.ResetOnSpawn = false
pcall(function()
	if gethui then fovGui.Parent = gethui() else fovGui.Parent = CoreGui end
end)
if not fovGui.Parent then fovGui.Parent = lp:WaitForChild("PlayerGui") end
local fovCircle = Instance.new("Frame")
fovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
fovCircle.BackgroundTransparency = 1
fovCircle.Parent = fovGui
Instance.new("UICorner", fovCircle).CornerRadius = UDim.new(1, 0)
local fovStroke = Instance.new("UIStroke")
fovStroke.Thickness = 1.5
fovStroke.Color = Color3.fromRGB(255, 255, 255)
fovStroke.Parent = fovCircle

C(RunService.RenderStepped, function()
	cam = workspace.CurrentCamera
	if not cam then return end
	local show = CFG.showFov and (CFG.silent or CFG.autoShot)
	fovCircle.Visible = show
	if show then
		local c = cam.ViewportSize / 2
		fovCircle.Position = UDim2.fromOffset(c.X, c.Y)
		fovCircle.Size = UDim2.fromOffset(CFG.fov * 2, CFG.fov * 2)
		local t = pick()
		fovStroke.Color = t and Color3.fromRGB(80, 255, 120) or Color3.fromRGB(255, 255, 255)
	end
end)

-- ===== UI (simple) =====
local function parentGui(gui)
	pcall(function()
		if gethui then gui.Parent = gethui() else gui.Parent = CoreGui end
	end)
	if not gui.Parent then gui.Parent = lp:WaitForChild("PlayerGui") end
end

local gui = Instance.new("ScreenGui")
gui.Name = "LV_Voxel_UI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100
parentGui(gui)

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(280, 420)
main.Position = UDim2.fromScale(0.02, 0.2)
main.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
main.BorderSizePixel = 0
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Size = UDim2.new(1, -40, 0, 32)
title.Position = UDim2.fromOffset(12, 6)
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextColor3 = Color3.fromRGB(235, 199, 246)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "Luau Vanguard · Voxel"
title.Parent = main

local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(26, 26)
close.Position = UDim2.new(1, -32, 0, 8)
close.BackgroundColor3 = Color3.fromRGB(40, 40, 48)
close.Text = "X"
close.TextColor3 = Color3.fromRGB(200, 200, 210)
close.Font = Enum.Font.GothamBold
close.TextSize = 12
close.Parent = main
Instance.new("UICorner", close).CornerRadius = UDim.new(0, 6)

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.fromOffset(10, 40)
list.Size = UDim2.new(1, -20, 1, -50)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 4
list.CanvasSize = UDim2.fromOffset(0, 520)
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
	ind.Size = UDim2.fromOffset(16, 16)
	ind.Position = UDim2.new(1, -28, 0.5, -8)
	ind.BackgroundColor3 = default and Color3.fromRGB(100, 220, 140) or Color3.fromRGB(70, 70, 80)
	ind.Parent = row
	Instance.new("UICorner", ind).CornerRadius = UDim.new(1, 0)
	row.MouseButton1Click:Connect(function()
		CFG[key] = not CFG[key]
		ind.BackgroundColor3 = CFG[key] and Color3.fromRGB(100, 220, 140) or Color3.fromRGB(70, 70, 80)
	end)
end

local function addSlider(text, key, min, max, default)
	CFG[key] = default
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 48)
	row.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	row.Parent = list
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
	local lab = Instance.new("TextLabel")
	lab.BackgroundTransparency = 1
	lab.Position = UDim2.fromOffset(10, 4)
	lab.Size = UDim2.new(1, -20, 0, 16)
	lab.Font = Enum.Font.Gotham
	lab.TextSize = 12
	lab.TextColor3 = Color3.fromRGB(230, 230, 235)
	lab.TextXAlignment = Enum.TextXAlignment.Left
	lab.Text = text .. ": " .. tostring(default)
	lab.Parent = row
	local bar = Instance.new("TextButton")
	bar.Position = UDim2.fromOffset(10, 26)
	bar.Size = UDim2.new(1, -20, 0, 12)
	bar.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
	bar.Text = ""
	bar.Parent = row
	Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new((default - min) / (max - min), 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(235, 199, 246)
	fill.BorderSizePixel = 0
	fill.Parent = bar
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
	local function setFromX(x)
		local rel = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
		local val = math.floor(min + (max - min) * rel + 0.5)
		CFG[key] = val
		fill.Size = UDim2.new(rel, 0, 1, 0)
		lab.Text = text .. ": " .. tostring(val)
	end
	bar.MouseButton1Down:Connect(function()
		local move
		move = UIS.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
				setFromX(input.Position.X)
			end
		end)
		local endc
		endc = UIS.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				if move then move:Disconnect() end
				if endc then endc:Disconnect() end
			end
		end)
		setFromX(UIS:GetMouseLocation().X)
	end)
end

addToggle("Silent Aim", "silent", true)
addToggle("Aimbot (Camera)", "aimbot", false)
addSlider("Aimbot Smooth", "aimbotSmooth", 5, 100, 35)
addToggle("Auto Shot", "autoShot", false)
addToggle("Team Check", "teamCheck", true)
addToggle("Wall Check", "wallcheck", true)
addToggle("Target Players", "players", true)
addToggle("Target Bots", "bots", true)
addToggle("ESP", "esp", true)
addToggle("ESP Box", "espBox", true)
addToggle("ESP Name", "espName", true)
addToggle("ESP HP", "espHP", true)
addToggle("ESP Tracers", "espTracer", false)
addToggle("Show FOV", "showFov", true)
addSlider("FOV", "fov", 40, 400, 160)
addSlider("Hit Chance %", "hitChance", 10, 100, 100)
addSlider("Head Chance %", "headChance", 0, 100, 70)
addSlider("Shot Delay ms", "shotDelay", 0, 200, 60)

-- fix shotDelay to seconds in loop - store ms in slider but convert
-- Override: CFG.shotDelay used as seconds in heartbeat - convert on use
-- Already using CFG.shotDelay as seconds with default 0.06 - slider sets ms numbers
-- Fix heartbeat:
-- patch: use CFG.shotDelay/1000 if > 1

-- Drag UI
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

close.MouseButton1Click:Connect(function()
	if genv.__LV_VOXEL_STOP then genv.__LV_VOXEL_STOP() end
end)

-- fix delay: slider writes ms
local _last = CFG.lastShot
C(RunService.Heartbeat, function()
	-- handled above; adjust delay interpretation
end)

-- Replace auto shot delay check by patching CFG usage - rewrite heartbeat connection is hard
-- Instead set initial and document: shotDelay slider is ms, convert in fire loop
-- Disconnect old auto and add new
for i = #conns, 1, -1 do
	-- leave hooks
end

-- Re-bind auto shot properly
local autoConn
autoConn = RunService.Heartbeat:Connect(function()
	if not CFG.autoShot then return end
	if not hasGun() then return end
	local model = pick()
	if not model then return end
	local now = os.clock()
	local delay = CFG.shotDelay
	if delay > 1 then delay = delay / 1000 end
	if now - CFG.lastShot < delay then return end
	CFG.lastShot = now
	fireClick()
end)
conns[#conns + 1] = autoConn

genv.__LV_VOXEL_STOP = function()
	CFG.silent = false
	CFG.aimbot = false
	CFG.autoShot = false
	CFG.esp = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	pcall(function() holder:Destroy() end)
	pcall(function() fovGui:Destroy() end)
	pcall(function() gui:Destroy() end)
	genv.__LV_VOXEL_STOP = nil
end


-- Aimbot (camera)
C(RunService.RenderStepped, function()
	if not CFG.aimbot then return end
	cam = workspace.CurrentCamera
	if not cam then return end
	local model = pick()
	if not model then return end
	local part = model:FindFirstChild("Head")
		or model:FindFirstChild("UpperTorso")
		or model:FindFirstChild("HumanoidRootPart")
	if not part then return end
	local sm = CFG.aimbotSmooth or 0.35
	if sm > 1 then sm = sm / 100 end
	local alpha = math.clamp(sm, 0.05, 1)
	local goal = CFrame.lookAt(cam.CFrame.Position, part.Position)
	cam.CFrame = cam.CFrame:Lerp(goal, alpha)
end)

print("[Luau Vanguard] Voxel · Silent + Aimbot + ESP + AutoShot · RightShift")
