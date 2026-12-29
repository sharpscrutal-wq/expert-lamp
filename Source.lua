
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Workspace = workspace

local LP = Players.LocalPlayer
while not LP do
	task.wait(0.05)
	LP = Players.LocalPlayer
end

local env = (type(getgenv) == "function" and getgenv()) or _G
if type(env.TeamAim) == "table" and type(env.TeamAim.Destroy) == "function" then
	pcall(env.TeamAim.Destroy)
end

local function getGuiParent()
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h ~= nil then
			return h
		end
	end
	local ok, cg = pcall(function()
		return game:GetService("CoreGui")
	end)
	if ok and cg ~= nil then
		return cg
	end
	return LP:WaitForChild("PlayerGui")
end

-- Config

local Config = {
	Menu = {
		Enabled = true,
		ToggleKey = Enum.KeyCode.Insert,
	},
	ESP = {
		Enabled = true,
		ToggleKey = Enum.KeyCode.RightShift,
		TeamCheck = true,
		MaxDistance = 1500,
		Box = true,
		TeamColorBox = true,
		EnemyColor = Color3.fromRGB(255, 70, 70),
		HealthBar = true,
		HealthColorFull = Color3.fromRGB(60, 220, 90),
		HealthColorLow = Color3.fromRGB(255, 60, 60),
		Name = true,
		Distance = true,
		Tracer = true,
		TracerFrom = "Bottom",
		TracerTransparency = 0.4,
		HeadDot = true,
	},
	Aim = {
		Enabled = true,
		TeamCheck = true,
		Keybind = Enum.KeyCode.E,
		Mode = "Hold",
		FOV = 130,
		FOVAnchor = "Center",
		MaxDistance = 1200,
		VisibleCheck = true,
		PartOrder = { "Head", "UpperTorso", "Torso", "HumanoidRootPart" },
		IgnoreForceField = true,
		Silent = {
			Raycast = true,
			Rays = true,
			Mouse = true,
		},
	},
}

-- Team helpers

local function getTeamKey(player)
	if player.Team ~= nil then
		return "team:" .. tostring(player.Team)
	end
	local a = player:GetAttribute("Team")
	if a == nil then
		a = player:GetAttribute("team")
	end
	if a ~= nil then
		return "attr:" .. tostring(a)
	end
	return nil
end

local function sameTeam(player)
	local mine = getTeamKey(LP)
	if mine ~= nil then
		return getTeamKey(player) == mine
	end
	if LP.TeamColor ~= BrickColor.new("White") then
		return player.TeamColor == LP.TeamColor
	end
	return false
end

local function getCharacter(player)
	local char = player.Character
	if not char or not char.Parent then return nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return nil end
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then return nil end
	return char, hum, root
end

local function getAimPart(char)
	for _, name in ipairs(Config.Aim.PartOrder) do
		local part = char:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part
		end
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	return (root and root:IsA("BasePart")) and root or nil
end

local rawRaycast = Workspace.Raycast
local visParams = RaycastParams.new()
visParams.FilterType = Enum.RaycastFilterType.Exclude
visParams.IgnoreWater = true

local function isVisible(char, part)
	local cam = Workspace.CurrentCamera
	if not cam then return true end
	local origin = cam.CFrame.Position
	local delta = part.Position - origin
	if delta.Magnitude < 0.5 then return true end
	local filter = { char }
	if LP.Character then
		table.insert(filter, LP.Character)
	end
	visParams.FilterDescendantsInstances = filter
	local ok, res = pcall(rawRaycast, Workspace, origin, delta, visParams)
	if not ok then return true end
	return res == nil
end

local function aimEligible(player, char)
	if player == LP then return false end
	if Config.Aim.TeamCheck and sameTeam(player) then return false end
	if Config.Aim.IgnoreForceField and char:FindFirstChildOfClass("ForceField") then return false end
	return true
end

local function espEligible(player)
	if player == LP then return false end
	if Config.ESP.TeamCheck and sameTeam(player) then return false end
	return true
end

-- State

local aimState = { pos = nil, part = nil, player = nil, char = nil }
local aimHeld = false
local aimToggled = false
local destroyed = false
local api
local toggleMenu
local syncMenu
local menuKeyListening = false

local function aimActive()
	if not Config.Aim.Enabled then return false end
	local mode = Config.Aim.Mode
	if mode == "Always" then return true end
	if mode == "Toggle" then return aimToggled end
	return aimHeld
