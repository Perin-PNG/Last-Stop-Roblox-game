--!strict
-- Builds road geometry along a list of path points (the road centreline). The road frame
-- is the path CFrame: -Z is forward, +X is the curb side (bus lane and sidewalk), -X is the
-- far side (shoulder). The road surface is at y = 0 of the frame.
--
-- Every chunk kind is built here: straight, curve, hill, bridge, tunnel, overpass. Stops
-- use a straight with no right-hand ground; the stop builder adds its own lot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.Util.Build)
local Seed = require(Shared.Util.Seed)
local Config = require(Shared.Config)

local C = Build.Colors
local Tuning = Config.Tuning.Chunks

local RoadBuilder = {}

local W = Tuning.RoadWidth
local HALF = W / 2
local SIDEWALK = Tuning.SidewalkWidth
local SHOULDER = 6
local GRASS = 170
local SEG_POINTS = 4 -- path points per road segment (points are 6 studs apart)

RoadBuilder.Width = W
RoadBuilder.Half = HALF
RoadBuilder.Sidewalk = SIDEWALK

export type SurfaceOptions = {
	groundLeft: boolean?,
	groundRight: boolean?,
	sidewalk: boolean?,
	shoulder: boolean?,
	thick: number?, -- slab thickness (bridges are thicker)
	railings: boolean?,
	lines: boolean?,
}

local function segmentFrame(a: CFrame, b: CFrame): (CFrame, number)
	local mid = (a.Position + b.Position) / 2
	local delta = b.Position - a.Position
	local len = delta.Magnitude
	if len < 0.01 then
		return a, 0
	end
	local up = (a.UpVector + b.UpVector).Unit
	return CFrame.lookAt(mid, b.Position, up), len
end

-- The segments along the points: list of (frame at segment middle, length).
function RoadBuilder.segments(points: { CFrame }, every: number?): { { cf: CFrame, len: number } }
	local out = {}
	local step = every or SEG_POINTS
	local n = #points
	local i = 1
	while i < n do
		local j = math.min(i + step, n)
		local cf, len = segmentFrame(points[i], points[j])
		if len > 0 then
			table.insert(out, { cf = cf, len = len })
		end
		i = j
	end
	return out
end

local function isFlatStraight(points: { CFrame }): boolean
	local n = #points
	if n < 2 then
		return false
	end
	local first, last = points[1], points[n]
	local dir = (last.Position - first.Position).Unit
	if math.abs(dir.Y) > 0.001 then
		return false
	end
	for i = 2, n - 1 do
		local p = points[i].Position - first.Position
		local along = p:Dot(dir)
		local off = (p - dir * along).Magnitude
		if off > 0.05 then
			return false
		end
	end
	return true
end

-- A decoration part: no collisions, no queries, no shadows.
local function deco(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	shape: Enum.PartType?
): Part
	return Build.part(parent, {
		name = name,
		size = size,
		cf = cf,
		color = color,
		material = material or Enum.Material.SmoothPlastic,
		transparency = transparency,
		shape = shape,
		collide = false,
		query = false,
		group = "World",
	})
end

-- Cheap repeatable variety from a position, so decoration doesn't use up the route's rng.
local function hashOf(pos: Vector3, salt: number?): number
	local v = math.sin(pos.X * 12.9898 + pos.Z * 78.233 + (salt or 0) * 37.719) * 43758.5453
	return v - math.floor(v)
end

local YELLOW = Color3.fromRGB(232, 178, 40)
local WHITE_LINE = Color3.fromRGB(222, 222, 212)
local TRACK = Color3.fromRGB(30, 30, 34)
local GUTTER = Color3.fromRGB(122, 120, 116)
local CURB_TOP = Color3.fromRGB(168, 166, 160)
local JOINT = Color3.fromRGB(78, 78, 80)
local GRAVEL = Color3.fromRGB(84, 78, 70)
local VERGE = Color3.fromRGB(36, 50, 32)

local function slab(parent: Instance, cf: CFrame, len: number, opts: SurfaceOptions)
	local thick = opts.thick or 1
	local extra = 0.6
	local L = len + extra
	Build.part(parent, {
		name = "Road",
		size = Vector3.new(W, thick, L),
		cf = cf * CFrame.new(0, -thick / 2, 0),
		color = C.Asphalt,
		material = Enum.Material.Asphalt,
		group = "World",
	})
	if opts.lines ~= false then
		-- Polished wheel tracks in each lane, and the white edge line on the open side.
		for _, x in { -HALF / 2 - 3, -HALF / 2 + 3, HALF / 2 - 3, HALF / 2 + 3 } do
			deco(
				parent,
				"WheelTrack",
				Vector3.new(2.6, 0.04, L),
				cf * CFrame.new(x, 0.012, 0),
				TRACK,
				Enum.Material.Asphalt
			)
		end
		deco(parent, "EdgeLine", Vector3.new(0.5, 0.05, L), cf * CFrame.new(-HALF + 1.2, 0.02, 0), WHITE_LINE)
		if opts.sidewalk == false then
			deco(parent, "EdgeLine", Vector3.new(0.5, 0.05, L), cf * CFrame.new(HALF - 1.2, 0.02, 0), WHITE_LINE)
		end
	end
	if opts.shoulder ~= false then
		Build.part(parent, {
			name = "Shoulder",
			size = Vector3.new(SHOULDER, 1, L),
			cf = cf * CFrame.new(-HALF - SHOULDER / 2, -0.62, 0),
			color = GRAVEL,
			material = Enum.Material.Pebble,
			group = "World",
		})
		-- Where the asphalt crumbles into the gravel.
		deco(
			parent,
			"ShoulderEdge",
			Vector3.new(0.8, 0.2, L),
			cf * CFrame.new(-HALF - 0.3, -0.08, 0),
			Color3.fromRGB(44, 43, 44),
			Enum.Material.Asphalt
		)
	end
	if opts.sidewalk ~= false then
		Build.part(parent, {
			name = "Sidewalk",
			size = Vector3.new(SIDEWALK, 1.2, L),
			cf = cf * CFrame.new(HALF + SIDEWALK / 2, 0, 0),
			color = C.Concrete,
			material = Enum.Material.Concrete,
			group = "World",
		})
		Build.part(parent, {
			name = "Curb",
			size = Vector3.new(0.6, 1.25, L),
			cf = cf * CFrame.new(HALF + 0.3, 0.02, 0),
			color = C.Curb,
			material = Enum.Material.Concrete,
			group = "World",
		})
		deco(
			parent,
			"CurbTop",
			Vector3.new(0.7, 0.08, L),
			cf * CFrame.new(HALF + 0.35, 0.66, 0),
			CURB_TOP,
			Enum.Material.Concrete
		)
		deco(
			parent,
			"Gutter",
			Vector3.new(1.8, 0.05, L),
			cf * CFrame.new(HALF - 0.9, 0.015, 0),
			GUTTER,
			Enum.Material.Concrete
		)
		-- Joints across the slab every 8 studs, and a grass verge sloping down at the back.
		local joints = math.floor(L / 8)
		for k = 0, joints - 1 do
			local z = -L / 2 + 4 + k * 8
			deco(
				parent,
				"Joint",
				Vector3.new(SIDEWALK - 0.4, 0.04, 0.16),
				cf * CFrame.new(HALF + SIDEWALK / 2 + 0.2, 0.61, z),
				JOINT,
				Enum.Material.Concrete
			)
		end
		if opts.groundRight ~= false then
			Build.wedge(parent, {
				name = "Verge",
				size = Vector3.new(L, 0.9, 2.4),
				cf = cf * CFrame.new(HALF + SIDEWALK + 1.2, 0.15, 0) * CFrame.Angles(0, -math.pi / 2, 0),
				color = VERGE,
				material = Enum.Material.Grass,
				group = "World",
			})
		end
	end
	if opts.groundLeft ~= false then
		Build.part(parent, {
			name = "Ground",
			size = Vector3.new(GRASS, 1, len + 2),
			cf = cf * CFrame.new(-HALF - SHOULDER - GRASS / 2, -0.8, 0),
			color = C.Grass,
			material = Enum.Material.Grass,
			group = "World",
		})
	end
	if opts.groundRight ~= false then
		Build.part(parent, {
			name = "Ground",
			size = Vector3.new(GRASS, 1, len + 2),
			cf = cf * CFrame.new(HALF + SIDEWALK + GRASS / 2, -0.8, 0),
			color = C.Grass,
			material = Enum.Material.Grass,
			group = "World",
		})
	end
	if opts.railings then
		-- Concrete parapets with a steel rail on top and drain slots along the foot.
		for _, side in { -1, 1 } do
			local x = side * (HALF + 0.6)
			Build.part(parent, {
				name = "Railing",
				size = Vector3.new(1.2, 3, L),
				cf = cf * CFrame.new(x, 1.5, 0),
				color = C.Concrete,
				material = Enum.Material.Concrete,
				group = "World",
			})
			deco(
				parent,
				"RailingCap",
				Vector3.new(1.5, 0.25, L),
				cf * CFrame.new(x, 3.1, 0),
				CURB_TOP,
				Enum.Material.Concrete
			)
			deco(parent, "TopRail", Vector3.new(0.3, 0.3, L), cf * CFrame.new(x, 4.3, 0), C.Metal, Enum.Material.Metal)
			local posts = math.max(1, math.floor(L / 10))
			for k = 0, posts - 1 do
				local z = -L / 2 + 5 + k * 10
				deco(
					parent,
					"RailPost",
					Vector3.new(0.25, 1.2, 0.25),
					cf * CFrame.new(x, 3.7, z),
					C.Metal,
					Enum.Material.Metal
				)
			end
		end
	end
