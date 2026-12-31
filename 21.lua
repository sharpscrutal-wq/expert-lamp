--[[
	Voxel Wars Combat Helper
	Made with Perfectus Creator for [🎄  Voxel Wars (place 78884249003161)
]]

local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local VirtualUser = game:GetService("VirtualUser")
local LocalPlayer = Players.LocalPlayer

local SCRIPT_ID = "voxel_wars_combat_helper"
local genv = (type(getgenv) == "function" and getgenv()) or _G

-- Runtime

-- Running the script twice replaces the first copy instead of doubling its loops.
genv.ScriptCreatorUnload = genv.ScriptCreatorUnload or {}
if genv.ScriptCreatorUnload[SCRIPT_ID] then
	pcall(genv.ScriptCreatorUnload[SCRIPT_ID])
end

local running = true
local cleanup = {}
local state = {
	antiAfk = true,
	runAgain = false,
	-- Combat
	silentAim = true,
	targetHead = true,
	visCheck = true,
	aimbot = false,
	aimbotSmooth = 10,
	fovRadius = 200,
	fovCircle = false,
	-- Visuals
	espEnabled = false,
	espNames = true,
	espDist = true,
	espHealth = true,
	espTracer = false,
	espMaxDist = 1000,
	-- Skins
	skinChanger = false,
	skinIndex = 1,
	skinList = {},
}

-- Anything passed here stops with the script: connections, instances, threads, functions.
local function track(item)
	table.insert(cleanup, item)
	return item
end

local function unload()
	if not running then
		return
	end
	running = false
	genv.ScriptCreatorUnload[SCRIPT_ID] = nil
	for index = #cleanup, 1, -1 do
		local item = cleanup[index]
		pcall(function()
			if typeof(item) == "RBXScriptConnection" then
				item:Disconnect()
			elseif typeof(item) == "Instance" then
				item:Destroy()
			elseif type(item) == "thread" then
				task.cancel(item)
			elseif type(item) == "function" then
				item()
			end
		end)
	end
end
genv.ScriptCreatorUnload[SCRIPT_ID] = unload

-- Runs `step` every `interval` seconds while `enabled()` is true. A failing step is
-- reported once and never ends the loop.
local function loop(interval, enabled, step)
	return track(task.spawn(function()
		local reported = false
		while running do
			if enabled() then
				local ok, problem = pcall(step)
				if not ok and not reported then
					reported = true
					warn("[" .. SCRIPT_ID .. "] " .. tostring(problem))
				end
			end
			task.wait(interval)
		end
	end))
end

-- Always ask for the character here: it is replaced on every respawn.
local function getCharacter()
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return character, root, humanoid
end

-- Server 

local function rejoin()
	if #Players:GetPlayers() <= 1 then
		TeleportService:Teleport(game.PlaceId, LocalPlayer)
	else
		TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
	end
end

local function serverHop(emptiest)
	local address = string.format(
		"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=%s&excludeFullGames=true&limit=100",
		game.PlaceId,
		emptiest and "Asc" or "Desc"
	)
	local ok, page = pcall(function()
		return HttpService:JSONDecode(game:HttpGet(address))
	end)
	if not ok or type(page) ~= "table" or type(page.data) ~= "table" then
		return false, "Roblox did not return the server list. Try again in a minute."
	end
	local choices = {}
	for _, server in ipairs(page.data) do
		if server.id ~= game.JobId and (server.playing or 0) < (server.maxPlayers or 0) then
			table.insert(choices, server)
		end
	end
	if #choices == 0 then
		return false, "No other server has room right now."
	end
	local pick = emptiest and choices[1] or choices[math.random(#choices)]
	TeleportService:TeleportToPlaceInstance(game.PlaceId, pick.id, LocalPlayer)
	return true
end

track(LocalPlayer.Idled:Connect(function()
	if state.antiAfk then
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end
end))

local queueTeleport = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
local savedCopy = "ScriptCreator/scripts/voxel_wars_combat_helper.lua"
local canRunAgain = queueTeleport ~= nil and isfile ~= nil and isfile(savedCopy)
if canRunAgain then
	track(LocalPlayer.OnTeleport:Connect(function(status)
		if status == Enum.TeleportState.Started and state.runAgain then
			queueTeleport(readfile(savedCopy))
		end
	end))
end

-- Interface 

local EXECUTOR_IDENTITY = (type(getthreadidentity) == "function" and getthreadidentity()) or 8
local function restoreIdentity()
	if type(setthreadidentity) == "function" then
		pcall(setthreadidentity, EXECUTOR_IDENTITY)
	end
	if type(setthreadcaps) == "function" then
		pcall(setthreadcaps, EXECUTOR_IDENTITY)
	end
end

local PLUENT_SOURCES = {
	"https://raw.githubusercontent.com/perfectusmim1/Pluent/main/dist/main.lua",
	"https://perfectus-creator.vercel.app/lib/pluent.lua",
}

local Pluent
for _, address in ipairs(PLUENT_SOURCES) do
	local ok, library = pcall(function()
		local source = game:HttpGet(address)
		-- Textbox Font safety on older executors.
		source = string.gsub(source, "f%.Input%.Font,", "Enum.Font.Gotham,")
		local fn, err = loadstring(source)
		assert(fn, tostring(err))
		return fn()
	end)
	if ok and type(library) == "table" and library.CreateWindow then
		Pluent = library
		break
	end
end
assert(Pluent, "Pluent could not be downloaded. Check your connection and run the script again.")

local function loadPluentAddon(file, mirror)
	for _, url in ipairs({
		"https://raw.githubusercontent.com/perfectusmim1/Pluent/main/Addons/" .. file,
		"https://perfectus-creator.vercel.app/lib/" .. mirror,
	}) do
		local ok, addon = pcall(function()
			return loadstring(game:HttpGet(url))()
		end)
		if ok and type(addon) == "table" then
			return addon
		end
	end
	return nil
end

local SaveManager = loadPluentAddon("SaveManager.lua", "pluent-savemanager.lua")
local InterfaceManager = loadPluentAddon("InterfaceManager.lua", "pluent-interfacemanager.lua")

local camera = workspace.CurrentCamera
local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
local touch = game:GetService("UserInputService").TouchEnabled
local Window = Pluent:CreateWindow({
	Title = "Voxel Wars Combat Helper",
	SubTitle = "[🎄  Voxel Wars",
	TabPosition = "Left",
	SidebarCollapsible = true,
	SidebarCollapsed = false,
	TabWidth = touch and 148 or 168,
	Size = UDim2.fromOffset(math.clamp(viewport.X - 24, 340, 700), math.clamp(viewport.Y - 40, 300, 520)),
	Acrylic = false,
	Transparency = false,
	Theme = "Baseplate",
	Accent = "Theme",
	MinimizeKey = Enum.KeyCode.RightShift,
	MinimizeButton = true,
})
local Options = Pluent.Options

local function notify(title, content, subContent, tone)
	restoreIdentity()
	pcall(Pluent.Notify, Pluent, { Title = title, Content = content, SubContent = subContent, Tone = tone, Duration = 5 })
end

-- Combat core 

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RED  = BrickColor.new("Really red")
local BLUE = BrickColor.new("Really blue")

local currentTarget = nil -- { player, character, position }

-- Teams are TeamColor based here: player.Team is always nil in this game.
local function isEnemy(player)
	if not player or player == LocalPlayer then return false end
	local mine, theirs = LocalPlayer.TeamColor, player.TeamColor
	if mine == theirs then return false end
	if mine ~= RED and mine ~= BLUE then return false end
	if theirs ~= RED and theirs ~= BLUE then return false end
	return true
end

local function isProtected(character)
	return character ~= nil and character:GetAttribute("Protected") == true -- spawn shield
end

local function isLobbyBody(character)
	return character ~= nil and character:GetAttribute("LobbyBody") == true -- lobby dummy
end

local function playerColor(player)
	if player.TeamColor == RED  then return Color3.fromRGB(255, 85,  85)  end
	if player.TeamColor == BLUE then return Color3.fromRGB(85,  160, 255) end
	return Color3.fromRGB(220, 220, 220)
end

local function getVisParams(...) -- exclude everything passed in
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ... }
	return params
end

local function aimPartOf(character)
	local head, root = character:FindFirstChild("Head"), character:FindFirstChild("HumanoidRootPart")
	return (state.targetHead and head) or root or head
end

-- Target selection (30 Hz). Chooses the enemy closest to the crosshair inside
-- the FOV radius; visibility-checked so walls are skipped when enabled.
local function findNearest()
	currentTarget = nil
	local character, root = getCharacter()
	if not character or not root then return end

	local cam    = workspace.CurrentCamera
	local camPos = cam.CFrame.Position
	local center = cam.ViewportSize * 0.5
	local best, bestDist = nil, math.huge

	for _, p in ipairs(Players:GetPlayers()) do
		if not isEnemy(p) then continue end
		local ec = p.Character
		if not ec or isLobbyBody(ec) or isProtected(ec) then continue end
		local humanoid = ec:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then continue end

		local part = aimPartOf(ec)
		if not part then continue end
		local tpos = part.Position

		local sp, onScreen = cam:WorldToViewportPoint(tpos)
		if not onScreen or sp.Z <= 0 then continue end

		local sd = (Vector2.new(sp.X, sp.Y) - center).Magnitude
		if sd > state.fovRadius or sd >= bestDist then continue end

		if state.visCheck then
			-- Exclude both characters, so only geometry blocks line of sight.
			local visParams = getVisParams(character, ec)
			if workspace:Raycast(camPos, tpos - camPos, visParams) then continue end
		end

		best, bestDist = { player = p, character = ec, position = tpos }, sd
	end
	currentTarget = best
end

-- Silent aim, Every weapon family (AR/SMG/DMR/Sniper/LMG/Pistol/
-- Shotgun) calls GunRecoil:spreadDir(dir, cone, extra) right before its fire
-- remote. We swap the direction toward the target and rotate the camera so
-- the game's own aimDir (camera LookVector) agrees without that the server
-- rejects the shot. hookfunction patches in place here, so GR.spreadDir must
-- NOT be reassigned afterwards (verified on this executor; restorefunction
-- works for cleanup)
local trampoline
local silentAimOriginal
local function installSilentAimHook()
	if genv.__vwSilentAimInstalled then return end
	if type(hookfunction) ~= "function" then return end
	local okGR, GR = pcall(require, ReplicatedStorage.Voxel.GunRecoil)
	if not okGR or type(GR) ~= "table" or type(GR.spreadDir) ~= "function" then return end

	local orig = GR.spreadDir
	local hook = function(self, dir, cone, extra)
		if state.silentAim and currentTarget then
			local ec = currentTarget.character
			local part = ec and aimPartOf(ec)
			if part and ec.Parent then
				local cam = workspace.CurrentCamera
				local aim = part.Position + Vector3.new(0, 0.4, 0)
				local toEnemy = aim - cam.CFrame.Position
				if toEnemy.Magnitude > 2 then
					dir = toEnemy.Unit
					cam.CFrame = CFrame.lookAt(cam.CFrame.Position, aim)
				end
			end
		end
		return trampoline(self, dir, cone, extra)
	end
	trampoline = hookfunction(orig, hook)
	if type(trampoline) ~= "function" then
		trampoline = nil
		return -- hook failed: leave the game untouched
	end
	silentAimOriginal = orig
	genv.__vwSilentAimInstalled = true
end

-- Aimbot: hold the right mouse button, smoothly turn toward the target
local aimbotDown = false
track(UserInputService.InputBegan:Connect(function(input, gp)
	if not gp and input.UserInputType == Enum.UserInputType.MouseButton2 then
		aimbotDown = true
	end
end))
track(UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		aimbotDown = false
	end
end))

local fpsAvg = 60
track(RunService.Heartbeat:Connect(function(dt)
	fpsAvg = fpsAvg * 0.95 + (1 / math.max(dt, 0.001)) * 0.05
	if state.aimbot and aimbotDown and currentTarget then
		local ec = currentTarget.character
		local part = ec and aimPartOf(ec)
		if part then
			local cam = workspace.CurrentCamera
			local goal = CFrame.lookAt(cam.CFrame.Position, part.Position)
			local alpha = math.clamp(dt * state.aimbotSmooth * 0.75, 0, 1)
			cam.CFrame = cam.CFrame:Lerp(goal, alpha)
		end
	end
end))

-- Enemy ESP (Drawing API)

local espFont = (Drawing.Fonts and (Drawing.Fonts.Monospace or Drawing.Fonts.UI)) or 3

local function newText(size)
	local t = Drawing.new("Text")
	t.Center, t.Outline, t.OutlineColor = true, true, Color3.new(0, 0, 0)
	t.Size, t.Font, t.Visible = size, espFont, false
	return t
end

local function newLine(thick)
	local l = Drawing.new("Line")
	l.Thickness, l.Transparency, l.Visible = thick or 1, 1, false
	return l
end

local function newSquare(filled)
	local s = Drawing.new("Square")
	s.Filled, s.Transparency, s.Visible = filled == true, 1, false
	return s
end

local function setCornerBox(lines, x, y, w, h, col, visible)
	local cw, ch = w * 0.22, h * 0.22
	local x2, y2 = x + w, y + h
	lines[1].From, lines[1].To = Vector2.new(x, y),   Vector2.new(x + cw, y)
	lines[2].From, lines[2].To = Vector2.new(x, y),   Vector2.new(x, y + ch)
	lines[3].From, lines[3].To = Vector2.new(x2, y),  Vector2.new(x2 - cw, y)
	lines[4].From, lines[4].To = Vector2.new(x2, y),  Vector2.new(x2, y + ch)
	lines[5].From, lines[5].To = Vector2.new(x, y2),  Vector2.new(x + cw, y2)
	lines[6].From, lines[6].To = Vector2.new(x, y2),  Vector2.new(x, y2 - ch)
	lines[7].From, lines[7].To = Vector2.new(x2, y2), Vector2.new(x2 - cw, y2)
	lines[8].From, lines[8].To = Vector2.new(x2, y2), Vector2.new(x2, y2 - ch)
	for _, l in ipairs(lines) do l.Color, l.Visible = col, visible end
end

local espBoxes = {}

local function makeESPEntry()
	local entry = {
		name = newText(13), dist = newText(11),
		tracer = newLine(1), head = newSquare(true),
		hpBg = newSquare(true), hpBar = newSquare(true),
	}
	entry.corners = {}
	for i = 1, 8 do entry.corners[i] = newLine(1.5) end
	return entry
end

local function hideESP(e)
	for _, l in ipairs(e.corners) do l.Visible = false end
	e.name.Visible, e.dist.Visible, e.tracer.Visible = false, false, false
	e.head.Visible, e.hpBg.Visible, e.hpBar.Visible = false, false, false
end

local function removeESP(e)
	pcall(function()
		for _, l in ipairs(e.corners) do l:Remove() end
		e.name:Remove() e.dist:Remove() e.tracer:Remove()
		e.head:Remove() e.hpBg:Remove() e.hpBar:Remove()
	end)
end

local COL_HP_HIGH = Color3.fromRGB(60, 220, 90)
local COL_HP_LOW  = Color3.fromRGB(255, 60,  60)

local function lerpColor(a, b, t)
	return Color3.new(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end

local function updateESP()
	if not state.espEnabled then
		if next(espBoxes) then
			for _, e in pairs(espBoxes) do removeESP(e) end
			espBoxes = {}
		end
		return
	end

	local character, root = getCharacter()
	if not character or not root then return end

	local cam = workspace.CurrentCamera
	local vp  = cam.ViewportSize
	local active = {}

	for _, p in ipairs(Players:GetPlayers()) do
		if not isEnemy(p) then continue end
		local ec = p.Character
		if not ec or isLobbyBody(ec) then continue end
		local humanoid = ec:FindFirstChildOfClass("Humanoid")
		local rp = ec:FindFirstChild("HumanoidRootPart")
		if not humanoid or not rp then continue end

		local dist3d = (root.Position - rp.Position).Magnitude
		if dist3d > state.espMaxDist then continue end

		active[p] = true
		local e = espBoxes[p] or makeESPEntry()
		espBoxes[p] = e

		local pos, onScreen = cam:WorldToViewportPoint(rp.Position)
		if not onScreen or pos.Z <= 0 then hideESP(e) continue end

		local topV = cam:WorldToViewportPoint(rp.Position + Vector3.new(0, 2.9, 0))
		local botV = cam:WorldToViewportPoint(rp.Position - Vector3.new(0, 3.1, 0))
		local h = math.abs(topV.Y - botV.Y)
		local w = h * 0.5
		local x, y = pos.X - w * 0.5, topV.Y
		local col = playerColor(p)

		setCornerBox(e.corners, x, y, w, h, col, true)

		local hp = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
		local bw = math.max(2, w * 0.07)
		local bx = x - bw - 2
		e.hpBg.Visible, e.hpBg.Color = state.espHealth, Color3.new(0.08, 0.08, 0.08)
		e.hpBg.Size, e.hpBg.Position = Vector2.new(bw, h), Vector2.new(bx, y)
		local fillH = h * hp
		e.hpBar.Visible, e.hpBar.Color = state.espHealth, lerpColor(COL_HP_LOW, COL_HP_HIGH, hp)
		e.hpBar.Size, e.hpBar.Position = Vector2.new(bw, math.max(fillH, 1)), Vector2.new(bx, y + h - fillH)

		local head = ec:FindFirstChild("Head")
		if head then
			local hsp, hOn = cam:WorldToViewportPoint(head.Position)
			e.head.Visible = hOn and hsp.Z > 0
			e.head.Color = col
			e.head.Size, e.head.Position = Vector2.new(4, 4), Vector2.new(hsp.X - 2, hsp.Y - 2)
		else
			e.head.Visible = false
		end

		e.name.Visible, e.name.Text, e.name.Color = state.espNames, p.Name, col
		e.name.Position = Vector2.new(pos.X, y - 15)

		e.dist.Visible, e.dist.Text = state.espDist, string.format("%.0fm", dist3d)
		e.dist.Color, e.dist.Position = Color3.new(0.9, 0.9, 0.9), Vector2.new(pos.X, y + h + 2)

		e.tracer.Visible = state.espTracer
		e.tracer.Color, e.tracer.Transparency = col, 0.6
		e.tracer.From, e.tracer.To = Vector2.new(vp.X * 0.5, vp.Y), Vector2.new(pos.X, y + h)
	end

	for p, e in pairs(espBoxes) do
		if not active[p] then removeESP(e) espBoxes[p] = nil end
	end
end

-- FOV circle overlay
local fovDraw = Drawing.new("Circle")
fovDraw.Thickness, fovDraw.NumSides = 1, 64
fovDraw.Filled, fovDraw.Transparency = false, 0.7
fovDraw.Color, fovDraw.Visible = Color3.new(1, 1, 1), false
track(function() pcall(function() fovDraw:Remove() end) end)
track(function()
	for _, e in pairs(espBoxes) do removeESP(e) end
	espBoxes = {}
end)

-- Loops
local statRow -- assigned when the Combat tab's Status section is built

loop(1 / 30, function() return true end, findNearest)
loop(1 / 20, function() return true end, function()
	updateESP()
	local cam = workspace.CurrentCamera
	fovDraw.Visible = state.fovCircle
	fovDraw.Position = cam.ViewportSize * 0.5
	fovDraw.Radius = state.fovRadius
	if statRow and statRow.Set then
		statRow:Set("target", currentTarget and currentTarget.player.Name or "none")
		statRow:Set("fps", tostring(math.floor(fpsAvg + 0.5)))
	end
end)

-- Skin changer (client side visual only) 

local okSkins, skinsModule = pcall(require, ReplicatedStorage.Game.WeaponSkins)
local skinLIST = (okSkins and skinsModule and skinsModule.LIST) or {}
for _, entry in ipairs(skinLIST) do
	-- Keep only skins that actually paint something (skips FACTORY etc.)
	if type(entry) == "table" and entry.image and #state.skinList < 40 then
		table.insert(state.skinList, {
			name    = tostring(entry.name or entry.id or "?"),
			plastic = entry.plastic,
			image   = tostring(entry.image),
		})
	end
end

-- Paint the held tool, Texture only exists on Decal/Texture (setting it on a
-- BasePart throws), so parts get the color and decals get the image
local function applySkin()
	if not state.skinChanger then return end
	local skin = state.skinList[state.skinIndex]
	if not skin then return end
	local character = LocalPlayer.Character
	if not character then return end

	local seen, tools = {}, {}
	local held = character:FindFirstChildWhichIsA("Tool")
	if held then tools[#tools + 1] = held seen[held] = true end
	local backpackTool = LocalPlayer.Backpack and LocalPlayer.Backpack:FindFirstChildWhichIsA("Tool")
	if backpackTool and not seen[backpackTool] then tools[#tools + 1] = backpackTool end

	for _, tool in ipairs(
