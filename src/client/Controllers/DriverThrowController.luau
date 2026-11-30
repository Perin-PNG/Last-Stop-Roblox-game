--!strict
-- Patience zero, on screen. The Driver gets out of his seat, walks down the aisle, lifts
-- the offender by the collar, carries them to the nearest door and throws them out. The
-- thrown rider lies limp on the road and watches the bus pull away without them.
--
-- Every client draws its own standing Driver from the shared timeline (Shared/DriverThrow)
-- and hides the seated one. The thrown rider's client also carries its own character
-- (it owns its physics), throws it, and runs the camera. The server ragdolls the body so
-- everyone sees it go limp, and stands it back up once the bus has gone.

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
local DriverThrow = require(Shared:WaitForChild("DriverThrow"))
local Log = require(Shared:WaitForChild("Log"))

local DriverThrowController = {}
DriverThrowController.active = false

local player = Players.LocalPlayer

local UNIFORM = Color3.fromRGB(32, 48, 72)
local TROUSERS = Color3.fromRGB(26, 28, 34)
local SKIN = Color3.fromRGB(150, 140, 130)
local VOID = Color3.fromRGB(0, 0, 0)

type Rig = {
	model: Model,
	parts: { [string]: BasePart },
	steps: Sound,
}

type Scene = {
	plan: DriverThrow.Plan,
	start: number,
	victim: number,
	rig: Rig,
	hidden: { BasePart },
	flickered: boolean,
	mine: boolean,
	thrown: boolean,
	landed: boolean,
	grabFrom: CFrame?,
	restore: { [BasePart]: boolean },
	look: number,
	shake: number,
	blur: BlurEffect?,
	tint: ColorCorrectionEffect?,
	held: RBXScriptConnection?,
	thrownAt: number,
}

local scene: Scene? = nil
local controls: any = nil

-- Rig -------------------------------------------------------------------------------------

local function part(model: Model, name: string, size: Vector3, color: Color3, opts: { [string]: any }?): BasePart
	local o: { [string]: any } = opts or {}
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = o.material or Enum.Material.SmoothPlastic
	p.Shape = o.shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = o.shadow ~= false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function buildRig(): Rig
	local model = Instance.new("Model")
	model.Name = "DriverStanding"
	local parts: { [string]: BasePart } = {}
	local function add(name: string, size: Vector3, color: Color3, opts: { [string]: any }?)
		parts[name] = part(model, name, size, color, opts)
	end
	local fabric = { material = Enum.Material.Fabric }
	add("Pelvis", Vector3.new(2.3, 0.8, 1.3), TROUSERS, fabric)
	add("Belt", Vector3.new(2.35, 0.25, 1.35), Color3.fromRGB(12, 12, 14))
	add("Buckle", Vector3.new(0.35, 0.22, 0.06), Color3.fromRGB(170, 150, 90), { material = Enum.Material.Metal })
	add("Torso", Vector3.new(2.6, 2.7, 1.4), UNIFORM, fabric)
	add("Shoulders", Vector3.new(3.2, 0.9, 1.5), UNIFORM, fabric)
	add("Collar", Vector3.new(1.3, 0.3, 1.0), Color3.fromRGB(200, 200, 192))
	add("Tie", Vector3.new(0.32, 1.5, 0.06), Color3.fromRGB(70, 18, 20))
	add("NameTag", Vector3.new(0.6, 0.18, 0.05), Color3.fromRGB(190, 190, 182), { material = Enum.Material.Metal })
	add("Neck", Vector3.new(0.7, 0.5, 0.7), SKIN)
	add("Head", Vector3.new(1.3, 1.4, 1.3), SKIN)
	add("Face", Vector3.new(1.12, 1.06, 0.08), VOID, { shadow = false })
	add("EyeL", Vector3.new(0.14, 0.06, 0.04), Color3.fromRGB(150, 148, 138), { material = Enum.Material.Neon })
	add("EyeR", Vector3.new(0.14, 0.06, 0.04), Color3.fromRGB(150, 148, 138), { material = Enum.Material.Neon })
	add("Hair", Vector3.new(1.35, 0.7, 0.5), Color3.fromRGB(46, 42, 40))
	add("EarL", Vector3.new(0.15, 0.4, 0.3), SKIN)
	add("EarR", Vector3.new(0.15, 0.4, 0.3), SKIN)
	add("Cap", Vector3.new(1.45, 0.45, 1.45), UNIFORM, fabric)
	add("CapBand", Vector3.new(1.48, 0.12, 1.48), Color3.fromRGB(12, 12, 14))
	add("CapBrim", Vector3.new(1.3, 0.12, 0.7), Color3.fromRGB(15, 15, 18))
	add("CapBadge", Vector3.new(0.35, 0.3, 0.06), Color3.fromRGB(200, 170, 80), { material = Enum.Material.Metal })
	for _, side in { "L", "R" } do
		add("Epaulette" .. side, Vector3.new(0.7, 0.12, 0.5), Color3.fromRGB(190, 160, 70))
		add("UpperArm" .. side, Vector3.new(0.78, 1.45, 0.78), UNIFORM, fabric)
		add("Forearm" .. side, Vector3.new(0.72, 1.35, 0.72), UNIFORM, fabric)
		add("Cuff" .. side, Vector3.new(0.76, 0.18, 0.76), Color3.fromRGB(190, 160, 70))
		add("Hand" .. side, Vector3.new(0.52, 0.62, 0.36), SKIN)
		add("Thigh" .. side, Vector3.new(0.95, 1.8, 0.95), TROUSERS, fabric)
		add("Shin" .. side, Vector3.new(0.85, 1.7, 0.85), TROUSERS, fabric)
		add("Shoe" .. side, Vector3.new(0.85, 0.45, 1.35), Color3.fromRGB(14, 14, 16))
	end
	local steps = Instance.new("Sound")
	steps.Name = "Steps"
	steps.SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3"
	steps.PlaybackSpeed = 0.55
	steps.Volume = 1.1
	steps.Looped = true
	steps.RollOffMaxDistance = 90
	steps.Parent = parts.Torso
	return { model = model, parts = parts, steps = steps }