end

local conns = {}
local function track(conn)
	table.insert(conns, conn)
	return conn
end

track(UserInputService.InputBegan:Connect(function(input, processed)
	if menuKeyListening then return end
	if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	if input.KeyCode == Config.Menu.ToggleKey then
		if not processed and toggleMenu then
			toggleMenu()
		end
		return
	end
	if processed then return end
	if input.KeyCode == Config.Aim.Keybind then
		if Config.Aim.Mode == "Toggle" then
			aimToggled = not aimToggled
		else
			aimHeld = true
		end
	elseif input.KeyCode == Config.ESP.ToggleKey then
		Config.ESP.Enabled = not Config.ESP.Enabled
	end
end))

track(UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == Config.Aim.Keybind then
		aimHeld = false
	end
end))

local function getCursorViewport()
	local loc = UserInputService:GetMouseLocation()
	local ok, inset = pcall(function()
		return GuiService:GetGuiInset()
	end)
	if ok and typeof(inset) == "Vector2" then
		return Vector2.new(loc.X - inset.X, loc.Y - inset.Y)
	end
	return loc
end

local function fovCenter(cam)
	if Config.Aim.FOVAnchor == "Cursor" then
		return getCursorViewport()
	end
	local size = cam.ViewportSize
	return Vector2.new(size.X * 0.5, size.Y * 0.5)
end

local function findTarget()
	local cam = Workspace.CurrentCamera
	if not cam then return nil end
	local center = fovCenter(cam)
	local maxFov = Config.Aim.FOV
	local camPos = cam.CFrame.Position
	local best, bestScore, bestDist
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LP then
			local char = getCharacter(player)
			if char and aimEligible(player, char) then
				local part = getAimPart(char)
				if part then
					local pos = part.Position
					local dist = (pos - camPos).Magnitude
					if dist > 0.5 and dist <= Config.Aim.MaxDistance then
						local sp, onScreen = cam:WorldToViewportPoint(pos)
						if sp.Z > 0 and onScreen then
							local fovDist = (Vector2.new(sp.X, sp.Y) - center).Magnitude
							if fovDist <= maxFov then
								if (not Config.Aim.VisibleCheck) or isVisible(char, part) then
									if (not bestScore) or fovDist < bestScore
										or (fovDist == bestScore and dist < bestDist) then
										best = { player = player, part = part, pos = pos, dist = dist, char = char }
										bestScore = fovDist
										bestDist = dist
									end
								end
							end
						end
					end
				end
			end
		end
	end
	return best
end

local function updateAim()
	if aimActive() then
		local target = findTarget()
		if target then
			aimState.pos = target.pos
			aimState.part = target.part
			aimState.player = target.player
			aimState.char = target.char
			return
		end
	end
	aimState.pos = nil
	aimState.part = nil
	aimState.player = nil
	aimState.char = nil
end

-- Silent aim hooks

local originalNamecall

local function retargetRay(ray, pos)
	local origin = ray.Origin
	local delta = pos - origin
	local d = delta.Magnitude
	if d < 0.001 then return nil end
	local range = ray.Direction.Magnitude
	if range < 0.001 then range = d end
	return Ray.new(origin, delta.Unit * range)
end

-- Only touches raycasts that look like a weapon's bullet cast:
-- fired from the camera, long range, exclude-filtered, roughly along the view.
-- Viewmodel wall-push and muzzle raycasts stay untouched.
local function isShotCast(origin, direction, params)
	local cam = Workspace.CurrentCamera
	if not cam then return false end
	local camCF = cam.CFrame
	if (origin - camCF.Position).Magnitude > 4 then
		return false
	end
	local mag = direction.Magnitude
	if mag < 40 then
		return false
	end
	if typeof(params) ~= "RaycastParams" then
		return false
	end
	local ok, filterType = pcall(function()
		return params.FilterType
	end)
	if not ok or filterType ~= Enum.RaycastFilterType.Exclude then
		return false
	end
	local look = camCF.LookVector
	-- avoid colon method calls inside the namecall hook: compute dot manually
	local dot = (direction.X * look.X + direction.Y * look.Y + direction.Z * look.Z) / mag
	if dot < 0.5 then
		return false
	end
	return true
end

