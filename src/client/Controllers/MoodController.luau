--!strict
-- The night's mood, on each client: fog, ambient light, haze and colour grade ease toward
-- a look for where you are. Each tier gets colder, closer and stranger; tunnels go sodium
-- orange and close in; the depot is a little clearer. A layer of ground mist drifts
-- around you, lying flat so it never pokes up through the bus floor.
--
-- Stands down while the server owns the sky (the finale's dawn, when ClockTime is past 4)
-- and while you walk The Between (DreadController sets that fog).

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Client = script.Parent.Parent
local State = require(Client:WaitForChild("State"))

local MoodController = {}

type Mood = {
	fogStart: number,
	fogEnd: number,
	fog: Color3,
	ambient: Color3,
	outdoor: Color3,
	density: number,
	haze: number,
	air: Color3,
	decay: Color3,
	tint: Color3,
	saturation: number,
	contrast: number,
	mist: number, -- mist particles per second
	mistColor: Color3,
}

local MOODS: { [string]: Mood } = {
	lobby = {
		fogStart = 64,
		fogEnd = 595,
		fog = Color3.fromRGB(16, 18, 24),
		ambient = Color3.fromRGB(19, 21, 27),
		outdoor = Color3.fromRGB(27, 30, 40),
		density = 0.36,
		haze = 1.8,
		air = Color3.fromRGB(42, 46, 58),
		decay = Color3.fromRGB(18, 20, 28),
		tint = Color3.fromRGB(240, 242, 255),
		saturation = -0.2,
		contrast = 0.1,
		mist = 4,
		mistColor = Color3.fromRGB(120, 128, 140),
	},
	tier1 = {
		fogStart = 48,
		fogEnd = 442,
		fog = Color3.fromRGB(14, 16, 22),
		ambient = Color3.fromRGB(14, 16, 22),
		outdoor = Color3.fromRGB(22, 26, 35),
		density = 0.42,
		haze = 2.2,
		air = Color3.fromRGB(40, 44, 56),
		decay = Color3.fromRGB(16, 18, 26),
		tint = Color3.fromRGB(235, 240, 255),
		saturation = -0.25,
		contrast = 0.12,
		mist = 7,
		mistColor = Color3.fromRGB(110, 118, 130),
	},
	tier2 = {
		fogStart = 40,
		fogEnd = 366,
		fog = Color3.fromRGB(13, 18, 16),
		ambient = Color3.fromRGB(13, 17, 16),
		outdoor = Color3.fromRGB(19, 26, 24),
		density = 0.46,
		haze = 2.6,
		air = Color3.fromRGB(36, 46, 42),
		decay = Color3.fromRGB(14, 22, 18),
		tint = Color3.fromRGB(232, 246, 236),
		saturation = -0.3,
		contrast = 0.14,
		mist = 11,
		mistColor = Color3.fromRGB(104, 118, 110),
	},
	tier3 = {
		fogStart = 29,
		fogEnd = 289,
		fog = Color3.fromRGB(18, 12, 12),
		ambient = Color3.fromRGB(18, 13, 14),
		outdoor = Color3.fromRGB(26, 19, 21),
		density = 0.5,
		haze = 3,
		air = Color3.fromRGB(52, 36, 36),
		decay = Color3.fromRGB(30, 14, 14),
		tint = Color3.fromRGB(255, 232, 226),
		saturation = -0.36,
		contrast = 0.17,
		mist = 15,
		mistColor = Color3.fromRGB(120, 104, 104),
	},
	tier4 = {
		fogStart = 24,
		fogEnd = 255,
		fog = Color3.fromRGB(8, 8, 11),
		ambient = Color3.fromRGB(13, 13, 18),
		outdoor = Color3.fromRGB(16, 16, 22),
		density = 0.52,
		haze = 3.2,
		air = Color3.fromRGB(30, 30, 40),
		decay = Color3.fromRGB(10, 10, 16),
		tint = Color3.fromRGB(230, 234, 255),
		saturation = -0.4,
		contrast = 0.18,
		mist = 16,
		mistColor = Color3.fromRGB(96, 100, 116),
	},
	tunnel = {
		fogStart = 30,
		fogEnd = 260,
		fog = Color3.fromRGB(34, 22, 10),
		ambient = Color3.fromRGB(34, 26, 16),
		outdoor = Color3.fromRGB(10, 9, 8),
		density = 0.4,
		haze = 1.6,
		air = Color3.fromRGB(70, 48, 26),
		decay = Color3.fromRGB(40, 24, 10),
		tint = Color3.fromRGB(255, 236, 210),
		saturation = -0.2,
		contrast = 0.14,
		mist = 0,
		mistColor = Color3.fromRGB(140, 110, 80),
	},
}

local current: Mood = table.clone(MOODS.tier1)
local inTunnel = false
local mistPart: Part? = nil
local mistEmitter: ParticleEmitter? = nil
local groundY = 0

local function lerpN(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function ease(target: Mood, t: number)
	for key, value in target do
		local now = (current :: any)[key]
		if type(value) == "number" then
			(current :: any)[key] = lerpN(now, value, t)
		else
			(current :: any)[key] = (now :: Color3):Lerp(value :: Color3, t)
		end
	end
end

local function wanted(): Mood
	if inTunnel then
		return MOODS.tunnel
	end
	local mine = State.mine("State")
	if mine == "Lobby" or State.get("Phase") == "Idle" or State.get("Phase") == nil then
		return MOODS.lobby
	end
	local tier = math.clamp((State.get("Tier") :: number?) or 1, 1, 4)
	return MOODS["tier" .. tier]
end

local function serverOwnsSky(): boolean
	return Lighting.ClockTime > 4 or State.mine("InBetween") == true
end

local function apply()
	Lighting.FogStart = current.fogStart
	Lighting.FogEnd = current.fogEnd
	Lighting.FogColor = current.fog
	Lighting.Ambient = current.ambient
	Lighting.OutdoorAmbient = current.outdoor
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		atmosphere.Density = current.density
		atmosphere.Haze = current.haze
		atmosphere.Color = current.air
		atmosphere.Decay = current.decay
	end
	local grade = Lighting:FindFirstChild("Grade")
	if grade and grade:IsA("ColorCorrectionEffect") then
		grade.TintColor = current.tint
		grade.Saturation = current.saturation
		grade.Contrast = current.contrast
	end
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

-- Look up for a tunnel roof and down for the ground, a few times a second.
local function probe()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local road = workspace:FindFirstChild("Road")
	local stops = workspace:FindFirstChild("Stops")
	local lobby = workspace:FindFirstChild("Lobby")
	local list: { Instance } = {}
	for _, f in { road, stops, lobby } do
		if f then
			table.insert(list, f)
		end
	end
	rayParams.FilterDescendantsInstances = list
	local origin = camera.CFrame.Position
	local up = workspace:Raycast(origin, Vector3.new(0, 40, 0), rayParams)
	inTunnel = up ~= nil and up.Instance.Name == "TunnelCeiling"
	local down = workspace:Raycast(origin + Vector3.new(0, 2, 0), Vector3.new(0, -60, 0), rayParams)
	if down then
		groundY = down.Position.Y
	end
end

local function makeMist()
	local part = Instance.new("Part")
	part.Name = "GroundMist"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(150, 0.2, 150)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.Speed = NumberRange.new(0.15, 0.4)
	emitter.Lifetime = NumberRange.new(12, 18)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 14),
		NumberSequenceKeypoint.new(1, 30),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.86),
		NumberSequenceKeypoint.new(0.7, 0.88),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-4, 4)
	emitter.LightInfluence = 1
	emitter.LightEmission = 0
	emitter.Rate = current.mist
	emitter.Parent = part
	part.Parent = workspace.CurrentCamera
	mistPart = part
	mistEmitter = emitter
end

function MoodController:Start()
	makeMist()
	local since = 0
	RunService.RenderStepped:Connect(function(dt: number)
		since += dt
		if since > 0.25 then
			since = 0
			probe()
		end
		local camera = workspace.CurrentCamera
		local part = mistPart
		if part and camera then
			local p = camera.CFrame.Position
			part.CFrame = CFrame.new(p.X, groundY + 0.6, p.Z)
			if part.Parent ~= camera then
				part.Parent = camera
			end
		end
		if serverOwnsSky() then
			if mistEmitter then
				mistEmitter.Rate = 0
			end
			return
		end
		-- Into a tunnel quickly, out of it and between tiers slowly.
		local rate = if inTunnel then 2.5 else 0.6
		ease(wanted(), math.min(1, dt * rate))
		apply()
		if mistEmitter then
			mistEmitter.Rate = current.mist
			mistEmitter.Color = ColorSequence.new(current.mistColor)
		end
	end)
end

return MoodController
