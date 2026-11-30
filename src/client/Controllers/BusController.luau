--!strict
-- Client side of the bus: the smooth moving bus and riding it (Physics mode), screen fades
-- (Stationary mode moves), the "bus pulling away" view for anyone left outside, and a
-- fallback stand-up from seats.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Client = script.Parent.Parent
local Notify = require(Client:WaitForChild("Notify"))
local Gui = require(Client:WaitForChild("Gui"))
local State = require(Client:WaitForChild("State"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Config = require(Shared:WaitForChild("Config"))

local BusTuning = Config.Tuning.Bus

local BusController = {}

local fade: Frame

function BusController.fade(seconds: number, hold: number?)
	fade.Visible = true
	fade.BackgroundTransparency = 1
	TweenService:Create(fade, TweenInfo.new(seconds * 0.5), { BackgroundTransparency = 0 }):Play()
	task.delay(seconds * 0.5 + (hold or 0.3), function()
		TweenService:Create(fade, TweenInfo.new(seconds), { BackgroundTransparency = 1 }):Play()
		task.delay(seconds, function()
			if fade.BackgroundTransparency >= 0.99 then
				fade.Visible = false
			end
		end)
	end)
end

-- Clone the bus locally and drive the clone away down the road (Stationary mode).
local function pullAway()
	local bus = State.bus()
	if not bus then
		return
	end
	local clone = bus:Clone()
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Constraint") or d:IsA("JointInstance") then
			d:Destroy()
		end
	end
	clone.Name = "LeavingBus"
	clone.Parent = workspace
	local start = clone:GetPivot()
	local t = 0
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt: number)
		t += dt
		local distance = 0.5 * 9 * t * t
		clone:PivotTo(start * CFrame.new(0, 0, -distance))
		if t > 9 then
			conn:Disconnect()
			clone:Destroy()
		end
	end)
end

-- The moving bus (Physics mode) --------------------------------------------------------
--
-- The server moves the bus and sends its pose 30 times a second. Here we draw our own
-- copy of the bus slightly ahead of the last pose we heard (by about the time our own
-- movement takes to reach the server), so the server sees us exactly where we are in the
-- bus. Every physics step we move the bus to its new pose and move our character by
-- exactly the same amount first. To the character's physics the floor never moves, so
-- walking, jumping and landing work as they do on solid ground, at any speed and around
-- any curve. Other riders are drawn at the spot in the bus they report, not where the
-- network last saw them on the road (that lags several studs behind at bus speed).

type Snap = { t: number, cf: CFrame, v: Vector3, w: Vector3 }
type RelSnap = { t: number, rel: CFrame }

local snaps: { Snap } = {}
local poseGen = -1
local latency = 0.06
local corr = CFrame.identity -- prediction error being eased out, in bus space
local simCf: CFrame? = nil -- where the bus was put for the current physics step
local simBus: Model? = nil
local interiorRel = CFrame.identity
local interiorSize = Vector3.zero
local yawPending = 0
local place: { rel: CFrame, frames: number, untilT: number }? = nil
local remote: { [Player]: { RelSnap } } = {}
local sendAccum = 0

local function lead(): number
	return math.clamp(latency, 0, BusTuning.LeadMax)
end

-- Pose of the bus at server time t, from the snapshots (interpolated or extrapolated).
local function predictAt(t: number): CFrame?
	local n = #snaps
	if n == 0 then
		return nil
	end
	local last = snaps[n]
	if t <= last.t then
		for i = n, 2, -1 do
			local a, b = snaps[i - 1], snaps[i]
			if t >= a.t then
				local span = b.t - a.t
				local alpha = if span > 1e-4 then math.clamp((t - a.t) / span, 0, 1) else 1
				return a.cf:Lerp(b.cf, alpha)
			end
		end
		return snaps[1].cf
	end
	local dt = math.clamp(t - last.t, 0, 0.5)
	local rot = last.cf.Rotation
	local spin = last.w.Magnitude
	if spin > 1e-5 then
		rot = CFrame.fromAxisAngle(last.w / spin, spin * dt) * rot
	end
	return CFrame.new(last.cf.Position + last.v * dt) * rot