end

-- Centre line: dashed yellow on straights, double solid yellow on curves and hills.
local function centreLine(parent: Instance, points: { CFrame }, double: boolean)
	if double then
		for _, seg in RoadBuilder.segments(points) do
			for _, x in { -0.4, 0.4 } do
				deco(
					parent,
					"CentreLine",
					Vector3.new(0.32, 0.05, seg.len + 0.3),
					seg.cf * CFrame.new(x, 0.02, 0),
					YELLOW
				)
			end
		end
		return
	end
	for _, seg in RoadBuilder.segments(points, 4) do
		deco(parent, "Dash", Vector3.new(0.45, 0.05, 9), seg.cf * CFrame.new(0, 0.02, 0), YELLOW)
	end
end

-- Small things that make a night road read as real: cat's eyes, reflector posts on the
-- shoulder, cracks and patches, storm drains at the curb. All decoration.
local function details(parent: Instance, points: { CFrame }, o: SurfaceOptions)
	local n = 0
	for _, seg in RoadBuilder.segments(points, 4) do
		n += 1
		local pos = seg.cf.Position
		local h = hashOf(pos)
		if n % 2 == 0 then
			for _, x in { 0, -HALF + 1.2 } do
				deco(
					parent,
					"CatsEye",
					Vector3.new(0.4, 0.1, 0.3),
					seg.cf * CFrame.new(x, 0.05, 4),
					if x == 0 then Color3.fromRGB(255, 196, 90) else Color3.fromRGB(235, 240, 255),
					Enum.Material.Neon,
					0.35
				)
			end
		end
		if o.shoulder ~= false and n % 3 == 0 then
			local post = seg.cf * CFrame.new(-HALF - SHOULDER + 1, 1.6, 0)
			Build.part(parent, {
				name = "ReflectorPost",
				size = Vector3.new(0.35, 3.2, 0.35),
				cf = post,
				color = Color3.fromRGB(225, 225, 220),
				collide = false,
				group = "World",
			})
			deco(
				parent,
				"PostBand",
				Vector3.new(0.38, 0.4, 0.38),
				post * CFrame.new(0, 0.6, 0),
				Color3.fromRGB(30, 30, 30)
			)
			deco(
				parent,
				"Reflector",
				Vector3.new(0.38, 0.5, 0.2),
				post * CFrame.new(0, 1.1, 0.1),
				Color3.fromRGB(255, 150, 40),
				Enum.Material.Neon,
				0.2
			)
		end
		if h < 0.18 then
			local a = math.rad(h * 900)
			deco(
				parent,
				"Patch",
				Vector3.new(5 + h * 20, 0.04, 3 + h * 12),
				seg.cf * CFrame.new(-HALF * 0.45 + h * 30, 0.014, 0) * CFrame.Angles(0, a, 0),
				Color3.fromRGB(24, 24, 27),
				Enum.Material.Asphalt
			)
		elseif h > 0.7 then
			-- A crack wandering across a lane, in three kinked pieces.
			local x = (h - 0.85) * 60
			local at = seg.cf * CFrame.new(x, 0.016, -2)
			for k = 1, 3 do
				local turn = math.rad((hashOf(pos, k) - 0.5) * 80)
				at *= CFrame.Angles(0, turn, 0)
				deco(
					parent,
					"Crack",
					Vector3.new(0.14, 0.03, 2.6),
					at * CFrame.new(0, 0, -1.3),
					Color3.fromRGB(14, 14, 16)
				)
				at *= CFrame.new(0, 0, -2.5)
			end
		end
		if o.sidewalk ~= false and n % 3 == 1 then
			local drain = seg.cf * CFrame.new(HALF - 0.9, 0.03, 0)
			deco(
				parent,
				"StormDrain",
				Vector3.new(1.5, 0.06, 3),
				drain,
				Color3.fromRGB(30, 30, 32),
				Enum.Material.DiamondPlate
			)
			for k = -1, 1 do
				deco(
					parent,
					"DrainSlot",
					Vector3.new(1.1, 0.07, 0.18),
					drain * CFrame.new(0, 0.01, k * 0.8),
					Color3.fromRGB(8, 8, 9)
				)
			end
		end
	end
end

