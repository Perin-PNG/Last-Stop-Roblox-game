--!strict
-- Unit 9: spawns the bus, drives it along ChunkService.path, pulls in at stops, works the
-- doors and lights, and answers "who is aboard".
--
-- Physics mode (default): the bus really drives the road. Its floor is an anchored root
-- that the server moves to a CFrame sampled from the path every step (everything else is
-- welded to it). The server sends that pose to every client ("BusPose"), and each client
-- predicts the bus a little ahead of the last pose it heard and moves its own copy, plus
-- its own character, by exactly the same amount every frame (BusController). Riders walk
-- and jump on a floor that, as far as their physics can tell, stands still: no friction
-- tricks, no velocity to lose mid-air. Each client also reports where its character is in
-- the bus ("RiderPose") so the others can draw it in the right seat, and so "aboard"
-- checks never depend on network lag.
--
-- Stationary mode (the fallback, Tuning.Bus.Mode = "Stationary"): the bus stays anchored at
-- the ride spot while each client scrolls scenery past the windows. At each stop the bus,
-- and everyone aboard, is moved to the stop's curb behind a short fade.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Signal = require(Shared.Util.Signal)
local Build = require(Shared.Util.Build)
local Net = require(Shared.Net)
local Log = require(Shared.Log)

local Builders = script.Parent.Parent:WaitForChild("Builders")
local BusBuilder = require(Builders:WaitForChild("BusBuilder"))
local Registry = require(script.Parent.Parent:WaitForChild("Registry"))

local Tuning = Config.Tuning.Bus

export type DriveState = "Parked" | "Cruise" | "Approach" | "Docked" | "Stalled" | "Manual"

local BusService = {}

BusService.mode = Tuning.Mode :: string
BusService.refs = (nil :: any) :: BusBuilder.BusRefs
BusService.s = 0
BusService.speed = 0
BusService.maxSpeed = Tuning.CruiseSpeed
BusService.lateral = Tuning.LaneOffset
BusService.state = "Parked" :: DriveState
BusService.stopS = nil :: number?
BusService.departS = nil :: number?
BusService.doorsOpen = false
BusService.lightsOn = true
BusService.Arrived = Signal.new()
BusService.DoorsChanged = Signal.new()
BusService.Stepped = Signal.new()
BusService.Spawned = Signal.new() -- (refs)

-- Pull-in: bus centre distance from the road centre when docked. The curb is at +20, the
-- bus is 12 wide, so this leaves about 1.5 studs between the doors and the curb.
BusService.PullInOffset = 12.5
BusService.PullInDistance = 170 -- studs before the curb the bus starts moving over
BusService.PullOutDistance = 140
BusService.manual = { throttle = 0, steer = 0, slowUntil = 0 }
BusService.RideSpot = CFrame.new(0, 0, 9000) -- Stationary: road centre frame the bus sits on

local Chunks: any
local World: any
local RunState: Folder
-- Riders' own report of where they stand in the bus: { rel = CFrame (to the root), at = clock }.
local riders: { [Player]: { rel: CFrame, at: number } } = {}
local RIDER_FRESH = 0.6
local stepConn: RBXScriptConnection?
local doorBase: { [Weld]: CFrame } = {}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Bus root CFrame for a road centreline frame and lateral offset.
local function rootCf(road: CFrame, lateral: number): CFrame
	-- The root part is the floor: its top is at local y=0, its centre at y=-0.5.
	return road * CFrame.new(lateral, Tuning.HoverHeight - 0.5, 0)
end

function BusService.busCFrame(): CFrame
	local refs = BusService.refs
	if not refs then
		return CFrame.identity
	end
	return refs.root.CFrame * CFrame.new(0, 0.5, 0)
end

-- Is a world position inside the bus cabin?
function BusService.isInside(pos: Vector3): boolean
	local refs = BusService.refs
	if not refs then
		return false
	end
	local rel = refs.interior.CFrame:PointToObjectSpace(pos)
	local size = refs.interior.Size
	return math.abs(rel.X) <= size.X / 2 + 0.3
		and rel.Y >= -size.Y / 2 - 1.5
		and rel.Y <= size.Y / 2 + 1
		and math.abs(rel.Z) <= size.Z / 2 + 0.3
end