local function installNamecallHook()
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
		return false
	end
	local ok, original = pcall(hookmetamethod, game, "__namecall", function(self, ...)
		local method = getnamecallmethod()
		local pos = aimState.pos
		if pos then
			if method == "Raycast" and self == Workspace and Config.Aim.Silent.Raycast then
				local origin, direction, params = ...
				if typeof(origin) == "Vector3" and typeof(direction) == "Vector3"
					and isShotCast(origin, direction, params) then
					local delta = pos - origin
					local d = delta.Magnitude
					if d > 0.001 then
						local range = direction.Magnitude
						if range < 0.001 then range = d end
						return originalNamecall(self, origin, delta.Unit * range, params)
					end
				end
				return originalNamecall(self, origin, direction, params)
			elseif (method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList"
				or method == "FindPartOnRayWithWhitelist") and Config.Aim.Silent.Rays then
				local ray, extra, extra2, extra3 = ...
				if typeof(ray) == "Ray" then
					local cam = Workspace.CurrentCamera
					if cam and (ray.Origin - cam.CFrame.Position).Magnitude <= 4 then
						local newRay = retargetRay(ray, pos)
						if newRay then
							return originalNamecall(self, newRay, extra, extra2, extra3)
						end
					end
				end
			end
		end
		return originalNamecall(self, ...)
	end)
	if ok and type(original) == "function" then
		originalNamecall = original
		return true
	end
	return false
end

local function installMouseHook()
	if type(getrawmetatable) ~= "function" then
		return false
	end
	local mouse = LP:GetMouse()
	local ok, mt = pcall(getrawmetatable, mouse)
	if not ok or type(mt) ~= "table" then
		return false
	end
	local oldIndex = rawget(mt, "__index")
	if type(oldIndex) ~= "function" then
		return false
	end
	if type(setreadonly) == "function" then
		pcall(setreadonly, mt, false)
	end
	local setOk = pcall(function()
		rawset(mt, "__index", function(self, key)
			if self == mouse and aimState.pos then
				local pos = aimState.pos
				if key == "Hit" then
					return CFrame.new(pos)
				elseif key == "Target" then
					return aimState.part
				elseif key == "UnitRay" then
					local origin = oldIndex(self, "Origin")
					local delta = pos - origin
					return Ray.new(origin, delta.Magnitude > 0.001 and delta.Unit or Vector3.new(0, 0, -1))
				end
			end
			return oldIndex(self, key)
		end)
	end)
	if type(setreadonly) == "function" then
		pcall(setreadonly, mt, true)
	end
	return setOk
end

local namecallOk = installNamecallHook()
local mouseOk = installMouseHook()

-- ESP renderer

local useDrawing = false
local hasCircle = false
do
	local ok = pcall(function()
		if Drawing == nil or type(Drawing.new) ~= "function" then
			error("no drawing")
		end
		for _, class in ipairs({ "Square", "Line", "Text" }) do
			local obj = Drawing.new(class)
			obj.Visible = false
			obj:Remove()
		end
	end)
	useDrawing = ok
	if useDrawing then
		hasCircle = pcall(function()
			local obj = Drawing.new("Circle")
			obj.Visible = false
			obj:Remove()
		end)
	end
end

local function dset(obj, key, value)
	if obj == nil then return end
	pcall(function()
		obj[key] = value
	end)
end

local function newD(class, props)
	local ok, obj = pcall(Drawing.new, class)
	if not ok or obj == nil then return nil end
	if props then
		for k, v in pairs(props) do
			dset(obj, k, v)
		end
	end
	return obj
end

local function mixColor(a, b, t)
	return Color3.new(
		a.R + (b.R - a.R) * t,
		a.G + (b.G - a.G) * t,
		a.B + (b.B - a.B) * t
	)
end

local function newDrawingEntry()
	local e = {}
	e.boxTop = newD("Line", { Thickness = 1, Visible = false })
	e.boxBottom = newD("Line", { Thickness = 1, Visible = false })
	e.boxLeft = newD("Line", { Thickness = 1, Visible = false })
	e.boxRight = newD("Line", { Thickness = 1, Visible = false })
	e.healthBg = newD("Square", { Filled = true, Visible = false })
	e.healthFill = newD("Square", { Filled = true, Visible = false })
	e.name = newD("Text", { Center = true, Outline = true, OutlineColor = Color3.new(0, 0, 0), Size = 14, Visible = false })
	e.dist = newD("Text", { Center = true, Outline = true, OutlineColor = Color3.new(0, 0, 0), Size = 12, Visible = false })
	e.tracer = newD("Line", { Thickness = 1, Visible = false })
	e.head = hasCircle and newD("Circle", { Filled = true, Radius = 3, NumSides = 16, Visible = false }) or nil

	local list = {
		e.boxTop, e.boxBottom, e.boxLeft, e.boxRight,
		e.healthBg, e.healthFill, e.name, e.dist, e.tracer, e.head,
	}
	if not e.boxTop or not e.name then
		for _, obj in ipairs(list) do
			if obj then pcall(function() obj:Remove() end) end
		end
		return nil
	end
	function e.hide()
		for _, obj in ipairs(list) do
			dset(obj, "Visible", false)
		end
	end
	function e.destroy()
		for _, obj in ipairs(list) do
			dset(obj, "Visible", false)
			if obj then pcall(function() obj:Remove() end) end
		end
		table.clear(list)
	end
	return e