end

local function insideRel(p: Vector3): boolean
	local q = interiorRel:PointToObjectSpace(p)
	return math.abs(q.X) <= interiorSize.X / 2 + 0.3
		and q.Y >= -interiorSize.Y / 2 - 1.5
		and q.Y <= interiorSize.Y / 2 + 1
		and math.abs(q.Z) <= interiorSize.Z / 2 + 0.3
end

local function yawOf(rotation: CFrame): number
	local look = rotation.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function physicsMode(): boolean
	return State.get("BusMode") == "Physics"
end

local function onPose(gen: any, t: any, cf: any, v: any, w: any)
	if
		type(gen) ~= "number"
		or type(t) ~= "number"
		or typeof(cf) ~= "CFrame"
		or typeof(v) ~= "Vector3"
		or typeof(w) ~= "Vector3"
	then
		return
	end
	local age = math.clamp(State.now() - t, 0, 0.5)
	latency += (age - latency) * 0.08
	if gen ~= poseGen then
		poseGen = gen
		table.clear(snaps)
		corr = CFrame.identity
		simCf = nil
	end
	local n = #snaps
	if n > 0 and t <= snaps[n].t then
		return -- out of order
	end
	local at = State.now() + lead()
	local before = if simCf then predictAt(at) else nil
	table.insert(snaps, { t = t, cf = cf, v = v, w = w })
	while #snaps > 4 do
		table.remove(snaps, 1)
	end
	local after = predictAt(at)
	if before and after then
		-- Keep the drawn bus where it is; ease the difference out over the next frames.
		local fixed = after:Inverse() * before * corr
		corr = if fixed.Position.Magnitude > 12 then CFrame.identity else fixed
	end
end

local function onRiders(t: any, list: any)
	if type(t) ~= "number" or type(list) ~= "table" then
		return
	end
	for _, entry in list do
		local player, rel = entry[1], entry[2]
		if
			typeof(player) == "Instance"
			and player:IsA("Player")
			and player ~= State.player
			and typeof(rel) == "CFrame"
		then
			local buf = remote[player]
			if not buf then
				buf = {}
				remote[player] = buf
			end
			if #buf == 0 or t > buf[#buf].t then
				table.insert(buf, { t = t, rel = rel })
				while #buf > 6 do
					table.remove(buf, 1)
				end
			end
		end
	end
end

local function remoteRel(buf: { RelSnap }, t: number): CFrame?
	local n = #buf
	if n == 0 or State.now() - buf[n].t > 0.7 then
		return nil
	end
	if t >= buf[n].t then
		return buf[n].rel
	end
	for i = n, 2, -1 do
		local a, b = buf[i - 1], buf[i]
		if t >= a.t then
			local span = b.t - a.t
			return a.rel:Lerp(b.rel, if span > 1e-4 then math.clamp((t - a.t) / span, 0, 1) else 1)
		end
	end
	return buf[1].rel
end

-- Draw the other riders at their spot on our copy of the bus.
local function placeRemote(busCf: CFrame)
	local t = State.now() - BusTuning.RemoteRiderDelay
	for player, buf in remote do
		if not player.Parent then
			remote[player] = nil
			continue
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid or humanoid.SeatPart or root.Anchored then
			continue -- seated riders are welded to the bus already
		end
		local rel = remoteRel(buf, t)
		if rel and insideRel(rel.Position) then
			root.CFrame = busCf * rel
		end
	end
end