function BusService.isAboard(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	-- While the bus drives, trust where the rider says it stands in the bus (its own
	-- character is its own to move anyway), as long as the server sees it near the bus.
	local refs = BusService.refs
	local report = riders[player]
	if
		refs
		and BusService.mode == "Physics"
		and report
		and os.clock() - report.at < RIDER_FRESH
		and (root.Position - refs.root.Position).Magnitude < 60
	then
		return BusService.isInside((refs.root.CFrame * report.rel).Position)
	end
	return BusService.isInside(root.Position)
end

-- Where a rider's character is, as the server's bus sees it. While the bus drives this
-- uses the rider's own report, which is free of network lag.
function BusService.riderCFrame(player: Player): CFrame?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local refs = BusService.refs
	local report = riders[player]
	if refs and BusService.mode == "Physics" and report and os.clock() - report.at < RIDER_FRESH then
		local cf = refs.root.CFrame * report.rel
		if (cf.Position - root.Position).Magnitude < 60 then
			return cf
		end
	end
	return root.CFrame
end

-- Make a loose part ride along inside the bus (dropped items, props).
function BusService.attach(part: BasePart): boolean
	local refs = BusService.refs
	if not refs or not BusService.isInside(part.Position) then
		return false
	end
	part.Parent = refs.model
	for _, d in part:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.Massless = true
			Build.weld(refs.root, d)
		end
	end
	part.Anchored = false
	part.Massless = true
	Build.weld(refs.root, part)
	return true
end

function BusService.playersAboard(): { Player }
	local out = {}
	for _, player in Players:GetPlayers() do
		if BusService.isAboard(player) then
			table.insert(out, player)
		end
	end
	return out
end

-- Motion the clients extrapolate from. Recomputed every physics step.
local motion = {
	gen = 0, -- bumped on every spawn, so clients never smooth across a respawn
	cf = CFrame.identity,
	vel = Vector3.zero,
	angVel = Vector3.zero,
	hasLast = false,
}
local poseAccum = 0

local function setupPhysics(refs: BusBuilder.BusRefs)
	Build.setAnchored(refs.model, false)
	refs.root.Anchored = true
	motion.gen += 1
	motion.cf = refs.root.CFrame
	motion.vel = Vector3.zero
	motion.angVel = Vector3.zero
	motion.hasLast = false
end

-- Move the anchored bus to `goal` and work out how fast it is going.
local function moveTo(refs: BusBuilder.BusRefs, goal: CFrame, dt: number)
	if motion.hasLast and dt > 0 then
		local last = motion.cf
		motion.vel = (goal.Position - last.Position) / dt
		local axis, angle = (last.Rotation:Inverse() * goal.Rotation):ToAxisAngle()
		if angle > 1e-5 and axis.Magnitude > 0.5 then
			motion.angVel = last:VectorToWorldSpace(axis.Unit) * (angle / dt)
		else
			motion.angVel = Vector3.zero
		end
	end
	motion.cf = goal
	motion.hasLast = true
	refs.root.CFrame = goal
end

local function sendPose(dt: number)
	poseAccum += dt
	if poseAccum < 1 / Tuning.PoseRate then
		return
	end
	poseAccum = 0
	Net.unreliable("BusPose")
		:FireAllClients(motion.gen, workspace:GetServerTimeNow(), motion.cf, motion.vel, motion.angVel)
end

-- Build the bus at distance s along the current path.
function BusService.spawn(s: number, livery: Color3?)
	BusService.despawn()
	BusService.mode = Tuning.Mode
	RunState:SetAttribute("BusMode", BusService.mode)
	local road: CFrame
	if BusService.mode == "Physics" then
		road = Chunks.path:sample(s)
	else
		road = BusService.RideSpot
	end
	BusService.s = s
	BusService.speed = 0
	BusService.lateral = Tuning.LaneOffset
	BusService.state = "Parked"
	BusService.stopS = nil
	BusService.departS = nil
	local at = rootCf(road, BusService.lateral) * CFrame.new(0, 0.5, 0)
	local refs = BusBuilder.build(World.Folders.Bus, at, livery)
	refs.model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	BusService.refs = refs
	table.clear(doorBase)
	for _, weld in refs.doorWelds do
		doorBase[weld] = weld.C0
	end
	BusService.setDoors(false, true)
	if BusService.mode == "Physics" then
		setupPhysics(refs)
	end
	Log.info("Bus", "Spawned in", BusService.mode, "mode at s =", s)
	local parts = 0
	for _, d in refs.model:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	if parts > Config.Tuning.Budget.PartsInBus then
		Log.warn("Budget", "The bus has", parts, "parts (budget", Config.Tuning.Budget.PartsInBus .. ")")
	end
	BusService.Spawned:Fire(refs)
end

function BusService.despawn()
	if BusService.refs then
		BusService.refs.model:Destroy()
		BusService.refs = nil :: any
	end
	motion.hasLast = false
end

-- Doors. Leaves slide outward along the side wall, then stop colliding.
function BusService.setDoors(open: boolean, instant: boolean?)
	local refs = BusService.refs
	if not refs then
		return
	end
	BusService.doorsOpen = open
	RunState:SetAttribute("DoorsOpen", open)
	local slide = BusBuilder.DoorWidth / 2 - 0.15
	for _, weld in refs.doorWelds do
		local leaf = weld.Part1 :: BasePart
		local dir = if leaf:GetAttribute("DoorLeaf") == 1 then -1 else 1
		local base = doorBase[weld] or weld.C0
		local goal = if open then CFrame.new(0.45, 0, dir * slide) * base else base
		if instant then
			weld.C0 = goal
		else
			TweenService:Create(weld, TweenInfo.new(Tuning.DoorOpenTime, Enum.EasingStyle.Quad), { C0 = goal }):Play()
		end
		if open then
			leaf.CanCollide = false
		else
			task.delay(if instant then 0 else Tuning.DoorOpenTime, function()
				if not BusService.doorsOpen and leaf.Parent then
					leaf.CanCollide = true
				end
			end)
		end
	end
	BusService.DoorsChanged:Fire(open)
	Net.notifyAll("Doors", { open = open })
end

-- Cabin lights by bank (1 front, 2 middle, 3 rear), or all banks when bank is nil.
function BusService.setLights(on: boolean, bank: number?)
	local refs = BusService.refs
	if not refs then
		return
	end
	for b, lights in refs.lightBanks do
		if bank == nil or bank == b then
			for _, light in lights do
				light.Enabled = on
			end
		end
	end
	for _, tube in refs.lightTubes do
		if bank == nil or tube:GetAttribute("Bank") == bank then
			tube.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			tube.Color = if on then Build.Colors.Fluor else Color3.fromRGB(70, 74, 72)
		end
	end
	if bank == nil then
		BusService.lightsOn = on
		refs.model:SetAttribute("LightsOn", on)
	end
end

function BusService.setHeadlights(on: boolean)
	local refs = BusService.refs
	if refs then
		for _, light in refs.headlights do
			light.Enabled = on
		end
	end
end

-- Drive to (and stop at) distance stopS along the path.
function BusService.driveTo(stopS: number)
	BusService.stopS = stopS
	BusService.state = "Approach"
end

-- Leave the current stop and cruise.
function BusService.depart()
	BusService.departS = BusService.s
	BusService.stopS = nil
	BusService.state = "Cruise"
end

-- Stalled (no fuel): stay put even if the doors close.
function BusService.stall(on: boolean)
	if on then
		BusService.state = "Stalled"
	elseif BusService.state == "Stalled" then
		BusService.state = "Docked"
	end
end

function BusService.velocity(): Vector3
	if BusService.refs and BusService.mode == "Physics" then
		return motion.vel
	end
	return Vector3.zero
end

-- Put a character in the bus at a world CFrame. In Physics mode the client is told the
-- spot relative to the bus too, because its own copy of the bus is a little ahead of the
-- server's.
function BusService.placeCharacter(character: Model, cf: CFrame)
	character:PivotTo(cf)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
	end
	local refs = BusService.refs
	local player = Players:GetPlayerFromCharacter(character)
	if refs and player and BusService.mode == "Physics" then
		riders[player] = nil
		Net.notify(player, "BusPlace", { rel = refs.root.CFrame:ToObjectSpace(cf) })
	end
end

-- Move every character and NPC aboard by the same offset as the bus (Stationary mode and
-- the Physics-mode reset only; never during a physics ride).
local function carryAboard(fn: () -> ())
	local refs = BusService.refs
	if not refs then
		fn()
		return
	end
	local before = refs.root.CFrame
	local riders: { Model } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if character and root and BusService.isInside(root.Position) then
			table.insert(riders, character)
		end
	end
	for _, model in World.Folders.Passengers:GetChildren() do
		if model:IsA("Model") and model.PrimaryPart and BusService.isInside(model.PrimaryPart.Position) then
			table.insert(riders, model)
		end
	end
	local offsets: { [Model]: CFrame } = {}
	for _, m in riders do
		offsets[m] = before:ToObjectSpace(m:GetPivot())
	end
	fn()
	local after = refs.root.CFrame
	for m, rel in offsets do
		if m.Parent then
			m:PivotTo(after * rel)
		end
	end
end

-- Stationary mode: put the bus at a road frame (stop curb lane or ride spot).
function BusService.placeAt(road: CFrame, lateral: number)
	local refs = BusService.refs
	if not refs then
		return
	end
	BusService.lateral = lateral
	carryAboard(function()
		refs.model:PivotTo(rootCf(road, lateral) * CFrame.new(0, 0.5, 0))
	end)
end

-- Where the bus will sit at a stop, as a root-frame CFrame (for lining up prefabs).
function BusService.dockedCFrame(curbRoad: CFrame): CFrame
	return rootCf(curbRoad, BusService.PullInOffset) * CFrame.new(0, 0.5, 0)
end

-- The finale's drive: a player at the wheel sets throttle and steer.
local Finale = Config.Tuning.Finale

function BusService.beginManual()
	BusService.state = "Manual"
	BusService.stopS = nil
	BusService.departS = nil
	BusService.manual.throttle = 0
	BusService.manual.steer = 0
	BusService.manual.slowUntil = 0
end

function BusService.endManual()
	BusService.manual.throttle = 0
	BusService.manual.steer = 0
	if BusService.state == "Manual" then
		BusService.state = "Parked"
	end
end

-- Throttle in [0, 1], steer in [-1, 1]. Checked by the caller; clamped again here.
function BusService.setInput(throttle: number, steer: number)
	BusService.manual.throttle = math.clamp(throttle, 0, 1)
	BusService.manual.steer = math.clamp(steer, -1, 1)
end

-- Knock the bus down to a crawl for a moment (it hit something).
function BusService.jolt(seconds: number)
	BusService.manual.slowUntil = os.clock() + seconds
	BusService.speed *= 0.35
end

local function manualStep(dt: number)
	local m = BusService.manual
	local fuel = (RunState:GetAttribute("Fuel") :: number?) or 1
	local cap = if os.clock() < m.slowUntil then 0.35 else 1
	local target = if fuel > 0 then m.throttle * Finale.DriveSpeed * cap else 0
	if target > BusService.speed then
		BusService.speed = math.min(target, BusService.speed + Tuning.Accel * 1.4 * dt)
	else
		BusService.speed = math.max(target, BusService.speed - Tuning.Brake * dt)
	end
	BusService.s += BusService.speed * dt
	local grip = if BusService.speed > 2 then 1 else 0.25
	BusService.lateral = math.clamp(
		BusService.lateral + m.steer * Finale.DriveSteerSpeed * grip * dt,
		-Finale.DriveLaneHalfWidth,
		Finale.DriveLaneHalfWidth
	)
	RunState:SetAttribute("BusSpeed", math.floor(BusService.speed + 0.5))
end

local manualYaw = 0

local function physicsStep(dt: number)
	local refs = BusService.refs
	if not refs then
		return
	end
	if BusService.state == "Manual" then
		manualStep(dt)
		-- Ease the nose into a turn instead of snapping it.
		local yaw = -BusService.manual.steer * 0.06 * math.min(1, BusService.speed / 10)
		manualYaw += (yaw - manualYaw) * math.min(1, dt * 6)
		local goal = rootCf(Chunks.path:sample(BusService.s), BusService.lateral) * CFrame.Angles(0, manualYaw, 0)
		moveTo(refs, goal, dt)
		sendPose(dt)
		BusService.Stepped:Fire(dt)
		return
	end
	local path = Chunks.path
	local target = BusService.maxSpeed
	local state = BusService.state
	if state == "Parked" or state == "Docked" or state == "Stalled" then
		target = 0
	end
	local remaining = math.huge
	if BusService.stopS then
		remaining = BusService.stopS - BusService.s
		target = math.min(target, math.sqrt(math.max(0, 2 * Tuning.Brake * remaining)))
	end
	if target > BusService.speed then
		BusService.speed = math.min(target, BusService.speed + Tuning.Accel * dt)
	else
		BusService.speed = target
	end
	BusService.s += BusService.speed * dt
	if BusService.stopS and state == "Approach" then
		if remaining <= 0.4 or (remaining < 3 and BusService.speed < 1) then
			BusService.s = BusService.stopS
			BusService.speed = 0
			BusService.state = "Docked"
			BusService.Arrived:Fire()
		end
	end
	-- Lateral: pull in near the curb, pull out after leaving.
	local lane, curb = Tuning.LaneOffset, BusService.PullInOffset
	if BusService.stopS then
		local t = 1 - math.clamp((BusService.stopS - BusService.s) / BusService.PullInDistance, 0, 1)
		BusService.lateral = lane + (curb - lane) * smooth(t)
	elseif BusService.departS then
		local t = math.clamp((BusService.s - BusService.departS) / BusService.PullOutDistance, 0, 1)
		BusService.lateral = curb + (lane - curb) * smooth(t)
		if t >= 1 then
			BusService.departS = nil
		end
	else
		BusService.lateral = lane
	end
	local road = path:sample(BusService.s)
	moveTo(refs, rootCf(road, BusService.lateral), dt)
	RunState:SetAttribute("BusSpeed", math.floor(BusService.speed + 0.5))
	sendPose(dt)
	BusService.Stepped:Fire(dt)
end

local function stationaryStep(dt: number)
	-- The ride is faked on clients; the server only tracks a virtual distance so ride
	-- events and the "approach" timing work the same in both modes.
	local state = BusService.state
	if state == "Manual" then
		manualStep(dt)
		BusService.Stepped:Fire(dt)
		return
	end
	local target = if state == "Cruise" or state == "Approach" then BusService.maxSpeed else 0
	if target > BusService.speed then
		BusService.speed = math.min(target, BusService.speed + Tuning.Accel * dt)
	else
		BusService.speed = math.max(target, BusService.speed - Tuning.Brake * dt)
	end
	BusService.s += BusService.speed * dt
	RunState:SetAttribute("BusSpeed", math.floor(BusService.speed + 0.5))
	if state == "Approach" and BusService.stopS and BusService.s >= BusService.stopS then
		BusService.speed = 0
		BusService.state = "Docked"
		BusService.Arrived:Fire()
	end
	BusService.Stepped:Fire(dt)
end

function BusService:Init()
	Chunks = Registry.get("ChunkService")
	World = Registry.get("WorldService")
	RunState = World.RunState
	RunState:SetAttribute("BusMode", Tuning.Mode)
end

function BusService:Start()
	stepConn = RunService.PreSimulation:Connect(function(dt: number)
		if not BusService.refs then
			return
		end
		if BusService.mode == "Physics" then
			physicsStep(dt)
		else
			stationaryStep(dt)
		end
	end)
	-- Fallback stand-up: a seated rider whose jump didn't free them asks to stand.
	Net.on("Move", function(player: Player, action: any)
		if action ~= "stand" then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.SeatPart then
			local weld = humanoid.SeatPart:FindFirstChild("SeatWeld")
			if weld then
				weld:Destroy()
			end
			humanoid.Sit = false
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
	-- Riders report where they stand in the bus; pass it on so every client draws them in
	-- the right place on its own copy of the bus.
	Net.on("RiderPose", function(player: Player, rel: any)
		if typeof(rel) ~= "CFrame" then
			Net.drop(player)
			return
		end
		local p = (rel :: CFrame).Position
		if p.X ~= p.X or p.Y ~= p.Y or p.Z ~= p.Z or p.Magnitude > 80 then
			return
		end
		riders[player] = { rel = rel :: CFrame, at = os.clock() }
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		riders[player] = nil
	end)
	local relayAccum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		relayAccum += dt
		if relayAccum < 1 / Tuning.RiderPoseRate or BusService.mode ~= "Physics" or not BusService.refs then
			return
		end
		relayAccum = 0
		local list: { { any } } = {}
		local clock = os.clock()
		for player, report in riders do
			if clock - report.at < RIDER_FRESH and player.Parent then
				table.insert(list, { player :: any, report.rel :: any })
			end
		end
		if #list > 0 then
			Net.unreliable("RiderPoses"):FireAllClients(workspace:GetServerTimeNow(), list)
		end
	end)
	Log.info("Bus", "Ready, mode", Tuning.Mode)
end

function BusService.stop()
	if stepConn then
		stepConn:Disconnect()
		stepConn = nil
	end
end

return BusService