-- Which way a run of points turns: 1 right, -1 left, 0 straight or a hill.
local function turnOf(points: { CFrame }): number
	local a, b = points[1].LookVector, points[#points].LookVector
	local y = a:Cross(b).Y
	if math.abs(y) < 0.05 then
		return 0
	end
	return if y < 0 then 1 else -1
end

-- A steel guardrail along the outside of a bend, posts every 6 studs.
local function guardrail(parent: Instance, points: { CFrame }, x: number)
	local steel = Color3.fromRGB(150, 154, 156)
	for _, seg in RoadBuilder.segments(points) do
		deco(
			parent,
			"Guardrail",
			Vector3.new(0.3, 1.1, seg.len + 0.4),
			seg.cf * CFrame.new(x, 2.1, 0),
			steel,
			Enum.Material.Metal
		)
		deco(
			parent,
			"GuardrailRib",
			Vector3.new(0.4, 0.25, seg.len + 0.4),
			seg.cf * CFrame.new(x, 2.1, 0),
			steel,
			Enum.Material.Metal
		)
		for k = 0, math.floor(seg.len / 6) - 1 do
			local z = -seg.len / 2 + 3 + k * 6
			Build.part(parent, {
				name = "GuardrailPost",
				size = Vector3.new(0.45, 2.6, 0.45),
				cf = seg.cf * CFrame.new(x + math.sign(x) * 0.35, 0.9, z),
				color = Color3.fromRGB(110, 112, 114),
				material = Enum.Material.Metal,
				group = "World",
			})
		end
	end
end

-- A road sign on a post. Faces oncoming traffic (the bus drives along -Z).
local function roadSign(parent: Instance, at: CFrame, kind: string, text: string?)
	local post = Build.part(parent, {
		name = "SignPost",
		size = Vector3.new(0.3, 8, 0.3),
		cf = at * CFrame.new(0, 3.5, 0),
		color = Color3.fromRGB(130, 132, 134),
		material = Enum.Material.Metal,
		group = "World",
	})
	local face = post.CFrame * CFrame.new(0, 3, 0.2)
	if kind == "diamond" then
		local board =
			deco(parent, "SignBoard", Vector3.new(3.4, 3.4, 0.12), face * CFrame.Angles(0, 0, math.rad(45)), YELLOW)
		deco(parent, "SignBorder", Vector3.new(3.1, 3.1, 0.13), board.CFrame, Color3.fromRGB(20, 20, 18))
		deco(parent, "SignInner", Vector3.new(2.85, 2.85, 0.14), board.CFrame, YELLOW)
		Build.sign(parent, {
			name = "SignText",
			size = Vector3.new(3, 1.6, 0.05),
			cf = face * CFrame.new(0, 0, 0.1),
			color = YELLOW,
			transparency = 1,
			collide = false,
			query = false,
			group = "World",
		}, text or "!", Enum.NormalId.Back, Color3.fromRGB(16, 16, 14))
	elseif kind == "chevron" then
		deco(parent, "SignBoard", Vector3.new(2.2, 2.8, 0.12), face, YELLOW)
		Build.sign(parent, {
			name = "SignText",
			size = Vector3.new(2.2, 2.8, 0.05),
			cf = face * CFrame.new(0, 0, 0.09),
			color = YELLOW,
			collide = false,
			query = false,
			group = "World",
		}, text or ">", Enum.NormalId.Back, Color3.fromRGB(16, 16, 14))
	else -- a white regulatory sign
		deco(parent, "SignBoard", Vector3.new(2.6, 3.4, 0.12), face, Color3.fromRGB(20, 20, 20))
		local _, label = Build.sign(parent, {
			name = "SignText",
			size = Vector3.new(2.4, 3.2, 0.05),
			cf = face * CFrame.new(0, 0, 0.08),
			color = Color3.fromRGB(236, 236, 230),
			collide = false,
			query = false,
			group = "World",
		}, text or "SPEED\nLIMIT\n45", Enum.NormalId.Back, Color3.fromRGB(16, 16, 14))
		label.LineHeight = 0.9
	end
end

RoadBuilder.roadSign = roadSign

-- Road surface along any points.
function RoadBuilder.surface(parent: Instance, points: { CFrame }, opts: SurfaceOptions?)
	local o: SurfaceOptions = opts or {}
	if #points < 2 then
		return
	end
	if isFlatStraight(points) then
		local cf, len = segmentFrame(points[1], points[#points])
		slab(parent, cf, len, o)
	else
		for _, seg in RoadBuilder.segments(points) do
			slab(parent, seg.cf, seg.len, o)
		end
	end
	if o.lines ~= false then
		local turn = turnOf(points)
		local straight = isFlatStraight(points)
		centreLine(parent, points, not straight)
		details(parent, points, o)
		if turn ~= 0 and #points > 8 then
			-- Outside of the bend: a guardrail on the shoulder side, chevrons on either.
			local outside = -turn
			if outside < 0 and o.shoulder ~= false then
				guardrail(parent, points, -HALF - SHOULDER + 2.2)
			end
			local x = if outside < 0 then -HALF - SHOULDER + 3.2 else HALF + SIDEWALK - 1.2
			for k = 1, 4 do
				local i = math.floor(#points * (0.2 + k * 0.15))
				roadSign(parent, points[i] * CFrame.new(x, 0, 0), "chevron", if turn > 0 then ">" else "<")
			end
		elseif straight and #points > 30 and o.sidewalk ~= false then
			local h = hashOf(points[1].Position, 4)
			local at = points[6] * CFrame.new(HALF + SIDEWALK - 1.2, 0.6, 0)
			if h < 0.35 then
				roadSign(parent, at, "white", "SPEED\nLIMIT\n45")
			elseif h < 0.55 then
				roadSign(parent, at, "diamond", "DEER\nXING")
			elseif h < 0.7 then
				roadSign(parent, at, "white", "ROUTE\n9N")
			end
		end
	end
end

-- A sodium streetlight on the curb side. Returns the lamp part (tagged Streetlight).
function RoadBuilder.streetlight(parent: Instance, at: CFrame, side: number?): BasePart
	local s = side or 1
	local base = at * CFrame.new(s * (HALF + 1.6), 0, 0)
	local model = Build.model(parent, "Streetlight")
	local metal = Color3.fromRGB(74, 76, 80)
	Build.part(model, {
		name = "Footing",
		size = Vector3.new(1.6, 1, 1.6),
		cf = base * CFrame.new(0, 0.5, 0),
		color = C.Concrete,
		material = Enum.Material.Concrete,
		group = "World",
	})
	deco(model, "BaseCollar", Vector3.new(1.1, 1.4, 1.1), base * CFrame.new(0, 1.7, 0), metal, Enum.Material.Metal)
	Build.part(model, {
		name = "Pole",
		size = Vector3.new(13, 0.8, 0.8),
		cf = base * CFrame.new(0, 7.5, 0) * CFrame.Angles(0, 0, math.pi / 2),
		color = metal,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
		group = "World",
	})
	deco(
		model,
		"PoleUpper",
		Vector3.new(8.4, 0.6, 0.6),
		base * CFrame.new(0, 18, 0) * CFrame.Angles(0, 0, math.pi / 2),
		metal,
		Enum.Material.Metal,
		nil,
		Enum.PartType.Cylinder
	)
	-- The arm leaves the pole at an angle and levels out over the road.
	deco(
		model,
		"ArmRise",
		Vector3.new(2.6, 0.32, 0.32),
		base * CFrame.new(-s * 1.05, 22.4, 0) * CFrame.Angles(0, 0, s * math.rad(-28)),
		metal,
		Enum.Material.Metal
	)
	deco(model, "Arm", Vector3.new(5, 0.3, 0.3), base * CFrame.new(-s * 4.4, 23.0, 0), metal, Enum.Material.Metal)
	local head = base * CFrame.new(-s * 7.6, 22.85, 0)
	deco(model, "Hood", Vector3.new(3, 0.55, 1.4), head, Color3.fromRGB(64, 66, 70), Enum.Material.Metal)
	deco(
		model,
		"HoodNose",
		Vector3.new(0.6, 0.35, 1.1),
		head * CFrame.new(-s * 1.7, -0.08, 0),
		Color3.fromRGB(64, 66, 70),
		Enum.Material.Metal
	)
	local lamp = Build.part(model, {
		name = "Lamp",
		size = Vector3.new(2.3, 0.25, 1.05),
		cf = head * CFrame.new(0, -0.38, 0),
		color = C.Sodium,
		material = Enum.Material.Neon,
		collide = false,
		group = "World",
		tag = "Streetlight",
	})
	local light = Build.light(lamp, "Spot", C.Sodium, 2.4, 42, false);
	(light :: SpotLight).Angle = 100
	deco(model, "Photocell", Vector3.new(0.3, 0.3, 0.3), head * CFrame.new(s * 0.9, 0.4, 0), Color3.fromRGB(40, 40, 42))
	return lamp
end

local LEAF = {
	Color3.fromRGB(22, 36, 22),
	Color3.fromRGB(28, 42, 24),
	Color3.fromRGB(20, 32, 26),
	Color3.fromRGB(34, 42, 22),
}
local BARK = Color3.fromRGB(44, 34, 27)

-- A broadleaf tree: a leaning trunk, two limbs and a crown of overlapping clumps.
local function tree(parent: Instance, at: Vector3, rng: Seed.Rng)
	local h = rng:float(12, 22)
	local lean = CFrame.Angles(rng:float(-0.06, 0.06), rng:float(0, math.pi * 2), rng:float(-0.06, 0.06))
	local base = CFrame.new(at) * lean
	Build.part(parent, {
		name = "Trunk",
		size = Vector3.new(h, 1.5, 1.5),
		cf = base * CFrame.new(0, h / 2 - 0.5, 0) * CFrame.Angles(0, 0, math.pi / 2),
		color = BARK,
		material = Enum.Material.Wood,
		shape = Enum.PartType.Cylinder,
		query = false,
		group = "World",
	})
	deco(
		parent,
		"RootFlare",
		Vector3.new(2.6, 2.6, 2.6),
		base * CFrame.new(0, -0.6, 0),
		BARK,
		Enum.Material.Wood,
		nil,
		Enum.PartType.Ball
	)
	for k = 1, 2 do
		local angle = k * math.pi + rng:float(-0.5, 0.5)
		deco(
			parent,
			"Limb",
			Vector3.new(0.6, h * 0.42, 0.6),
			base
				* CFrame.new(0, h * 0.62, 0)
				* CFrame.Angles(0, angle, 0)
				* CFrame.Angles(0, 0, math.rad(38))
				* CFrame.new(0, h * 0.2, 0),
			BARK,
			Enum.Material.Wood
		)
	end
	local crown = rng:float(8, 13)
	local top = base * CFrame.new(0, h + crown * 0.15, 0)
	local leaf = LEAF[rng:int(1, #LEAF)]
	deco(parent, "Leaves", Vector3.one * crown, top, leaf, Enum.Material.LeafyGrass, nil, Enum.PartType.Ball)
	for k = 1, 4 do
		local a = k * math.pi / 2 + rng:float(-0.4, 0.4)
		local r = crown * rng:float(0.3, 0.45)
		local size = crown * rng:float(0.55, 0.75)
		deco(
			parent,
			"Leaves",
			Vector3.one * size,
			top * CFrame.new(math.cos(a) * r, rng:float(-crown * 0.3, 0), math.sin(a) * r),
			LEAF[rng:int(1, #LEAF)],
			Enum.Material.LeafyGrass,
			nil,
			Enum.PartType.Ball
		)
	end
end

-- A conifer: a straight trunk and tiers of four-sided wedge skirts, each turned 45 degrees.
local function pine(parent: Instance, at: Vector3, rng: Seed.Rng)
	local h = rng:float(22, 36)
	local base = CFrame.new(at) * CFrame.Angles(0, rng:float(0, math.pi), 0)
	Build.part(parent, {
		name = "Trunk",
		size = Vector3.new(h * 0.55, 1.2, 1.2),
		cf = base * CFrame.new(0, h * 0.275 - 0.5, 0) * CFrame.Angles(0, 0, math.pi / 2),
		color = Color3.fromRGB(40, 31, 25),
		material = Enum.Material.Wood,
		shape = Enum.PartType.Cylinder,
		query = false,
		group = "World",
	})
	local needles = Color3.fromRGB(14, rng:int(26, 32), 22)
	local tiers = 3
	for k = 0, tiers - 1 do
		local w = h * (0.42 - k * 0.1)
		local th = h * 0.36
		local tierBase = base * CFrame.new(0, h * 0.2 + k * h * 0.22, 0) * CFrame.Angles(0, k * math.pi / 4, 0)
		for d = 0, 3 do
			Build.wedge(parent, {
				name = "Needles",
				size = Vector3.new(w, th, w / 2),
				cf = tierBase * CFrame.Angles(0, d * math.pi / 2, 0) * CFrame.new(0, th / 2, -w / 4),
				color = needles,
				material = Enum.Material.LeafyGrass,
				collide = false,
				group = "World",
			})
		end
	end
end

local function bush(parent: Instance, at: Vector3, rng: Seed.Rng)
	for _ = 1, rng:int(2, 3) do
		local size = rng:float(2.4, 4.2)
		deco(
			parent,
			"Bush",
			Vector3.one * size,
			CFrame.new(at + Vector3.new(rng:float(-1.6, 1.6), size * 0.25, rng:float(-1.6, 1.6))),
			LEAF[rng:int(1, #LEAF)],
			Enum.Material.LeafyGrass,
			nil,
			Enum.PartType.Ball
		)
	end
end

local function rock(parent: Instance, at: Vector3, rng: Seed.Rng)
	local size = rng:float(1.4, 3.6)
	deco(
		parent,
		"Rock",
		Vector3.new(size * 1.3, size * 0.7, size),
		CFrame.new(at + Vector3.new(0, size * 0.15, 0))
			* CFrame.Angles(rng:float(-0.3, 0.3), rng:float(0, 3), rng:float(-0.3, 0.3)),
		Color3.fromRGB(rng:int(62, 78), rng:int(62, 72), 66),
		Enum.Material.Slate
	)
end

local function log(parent: Instance, at: Vector3, rng: Seed.Rng)
	local len = rng:float(7, 13)
	deco(
		parent,
		"FallenLog",
		Vector3.new(len, 1.3, 1.3),
		CFrame.new(at + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, rng:float(0, math.pi), 0),
		Color3.fromRGB(52, 42, 32),
		Enum.Material.Wood,
		nil,
		Enum.PartType.Cylinder
	)
end

-- A dark wall of distant trees, so the world doesn't end in a flat edge.
local function treeline(parent: Instance, seg: { cf: CFrame, len: number }, x: number, rng: Seed.Rng)
	for k = -1, 1 do
		local hgt = rng:float(26, 46)
		deco(
			parent,
			"Treeline",
			Vector3.new(16, hgt, seg.len * 0.5),
			seg.cf
				* CFrame.new(x + rng:float(-6, 6), hgt / 2 - 1, k * seg.len * 0.33)
				* CFrame.Angles(0, rng:float(-0.2, 0.2), 0),
			Color3.fromRGB(10, 18, 13),
			Enum.Material.LeafyGrass
		)
	end
end

-- A one-storey house facing the road (+Z faces the road), with a porch, driveway and mailbox.
local function house(parent: Instance, cf: CFrame, rng: Seed.Rng, toRoad: number)
	local w, d, h = rng:float(22, 32), rng:float(18, 24), rng:float(10, 13)
	local wall =
		rng:pick({ C.Siding, Color3.fromRGB(110, 100, 90), Color3.fromRGB(80, 90, 100), Color3.fromRGB(120, 112, 96) })
	local trim = Color3.fromRGB(205, 200, 190)
	local roofColor = Color3.fromRGB(38, 33, 31)
	Build.part(parent, {
		name = "Foundation",
		size = Vector3.new(w + 0.6, 1.4, d + 0.6),
		cf = cf * CFrame.new(0, 0.2, 0),
		color = Color3.fromRGB(96, 94, 90),
		material = Enum.Material.Concrete,
		group = "World",
	})
	local body = Build.part(parent, {
		name = "House",
		size = Vector3.new(w, h, d),
		cf = cf * CFrame.new(0, h / 2 + 0.9, 0),
		color = wall,
		material = Enum.Material.WoodPlanks,
		group = "World",
	})
	for _, z in { -1, 1 } do
		Build.wedge(parent, {
			name = "Roof",
			size = Vector3.new(w + 2, 6, d / 2 + 1.2),
			cf = body.CFrame
				* CFrame.new(0, h / 2 + 3, z * (d / 4 + 0.6))
				* CFrame.Angles(0, if z > 0 then math.pi else 0, 0),
			color = roofColor,
			material = Enum.Material.Slate,
			group = "World",
		})
		deco(
			parent,
			"Fascia",
			Vector3.new(w + 2.1, 0.35, 0.3),
			body.CFrame * CFrame.new(0, h / 2 + 0.1, z * (d / 2 + 1.2)),
			trim
		)
	end
	deco(
		parent,
		"RoofRidge",
		Vector3.new(w + 2.2, 0.3, 0.6),
		body.CFrame * CFrame.new(0, h / 2 + 6.05, 0),
		Color3.fromRGB(28, 25, 24)
	)
	deco(
		parent,
		"Chimney",
		Vector3.new(2.4, 7, 2.4),
		body.CFrame * CFrame.new(w / 2 - 4, h / 2 + 4.5, -d / 6),
		C.Brick,
		Enum.Material.Brick
	)
	deco(
		parent,
		"ChimneyCap",
		Vector3.new(2.8, 0.4, 2.8),
		body.CFrame * CFrame.new(w / 2 - 4, h / 2 + 8.1, -d / 6),
		Color3.fromRGB(60, 58, 56),
		Enum.Material.Concrete
	)
	for _, x in { -w / 2 + 0.15, w / 2 - 0.15 } do
		deco(parent, "CornerBoard", Vector3.new(0.5, h, 0.5), body.CFrame * CFrame.new(x, 0, d / 2 - 0.15), trim)
	end
	local front = body.CFrame * CFrame.new(0, 0, d / 2)
	-- Door with a little porch roof and a light.
	local doorX = rng:float(-w / 5, w / 5)
	deco(
		parent,
		"Door",
		Vector3.new(3.4, 6.8, 0.25),
		front * CFrame.new(doorX, -h / 2 + 3.4, 0.05),
		Color3.fromRGB(70, 40, 34),
		Enum.Material.Wood
	)
	deco(parent, "DoorFrame", Vector3.new(4.2, 7.4, 0.18), front * CFrame.new(doorX, -h / 2 + 3.7, 0.02), trim)
	deco(
		parent,
		"Knob",
		Vector3.new(0.3, 0.3, 0.3),
		front * CFrame.new(doorX + 1.2, -h / 2 + 3.3, 0.25),
		Color3.fromRGB(200, 170, 90),
		Enum.Material.Metal,
		nil,
		Enum.PartType.Ball
	)
	Build.part(parent, {
		name = "Porch",
		size = Vector3.new(8, 0.8, 5),
		cf = front * CFrame.new(doorX, -h / 2 - 0.1, 2.5),
		color = Color3.fromRGB(90, 76, 60),
		material = Enum.Material.WoodPlanks,
		group = "World",
	})
	for _, px in { -3.6, 3.6 } do
		deco(parent, "PorchPost", Vector3.new(0.4, 7.4, 0.4), front * CFrame.new(doorX + px, -h / 2 + 3.9, 4.7), trim)
	end
	deco(
		parent,
		"PorchRoof",
		Vector3.new(8.6, 0.4, 5.6),
		front * CFrame.new(doorX, -h / 2 + 7.8, 2.6) * CFrame.Angles(math.rad(-8), 0, 0),
		roofColor,
		Enum.Material.Slate
	)
	local litPorch = rng:chance(0.45)
	local bulb = deco(
		parent,
		"PorchLight",
		Vector3.new(0.4, 0.6, 0.4),
		front * CFrame.new(doorX + 2.6, -h / 2 + 6.2, 0.35),
		if litPorch then C.Warm else Color3.fromRGB(90, 86, 78),
		if litPorch then Enum.Material.Neon else Enum.Material.Glass
	)
	if litPorch then
		Build.light(bulb, "Point", C.Warm, 0.7, 14, false)
	end
	-- Windows either side of the door, some lit.
	for _, wx in { -w / 2 + 4, w / 2 - 4 } do
		if math.abs(wx - doorX) > 5 then
			local lit = rng:chance(0.35)
			local at = front * CFrame.new(wx, 0.6, 0.06)
			deco(parent, "WindowFrame", Vector3.new(4, 4.2, 0.2), at, trim)
			deco(
				parent,
				if lit then "LitWindow" else "Window",
				Vector3.new(3.4, 3.6, 0.22),
				at,
				if lit then C.Warm else Color3.fromRGB(16, 18, 22),
				if lit then Enum.Material.Neon else Enum.Material.Glass,
				if lit then 0.15 else nil
			)
			deco(parent, "Muntin", Vector3.new(0.18, 3.6, 0.26), at, trim)
			deco(parent, "Muntin", Vector3.new(3.4, 0.18, 0.26), at, trim)
			for _, sx in { -2.4, 2.4 } do
				deco(
					parent,
					"Shutter",
					Vector3.new(1.1, 4.2, 0.16),
					at * CFrame.new(sx, 0, 0),
					Color3.fromRGB(30, 40, 38)
				)
			end
		end
	end
	-- Gravel drive to the road and a mailbox at its end.
	local driveLen = math.max(6, toRoad - d / 2)
	local driveX = if doorX > 0 then -w / 2 + 5 else w / 2 - 5
	local ground = cf * CFrame.new(driveX, 0.03, d / 2 + driveLen / 2)
	deco(parent, "Driveway", Vector3.new(7, 0.06, driveLen), ground, Color3.fromRGB(70, 66, 60), Enum.Material.Pebble)
	local box = cf * CFrame.new(driveX + 4.6, 0, d / 2 + driveLen - 2)
	deco(
		parent,
		"MailboxPost",
		Vector3.new(0.35, 3.6, 0.35),
		box * CFrame.new(0, 1.8, 0),
		Color3.fromRGB(70, 56, 42),
		Enum.Material.Wood
	)
	deco(
		parent,
		"Mailbox",
		Vector3.new(0.9, 0.9, 1.8),
		box * CFrame.new(0, 3.9, 0),
		Color3.fromRGB(40, 42, 44),
		Enum.Material.Metal
	)
	deco(parent, "MailboxFlag", Vector3.new(0.1, 0.8, 0.3), box * CFrame.new(0.5, 4.3, -0.4), C.Red)
end

-- Post and rail fence along a segment.
local function fence(parent: Instance, a: CFrame, len: number, x: number)
	local wood = Color3.fromRGB(78, 66, 54)
	for _, y in { 1.4, 2.8 } do
		deco(parent, "FenceRail", Vector3.new(0.25, 0.4, len), a * CFrame.new(x, y, 0), wood, Enum.Material.Wood)
	end
	for k = 0, math.floor(len / 8) do
		Build.part(parent, {
			name = "FencePost",
			size = Vector3.new(0.5, 3.6, 0.5),
			cf = a * CFrame.new(x, 1.3, -len / 2 + k * 8),
			color = wood,
			material = Enum.Material.Wood,
			group = "World",
		})
	end
end

local POLE_WOOD = Color3.fromRGB(56, 44, 34)

-- A utility pole. Returns the world positions the wires hang from.
local function powerPole(parent: Instance, cf: CFrame, x: number, transformer: boolean): { Vector3 }
	Build.part(parent, {
		name = "PowerPole",
		size = Vector3.new(28, 1.1, 1.1),
		cf = cf * CFrame.new(x, 13.5, 0) * CFrame.Angles(0, 0, math.pi / 2),
		color = POLE_WOOD,
		material = Enum.Material.Wood,
		shape = Enum.PartType.Cylinder,
		group = "World",
	})
	local up = cf * CFrame.new(x, 0, 0)
	deco(parent, "CrossArm", Vector3.new(8, 0.55, 0.55), up * CFrame.new(0, 25.5, 0), POLE_WOOD, Enum.Material.Wood)
	for _, s in { -1, 1 } do
		deco(
			parent,
			"Brace",
			Vector3.new(0.2, 3, 0.2),
			up * CFrame.new(s * 1.2, 24.4, 0) * CFrame.Angles(0, 0, s * math.rad(-45)),
			Color3.fromRGB(80, 80, 82),
			Enum.Material.Metal
		)
	end
	local tops = {}
	for _, ax in { -3.5, 0.6, 3.5 } do
		deco(
			parent,
			"Insulator",
			Vector3.new(0.35, 0.7, 0.35),
			up * CFrame.new(ax, 26.1, 0),
			Color3.fromRGB(110, 140, 120),
			Enum.Material.Glass
		)
		table.insert(tops, (up * CFrame.new(ax, 26.4, 0)).Position)
	end
	if transformer then
		deco(
			parent,
			"Transformer",
			Vector3.new(3.2, 2.2, 2.2),
			up * CFrame.new(0, 21, -1.4) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(96, 100, 102),
			Enum.Material.Metal,
			nil,
			Enum.PartType.Cylinder
		)
	end
	return tops
end

-- A sagging wire between two points, in two pieces.
local function wire(parent: Instance, a: Vector3, b: Vector3)
	local mid = (a + b) / 2 - Vector3.new(0, 1.8, 0)
	for _, pair in { { a, mid }, { mid, b } } do
		local p, q = pair[1], pair[2]
		local len = (q - p).Magnitude
		if len > 0.1 then
			deco(parent, "Wire", Vector3.new(0.1, 0.1, len), CFrame.lookAt((p + q) / 2, q), Color3.fromRGB(16, 16, 16))
		end
	end
end

local function cornRows(parent: Instance, seg: { cf: CFrame, len: number }, side: number, edge: number, rng: Seed.Rng)
	local h = rng:float(7, 9)
	for k = 0, 7 do
		local x = side * (edge + 12 + k * 4.5)
		deco(
			parent,
			"Corn",
			Vector3.new(1.6, h, seg.len - 3),
			seg.cf * CFrame.new(x, h / 2 - 0.4, 0),
			C.Corn,
			Enum.Material.LeafyGrass
		)
		deco(
			parent,
			"Tassels",
			Vector3.new(0.8, 0.8, seg.len - 3.4),
			seg.cf * CFrame.new(x, h - 0.1, 0),
			Color3.fromRGB(150, 130, 70),
			Enum.Material.Fabric
		)
	end
end

local function barn(parent: Instance, cf: CFrame)
	local red = Color3.fromRGB(110, 34, 28)
	local white = Color3.fromRGB(210, 205, 195)
	local body = Build.part(parent, {
		name = "Barn",
		size = Vector3.new(30, 16, 40),
		cf = cf * CFrame.new(0, 7.6, 0),
		color = red,
		material = Enum.Material.WoodPlanks,
		group = "World",
	})
	for _, s in { -1, 1 } do
		-- Gambrel roof: a steep lower slope and a shallow upper one each side.
		deco(
			parent,
			"BarnRoof",
			Vector3.new(1, 9, 41),
			body.CFrame * CFrame.new(s * 12.4, 11.6, 0) * CFrame.Angles(0, 0, s * math.rad(30)),
			Color3.fromRGB(46, 44, 44),
			Enum.Material.CorrodedMetal
		)
		Build.wedge(parent, {
			name = "BarnRoofTop",
			size = Vector3.new(41, 5, 10.5),
			cf = body.CFrame * CFrame.new(s * 5.2, 18.4, 0) * CFrame.Angles(0, s * math.pi / 2, 0),
			color = Color3.fromRGB(46, 44, 44),
			material = Enum.Material.CorrodedMetal,
			group = "World",
		})
	end
	deco(
		parent,
		"BarnGable",
		Vector3.new(20, 8, 39.8),
		body.CFrame * CFrame.new(0, 12, 0),
		red,
		Enum.Material.WoodPlanks
	)
	local door = body.CFrame * CFrame.new(0, -2, 20.1)
	deco(parent, "BarnDoor", Vector3.new(12, 12, 0.3), door, Color3.fromRGB(96, 28, 24), Enum.Material.WoodPlanks)
	deco(parent, "BarnTrim", Vector3.new(12.6, 12.6, 0.25), door * CFrame.new(0, 0, -0.05), white)
	for _, a in { 45, -45 } do
		deco(
			parent,
			"BarnBrace",
			Vector3.new(0.5, 16.6, 0.35),
			door * CFrame.new(0, 0, 0.1) * CFrame.Angles(0, 0, math.rad(a)),
			white
		)
	end
	local silo = cf * CFrame.new(22, 0, -8)
	deco(
		parent,
		"Silo",
		Vector3.new(30, 9, 9),
		silo * CFrame.new(0, 14.5, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.fromRGB(150, 150, 148),
		Enum.Material.Metal,
		nil,
		Enum.PartType.Cylinder
	)
	deco(
		parent,
		"SiloDome",
		Vector3.new(9, 9, 9),
		silo * CFrame.new(0, 29.5, 0),
		Color3.fromRGB(120, 122, 124),
		Enum.Material.Metal,
		nil,
		Enum.PartType.Ball
	)
end

local function hayBale(parent: Instance, at: Vector3, rng: Seed.Rng)
	deco(
		parent,
		"HayBale",
		Vector3.new(4, 4.4, 4.4),
		CFrame.new(at + Vector3.new(0, 1.9, 0)) * CFrame.Angles(0, rng:float(0, math.pi), 0),
		Color3.fromRGB(150, 128, 70),
		Enum.Material.Fabric,
		nil,
		Enum.PartType.Cylinder
	)
end

RoadBuilder.tree = tree
RoadBuilder.pine = pine
RoadBuilder.bush = bush
RoadBuilder.rock = rock

-- Scenery beside the road: trees, houses, fields, fences and power lines. Themes follow the tier.
function RoadBuilder.scenery(parent: Instance, points: { CFrame }, rng: Seed.Rng, theme: string, sides: { number }?)
	local useSides: { number } = sides or { -1, 1 }
	local segs = RoadBuilder.segments(points, 8)
	local lastPole: { Vector3 }? = nil
	for index, seg in segs do
		for _, side in useSides do
			local edge = if side > 0 then HALF + SIDEWALK else HALF + SHOULDER
			local function near(minD: number, maxD: number, spread: number?): Vector3
				local z = spread or 20
				return (seg.cf * CFrame.new(side * (edge + rng:float(minD, maxD)), -0.3, rng:float(-z, z))).Position
			end
			if theme == "farm" then
				if rng:chance(0.55) then
					cornRows(parent, seg, side, edge, rng)
				elseif rng:chance(0.4) then
					for _ = 1, rng:int(1, 3) do
						hayBale(parent, near(14, 60), rng)
					end
				end
				if index % 4 == 2 and rng:chance(0.35) then
					barn(
						parent,
						seg.cf
							* CFrame.new(side * (edge + 95), -0.3, 0)
							* CFrame.Angles(0, if side > 0 then -math.pi / 2 else math.pi / 2, 0)
					)
				end
				fence(parent, seg.cf, seg.len, side * (edge + 8))
				if rng:chance(0.3) then
					tree(parent, near(10, 40), rng)
				end
			elseif theme == "town" then
				if rng:chance(0.45) then
					local dist = rng:float(30, 50)
					house(
						parent,
						seg.cf
							* CFrame.new(side * (edge + dist), -0.3, rng:float(-6, 6))
							* CFrame.Angles(0, if side > 0 then -math.pi / 2 else math.pi / 2, 0),
						rng,
						dist
					)
				end
				if rng:chance(0.6) then
					tree(parent, near(8, 26), rng)
				end
				if rng:chance(0.4) then
					bush(parent, near(4, 12), rng)
				end
			else -- woods
				local count = rng:int(2, 4)
				for _ = 1, count do
					local pos = near(8, 95)
					if rng:chance(0.65) then
						pine(parent, pos, rng)
					else
						tree(parent, pos, rng)
					end
				end
				if rng:chance(0.5) then
					bush(parent, near(3, 14), rng)
				end
				if rng:chance(0.3) then
					rock(parent, near(2, 30), rng)
				end
				if rng:chance(0.15) then
					log(parent, near(10, 40), rng)
				end
			end
			treeline(parent, seg, side * (edge + rng:float(140, 158)), rng)
			if side < 0 and index % 3 == 0 then
				local tops = powerPole(parent, seg.cf, -(HALF + SHOULDER + 3), index % 6 == 0)
				if lastPole then
					for k = 1, 3 do
						wire(parent, lastPole[k], tops[k])
					end
				end
				lastPole = tops
			end
		end
	end
end

-- Streetlights every `spacing` studs on the curb side.
function RoadBuilder.streetlights(parent: Instance, points: { CFrame }, spacing: number, offset: number?)
	local n = #points
	if n < 2 then
		return
	end
	local travelled = offset or 0
	local nextAt = 0
	for i = 2, n do
		travelled += (points[i].Position - points[i - 1].Position).Magnitude
		if travelled >= nextAt then
			RoadBuilder.streetlight(parent, points[i])
			nextAt = travelled + spacing
		end
	end
end

function RoadBuilder.tunnel(parent: Instance, points: { CFrame })
	local height = 22
	local wallX = HALF + 8
	local tile = Color3.fromRGB(150, 146, 132)
	local grime = Color3.fromRGB(46, 44, 40)
	for _, seg in RoadBuilder.segments(points) do
		local L = seg.len + 0.6
		for _, side in { -1, 1 } do
			Build.part(parent, {
				name = "TunnelWall",
				size = Vector3.new(3, height, L),
				cf = seg.cf * CFrame.new(side * (wallX + 1.5), height / 2 - 1, 0),
				color = Color3.fromRGB(70, 70, 66),
				material = Enum.Material.Concrete,
				group = "World",
			})
			-- Tiled lower wall gone grimy at the bottom, and a cable tray up high.
			deco(
				parent,
				"WallTiles",
				Vector3.new(0.2, 9, L),
				seg.cf * CFrame.new(side * (wallX - 0.05), 4.9, 0),
				tile,
				Enum.Material.CeramicTiles
			)
			deco(
				parent,
				"Grime",
				Vector3.new(0.22, 1.6, L),
				seg.cf * CFrame.new(side * (wallX - 0.06), 1.2, 0),
				grime,
				Enum.Material.Concrete
			)
			deco(
				parent,
				"TileBand",
				Vector3.new(0.24, 0.6, L),
				seg.cf * CFrame.new(side * (wallX - 0.07), 9.2, 0),
				Color3.fromRGB(40, 80, 70),
				Enum.Material.CeramicTiles
			)
			deco(
				parent,
				"CableTray",
				Vector3.new(0.9, 0.4, L),
				seg.cf * CFrame.new(side * (wallX - 0.5), height - 3.5, 0),
				Color3.fromRGB(90, 92, 94),
				Enum.Material.Metal
			)
			-- Raised service walkway against the left wall (the right has the sidewalk).
			if side < 0 then
				Build.part(parent, {
					name = "Walkway",
					size = Vector3.new(wallX - HALF - SHOULDER + 5.5, 1.6, L),
					cf = seg.cf * CFrame.new(-(HALF + SHOULDER + wallX) / 2 + 2.2, 0.3, 0),
					color = Color3.fromRGB(96, 96, 94),
					material = Enum.Material.Concrete,
					group = "World",
				})
			end
		end
		Build.part(parent, {
			name = "TunnelCeiling",
			size = Vector3.new(wallX * 2 + 6, 3, L),
			cf = seg.cf * CFrame.new(0, height + 0.5, 0),
			color = Color3.fromRGB(60, 60, 58),
			material = Enum.Material.Concrete,
			group = "World",
		})
		Build.part(parent, {
			name = "Hillside",
			size = Vector3.new(wallX * 2 + 120, 30, L),
			cf = seg.cf * CFrame.new(0, height + 17, 0),
			color = C.Grass,
			material = Enum.Material.Grass,
			group = "World",
			query = false,
		})
	end
	-- Two rows of fittings along the ceiling, a lamp every 12 studs; every third one lights.
	local travelled, nextAt, count = 0, 6, 0
	for i = 2, #points do
		travelled += (points[i].Position - points[i - 1].Position).Magnitude
		if travelled >= nextAt then
			nextAt += 12
			count += 1
			for _, x in { -HALF + 4, HALF - 4 } do
				local at = points[i] * CFrame.new(x, height - 0.6, 0)
				deco(
					parent,
					"LampHousing",
					Vector3.new(1.6, 0.5, 5),
					at,
					Color3.fromRGB(80, 82, 84),
					Enum.Material.Metal
				)
				local lamp = Build.part(parent, {
					name = "TunnelLight",
					size = Vector3.new(1.2, 0.2, 4.6),
					cf = at * CFrame.new(0, -0.3, 0),
					color = C.Sodium,
					material = Enum.Material.Neon,
					collide = false,
					query = false,
					group = "World",
					tag = "TunnelLight",
				})
				if count % 3 == 0 then
					Build.light(lamp, "Point", C.Sodium, 1.1, 24, false)
				end
			end
			if count % 12 == 6 then
				-- A pair of jet fans.
				for _, x in { -7, 7 } do
					deco(
						parent,
						"JetFan",
						Vector3.new(9, 3.6, 3.6),
						points[i] * CFrame.new(x, height - 2.6, 0) * CFrame.Angles(0, math.pi / 2, 0),
						Color3.fromRGB(120, 124, 126),
						Enum.Material.Metal,
						nil,
						Enum.PartType.Cylinder
					)
					deco(
						parent,
						"FanHanger",
						Vector3.new(0.3, 1.2, 0.3),
						points[i] * CFrame.new(x, height - 0.6, 0),
						Color3.fromRGB(80, 80, 82),
						Enum.Material.Metal
					)
				end
			end
			if count % 10 == 4 then
				-- An emergency door in the left wall with a green sign over it.
				local door = points[i] * CFrame.new(-wallX + 0.15, 4.6, 0)
				deco(
					parent,
					"EmergencyDoor",
					Vector3.new(0.3, 7, 4),
					door,
					Color3.fromRGB(40, 110, 70),
					Enum.Material.Metal
				)
				deco(
					parent,
					"DoorFrame",
					Vector3.new(0.25, 7.6, 4.8),
					door * CFrame.new(-0.05, 0.1, 0),
					Color3.fromRGB(200, 200, 190)
				)
				deco(
					parent,
					"ExitSign",
					Vector3.new(0.3, 1.2, 3.6),
					door * CFrame.new(0.1, 5, 0),
					Color3.fromRGB(40, 200, 110),
					Enum.Material.Neon
				)
			end
		end
	end
	-- Portals: a headwall over the opening, pilasters, a nameplate and angled wing walls.
	for _, index in { 1, #points } do
		local cf = points[index]
		if index ~= 1 then
			cf *= CFrame.Angles(0, math.pi, 0)
		end
		Build.part(parent, {
			name = "Portal",
			size = Vector3.new(wallX * 2 + 14, 10, 4),
			cf = cf * CFrame.new(0, height + 5, 0),
			color = Color3.fromRGB(86, 86, 82),
			material = Enum.Material.Concrete,
			group = "World",
		})
		deco(
			parent,
			"PortalBand",
			Vector3.new(wallX * 2 + 14.4, 1, 4.4),
			cf * CFrame.new(0, height + 0.6, 0),
			Color3.fromRGB(110, 108, 102),
			Enum.Material.Concrete
		)
		for _, side in { -1, 1 } do
			Build.part(parent, {
				name = "Pilaster",
				size = Vector3.new(5, height + 10, 5),
				cf = cf * CFrame.new(side * (wallX + 4.5), (height + 10) / 2 - 1, 0.5),
				color = Color3.fromRGB(80, 80, 76),
				material = Enum.Material.Concrete,
				group = "World",
			})
			Build.wedge(parent, {
				name = "WingWall",
				size = Vector3.new(4, height + 8, 40),
				cf = cf
					* CFrame.new(side * (wallX + 9), (height + 8) / 2 - 1, 20)
					* CFrame.Angles(0, side * math.rad(-12), 0)
					* CFrame.Angles(0, math.pi, 0),
				color = Color3.fromRGB(78, 78, 74),
				material = Enum.Material.Concrete,
				group = "World",
			})
		end
		Build.sign(parent, {
			name = "TunnelName",
			size = Vector3.new(22, 2.6, 0.3),
			cf = cf * CFrame.new(0, height + 5, 2.15),
			color = Color3.fromRGB(30, 34, 36),
			collide = false,
			query = false,
			group = "World",
		}, "HOLLOW RIDGE TUNNEL", Enum.NormalId.Back, Color3.fromRGB(225, 220, 200))
	end
end

function RoadBuilder.bridge(parent: Instance, points: { CFrame })
	local drop = 46
	local deckBottom = -3
	local steel = Color3.fromRGB(56, 82, 70)
	local segs = RoadBuilder.segments(points)
	for i, seg in segs do
		local L = seg.len + 0.6
		-- Three plate girders under the deck and painted steel fascias on the edges.
		for _, x in { -12, 0, 12 } do
			deco(
				parent,
				"Girder",
				Vector3.new(0.8, 3.4, L),
				seg.cf * CFrame.new(x, deckBottom - 1.7, 0),
				steel,
				Enum.Material.Metal
			)
			deco(
				parent,
				"GirderFlange",
				Vector3.new(2.4, 0.35, L),
				seg.cf * CFrame.new(x, deckBottom - 3.3, 0),
				steel,
				Enum.Material.Metal
			)
		end
		for _, side in { -1, 1 } do
			deco(
				parent,
				"Fascia",
				Vector3.new(0.4, 3.2, L),
				seg.cf * CFrame.new(side * (HALF + 1.4), deckBottom + 1.4, 0),
				steel,
				Enum.Material.Metal
			)
		end
		if i % 3 == 0 then
			-- A pier: two round columns and a cap beam.
			deco(
				parent,
				"PierCap",
				Vector3.new(W + 6, 3, 5),
				seg.cf * CFrame.new(0, deckBottom - 5, 0),
				C.Concrete,
				Enum.Material.Concrete
			)
			for _, x in { -HALF + 6, HALF - 6 } do
				Build.part(parent, {
					name = "Pillar",
					size = Vector3.new(drop - 6, 5, 5),
					cf = seg.cf * CFrame.new(x, -drop / 2 - 4, 0) * CFrame.Angles(0, 0, math.pi / 2),
					color = C.Concrete,
					material = Enum.Material.Concrete,
					shape = Enum.PartType.Cylinder,
					group = "World",
				})
				deco(
					parent,
					"Waterline",
					Vector3.new(2.4, 5.2, 5.2),
					seg.cf * CFrame.new(x, -drop + 1.6, 0) * CFrame.Angles(0, 0, math.pi / 2),
					Color3.fromRGB(46, 50, 44),
					Enum.Material.Concrete,
					nil,
					Enum.PartType.Cylinder
				)
			end
		end
		if i % 4 == 2 then
			-- Lamp posts on both parapets.
			for _, side in { -1, 1 } do
				local base = seg.cf * CFrame.new(side * (HALF + 0.6), 3.2, 0)
				deco(
					parent,
					"BridgeLampPost",
					Vector3.new(0.4, 9, 0.4),
					base * CFrame.new(0, 4.5, 0),
					Color3.fromRGB(50, 52, 56),
					Enum.Material.Metal
				)
				deco(
					parent,
					"BridgeLampArm",
					Vector3.new(2.4, 0.25, 0.25),
					base * CFrame.new(-side * 1.1, 9, 0),
					Color3.fromRGB(50, 52, 56),
					Enum.Material.Metal
				)
				local lamp = deco(
					parent,
					"BridgeLamp",
					Vector3.new(1, 0.4, 0.7),
					base * CFrame.new(-side * 2.2, 8.75, 0),
					C.Sodium,
					Enum.Material.Neon
				)
				if side > 0 then
					Build.light(lamp, "Point", C.Sodium, 1.2, 30, false)
				end
			end
		end
		Build.part(parent, {
			name = "Water",
			size = Vector3.new(420, 1, seg.len + 1),
			cf = seg.cf * CFrame.new(0, -drop, 0),
			color = C.Water,
			material = Enum.Material.Glass,
			transparency = 0.1,
			reflectance = 0.15,
			group = "World",
		})
		local h = hashOf(seg.cf.Position, 9)
		deco(
			parent,
			"Ripple",
			Vector3.new(6 + h * 14, 0.05, 0.4),
			seg.cf * CFrame.new((h - 0.5) * 120, -drop + 0.53, 0) * CFrame.Angles(0, h, 0),
			Color3.fromRGB(70, 96, 104),
			Enum.Material.Neon,
			0.75
		)
	end
	-- Abutments and banks sloping down to the water at each end.
	for _, index in { 1, #points } do
		local cf = points[index]
		if index ~= 1 then
			cf *= CFrame.Angles(0, math.pi, 0)
		end
		Build.part(parent, {
			name = "Abutment",
			size = Vector3.new(W + 6, drop, 4),
			cf = cf * CFrame.new(0, -drop / 2 - 1, -1),
			color = Color3.fromRGB(96, 96, 92),
			material = Enum.Material.Concrete,
			group = "World",
		})
		for _, side in { -1, 1 } do
			Build.wedge(parent, {
				name = "Bank",
				size = Vector3.new(190, drop, 44),
				cf = cf * CFrame.new(side * (HALF + 3 + 95), -drop / 2 - 0.4, -22),
				color = Color3.fromRGB(40, 46, 32),
				material = Enum.Material.Grass,
				group = "World",
			})
		end
	end
end

function RoadBuilder.overpass(parent: Instance, at: CFrame, label: string)
	local h = 24
	local deck = Build.part(parent, {
		name = "OverpassDeck",
		size = Vector3.new(W + 160, 2.5, 26),
		cf = at * CFrame.new(0, h, 0),
		color = C.Concrete,
		material = Enum.Material.Concrete,
		group = "World",
	})
	for _, z in { -12.5, 12.5 } do
		Build.part(parent, {
			name = "OverpassRail",
			size = Vector3.new(W + 160, 3, 1),
			cf = deck.CFrame * CFrame.new(0, 2.6, z),
			color = C.Concrete,
			material = Enum.Material.Concrete,
			group = "World",
		})
	end
	for _, x in { -HALF - 9, HALF + SIDEWALK + 4 } do
		Build.part(parent, {
			name = "OverpassPier",
			size = Vector3.new(4, h, 18),
			cf = at * CFrame.new(x, h / 2 - 0.5, 0),
			color = C.Concrete,
			material = Enum.Material.Concrete,
			group = "World",
		})
	end
	local sign, _ = Build.sign(parent, {
		name = "OverpassSign",
		size = Vector3.new(26, 5, 0.4),
		cf = deck.CFrame * CFrame.new(6, 4.5, 13.4) * CFrame.Angles(0, math.pi, 0),
		color = Color3.fromRGB(20, 80, 50),
		group = "World",
		collide = false,
	}, label, Enum.NormalId.Front)
	sign.Material = Enum.Material.SmoothPlastic
end

return RoadBuilder
