--!strict
-- Makes the threats walk instead of glide. The server moves each rig's root; here, on each
-- client, the legs and arms are rehung on local joints and swing with how fast the root is
-- really moving. A chase is a lurching, uneven run with the arms out; a standing threat
-- twitches now and then. Watchers (mannequins, scarecrows) get nothing: they only ever
-- move between frames, which is the point.
--
-- All local and cosmetic: the server's parts, hitboxes and timing are untouched.

local RunService = game:GetService("RunService")

local EntityAnimator = {}

type Swing = { weld: Weld, base: CFrame, pivot: CFrame, side: number, arm: boolean }
type Rig = {
	model: Model,
	root: BasePart,
	swings: { Swing },
	last: Vector3,
	speed: number,
	phase: number,
	twitchAt: number,
	twitch: number,
	scale: number,
}

local rigs: { [Model]: Rig } = {}
local rng = Random.new()

local LEG = { Leg = true, Shoe = true }
local ARM = { Arm = true, Hand = true, Finger = true }

local function setup(model: Model)
	if rigs[model] then
		return
	end
	local root = model:FindFirstChild("Root")
	if not root or not root:IsA("BasePart") then
		return
	end
	-- Mannequins (ball joints) and scarecrows (arms on a crossbar) don't walk.
	if model:FindFirstChild("Joint") then
		return
	end
	local scale = root.Size.Y / 2
	local swings: { Swing } = {}
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and (LEG[d.Name] or ARM[d.Name]) and d ~= root then
			if d.Name == "Arm" and d.Size.X > d.Size.Y then
				return
			end
			local base = root.CFrame:ToObjectSpace(d.CFrame)
			local arm = ARM[d.Name] == true
			local side = if base.Position.X >= 0 then 1 else -1
			-- Hips at the root's centre; shoulders 2.1 up (scaled with the rig).
			local pivot = CFrame.new(side * 0.5 * scale, if arm then 2.1 * scale else 0, 0)
			for _, c in d:GetChildren() do
				if c:IsA("WeldConstraint") then
					c:Destroy()
				end
			end
			for _, c in root:GetChildren() do
				if c:IsA("WeldConstraint") and (c.Part0 == d or c.Part1 == d) then
					c:Destroy()
				end
			end
			local weld = Instance.new("Weld")
			weld.Name = "Swing"
			weld.Part0 = root
			weld.Part1 = d
			weld.C0 = base
			weld.Parent = d
			table.insert(swings, { weld = weld, base = base, pivot = pivot, side = side, arm = arm })
		end
	end
	if #swings == 0 then
		return
	end
	rigs[model] = {
		model = model,
		root = root,
		swings = swings,
		last = root.Position,
		speed = 0,
		phase = rng:NextNumber(0, math.pi * 2),
		twitchAt = os.clock() + rng:NextNumber(2, 6),
		twitch = 0,
		scale = scale,
	}
end

local function stepRig(rig: Rig, dt: number)
	local pos = rig.root.Position
	local moved = (pos - rig.last) * Vector3.new(1, 0, 1)
	rig.last = pos
	local raw = if dt > 0 then moved.Magnitude / dt else 0
	if raw > 80 then
		raw = 0 -- a teleport, not a stride
	end
	rig.speed += (raw - rig.speed) * math.min(1, dt * 8)
	local chasing = rig.model:GetAttribute("State") == "Chase"
	local stride = math.clamp(rig.speed / 14, 0, 1.2)
	-- Long strides for long legs; a hitch in the rhythm when it runs.
	local rate = rig.speed / (2.2 * rig.scale)
	if chasing then
		rate *= 1 + 0.25 * math.sin(rig.phase * 0.37)
	end
	rig.phase += dt * rate
	local now = os.clock()
	if rig.speed < 0.5 and now >= rig.twitchAt then
		rig.twitch = 1
		rig.twitchAt = now + rng:NextNumber(2.5, 7)
	end
	rig.twitch = math.max(0, rig.twitch - dt * 6)
	for _, s in rig.swings do
		local angle: number
		if s.arm then
			if chasing then
				-- Arms forward and grasping.
				angle = math.rad(-55)
					+ math.sin(rig.phase + (if s.side > 0 then 0 else math.pi)) * math.rad(20) * stride
			else
				angle = math.sin(rig.phase + (if s.side > 0 then 0 else math.pi)) * math.rad(24) * stride
			end
			angle += rig.twitch * math.rad(9) * s.side
		else
			angle = math.sin(rig.phase + (if s.side > 0 then math.pi else 0)) * math.rad(30) * stride
		end
		s.weld.C0 = s.pivot * CFrame.Angles(angle, 0, 0) * s.pivot:Inverse() * s.base
	end
end

function EntityAnimator:Start()
	local folder = workspace:WaitForChild("Entities")
	local function consider(inst: Instance)
		if inst:IsA("Model") and inst.Parent == folder then
			-- Let its parts arrive first.
			task.delay(0.5, function()
				if inst.Parent then
					setup(inst)
				end
			end)
		end
	end
	folder.ChildAdded:Connect(consider)
	folder.ChildRemoved:Connect(function(inst: Instance)
		if inst:IsA("Model") then
			rigs[inst] = nil
		end
	end)
	for _, m in folder:GetChildren() do
		consider(m)
	end
	RunService.RenderStepped:Connect(function(dt: number)
		for model, rig in rigs do
			if not model.Parent or not rig.root.Parent then
				rigs[model] = nil
			else
				stepRig(rig, dt)
			end
		end
	end)
end

return EntityAnimator