end

local function smooth(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

type Pose = {
	crouch: number, -- 0 standing, 1 seated
	stride: number, -- radians through the walk cycle
	strideAmount: number,
	lean: number,
	armL: number, -- shoulder pitch, + reaches forward
	armR: number,
	elbow: number,
	headYaw: number,
	headPitch: number,
	headRoll: number,
}

local function place(rig: Rig, base: CFrame, pose: Pose)
	local p = rig.parts
	local hipY = 3.5 + (2.3 - 3.5) * pose.crouch + math.abs(math.cos(pose.stride)) * 0.08 * pose.strideAmount
	local seated = math.rad(90) * pose.crouch
	for i, side in { "L", "R" } do
		local s = if i == 1 then -1 else 1
		local phase = pose.stride + (if i == 1 then 0 else math.pi)
		local swing = seated + math.sin(phase) * 0.55 * pose.strideAmount
		local knee = seated + math.max(0, -math.cos(phase)) * 0.75 * pose.strideAmount
		local hip = base * CFrame.new(s * 0.55, hipY, 0) * CFrame.Angles(swing, 0, 0)
		p["Thigh" .. side].CFrame = hip * CFrame.new(0, -0.9, 0)
		local kneeCf = hip * CFrame.new(0, -1.8, 0) * CFrame.Angles(-knee, 0, 0)
		p["Shin" .. side].CFrame = kneeCf * CFrame.new(0, -0.85, 0)
		local ankle = kneeCf * CFrame.new(0, -1.65, 0)
		p["Shoe" .. side].CFrame = CFrame.new(ankle.Position) * base.Rotation * CFrame.new(0, 0.05, -0.25)
	end
	local torsoBase = base
		* CFrame.new(0, hipY, 0)
		* CFrame.Angles(-pose.lean, math.sin(pose.stride) * 0.06 * pose.strideAmount, 0)
	p.Pelvis.CFrame = torsoBase * CFrame.new(0, 0.2, 0)
	p.Belt.CFrame = torsoBase * CFrame.new(0, 0.62, 0)
	p.Buckle.CFrame = torsoBase * CFrame.new(0, 0.62, -0.7)
	p.Torso.CFrame = torsoBase * CFrame.new(0, 2.0, 0)
	p.Shoulders.CFrame = torsoBase * CFrame.new(0, 3.05, 0.05)
	p.Collar.CFrame = torsoBase * CFrame.new(0, 3.45, 0.02)
	p.Tie.CFrame = torsoBase * CFrame.new(0, 2.6, -0.72)
	p.NameTag.CFrame = torsoBase * CFrame.new(0.75, 2.9, -0.72)
	p.Neck.CFrame = torsoBase * CFrame.new(0, 3.65, -0.05)
	for i, side in { "L", "R" } do
		local s = if i == 1 then -1 else 1
		p["Epaulette" .. side].CFrame = torsoBase * CFrame.new(s * 1.25, 3.52, 0.1)
		local pitch = if i == 1 then pose.armL else pose.armR
		local phase = pose.stride + (if i == 1 then math.pi else 0)
		pitch += math.sin(phase) * 0.25 * pose.strideAmount
		local shoulder = torsoBase * CFrame.new(s * 1.6, 3.2, 0) * CFrame.Angles(pitch, 0, s * -0.06)
		p["UpperArm" .. side].CFrame = shoulder * CFrame.new(0, -0.72, 0)
		local elbow = shoulder * CFrame.new(0, -1.42, 0) * CFrame.Angles(pose.elbow, 0, 0)
		p["Forearm" .. side].CFrame = elbow * CFrame.new(0, -0.66, 0)
		p["Cuff" .. side].CFrame = elbow * CFrame.new(0, -1.28, 0)
		p["Hand" .. side].CFrame = elbow * CFrame.new(0, -1.62, 0)
	end
	local head = torsoBase
		* CFrame.new(0, 3.85, -0.1)
		* CFrame.Angles(0, pose.headYaw, 0)
		* CFrame.Angles(pose.headPitch, 0, pose.headRoll)
	p.Head.CFrame = head * CFrame.new(0, 0.7, 0)
	p.Face.CFrame = head * CFrame.new(0, 0.62, -0.62)
	p.EyeL.CFrame = head * CFrame.new(-0.25, 0.78, -0.67)
	p.EyeR.CFrame = head * CFrame.new(0.25, 0.78, -0.67)
	p.Hair.CFrame = head * CFrame.new(0, 0.85, 0.45)
	p.EarL.CFrame = head * CFrame.new(-0.7, 0.7, 0.05)
	p.EarR.CFrame = head * CFrame.new(0.7, 0.7, 0.05)
	p.Cap.CFrame = head * CFrame.new(0, 1.5, 0)
	p.CapBand.CFrame = head * CFrame.new(0, 1.33, 0)
	p.CapBrim.CFrame = head * CFrame.new(0, 1.32, -0.9) * CFrame.Angles(math.rad(-8), 0, 0)
	p.CapBadge.CFrame = head * CFrame.new(0, 1.5, -0.74)
end

-- Scene -----------------------------------------------------------------------------------

local function busFrame(): CFrame?
	local bus = State.bus()
	local floor = bus and bus.PrimaryPart
	if not floor then
		return nil
	end
	return floor.CFrame * CFrame.new(0, 0.5, 0)
end

local function getControls(): any
	if controls then
		return controls
	end
	local scripts = player:FindFirstChild("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(function()
			return (require :: any)(module):GetControls()
		end)
		if ok then
			controls = result
		end
	end
	return controls
end

local function setControls(on: boolean)
	local c = getControls()
	if c then
		if on then
			c:Enable()
		else
			c:Disable()
		end
	end
end

local function cameraController(): any?
	return Registry.find("CameraController")
end

local function setCinematic(on: boolean)
	local cam = cameraController()
	if cam then
		cam.cinematic = on
		cam.refresh()
	end
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = if on then Enum.CameraType.Scriptable else Enum.CameraType.Custom
		if not on then
			camera.FieldOfView = 70
		end
	end
end

-- Go limp (or stand back up) on this client: the server swaps the joints; the humanoid
-- has to stop fighting them here, where its physics runs.
local function limp(s: Scene, on: boolean)
	local character = State.character()
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	if on then
		humanoid.PlatformStand = false
		humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		for _, d in character:GetDescendants() do
			if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and s.restore[d] == nil then
				s.restore[d] = d.CanCollide
				d.CanCollide = true
			end
		end
	else
		for p, was in s.restore do
			if p.Parent then
				p.CanCollide = was
			end
		end
		table.clear(s.restore)
		humanoid.PlatformStand = false
		humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
		local root = humanoid.RootPart
		if root then
			local look = root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 0.1 then
				flat = Vector3.new(0, 0, -1)
			end
			root.CFrame = CFrame.lookAt(
				root.Position + Vector3.new(0, 1.5, 0),
				root.Position + Vector3.new(0, 1.5, 0) + flat.Unit
			)
		end
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

local function stopHold(s: Scene)
	if s.held then
		s.held:Disconnect()
		s.held = nil
	end
end

local function finish(s: Scene)
	if scene ~= s then
		return
	end
	scene = nil
	DriverThrowController.active = false
	stopHold(s)
	s.rig.model:Destroy()
	for _, p in s.hidden do
		if p.Parent then
			p.LocalTransparencyModifier = 0
		end
	end
	if s.mine then
		limp(s, false)
		setCinematic(false)
		setControls(true)
		if s.blur then
			s.blur:Destroy()
		end
		if s.tint then
			s.tint:Destroy()
		end
	end
end

local function hideSeated(s: Scene)
	local bus = State.bus()
	local driver = bus and bus:FindFirstChild("Driver")
	if not driver then
		return
	end
	for _, d in driver:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
			if not table.find(s.hidden, d) then
				table.insert(s.hidden, d)
			end
		end
	end
end

local function victimCharacter(s: Scene): Model?
	local who = Players:GetPlayerByUserId(s.victim)
	return who and who.Character
end

-- Where the rider hangs from his hands, by pose.
local function holdCf(driverCf: CFrame, pose: string, a: number): CFrame
	local hold = DriverThrow.Hold
	if pose == "windup" then
		-- Draw back, then heave toward the door.
		local back = smooth(a / 0.55)
		local heave = smooth((a - 0.55) / 0.45)
		hold = hold * CFrame.new(0, -0.5 * back + 0.9 * heave, 0.8 * back - 2.4 * heave)
	end
	local sway = math.sin(os.clock() * 7) * 0.06
	return driverCf * hold * CFrame.Angles(math.rad(-12) + sway, math.pi, sway)
end

local function poseFor(s: Scene, poseName: string, a: number, t: number, driverCf: CFrame): Pose
	local pose: Pose = {
		crouch = 0,
		stride = 0,
		strideAmount = 0,
		lean = 0.1,
		armL = 0.05,
		armR = 0.05,
		elbow = 0.15,
		headYaw = 0,
		headPitch = -0.12,
		headRoll = 0.14,
	}
	local walking = poseName == "walk" or poseName == "drag"
	if walking then
		local speed = if poseName == "drag" then DriverThrow.Drag else DriverThrow.Walk
		pose.stride = t * speed / 3.4 * math.pi
		pose.strideAmount = if poseName == "drag" then 0.7 else 1
	end
	if poseName == "rise" then
		local k = smooth(a)
		pose.crouch = 1 - k
		pose.armL = math.rad(70) * (1 - k)
		pose.armR = pose.armL
		pose.elbow = 0.4 * (1 - k) + 0.15 * k
		pose.lean = 0.25 * (1 - k) + 0.1 * k
	elseif poseName == "sit" then
		local k = smooth(a)
		pose.crouch = k
		pose.armL = math.rad(70) * k
		pose.armR = pose.armL
		pose.lean = 0.1 + 0.15 * k
	elseif poseName == "grab" then
		local k = smooth(a / 0.6)
		pose.armL = math.rad(78) * k
		pose.armR = math.rad(84) * k
		pose.elbow = 0.15 + 0.25 * k
		pose.lean = 0.1 + 0.12 * k
	elseif poseName == "drag" then
		pose.armL = math.rad(80)
		pose.armR = math.rad(86)
		pose.elbow = 0.35
		pose.strideAmount = 0.7
	elseif poseName == "windup" then
		local back = smooth(a / 0.55)
		local heave = smooth((a - 0.55) / 0.45)
		pose.armL = math.rad(80 - 30 * back + 50 * heave)
		pose.armR = math.rad(86 - 30 * back + 50 * heave)
		pose.elbow = 0.35 + 0.6 * back - 0.9 * heave
		pose.lean = 0.1 - 0.25 * back + 0.5 * heave
	elseif poseName == "linger" then
		local k = smooth(a)
		pose.armL = math.rad(100) * (1 - k)
		pose.armR = math.rad(100) * (1 - k)
		pose.lean = 0.35 * (1 - k) + 0.1 * k
	end
	-- The head: on the rider while he deals with them, otherwise on whoever is closest
	-- to him (that might be you), and it tips a little too far.
	local target: Vector3? = nil
	if poseName == "grab" or poseName == "drag" or poseName == "windup" then
		local body = victimCharacter(s)
		local head = body and body:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			target = head.Position
		end
	else
		local camera = workspace.CurrentCamera
		if camera and (camera.CFrame.Position - driverCf.Position).Magnitude < 16 then
			target = camera.CFrame.Position
		end
	end
	if target then
		local headPos = driverCf * Vector3.new(0, 7.3, 0)
		local rel = driverCf:VectorToObjectSpace(target - headPos)
		local yaw = math.clamp(math.atan2(-rel.X, -rel.Z), -1.2, 1.2)
		local pitch = math.clamp(math.atan2(rel.Y, Vector3.new(rel.X, 0, rel.Z).Magnitude), -0.7, 0.5)
		s.look += (1 - s.look) * 0.15
		pose.headYaw = yaw * s.look
		pose.headPitch = pose.headPitch * (1 - s.look) + pitch * s.look
	else
		s.look *= 0.9
	end
	return pose
end

-- The thrown rider's own body and camera.
local function heldStep(s: Scene)
	local frame = busFrame()
	local character = State.character()
	local root = State.root()
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not frame or not root or not humanoid then
		return
	end
	local t = State.now() - s.start
	local plan = s.plan
	if t < plan.grabAt or s.thrown then
		return
	end
	local pos, yaw, poseName, a = DriverThrow.sample(plan, math.min(t, plan.throwAt - 1e-3))
	local driverCf = frame * CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	local want = holdCf(driverCf, poseName, a)
	if poseName == "grab" then
		s.grabFrom = s.grabFrom or root.CFrame
		local from = s.grabFrom :: CFrame
		want = from:Lerp(want, smooth((t - plan.grabAt) / 0.5))
	end
	humanoid.PlatformStand = true
	root.CFrame = want
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local function throw(s: Scene, frame: CFrame)
	s.thrown = true
	s.thrownAt = os.clock()
	stopHold(s)
	local root = State.root()
	if not root then
		return
	end
	limp(s, true)
	local out = frame.RightVector
	-- Clear the doorway in one push so a limb doesn't catch the frame.
	local rel = frame:PointToObjectSpace(root.Position)
	if rel.X < 5 then
		root.CFrame = CFrame.new(frame * Vector3.new(5, rel.Y, s.plan.doorZ)) * root.CFrame.Rotation
	end
	root.AssemblyLinearVelocity = out * DriverThrow.ThrowOut + frame.UpVector * DriverThrow.ThrowUp
	root.AssemblyAngularVelocity = frame.LookVector * -9
	s.shake = 1.4
	local hit = Instance.new("Sound")
	hit.SoundId = "rbxasset://sounds/action_jump_land.mp3"
	hit.PlaybackSpeed = 0.5
	hit.Volume = 2
	hit.Parent = root
	task.delay(0.55, function()
		hit:Play()
		s.shake = math.max(s.shake, 1)
		s.landed = true
		task.delay(3, function()
			hit:Destroy()
		end)
	end)
	-- Dazed: the world blurs and drains of colour, then slowly comes back.
	local blur = Instance.new("BlurEffect")
	blur.Name = "ThrownBlur"
	blur.Size = 0
	blur.Parent = Lighting
	s.blur = blur
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "ThrownTint"
	tint.Parent = Lighting
	s.tint = tint
	task.delay(0.5, function()
		if blur.Parent then
			blur.Size = 18
			TweenService:Create(blur, TweenInfo.new(5, Enum.EasingStyle.Sine), { Size = 4 }):Play()
		end
		if tint.Parent then
			tint.Saturation = -0.7
			tint.Brightness = 0.25
			TweenService
				:Create(tint, TweenInfo.new(6, Enum.EasingStyle.Sine), { Saturation = -0.35, Brightness = -0.05 })
				:Play()
		end
	end)
end

local function cameraStep(s: Scene, dt: number)
	local camera = workspace.CurrentCamera
	local frame = busFrame()
	if not camera or not frame then
		return
	end
	local t = State.now() - s.start
	local plan = s.plan
	local driver = s.rig.parts.Head
	local character = State.character()
	local head = character and character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	s.shake = math.max(0, s.shake - dt * 1.6)
	local shake = Vector3.new(math.noise(os.clock() * 9, 1), math.noise(os.clock() * 9, 2), 0) * s.shake * 0.35
	if t < plan.grabAt then
		-- Still first person, but the view is dragged round to watch him come.
		local k = smooth(t / 1.2)
		local from = camera.CFrame
		local want = CFrame.lookAt(from.Position, driver.Position)
		camera.CFrame = from:Lerp(want, k)
		return
	end
	if not s.thrown then
		-- Lifted by the collar, face to face with nothing.
		for _, d in (character :: Model):GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 1
			end
		end
		local eye = head.CFrame * CFrame.new(0, 0.3, 0)
		camera.FieldOfView = 62
		camera.CFrame = CFrame.lookAt(eye.Position, driver.Position + Vector3.new(0, 0.2, 0)) * CFrame.new(shake)
		return
	end
	for _, d in (character :: Model):GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 0
		end
	end
	-- On the road: low, beside your own body, looking back at the bus as it goes.
	local bus = frame * Vector3.new(0, 4, s.plan.doorZ)
	local away = frame.RightVector
	local spot = head.Position + away * 5.5 + Vector3.new(0, 2.4, 0) + frame.LookVector * 2
	local blend = smooth((os.clock() - s.thrownAt) / 0.6)
	local focus = head.Position:Lerp(bus:Lerp(head.Position, 0.25), blend)
	camera.FieldOfView = 60
	local want = CFrame.lookAt(spot, focus) * CFrame.new(shake)
	camera.CFrame = camera.CFrame:Lerp(want, math.min(1, dt * 6))
end

local function step(dt: number)
	local s = scene
	if not s then
		return
	end
	local frame = busFrame()
	if not frame then
		finish(s)
		return
	end
	local t = State.now() - s.start
	local plan = s.plan
	if not s.flickered then
		s.flickered = true
		Notify.emit("BusFlicker", { count = 3 })
	end
	if t < plan.doneAt then
		hideSeated(s)
		local pos, yaw, poseName, a = DriverThrow.sample(plan, math.max(0, t))
		local driverCf = frame * CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
		place(s.rig, driverCf, poseFor(s, poseName, a, t, driverCf))
		local walking = poseName == "walk" or poseName == "drag"
		if walking and not s.rig.steps.IsPlaying then
			s.rig.steps:Play()
		elseif not walking and s.rig.steps.IsPlaying then
			s.rig.steps:Stop()
		end
		if s.rig.model.Parent ~= workspace then
			s.rig.model.Parent = workspace
		end
	elseif s.rig.model.Parent then
		-- Back in his seat: the real one takes over again.
		s.rig.model.Parent = nil
		for _, p in s.hidden do
			if p.Parent then
				p.LocalTransparencyModifier = 0
			end
		end
		table.clear(s.hidden)
	end
	if s.mine then
		if not s.thrown and t >= plan.throwAt then
			throw(s, frame)
		end
		cameraStep(s, dt)
		if s.thrown then
			local character = State.character()
			local gone = character == nil or character:GetAttribute("Ragdoll") == nil
			local since = os.clock() - s.thrownAt
			if (since > 1.5 and gone) or since > 45 then
				finish(s)
			end
		end
	elseif t >= plan.doneAt then
		finish(s)
	end
end

local function begin(payload: any)
	if type(payload) ~= "table" or type(payload.userId) ~= "number" or type(payload.z) ~= "number" then
		return
	end
	if scene then
		finish(scene)
	end
	local plan = DriverThrow.plan(payload.z)
	local start = if type(payload.start) == "number" then payload.start else State.now()
	local s: Scene = {
		plan = plan,
		start = start,
		victim = payload.userId,
		rig = buildRig(),
		hidden = {},
		flickered = false,
		mine = payload.userId == player.UserId,
		thrown = false,
		landed = false,
		grabFrom = nil,
		restore = {},
		look = 0,
		shake = 0,
		blur = nil,
		tint = nil,
		held = nil,
		thrownAt = 0,
	}
	scene = s
	DriverThrowController.active = true
	Log.info("DriverThrow", "scene for", payload.userId, "z", payload.z, "lasts", plan.doneAt)
	if s.mine then
		setControls(false)
		local movement = Registry.find("MovementController")
		if movement then
			movement.stop()
		end
		task.delay(plan.grabAt, function()
			if scene == s and not s.thrown then
				setCinematic(true)
				s.held = RunService.PreSimulation:Connect(function()
					heldStep(s)
				end)
			end
		end)
	end
end

function DriverThrowController:Start()
	Notify.on("DriverThrow", begin)
	RunService:BindToRenderStep("DriverThrow", Enum.RenderPriority.Camera.Value + 5, step)
	player.CharacterAdded:Connect(function()
		local s = scene
		if s and s.mine then
			finish(s)
		end
	end)
	-- The run ended or reset under us.
	State.watch("Phase", function(phase: any)
		local s = scene
		if s and (phase == "Idle" or phase == "Ending") then
			finish(s)
		end
	end)
end

return DriverThrowController