end

local function setBoxLines(e, visible, x, y, w, h, color)
	local lines = { e.boxTop, e.boxBottom, e.boxLeft, e.boxRight }
	for _, obj in ipairs(lines) do
		dset(obj, "Visible", visible)
	end
	if not visible then return end
	local x2 = x + w
	local y2 = y + h
	dset(e.boxTop, "From", Vector2.new(x, y))
	dset(e.boxTop, "To", Vector2.new(x2, y))
	dset(e.boxBottom, "From", Vector2.new(x, y2))
	dset(e.boxBottom, "To", Vector2.new(x2, y2))
	dset(e.boxLeft, "From", Vector2.new(x, y))
	dset(e.boxLeft, "To", Vector2.new(x, y2))
	dset(e.boxRight, "From", Vector2.new(x2, y))
	dset(e.boxRight, "To", Vector2.new(x2, y2))
	for _, obj in ipairs(lines) do
		dset(obj, "Color", color)
		dset(obj, "Transparency", 1)
	end
end

local function updateDrawingEntry(e, d, cfg)
	setBoxLines(e, cfg.Box, d.x, d.y, d.w, d.h, d.color)

	local showHealth = cfg.HealthBar and d.health ~= nil
	dset(e.healthBg, "Visible", showHealth)
	dset(e.healthFill, "Visible", showHealth)
	if showHealth then
		local pct = math.clamp(d.health, 0, 1)
		local bx = d.x - 7
		local barH = math.max(d.h, 1)
		dset(e.healthBg, "Position", Vector2.new(bx, d.y))
		dset(e.healthBg, "Size", Vector2.new(3, barH))
		dset(e.healthBg, "Color", Color3.new(0, 0, 0))
		dset(e.healthBg, "Transparency", 0.45)
		local fillH = barH * pct
		dset(e.healthFill, "Position", Vector2.new(bx, d.y + barH - fillH))
		dset(e.healthFill, "Size", Vector2.new(3, math.max(fillH, 0)))
		dset(e.healthFill, "Color", mixColor(cfg.HealthColorLow, cfg.HealthColorFull, pct))
		dset(e.healthFill, "Transparency", 1)
	end

	dset(e.name, "Visible", cfg.Name)
	if cfg.Name then
		dset(e.name, "Text", d.name)
		dset(e.name, "Position", Vector2.new(d.x + d.w * 0.5, d.y - 18))
		dset(e.name, "Color", d.color)
	end

	dset(e.dist, "Visible", cfg.Distance)
	if cfg.Distance then
		dset(e.dist, "Text", string.format("%dm", math.floor(d.distance + 0.5)))
		dset(e.dist, "Position", Vector2.new(d.x + d.w * 0.5, d.y + d.h + 14))
		dset(e.dist, "Color", Color3.fromRGB(235, 235, 235))
	end

	dset(e.tracer, "Visible", cfg.Tracer)
	if cfg.Tracer then
		local fromX, fromY
		if cfg.TracerFrom == "Top" then
			fromX, fromY = d.vp.X * 0.5, 0
		elseif cfg.TracerFrom == "Center" then
			fromX, fromY = d.vp.X * 0.5, d.vp.Y * 0.5
		else
			fromX, fromY = d.vp.X * 0.5, d.vp.Y
		end
		dset(e.tracer, "From", Vector2.new(fromX, fromY))
		dset(e.tracer, "To", Vector2.new(d.x + d.w * 0.5, d.y + d.h))
		dset(e.tracer, "Color", d.color)
		dset(e.tracer, "Transparency", cfg.TracerTransparency)
	end

	local showHead = cfg.HeadDot and d.headOk and e.head ~= nil
	dset(e.head, "Visible", showHead)
	if showHead then
		dset(e.head, "Position", Vector2.new(d.headX, d.headY))
		dset(e.head, "Color", d.color)
		dset(e.head, "Transparency", 1)
	end
