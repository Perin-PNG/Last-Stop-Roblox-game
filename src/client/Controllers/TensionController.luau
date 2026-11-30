--!strict
-- The road watches you. Small, local, harmless scares that build with the tier and your
-- Dread, spaced out so the quiet between them does half the work:
--   roadside   a tall figure stands at the edge of the light ahead, its head following
--              the bus; look straight at it and it's gone, and the streetlight over it dies
--   lightdies  the next streetlight ahead gutters out as the bus reaches it
--   cabin      the cabin lights stutter
--   handprints two pale handprints on the rear window, fading, while you face forward
--   follower   off the bus: footsteps behind you, and something at the fog line that
--              isn't there when you turn
-- And the Driver: while you aren't looking, the Driver's head turns, slowly, toward the
-- cabin. The moment you look, it faces the road again.
--
-- Everything here is drawn only for you. Nothing can touch you or change the run. Reduce
-- jumpscares spaces the scares out further; Reduce flashing turns flickers into slow dips.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Client = script.Parent.Parent
local Notify = require(Client:WaitForChild("Notify"))
local Registry = require(Client:WaitForChild("Registry"))
local State = require(Client:WaitForChild("State"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Log = require(Shared:WaitForChild("Log"))

local Tuning = Config.Tuning.Tension

local TensionController = {}

local player = Players.LocalPlayer
local folder: Folder
local rng = Random.new()

local function setting(key: string): boolean
	local settings = Registry.find("SettingsController")
	return settings ~= nil and settings.get(key) == true
end

local function audio(key: string, at: Vector3?)
	local a = Registry.find("AudioController")
	if a then
		a.play(key, nil, at)
	end
end

-- Only during a live run, on the road or at a stop, and never while the server owns the
-- sky (the dawn) or you're walking The Between.
local function active(): boolean
	local phase = State.get("Phase")
	if phase == nil or phase == "Idle" or phase == "Ending" or phase == "Finale" then
		return false
	end
	local mine = State.mine("State")
	if mine ~= "Aboard" and mine ~= "Outside" then
		return false
	end
	return Lighting.ClockTime <= 4 and State.mine("InBetween") ~= true
end

-- 0..1: how much the night is leaning on you.
local function tension(): number
	local tier = math.clamp((State.get("Tier") :: number?) or 1, 1, 4)
	local dread = (State.mine("Dread") :: number?) or 0
	return math.clamp(Tuning.TierBase[tier] + dread / 250, 0, 1)
end

local function camera(): Camera?
	return workspace.CurrentCamera
end

local function lookedAt(pos: Vector3, cone: number): boolean
	local cam = camera()
	if not cam then
		return false
	end
	local to = pos - cam.CFrame.Position
	if to.Magnitude < 0.1 then
		return true
	end
	return cam.CFrame.LookVector:Dot(to.Unit) >= math.cos(math.rad(cone))
end

local function busFrame(): CFrame?
	local bus = State.bus()
	return if bus then bus:GetPivot() else nil
end

local function ground(at: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list: { Instance } = {}
	for _, name in { "Road", "Stops" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	params.FilterDescendantsInstances = list
	local hit = workspace:Raycast(at + Vector3.new(0, 30, 0), Vector3.new(0, -80, 0), params)
	return if hit then hit.Position else at
end

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Fabric
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	p.Parent = parent
	return p
end

-- A figure that is a little too tall and a little too thin, arms hanging past its knees,
-- head tipped to one side. Returns the model and a function that turns its head to look
-- at a point.
local function tallFigure(at: Vector3, facing: Vector3): (Model, (Vector3) -> ())
	local m = Instance.new("Model")
	m.Name = "Figure"
	m.Parent = folder
	local base = CFrame.lookAt(at, Vector3.new(facing.X, at.Y, facing.Z))
	local dark = Color3.fromRGB(10, 10, 12)
	local coat = Color3.fromRGB(18, 18, 20)
	for side = -1, 1, 2 do
		part(m, "Leg", Vector3.new(0.6, 4.2, 0.6), base * CFrame.new(side * 0.45, 2.1, 0), dark)
		part(
			m,
			"Arm",
			Vector3.new(0.45, 4.6, 0.45),
			base * CFrame.new(side * 1.15, 4.6, 0.1) * CFrame.Angles(0, 0, math.rad(side * 4)),
			coat
		)
		part(m, "Hand", Vector3.new(0.35, 1.3, 0.25), base * CFrame.new(side * 1.3, 1.85, 0.1), dark)
	end
	part(m, "Coat", Vector3.new(1.9, 3.6, 0.9), base * CFrame.new(0, 5.4, 0), coat)
	part(m, "Shoulders", Vector3.new(2.3, 0.6, 0.9), base * CFrame.new(0, 7.0, 0), coat)
	part(m, "Neck", Vector3.new(0.4, 0.8, 0.4), base * CFrame.new(0, 7.6, 0), dark)
	local neck = base * CFrame.new(0, 7.9, 0)
	local head = part(m, "Head", Vector3.new(1.0, 1.35, 1.0), neck * CFrame.new(0, 0.7, 0), dark)
	local eyes: { Part } = {}
	for side = -1, 1, 2 do
		local eye = part(
			m,
			"Eye",
			Vector3.new(0.12, 0.08, 0.05),
			neck * CFrame.new(side * 0.22, 0.85, -0.5),
			Color3.fromRGB(235, 225, 200),
			Enum.Material.Neon
		)
		eye.Transparency = 0.35
		eye.CastShadow = false
		table.insert(eyes, eye)
	end
	m.PrimaryPart = head
	local tilt = math.rad(rng:NextNumber(-18, 18))
	local function look(target: Vector3)
		local flat = Vector3.new(target.X, neck.Position.Y, target.Z)
		if (flat - neck.Position).Magnitude < 0.5 then
			return
		end
		local turned = CFrame.lookAt(neck.Position, flat) * CFrame.Angles(0, 0, tilt)
		head.CFrame = turned * CFrame.new(0, 0.7, 0)
		eyes[1].CFrame = turned * CFrame.new(-0.22, 0.85, -0.5)
		eyes[2].CFrame = turned * CFrame.new(0.22, 0.85, -0.5)
	end
	look(facing)
	return m, look
end

-- Streetlights we've put out, so we can give them back.
type Saved = { light: Light?, color: Color3, material: Enum.Material }
local dimmed: { [BasePart]: Saved } = {}

local function lightOut(lamp: BasePart, seconds: number)
	if dimmed[lamp] then
		return
	end
	local light = lamp:FindFirstChildWhichIsA("Light")
	local saved: Saved = { light = light, color = lamp.Color, material = lamp.Material }
	dimmed[lamp] = saved
	task.spawn(function()
		if setting("reduceFlashing") then
			if light then
				local was = light.Brightness
				TweenService:Create(light, TweenInfo.new(1.5), { Brightness = 0 }):Play()
				task.wait(1.5)
				light.Enabled = false
				light.Brightness = was
			end
		else
			-- Gutter, catch, gutter, gone.
			for _, wait in { 0.08, 0.12, 0.05, 0.3, 0.06, 0.5 } do
				if light then
					light.Enabled = not light.Enabled
				end
				task.wait(wait)
			end
			if light then
				light.Enabled = false
			end
		end
		lamp.Material = Enum.Material.SmoothPlastic
		lamp.Color = Color3.fromRGB(40, 38, 34)
		audio("LightPop", lamp.Position)
		task.wait(seconds)
		if lamp.Parent and dimmed[lamp] == saved then
			lamp.Color = saved.color
			lamp.Material = saved.material
			if light and light.Parent then
				light.Enabled = true
			end
		end
		dimmed[lamp] = nil
	end)
end

local function streetlightNear(at: Vector3, radius: number): BasePart?
	local best: BasePart? = nil
	local bestD = radius
	for _, lamp in CollectionService:GetTagged("Streetlight") do
		if lamp:IsA("BasePart") then
			local light = lamp:FindFirstChildWhichIsA("Light")
			local d = (lamp.Position - at).Magnitude
			if d < bestD and light and light.Enabled then
				best = lamp
				bestD = d
			end
		end
	end
	return best
end

-- Scares -------------------------------------------------------------------------------

local function roadside(): boolean
	local frame = busFrame()
	local cam = camera()
	if not frame or not cam then
		return false
	end
	local ahead = rng:NextNumber(70, 110)
	local side = if rng:NextNumber() < 0.5 then -1 else 1
	local spot = frame * CFrame.new(side * rng:NextNumber(15, 22), 0, -ahead)
	-- Stand under a streetlight if there's one near; the light dies when it goes.
	local lamp = streetlightNear(spot.Position, 40)
	local at = spot.Position
	if lamp then
		local toward = (frame.Position - lamp.Position) * Vector3.new(1, 0, 1)
		at = lamp.Position + (if toward.Magnitude > 0 then toward.Unit * 3 else Vector3.zero)
	end
	local foot = ground(at)
	local m, look = tallFigure(foot, cam.CFrame.Position)
	local born = os.clock()
	local seen = 0
	local conn: RBXScriptConnection? = nil
	conn = RunService.RenderStepped:Connect(function(dt: number)
		local c = camera()
		local f = busFrame()
		if not c or not m.Parent then
			if conn then
				conn:Disconnect()
			end
			return
		end
		look(c.CFrame.Position)
		local head = foot + Vector3.new(0, 8, 0)
		if lookedAt(head, 7) then
			seen += dt
		end
		local behind = f ~= nil and f.LookVector:Dot(head - f.Position) < -4
		if seen > 0.35 or behind or os.clock() - born > Tuning.FigureLife then
			if conn then
				conn:Disconnect()
			end
			m:Destroy()
			if lamp and seen > 0.35 then
				lightOut(lamp, Tuning.LightOutSeconds)
			end
		end
	end)
	return true
end

local function lightdies(): boolean
	local frame = busFrame()
	if not frame then
		return false
	end
	-- The first lit streetlight ahead of the bus, 40..140 studs out.
	local best: BasePart? = nil
	local bestAhead = 141
	for _, lamp in CollectionService:GetTagged("Streetlight") do
		if lamp:IsA("BasePart") and not dimmed[lamp] then
			local rel = frame:PointToObjectSpace(lamp.Position)
			local light = lamp:FindFirstChildWhichIsA("Light")
			if light and light.Enabled and -rel.Z > 40 and -rel.Z < bestAhead and math.abs(rel.X) < 40 then
				best = lamp
				bestAhead = -rel.Z
			end
		end
	end
	if not best then
		return false
	end
	local lamp = best
	-- Wait until the bus is nearly under it.
	task.spawn(function()
		local started = os.clock()
		while os.clock() - started < 12 do
			local f = busFrame()
			if not f or not lamp.Parent then
				return
			end
			if -f:PointToObjectSpace(lamp.Position).Z < 18 then
				break
			end
			task.wait(0.1)
		end
		lightOut(lamp, Tuning.LightOutSeconds)
	end)
	return true
end

local function cabin(): boolean
	if setting("reduceScares") or State.get("Blackout") == true then
		return false
	end
	Notify.emit("BusFlicker", { count = rng:NextInteger(2, 4) })
	return true
end

local function handprints(): boolean
	local bus = State.bus()
	local frame = busFrame()
	local cam = camera()
	local window = bus and bus:FindFirstChild("RearWindow", true)
	if not frame or not cam or not window or not window:IsA("BasePart") then
		return false
	end
	-- Only while you face the front, so you find them when you turn round.
	if cam.CFrame.LookVector:Dot(frame.LookVector) < 0.5 then
		return false
	end
	local m = Instance.new("Model")
	m.Name = "Handprints"
	m.Parent = folder
	local prints: { Part } = {}
	local pale = Color3.fromRGB(200, 196, 188)
	for i = 1, 2 do
		local x = (if i == 1 then -1 else 1) * rng:NextNumber(0.8, 2.6)
		local y = rng:NextNumber(-0.8, 1.2)
		local cf = window.CFrame
			* CFrame.new(x, y, window.Size.Z / 2 + 0.03)
			* CFrame.Angles(0, 0, math.rad(rng:NextNumber(-20, 20)))
		table.insert(prints, part(m, "Palm", Vector3.new(0.9, 1.0, 0.02), cf, pale, Enum.Material.Glass))
		for f = -2, 1 do
			local finger = part(
				m,
				"Finger",
				Vector3.new(0.17, 0.75, 0.02),
				cf * CFrame.new(f * 0.22 + 0.11, 0.85, 0),
				pale,
				Enum.Material.Glass
			)
			table.insert(prints, finger)
		end
		table.insert(
			prints,
			part(
				m,
				"Thumb",
				Vector3.new(0.18, 0.55, 0.02),
				cf * CFrame.new(0.55 * (if i == 1 then 1 else -1), 0.05, 0) * CFrame.Angles(0, 0, math.rad(40)),
				pale,
				Enum.Material.Glass
			)
		)
	end
	-- The window moves with the bus; keep the prints on it.
	local offsets: { [Part]: CFrame } = {}
	for _, p in prints do
		p.Transparency = 0.45
		p.CastShadow = false
		offsets[p] = window.CFrame:ToObjectSpace(p.CFrame)
	end
	local born = os.clock()
	local conn: RBXScriptConnection? = nil
	conn = RunService.RenderStepped:Connect(function()
		local age = os.clock() - born
		if not window.Parent or age > Tuning.HandprintLife then
			if conn then
				conn:Disconnect()
			end
			m:Destroy()
			return
		end
		local fade = 0.45 + 0.55 * math.clamp((age - Tuning.HandprintLife * 0.5) / (Tuning.HandprintLife * 0.5), 0, 1)
		for p, offset in offsets do
			p.CFrame = window.CFrame * offset
			p.Transparency = fade
		end
	end)
	if rng:NextNumber() < 0.5 then
		audio("Knock", window.Position)
	end
	return true
end

local function follower(): boolean
	local root = State.root()
	local cam = camera()
	if not root or not cam then
		return false
	end
	local back = -cam.CFrame.LookVector * Vector3.new(1, 0, 1)
	if back.Magnitude < 0.1 then
		return false
	end
	back = back.Unit
	audio("Footsteps", root.Position + back * 12)
	local foot = ground(root.Position + back * rng:NextNumber(34, 46) + cam.CFrame.RightVector * rng:NextNumber(-8, 8))
	local m, look = tallFigure(foot, root.Position)
	local born = os.clock()
	local seen = 0
	local conn: RBXScriptConnection? = nil
	conn = RunService.RenderStepped:Connect(function(dt: number)
		local c = camera()
		if not c or not m.Parent then
			if conn then
				conn:Disconnect()
			end
			return
		end
		look(c.CFrame.Position)
		if lookedAt(foot + Vector3.new(0, 6, 0), 12) then
			seen += dt
		end
		if seen > 0.12 or os.clock() - born > 6 then
			if conn then
				conn:Disconnect()
			end
			m:Destroy()
		end
	end)
	return true
end

local function pick(): boolean
	local mine = State.mine("State")
	local speed = (State.get("BusSpeed") :: number?) or 0
	local options: { () -> boolean } = {}
	if mine == "Aboard" then
		if speed > 10 then
			table.insert(options, roadside)
			table.insert(options, roadside)
			table.insert(options, lightdies)
		end
		table.insert(options, cabin)
		table.insert(options, handprints)
	elseif mine == "Outside" then
		table.insert(options, follower)
		table.insert(options, lightdies)
	end
	while #options > 0 do
		local i = rng:NextInteger(1, #options)
		local fn = table.remove(options, i) :: () -> boolean
		if fn() then
			return true
		end
	end
	return false
end

-- The Driver's head ---------------------------------------------------------------------

type Head = { real: { BasePart }, clones: { [BasePart]: BasePart }, head: BasePart, turn: number }
local driverHead: Head? = nil
local HEAD_PARTS = { Head = true, Cap = true, CapBrim = true, Hair = true, Ear = true, CapBadge = true }

local function releaseHead()
	local h = driverHead
	if not h then
		return
	end
	for real, clone in h.clones do
		clone:Destroy()
		if real.Parent then
			real.LocalTransparencyModifier = 0
		end
	end
	driverHead = nil
end

local function takeHead(driver: Model): Head?
	local head = driver:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return nil
	end
	local h: Head = { real = {}, clones = {}, head = head, turn = 0 }
	for _, d in driver:GetChildren() do
		if d:IsA("BasePart") and HEAD_PARTS[d.Name] then
			local clone = d:Clone()
			clone:ClearAllChildren()
			clone.Anchored = true
			clone.CanCollide = false
			clone.CanQuery = false
			clone.CanTouch = false
			clone.Parent = folder
			d.LocalTransparencyModifier = 1
			table.insert(h.real, d)
			h.clones[d] = clone
		end
	end
	return h
end

local function headStep(dt: number)
	local bus = State.bus()
	local driver = bus and bus:FindFirstChild("Driver")
	local throw = Registry.find("DriverThrowController")
	local wanted = State.mine("State") == "Aboard" and active() and driver ~= nil and not (throw and throw.active)
	if not wanted then
		releaseHead()
		return
	end
	local h = driverHead
	if h and not h.head:IsDescendantOf(driver :: Instance) then
		releaseHead()
		h = nil
	end
	if not h then
		local taken = takeHead(driver :: Model)
		driverHead = taken
		if not taken then
			return
		end
		h = taken
	end
	assert(h, "driver head")
	local real = h.head
	local cam = camera()
	if not cam then
		return
	end
	-- Turn toward you only while you're not looking. Snap back the moment you do.
	local watching = lookedAt(real.Position, Tuning.DriverWatchCone)
	if watching then
		h.turn = 0
	else
		local max = Tuning.DriverMaxTurn * (0.4 + 0.6 * tension())
		h.turn = math.min(max, h.turn + dt * Tuning.DriverTurnRate)
	end
	local neck = real.CFrame * CFrame.new(0, -0.7, 0)
	local rel = neck:PointToObjectSpace(cam.CFrame.Position)
	local sign = if rel.X >= 0 then -1 else 1
	local turn = neck * CFrame.Angles(0, math.rad(h.turn) * sign, 0) * neck:Inverse()
	for _, r in h.real do
		local clone = h.clones[r]
		if clone then
			clone.CFrame = turn * r.CFrame
		end
	end
end

function TensionController:Init()
	folder = Instance.new("Folder")
	folder.Name = "Tension"
	folder.Parent = workspace
end

function TensionController:Start()
	local nextAt = os.clock() + Tuning.FirstAfter
	local wasActive = false
	RunService.Heartbeat:Connect(function()
		local on = active()
		if on and not wasActive then
			nextAt = os.clock() + Tuning.FirstAfter
		end
		wasActive = on
		if not on then
			if #folder:GetChildren() > 0 and not driverHead then
				folder:ClearAllChildren()
			end
			return
		end
		if os.clock() < nextAt then
			return
		end
		local t = tension()
		local gap = Tuning.GapMax + (Tuning.GapMin - Tuning.GapMax) * t
		if setting("reduceScares") then
			gap *= 1.8
		end
		local fired = pick()
		nextAt = os.clock() + (if fired then gap * rng:NextNumber(0.7, 1.3) else 4)
		if fired then
			Log.info("Tension", "scare at tension", math.floor(t * 100))
		end
	end)
	RunService:BindToRenderStep("DriverHead", Enum.RenderPriority.Camera.Value + 2, headStep)
	player.CharacterRemoving:Connect(releaseHead)
end

return TensionController