local function rideStep(dt: number)
	local bus = State.bus()
	local busRoot = bus and bus.PrimaryPart
	if not bus or not busRoot or not physicsMode() or #snaps == 0 then
		simCf = nil
		return
	end
	if bus ~= simBus then
		simBus = bus
		simCf = nil
		local interior = bus:FindFirstChild("Interior", true)
		if interior and interior:IsA("BasePart") then
			interiorRel = busRoot.CFrame:ToObjectSpace(interior.CFrame)
			interiorSize = interior.Size
		end
	end
	local target = predictAt(State.now() + lead())
	if not target then
		return
	end
	corr = corr:Lerp(CFrame.identity, 1 - math.exp(-BusTuning.CorrectionRate * dt))
	local newCf = target * corr
	local old = simCf

	local character = State.character()
	local root = State.root()
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and not root.Anchored then
		if place and os.clock() > place.untilT then
			place = nil
		end
		if place then
			root.CFrame = newCf * place.rel
			root.AssemblyLinearVelocity = Vector3.zero
			place.frames -= 1
			if place.frames <= 0 then
				place = nil
			end
		elseif old and humanoid.Health > 0 then
			local relPos = old:PointToObjectSpace(root.Position)
			if insideRel(relPos) then
				local yaw = yawOf(newCf.Rotation * old.Rotation:Inverse())
				if not humanoid.SeatPart then
					-- Same move as the floor: position fully, turn only around the vertical,
					-- so hills never tip the character over.
					root.CFrame = CFrame.new(newCf * relPos) * CFrame.Angles(0, yaw, 0) * root.CFrame.Rotation
				end
				yawPending += yaw
			end
		end
	end
	busRoot.CFrame = newCf
	simCf = newCf
	placeRemote(newCf)

	-- Tell the server (and through it the others) where we stand in the bus.
	sendAccum += dt
	if root and sendAccum >= 1 / BusTuning.RiderPoseRate then
		sendAccum = 0
		Net.unreliable("RiderPose"):FireServer(newCf:ToObjectSpace(root.CFrame))
	end
end

-- Before drawing: put the bus back where our physics step left it (a pose from the
-- server may have landed since), and the other riders with it.
local function renderStep()
	local bus = State.bus()
	local busRoot = bus and bus.PrimaryPart
	if simCf and busRoot and bus == simBus then
		busRoot.CFrame = simCf
		placeRemote(simCf)
	end
end

-- Turn the view with the bus on curves, before the camera scripts run.
local function turnCamera()
	if yawPending == 0 then
		return
	end
	local yaw = yawPending
	yawPending = 0
	local camera = workspace.CurrentCamera
	if not camera or not BusTuning.CameraTurnsWithBus then
		return
	end
	local focus = camera.Focus.Position
	local spin = CFrame.new(focus) * CFrame.Angles(0, yaw, 0) * CFrame.new(-focus)
	camera.CFrame = spin * camera.CFrame
	camera.Focus = spin * camera.Focus
end

function BusController:Init()
	local sg = Gui.screen("Fade", 50, true)
	fade = Gui.frame(sg, {
		Name = "Black",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 10,
	})
end

function BusController:Start()
	Notify.on("Fade", function(payload: any)
		BusController.fade(if type(payload) == "table" and payload.seconds then payload.seconds else 0.6)
	end)
	Notify.on("BusLeaving", function()
		pullAway()
	end)
	Net.unreliable("BusPose").OnClientEvent:Connect(onPose)
	Net.unreliable("RiderPoses").OnClientEvent:Connect(onRiders)
	Notify.on("BusPlace", function(payload: any)
		if type(payload) == "table" and typeof(payload.rel) == "CFrame" then
			place = { rel = payload.rel, frames = 8, untilT = os.clock() + 3 }
		end
	end)
	RunService.PreSimulation:Connect(rideStep)
	RunService.PreRender:Connect(renderStep)
	RunService:BindToRenderStep("BusTurnCamera", Enum.RenderPriority.Camera.Value - 1, turnCamera)
	-- If a seat in the moving bus won't let go, jumping asks the server to stand us up.
	local UserInputService = game:GetService("UserInputService")
	UserInputService.JumpRequest:Connect(function()
		local character = State.character()
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Sit then
			task.delay(0.25, function()
				if humanoid.Sit then
					Net.event("Move"):FireServer("stand")
				end
			end)
		end
	end)
end

return BusController