end

local function newGuiRenderer()
	local gui = Instance.new("ScreenGui")
	gui.Name = "TeamAimESP"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 100
	gui.Parent = getGuiParent()
	return gui
end

local function newGuiEntry(gui)
	local function frame(props)
		local f = Instance.new("Frame")
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.Visible = false
		for k, v in pairs(props) do
			f[k] = v
		end
		f.Parent = gui
		return f
	end
	local function label(props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.BorderSizePixel = 0
		l.Font = Enum.Font.SourceSansSemibold
		l.TextSize = 14
		l.TextColor3 = Color3.new(1, 1, 1)
		l.TextStrokeTransparency = 0.4
		l.Text = ""
		l.Visible = false
		for k, v in pairs(props) do
			l[k] = v
		end
		l.Parent = gui
		return l
	end

	local e = {}
	e.box = frame({ ZIndex = 2 })
	e.stroke = Instance.new("UIStroke")
	e.stroke.Thickness = 1
	e.stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	e.stroke.Parent = e.box
	e.healthBg = frame({
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		ZIndex = 2,
	})
	e.healthFill = frame({ BackgroundTransparency = 0, ZIndex = 2 })
	e.name = label({
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(240, 16),
		ZIndex = 3,
	})
	e.dist = label({
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(140, 14),
		TextSize = 12,
		TextColor3 = Color3.fromRGB(235, 235, 235),
		ZIndex = 3,
	})
	e.tracer = frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 0,
		ZIndex = 1,
	})
	e.head = frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 0,
		ZIndex = 2,
	})

	local list = { e.box, e.healthBg, e.healthFill, e.name, e.dist, e.tracer, e.head }
	function e.hide()
		for _, obj in ipairs(list) do
			obj.Visible = false
		end
	end
	function e.destroy()
		e.hide()
		for _, obj in ipairs(list) do
			pcall(function() obj:Destroy() end)
		end
		table.clear(list)
	end
	return e
end

local function updateGuiEntry(e, d, cfg)
	e.box.Visible = cfg.Box
	if cfg.Box then
		e.box.Position = UDim2.fromOffset(d.x, d.y)
		e.box.Size = UDim2.fromOffset(math.max(d.w, 1), math.max(d.h, 1))
		e.stroke.Color = d.color
	end

	local showHealth = cfg.HealthBar and d.health ~= nil
	e.healthBg.Visible = showHealth
	e.healthFill.Visible = showHealth
	if showHealth then
		local pct = math.clamp(d.health, 0, 1)
		local bx = d.x - 7
		local barH = math.max(d.h, 1)
		e.healthBg.Position = UDim2.fromOffset(bx, d.y)
		e.healthBg.Size = UDim2.fromOffset(3, barH)
		local fillH = barH * pct
		e.healthFill.Position = UDim2.fromOffset(bx, d.y + barH - fillH)
		e.healthFill.Size = UDim2.fromOffset(3, math.max(fillH, 0))
		e.healthFill.BackgroundColor3 = mixColor(cfg.HealthColorLow, cfg.HealthColorFull, pct)
	end

	e.name.Visible = cfg.Name
	if cfg.Name then
		e.name.Text = d.name
		e.name.TextColor3 = d.color
		e.name.Position = UDim2.fromOffset(d.x + d.w * 0.5, d.y - 2)
	end

	e.dist.Visible = cfg.Distance
	if cfg.Distance then
		e.dist.Text = string.format("%dm", math.floor(d.distance + 0.5))
		e.dist.Position = UDim2.fromOffset(d.x + d.w * 0.5, d.y + d.h + 2)
	end

	e.tracer.Visible = cfg.Tracer
	if cfg.Tracer then
		local fromX, fromY
		if cfg.TracerFrom == "Top" then
			fromX, fromY = d.vp.X * 0.5, 0
		elseif cfg.TracerFrom == "Center" then
			fromX, fromY = d.vp.X * 0.5, d.vp.Y * 0.5
		else
			fromX, fromY = d.vp.X * 0.5, d.vp.Y
		end
		local toX, toY = d.x + d.w * 0.5, d.y + d.h
		local dx, dy = toX - fromX, toY - fromY
		local length 
