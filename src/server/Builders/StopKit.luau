--!strict
-- Shared pieces every stop prefab uses: the lot, the curb zone with its shelter and
-- timetable clock, streetlights the Latecomer puts out, loot points, the fragment site,
-- anomaly slots and the trailhead.
--
-- Stop frame: origin is the curb point (where the bus's middle door lines up), +X points
-- into the lot, -Z is road-forward, +Y is up. The road is at x in [-40, 0], the sidewalk
-- at x in [0, 10]. The Latecomer walks in along the sidewalk from +Z.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.Util.Build)
local Seed = require(Shared.Util.Seed)

local C = Build.Colors

local StopKit = {}

export type StopRefs = {
	id: string,
	model: Model,
	frame: CFrame, -- the stop frame (curb point)
	lootPoints: { BasePart },
	fragmentSites: { BasePart },
	slots: { [string]: Instance }, -- anomaly slot name -> object
	streetlights: { BasePart }, -- in order from the far end (+Z) to the curb
	trailhead: BasePart,
	backEntrance: BasePart,
	shelter: Model,
	timetable: TextLabel?,
	entitySpawns: { BasePart },
	hidingSpots: { BasePart },
	passengerSpot: BasePart,
	interior: { BasePart }, -- zone parts for "indoors" (sound, Dread)
	extras: { [string]: any },
}

export type Ctx = {
	rng: Seed.Rng,
	tier: number,
	loopCheck: number?,
	stopIndex: number,
	id: string,
}

function StopKit.new(id: string, parent: Instance, frame: CFrame): StopRefs
	local model = Build.model(parent, "Stop_" .. id)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("StopId", id)
	local marker = Build.part(model, {
		name = "CurbMarker",
		size = Vector3.new(1, 1, 1),
		cf = frame,
		transparency = 1,
		collide = false,
		query = false,
	})
	model.PrimaryPart = marker
	return {
		id = id,
		model = model,
		frame = frame,
		lootPoints = {},
		fragmentSites = {},
		slots = {},
		streetlights = {},
		trailhead = marker,
		backEntrance = marker,
		shelter = model,
		timetable = nil,
		entitySpawns = {},
		hidingSpots = {},
		passengerSpot = marker,
		interior = {},
		extras = {},
	}
end

-- A part in stop-frame coordinates.
function StopKit.part(refs: StopRefs, props: Build.PartProps, parent: Instance?): Part
	local p = table.clone(props)
	p.cf = refs.frame * (props.cf or CFrame.identity)
	if p.group == nil then
		p.group = "World"
	end
	return Build.part(parent or refs.model, p)
end

function StopKit.wedge(refs: StopRefs, props: Build.PartProps, parent: Instance?): WedgePart
	local p = table.clone(props)
	p.cf = refs.frame * (props.cf or CFrame.identity)
	if p.group == nil then
		p.group = "World"
	end
	return Build.wedge(parent or refs.model, p)
end

-- Decoration: no collisions, no queries, no shadow. Used for trim and detail.
function StopKit.deco(
	refs: StopRefs,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	parent: Instance?,
	shape: Enum.PartType?
): Part
	return StopKit.part(refs, {
		name = name,
		size = size,
		cf = cf,
		color = color,
		material = material or Enum.Material.SmoothPlastic,
		collide = false,
		query = false,
		shape = shape,
	}, parent)
end

function StopKit.sign(
	refs: StopRefs,
	props: Build.PartProps,
	text: string,
	face: Enum.NormalId?,
	textColor: Color3?,
	parent: Instance?
): (Part, TextLabel)
	local p = table.clone(props)
	p.cf = refs.frame * (props.cf or CFrame.identity)
	if p.group == nil then
		p.group = "World"
	end
	return Build.sign(parent or refs.model, p, text, face, textColor)
end

-- Flat lot ground from the sidewalk back to `depth`, spanning z in [z0, z1].
function StopKit.lot(refs: StopRefs, depth: number, z0: number, z1: number, color: Color3?, material: Enum.Material?)
	local len = z1 - z0
	StopKit.part(refs, {
		name = "Lot",
		size = Vector3.new(depth, 1, len),
		cf = CFrame.new(10 + depth / 2, -0.5, (z0 + z1) / 2),
		color = color or Color3.fromRGB(48, 48, 50),
		material = material or Enum.Material.Asphalt,
	})
	-- A concrete edge where the lot meets the grass, and wear on the asphalt: oil stains,
	-- sealed cracks and patches, placed from the stop's id so they don't move between runs.
	local edgeColor = Color3.fromRGB(128, 128, 124)
	StopKit.deco(
		refs,
		"LotEdge",
		Vector3.new(0.8, 0.5, len),
		CFrame.new(10 + depth, 0.1, (z0 + z1) / 2),
		edgeColor,
		Enum.Material.Concrete
	)
	for _, z in { z0, z1 } do
		StopKit.deco(
			refs,
			"LotEdge",
			Vector3.new(depth, 0.5, 0.8),
			CFrame.new(10 + depth / 2, 0.1, z),
			edgeColor,
			Enum.Material.Concrete
		)
	end
	local hash = 0
	for i = 1, #refs.id do
		hash = (hash * 31 + string.byte(refs.id, i)) % 100003
	end
	local function rand(): number
		hash = (hash * 1103515245 + 12345) % 2147483648
		return hash / 2147483648
	end
	for _ = 1, math.floor(depth * len / 900) do
		local x = 14 + rand() * (depth - 8)
		local z = z0 + 4 + rand() * (len - 8)
		local kind = rand()
		if kind < 0.45 then
			StopKit.deco(
				refs,
				"OilStain",
				Vector3.new(0.04, 1.5 + rand() * 2.5, 1.5 + rand() * 2.5),
				CFrame.new(x, 0.02, z) * CFrame.Angles(0, rand() * 3, math.rad(90)),
				Color3.fromRGB(26, 26, 28),
				Enum.Material.SmoothPlastic,
				nil,
				Enum.PartType.Cylinder
			)
		elseif kind < 0.8 then
			StopKit.deco(
				refs,
				"Crack",
				Vector3.new(0.25, 0.04, 4 + rand() * 10),
				CFrame.new(x, 0.02, z) * CFrame.Angles(0, rand() * 3, 0),
				Color3.fromRGB(22, 22, 24),
				Enum.Material.Asphalt
			)
		else
			StopKit.deco(
				refs,
				"Patch",
				Vector3.new(3 + rand() * 4, 0.04, 3 + rand() * 5),
				CFrame.new(x, 0.02, z) * CFrame.Angles(0, rand() * 0.4, 0),
				Color3.fromRGB(58, 58, 60),
				Enum.Material.Asphalt
			)
		end
	end
	-- Grass around the lot so the world never ends at the lot edge. The stop chunk's road
	-- runs from z = -220 to z = +300 in the stop frame.
	local far0, far1 = -230, 310
	StopKit.part(refs, {
		name = "Ground",
		size = Vector3.new(200, 1, far1 - far0),
		cf = CFrame.new(10 + depth + 100, -0.8, (far0 + far1) / 2),
		color = C.Grass,
		material = Enum.Material.Grass,
	})
	for _, span in { { far0, z0 }, { z1, far1 } } do
		local a, b = span[1], span[2]
		if b - a > 1 then
			StopKit.part(refs, {
				name = "Ground",
				size = Vector3.new(depth + 0.2, 1, b - a),
				cf = CFrame.new(10 + depth / 2, -0.8, (a + b) / 2),
				color = C.Grass,
				material = Enum.Material.Grass,
			})
		end
	end
end

-- The sidewalk along the curb from z0 to z1 (on top of the road builder's sidewalk, wider
-- at the stop).
function StopKit.sidewalk(refs: StopRefs, z0: number, z1: number)
	StopKit.part(refs, {
		name = "StopSidewalk",
		size = Vector3.new(10, 0.2, z1 - z0),
		cf = CFrame.new(5, 0.62, (z0 + z1) / 2),
		color = Color3.fromRGB(120, 120, 122),
		material = Enum.Material.Concrete,
	})
end

-- The bus shelter at the curb, with a timetable that shows the departure clock.
function StopKit.shelter(refs: StopRefs, title: string, z: number?): Model
	local zc = z or -8
	local shelter = Build.model(refs.model, "Shelter")
	local roof = StopKit.part(refs, {
		name = "Roof",
		size = Vector3.new(6, 0.4, 12),
		cf = CFrame.new(6.5, 9.2, zc),
		color = C.DarkMetal,
		material = Enum.Material.Metal,
	}, shelter)
	roof.CastShadow = true
	for _, dz in { -5.6, 5.6 } do
		StopKit.part(refs, {
			name = "Post",
			size = Vector3.new(0.4, 8.6, 0.4),
			cf = CFrame.new(9, 4.9, zc + dz),
			color = C.DarkMetal,
		}, shelter)
	end
	StopKit.part(refs, {
		name = "BackPanel",
		size = Vector3.new(0.2, 7, 11.6),
		cf = CFrame.new(9.2, 4.6, zc),
		color = C.Glass,
		material = Enum.Material.Glass,
		transparency = 0.6,
	}, shelter)
	StopKit.part(refs, {
		name = "Bench",
		size = Vector3.new(1.6, 0.4, 7),
		cf = CFrame.new(8.2, 2.3, zc),
		color = C.Wood,
		material = Enum.Material.Wood,
	}, shelter)
	local tt, label = StopKit.sign(refs, {
		name = "Timetable",
		size = Vector3.new(0.2, 2.8, 2.4),
		cf = CFrame.new(9.05, 4.8, zc + 4),
		color = Color3.fromRGB(235, 232, 220),
		collide = false,
	}, "9N NIGHT OWL\n--:--", Enum.NormalId.Left, Color3.fromRGB(20, 20, 30), shelter)
	tt:SetAttribute("Timetable", true)
	label.Font = Enum.Font.Code
	refs.timetable = label
	-- The stop sign pole at the curb.
	StopKit.part(refs, {
		name = "SignPole",
		size = Vector3.new(0.4, 11, 0.4),
		cf = CFrame.new(1.6, 5.8, zc - 9),
		color = C.Metal,
		material = Enum.Material.Metal,
	}, shelter)
	StopKit.sign(refs, {
		name = "StopSign",
		size = Vector3.new(0.2, 3.4, 3.4),
		cf = CFrame.new(1.6, 10, zc - 9),
		color = Color3.fromRGB(30, 70, 120),
		collide = false,
	}, "HCTA\n9N\n" .. title, Enum.NormalId.Left, Color3.new(1, 1, 1), shelter)
	-- A lit advertising panel at the end of the shelter (the glow you see from the road),
	-- a strip light under the roof, and a bin.
	local ad, adLabel = StopKit.sign(refs, {
		name = "AdPanel",
		size = Vector3.new(3.4, 6.4, 0.5),
		cf = CFrame.new(7.4, 4.4, zc + 6.1),
		color = Color3.fromRGB(230, 236, 240),
		material = Enum.Material.Neon,
	}, "RIDE THE 9N\nWE NEVER STOP", Enum.NormalId.Back, Color3.fromRGB(40, 60, 90), shelter)
	adLabel.Font = Enum.Font.GothamBlack
	local glow = Instance.new("SurfaceLight")
	glow.Face = Enum.NormalId.Back
	glow.Color = Color3.fromRGB(220, 235, 255)
	glow.Brightness = 1.2
	glow.Range = 16
	glow.Angle = 120
	glow.Parent = ad
	local strip = StopKit.part(refs, {
		name = "StripLight",
		size = Vector3.new(0.3, 0.15, 9),
		cf = CFrame.new(7.4, 8.9, zc),
		color = C.Fluor,
		material = Enum.Material.Neon,
		collide = false,
	}, shelter)
	Build.light(strip, "Point", C.Fluor, 0.8, 14, false)
	StopKit.part(refs, {
		name = "Bin",
		size = Vector3.new(1.6, 2.6, 1.6),
		cf = CFrame.new(8.4, 1.3, zc - 7.6),
		color = Color3.fromRGB(40, 64, 46),
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
	}, shelter).CFrame = refs.frame
		* CFrame.new(8.4, 1.3, zc - 7.6)
		* CFrame.Angles(0, 0, math.rad(90))
	-- Puddles on the sidewalk catch the streetlights.
	for i, at in { Vector3.new(4.5, 0.75, zc - 4), Vector3.new(3, 0.75, zc + 12), Vector3.new(6.5, 0.75, zc - 20) } do
		StopKit.part(refs, {
			name = "Puddle",
			size = Vector3.new(0.05, 2.5 + i * 0.7, 3.6 + i),
			cf = CFrame.new(at) * CFrame.Angles(0, math.rad(i * 37), math.rad(90)),
			color = Color3.fromRGB(16, 18, 24),
			material = Enum.Material.Glass,
			reflectance = 0.25,
			transparency = 0.15,
			shape = Enum.PartType.Cylinder,
			collide = false,
			query = false,
		}, shelter)
	end
	-- Detail: the HCTA fascia round the roof, frame rails and mullions on the glass, an end
	-- panel, a slatted bench back on brackets, and the tactile strip at the curb.
	local hcta = Color3.fromRGB(30, 70, 120)
	local frame = Color3.fromRGB(46, 48, 54)
	local d = function(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?)
		return StopKit.deco(refs, name, size, cf, color, material, shelter)
	end
	d("Fascia", Vector3.new(0.2, 0.7, 12.4), CFrame.new(3.45, 9.15, zc), hcta, Enum.Material.Metal)
	for _, dz in { -6.15, 6.15 } do
		d("FasciaEnd", Vector3.new(6.2, 0.7, 0.2), CFrame.new(6.5, 9.15, zc + dz), hcta, Enum.Material.Metal)
	end
	d(
		"FasciaTrim",
		Vector3.new(0.25, 0.12, 12.4),
		CFrame.new(3.4, 8.75, zc),
		Color3.fromRGB(240, 160, 50),
		Enum.Material.Neon
	)
	for _, y in { 1.1, 8.15 } do
		d("Rail", Vector3.new(0.3, 0.3, 11.6), CFrame.new(9.2, y, zc), frame, Enum.Material.Metal)
	end
	for _, dz in { -1.95, 1.95 } do
		d("Mullion", Vector3.new(0.3, 7, 0.25), CFrame.new(9.2, 4.6, zc + dz), frame, Enum.Material.Metal)
	end
	d("EndPanel", Vector3.new(2.6, 6.6, 0.15), CFrame.new(7.85, 4.6, zc - 5.6), C.Glass, Enum.Material.Glass).Transparency =
		0.6
	d("EndRail", Vector3.new(2.6, 0.25, 0.3), CFrame.new(7.85, 7.9, zc - 5.6), frame, Enum.Material.Metal)
	for i = 0, 2 do
		d("BenchSlat", Vector3.new(0.18, 0.35, 7), CFrame.new(8.95, 2.9 + i * 0.45, zc), C.Wood, Enum.Material.Wood)
	end
	for _, dz in { -3, 0, 3 } do
		d("BenchBracket", Vector3.new(1.4, 1.9, 0.25), CFrame.new(8.4, 1.25, zc + dz), frame, Enum.Material.Metal)
	end
	d(
		"TactileStrip",
		Vector3.new(1.2, 0.06, 14),
		CFrame.new(2.4, 0.74, zc),
		Color3.fromRGB(220, 180, 40),
		Enum.Material.Plastic
	)
	d(
		"RouteFlag",
		Vector3.new(0.12, 0.9, 2.2),
		CFrame.new(1.6, 7.7, zc - 9),
		Color3.fromRGB(240, 160, 50),
		Enum.Material.Metal
	)
	refs.shelter = shelter
	return shelter
end

-- A streetlight on the sidewalk. Lights are ordered far (+Z) to near, so the Latecomer can
-- put them out one by one as it walks in.
function StopKit.streetlight(refs: StopRefs, z: number, x: number?): BasePart
	local px = x or 8.8
	local model = Build.model(refs.model, "Streetlight")
	StopKit.part(refs, {
		name = "Pole",
		size = Vector3.new(0.7, 22, 0.7),
		cf = CFrame.new(px, 11, z),
		color = C.DarkMetal,
		material = Enum.Material.Metal,
	}, model)
	StopKit.part(refs, {
		name = "Arm",
		size = Vector3.new(7, 0.4, 0.4),
		cf = CFrame.new(px - 3.3, 21.8, z),
		color = C.DarkMetal,
		collide = false,
	}, model)
	local lamp = StopKit.part(refs, {
		name = "Lamp",
		size = Vector3.new(2.2, 0.5, 1.2),
		cf = CFrame.new(px - 6.4, 21.4, z),
		color = C.Sodium,
		material = Enum.Material.Neon,
		collide = false,
		tag = "StopLight",
	}, model)
	-- A cast base, an arm bracket and a cobra-head housing over the lens.
	StopKit.deco(
		refs,
		"Base",
		Vector3.new(1.4, 2.2, 1.4),
		CFrame.new(px, 1.1, z),
		C.DarkMetal,
		Enum.Material.Metal,
		model
	)
	StopKit.deco(
		refs,
		"BaseCollar",
		Vector3.new(1.0, 0.5, 1.0),
		CFrame.new(px, 2.45, z),
		C.DarkMetal,
		Enum.Material.Metal,
		model
	)
	StopKit.deco(
		refs,
		"Bracket",
		Vector3.new(1.6, 1.6, 0.25),
		CFrame.new(px - 0.8, 21.0, z) * CFrame.Angles(0, 0, math.rad(45)),
		C.DarkMetal,
		Enum.Material.Metal,
		model
	)
	StopKit.deco(
		refs,
		"Head",
		Vector3.new(3.0, 0.7, 1.6),
		CFrame.new(px - 6.5, 21.95, z),
		Color3.fromRGB(70, 72, 76),
		Enum.Material.Metal,
		model
	)
	StopKit.deco(
		refs,
		"HeadNose",
		Vector3.new(0.8, 0.5, 1.2),
		CFrame.new(px - 8.3, 21.85, z),
		Color3.fromRGB(70, 72, 76),
		Enum.Material.Metal,
		model
	)
	local light = Build.light(lamp, "Spot", C.Sodium, 3, 46, false);
	(light :: SpotLight).Angle = 110
	-- A faint sodium hum the client plays while the lamp is lit (see AudioController).
	lamp:SetAttribute("Emit", "StreetlightHum")
	CollectionService:AddTag(lamp, "Emitter")
	table.insert(refs.streetlights, lamp)
	return lamp
end

-- The usual row of streetlights the Latecomer walks under: from 230 studs back to the curb.
function StopKit.approachLights(refs: StopRefs, count: number?)
	local n = count or 5
	local far = 230
	for i = 0, n - 1 do
		StopKit.streetlight(refs, far - i * (far / n))
	end
	table.sort(refs.streetlights, function(a, b)
		return refs.frame:PointToObjectSpace(a.Position).Z > refs.frame:PointToObjectSpace(b.Position).Z
	end)
end

function StopKit.lootPoint(refs: StopRefs, pos: Vector3, tag: string?): BasePart
	local p = StopKit.part(refs, {
		name = "LootPoint",
		size = Vector3.new(1, 1, 1),
		cf = CFrame.new(pos),
		transparency = 1,
		collide = false,
		query = false,
		attrs = { Loot = tag or "" },
	})
	table.insert(refs.lootPoints, p)
	return p
end

function StopKit.fragmentSite(refs: StopRefs, pos: Vector3): BasePart
	local p = StopKit.part(refs, {
		name = "FragmentSite",
		size = Vector3.new(1, 1, 1),
		cf = CFrame.new(pos),
		transparency = 1,
		collide = false,
		query = false,
	})
	table.insert(refs.fragmentSites, p)
	return p
end

-- A lore note: a folded sheet with a Read prompt that puts a Journal entry in. `cf` is in
-- the stop frame; the sheet lies flat unless `upright` (pinned to a wall facing -X).
function StopKit.lore(refs: StopRefs, id: string, cf: CFrame, upright: boolean?): BasePart
	local sheet = StopKit.part(refs, {
		name = "LoreNote",
		size = if upright then Vector3.new(0.05, 1.3, 1) else Vector3.new(1, 0.05, 1.3),
		cf = cf,
		color = Color3.fromRGB(226, 218, 190),
		material = Enum.Material.SmoothPlastic,
		collide = false,
		attrs = { Lore = id },
	})
	-- A few lines of scrawl on the face, so it reads as writing from a step away.
	local surface = Instance.new("SurfaceGui")
	surface.Face = if upright then Enum.NormalId.Left else Enum.NormalId.Top
	surface.CanvasSize = Vector2.new(100, 130)
	surface.LightInfluence = 1
	surface.Parent = sheet
	local ink = Instance.new("TextLabel")
	ink.BackgroundTransparency = 1
	ink.Size = UDim2.fromScale(1, 1)
	ink.Font = Enum.Font.IndieFlower
	ink.TextScaled = true
	ink.TextWrapped = true
	ink.TextColor3 = Color3.fromRGB(40, 40, 60)
	ink.Text = "~~~ ~~ ~~~~\n~~ ~~~~ ~\n~~~~ ~~ ~~"
	ink.Parent = surface
	local glint = Instance.new("PointLight")
	glint.Color = Color3.fromRGB(255, 240, 200)
	glint.Brightness = 0.25
	glint.Range = 4
	glint.Shadows = false
	glint.Parent = sheet
	refs.extras.lore = sheet
	local Registry = require(script.Parent.Parent:WaitForChild("Registry"))
	local journal = Registry.find("JournalService")
	if journal then
		journal.attach(sheet, id)
	end
	return sheet
end

function StopKit.marker(refs: StopRefs, name: string, cf: CFrame): BasePart
	return StopKit.part(refs, {
		name = name,
		size = Vector3.new(2, 1, 2),
		cf = cf,
		transparency = 1,
		collide = false,
		query = false,
	})
end

function StopKit.entitySpawn(refs: StopRefs, cf: CFrame): BasePart
	local p = StopKit.marker(refs, "EntitySpawn", cf)
	table.insert(refs.entitySpawns, p)
	return p
end

function StopKit.hidingSpot(refs: StopRefs, cf: CFrame): BasePart
	local p = StopKit.marker(refs, "HidingSpot", cf)
	table.insert(refs.hidingSpots, p)
	return p
end

-- An anomaly slot. `normal` is visible by default; variants are pre-built and hidden, each
-- tagged with the anomaly id that shows it.
function StopKit.slot(refs: StopRefs, name: string, normal: Instance, variants: { [string]: Instance }?)
	normal:SetAttribute("AnomalySlot", name)
	refs.slots[name] = normal
	if variants then
		for anomalyId, variant in variants do
			variant:SetAttribute("AnomalyVariant", anomalyId)
			variant:SetAttribute("AnomalySlotOf", name)
			StopKit.setShown(variant, false)
		end
	end
end

-- Show or hide a part or model (transparency, collisions, lights, guis).
function StopKit.setShown(inst: Instance, shown: boolean)
	local function apply(d: Instance)
		if d:IsA("BasePart") then
			if shown then
				d.Transparency = (d:GetAttribute("ShownTransparency") :: number?) or d.Transparency
				d.CanCollide = (d:GetAttribute("ShownCollide") :: boolean?) ~= false
			else
				if d:GetAttribute("ShownTransparency") == nil then
					d:SetAttribute("ShownTransparency", d.Transparency)
					d:SetAttribute("ShownCollide", d.CanCollide)
				end
				d.Transparency = 1
				d.CanCollide = false
			end
			d.CanQuery = shown
		elseif d:IsA("Light") or d:IsA("ParticleEmitter") then
			local e = d :: any
			if not shown then
				if d:GetAttribute("ShownEnabled") == nil then
					d:SetAttribute("ShownEnabled", e.Enabled)
				end
				e.Enabled = false
			else
				e.Enabled = (d:GetAttribute("ShownEnabled") :: boolean?) ~= false
			end
		elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") or d:IsA("ProximityPrompt") then
			(d :: any).Enabled = shown
		elseif d:IsA("Decal") then
			if not shown then
				if d:GetAttribute("ShownTransparency") == nil then
					d:SetAttribute("ShownTransparency", d.Transparency)
				end
				d.Transparency = 1
			else
				d.Transparency = (d:GetAttribute("ShownTransparency") :: number?) or 0
			end
		end
	end
	apply(inst)
	for _, d in inst:GetDescendants() do
		apply(d)
	end
	inst:SetAttribute("Shown", shown)
end

-- The trailhead: a marked footpath entrance behind the stop.
function StopKit.trailhead(refs: StopRefs, cf: CFrame): BasePart
	local post = StopKit.part(refs, {
		name = "TrailheadPost",
		size = Vector3.new(0.8, 5, 0.8),
		cf = cf * CFrame.new(-2, 2, 0),
		color = C.Wood,
		material = Enum.Material.Wood,
	})
	StopKit.sign(refs, {
		name = "TrailheadSign",
		size = Vector3.new(0.2, 1.6, 3.2),
		cf = cf * CFrame.new(-2, 4.6, 0),
		color = Color3.fromRGB(60, 50, 40),
		collide = false,
	}, "FOOTPATH", Enum.NormalId.Left, Color3.fromRGB(230, 220, 190))
	local glow = StopKit.part(refs, {
		name = "TrailMarker",
		size = Vector3.new(0.6, 0.6, 0.6),
		cf = cf * CFrame.new(-2, 5.8, 0),
		color = Color3.fromRGB(180, 220, 255),
		material = Enum.Material.Neon,
		collide = false,
		shape = Enum.PartType.Ball,
	})
	Build.light(glow, "Point", Color3.fromRGB(180, 220, 255), 0.8, 10, false)
	local zone = StopKit.part(refs, {
		name = "Trailhead",
		size = Vector3.new(8, 8, 8),
		cf = cf * CFrame.new(0, 4, 0),
		transparency = 1,
		collide = false,
		touch = true,
		query = false,
	})
	refs.trailhead = zone
	local _ = post
	return zone
end

function StopKit.backEntrance(refs: StopRefs, cf: CFrame): BasePart
	local p = StopKit.marker(refs, "BackEntrance", cf)
	refs.backEntrance = p
	return p
end

-- A simple box building with a door gap facing the curb (-X side). Returns the model.
function StopKit.building(
	refs: StopRefs,
	name: string,
	centre: Vector3,
	size: Vector3,
	color: Color3,
	doorWidth: number?,
	doorZ: number?
): Model
	local m = Build.model(refs.model, name)
	local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
	local dw = doorWidth or 6
	local dz = doorZ or 0
	local wall = 1
	local mat = Enum.Material.Brick
	-- back and sides
	StopKit.part(refs, {
		name = "Wall",
		size = Vector3.new(wall, size.Y, size.Z),
		cf = CFrame.new(centre + Vector3.new(hx - wall / 2, 0, 0)),
		color = color,
		material = mat,
	}, m)
	for _, s in { -1, 1 } do
		StopKit.part(refs, {
			name = "Wall",
			size = Vector3.new(size.X, size.Y, wall),
			cf = CFrame.new(centre + Vector3.new(0, 0, s * (hz - wall / 2))),
			color = color,
			material = mat,
		}, m)
	end
	-- front with a door gap
	local frontX = centre.X - hx + wall / 2
	local left = (dz - dw / 2) - (centre.Z - hz)
	local right = (centre.Z + hz) - (dz + dw / 2)
	if left > 0.1 then
		StopKit.part(refs, {
			name = "Front",
			size = Vector3.new(wall, size.Y, left),
			cf = CFrame.new(frontX, centre.Y, centre.Z - hz + left / 2),
			color = color,
			material = mat,
		}, m)
	end
	if right > 0.1 then
		StopKit.part(refs, {
			name = "Front",
			size = Vector3.new(wall, size.Y, right),
			cf = CFrame.new(frontX, centre.Y, centre.Z + hz - right / 2),
			color = color,
			material = mat,
		}, m)
	end
	local doorTop = 9
	if size.Y - doorTop > 0.1 then
		StopKit.part(refs, {
			name = "Lintel",
			size = Vector3.new(wall, size.Y - doorTop, dw),
			cf = CFrame.new(frontX, centre.Y - hy + doorTop + (size.Y - doorTop) / 2, dz),
			color = color,
			material = mat,
		}, m)
	end
	StopKit.part(refs, {
		name = "Roof",
		size = Vector3.new(size.X + 1, 1, size.Z + 1),
		cf = CFrame.new(centre + Vector3.new(0, hy + 0.5, 0)),
		color = Color3.fromRGB(40, 40, 42),
	}, m)
	StopKit.part(refs, {
		name = "Floor",
		size = Vector3.new(size.X - 0.2, 0.4, size.Z - 0.2),
		cf = CFrame.new(centre + Vector3.new(0, -hy + 0.2, 0)),
		color = Color3.fromRGB(120, 118, 110),
		material = Enum.Material.SmoothPlastic,
	}, m)
	-- Facade detail: a darker plinth, corner pilasters, a parapet with coping, a framed
	-- doorway with a canopy and a wall lamp, a drainpipe, and plant on bigger roofs.
	local base = centre.Y - hy
	local top = centre.Y + hy + 1
	local plinthColor = color:Lerp(Color3.new(0, 0, 0), 0.35)
	local trimColor = Color3.fromRGB(36, 38, 42)
	local coping = Color3.fromRGB(150, 148, 140)
	local function d(pname: string, psize: Vector3, pcf: CFrame, pcolor: Color3, pmat: Enum.Material?): Part
		return StopKit.deco(refs, pname, psize, pcf, pcolor, pmat, m)
	end
	local ph = math.min(1.4, size.Y * 0.15)
	d(
		"Plinth",
		Vector3.new(0.3, ph, size.Z + 0.6),
		CFrame.new(centre.X + hx + 0.15, base + ph / 2, centre.Z),
		plinthColor,
		Enum.Material.Concrete
	)
	for _, sgn in { -1, 1 } do
		d(
			"Plinth",
			Vector3.new(size.X + 0.6, ph, 0.3),
			CFrame.new(centre.X, base + ph / 2, centre.Z + sgn * (hz + 0.15)),
			plinthColor,
			Enum.Material.Concrete
		)
	end
	if left > 0.1 then
		d(
			"Plinth",
			Vector3.new(0.3, ph, left),
			CFrame.new(frontX - wall / 2 - 0.15, base + ph / 2, centre.Z - hz + left / 2),
			plinthColor,
			Enum.Material.Concrete
		)
	end
	if right > 0.1 then
		d(
			"Plinth",
			Vector3.new(0.3, ph, right),
			CFrame.new(frontX - wall / 2 - 0.15, base + ph / 2, centre.Z + hz - right / 2),
			plinthColor,
			Enum.Material.Concrete
		)
	end
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local clear = if sz < 0 then left else right
			if sx < 0 and clear < 2 then
				continue -- the door is right at this corner
			end
			d(
				"Pilaster",
				Vector3.new(1.6, size.Y, 1.6),
				CFrame.new(centre.X + sx * (hx - 0.5), centre.Y, centre.Z + sz * (hz - 0.5)),
				color:Lerp(Color3.new(0, 0, 0), 0.12),
				mat
			)
		end
	end
	-- Parapet round the roof.
	local parH = 1.3
	for _, sx in { -1, 1 } do
		d(
			"Parapet",
			Vector3.new(0.8, parH, size.Z + 1),
			CFrame.new(centre.X + sx * (hx + 0.1), top + parH / 2, centre.Z),
			color,
			mat
		)
		d(
			"Coping",
			Vector3.new(1.2, 0.3, size.Z + 1.4),
			CFrame.new(centre.X + sx * (hx + 0.1), top + parH + 0.15, centre.Z),
			coping,
			Enum.Material.Concrete
		)
	end
	for _, sz in { -1, 1 } do
		d(
			"Parapet",
			Vector3.new(size.X + 1, parH, 0.8),
			CFrame.new(centre.X, top + parH / 2, centre.Z + sz * (hz + 0.1)),
			color,
			mat
		)
		d(
			"Coping",
			Vector3.new(size.X + 1.4, 0.3, 1.2),
			CFrame.new(centre.X, top + parH + 0.15, centre.Z + sz * (hz + 0.1)),
			coping,
			Enum.Material.Concrete
		)
	end
	-- Doorway: jambs, head, threshold, canopy on tie rods, and a lamp beside it.
	local doorH = math.min(doorTop, size.Y)
	local outX = frontX - wall / 2
	for _, sgn in { -1, 1 } do
		d(
			"DoorJamb",
			Vector3.new(0.5, doorH, 0.45),
			CFrame.new(outX - 0.1, base + doorH / 2, dz + sgn * (dw / 2 + 0.2)),
			trimColor,
			Enum.Material.Metal
		)
	end
	if size.Y > doorTop + 0.5 then
		d(
			"DoorHead",
			Vector3.new(0.5, 0.5, dw + 0.9),
			CFrame.new(outX - 0.1, base + doorTop + 0.25, dz),
			trimColor,
			Enum.Material.Metal
		)
		d(
			"Canopy",
			Vector3.new(2.6, 0.3, dw + 2),
			CFrame.new(outX - 1.3, base + doorTop + 1.1, dz),
			trimColor,
			Enum.Material.Metal
		)
		for _, sgn in { -1, 1 } do
			d(
				"TieRod",
				Vector3.new(0.12, 0.12, 2.9),
				CFrame.new(outX - 1.2, base + doorTop + 1.75, dz + sgn * (dw / 2 + 0.6))
					* CFrame.Angles(0, math.rad(90), math.rad(-26)),
				trimColor,
				Enum.Material.Metal
			)
		end
		local lamp = d(
			"WallLamp",
			Vector3.new(0.35, 0.7, 0.5),
			CFrame.new(outX - 0.25, base + doorTop - 1.2, dz + dw / 2 + 1.4),
			Color3.fromRGB(255, 214, 150),
			Enum.Material.Neon
		)
		local _ = lamp
		d(
			"WallLampCap",
			Vector3.new(0.5, 0.2, 0.7),
			CFrame.new(outX - 0.25, base + doorTop - 0.75, dz + dw / 2 + 1.4),
			trimColor,
			Enum.Material.Metal
		)
	end
	d(
		"Threshold",
		Vector3.new(1.6, 0.12, dw + 0.6),
		CFrame.new(outX - 0.8, base + 0.06, dz),
		Color3.fromRGB(96, 96, 92),
		Enum.Material.Concrete
	)
	d(
		"Drainpipe",
		Vector3.new(0.45, size.Y + 1, 0.45),
		CFrame.new(outX - 0.3, centre.Y + 0.5, centre.Z - hz + 1.6),
		trimColor,
		Enum.Material.Metal
	)
	-- Windows down the sides and along the back: framed dark glass with a sill and a
	-- brick head. Now and then one is lit from inside, dimly.
	local seed = 0
	for i = 1, #name do
		seed = (seed * 31 + string.byte(name, i)) % 9973
	end
	local glassColor = Color3.fromRGB(16, 20, 26)
	local headColor = color:Lerp(Color3.new(0, 0, 0), 0.22)
	local sillColor = Color3.fromRGB(150, 146, 138)
	local function window(pos: Vector3, normal: Vector3, w: number, h: number, lit: boolean)
		local face = CFrame.lookAt(pos, pos + normal)
		local glass =
			d("WindowGlass", Vector3.new(w, h, 0.1), face * CFrame.new(0, 0, 0.02), glassColor, Enum.Material.Glass)
		glass.Reflectance = 0.25
		glass.Transparency = 0.1
		if lit then
			local glow = d(
				"WindowGlow",
				Vector3.new(w - 0.3, h - 0.3, 0.05),
				face * CFrame.new(0, 0, 0.1),
				Color3.fromRGB(255, 196, 120),
				Enum.Material.Neon
			)
			glow.Transparency = 0.55
		end
		for _, sgn in { -1, 1 } do
			d(
				"WindowFrame",
				Vector3.new(0.22, h + 0.2, 0.28),
				face * CFrame.new(sgn * (w / 2 + 0.05), 0, -0.08),
				trimColor,
				Enum.Material.Metal
			)
			d(
				"WindowFrame",
				Vector3.new(w + 0.3, 0.22, 0.28),
				face * CFrame.new(0, sgn * (h / 2 + 0.05), -0.08),
				trimColor,
				Enum.Material.Metal
			)
		end
		d("WindowMullion", Vector3.new(0.14, h, 0.2), face * CFrame.new(0, 0, -0.06), trimColor, Enum.Material.Metal)
		d(
			"WindowTransom",
			Vector3.new(w, 0.14, 0.2),
			face * CFrame.new(0, h * 0.18, -0.06),
			trimColor,
			Enum.Material.Metal
		)
		d(
			"WindowSill",
			Vector3.new(w + 0.7, 0.22, 0.5),
			face * CFrame.new(0, -h / 2 - 0.2, -0.22),
			sillColor,
			Enum.Material.Concrete
		)
		d("WindowHead", Vector3.new(w + 0.9, 0.5, 0.22), face * CFrame.new(0, h / 2 + 0.38, -0.1), headColor, mat)
	end
	local floors = if size.Y >= 18 then math.floor((size.Y - 2) / 7.5) else 1
	if size.Y >= 9 then
		local winW, winH = 3.4, 3.2
		for f = 1, floors do
			local sillY = base + 3.6 + (f - 1) * 7.5
			local midY = sillY + winH / 2
			-- Sides run along X.
			local countX = math.max(0, math.floor((size.X - 8) / 8))
			for _, sgn in { -1, 1 } do
				for k = 1, countX do
					local x = centre.X - hx + 4 + (k - 0.5) * ((size.X - 8) / countX)
					local lit = (seed + k * 7 + f * 13 + (if sgn > 0 then 5 else 0)) % 9 == 0
					window(Vector3.new(x, midY, centre.Z + sgn * (hz + 0.06)), Vector3.new(0, 0, sgn), winW, winH, lit)
				end
			end
			-- The back runs along Z.
			local countZ = math.max(0, math.floor((size.Z - 8) / 9))
			for k = 1, countZ do
				local z = centre.Z - hz + 4 + (k - 0.5) * ((size.Z - 8) / countZ)
				local lit = (seed + k * 11 + f * 3) % 7 == 0
				window(Vector3.new(centre.X + hx + 0.06, midY, z), Vector3.new(1, 0, 0), winW, winH, lit)
			end
		end
	end
	-- A string course at door-head height, and dark rain streaks under the coping.
	if size.Y > doorTop + 2 then
		local courseY = base + doorTop + 0.9
		local courseColor = color:Lerp(Color3.new(1, 1, 1), 0.12)
		d(
			"Course",
			Vector3.new(0.3, 0.32, size.Z + 0.6),
			CFrame.new(centre.X + hx + 0.15, courseY, centre.Z),
			courseColor,
			Enum.Material.Concrete
		)
		for _, sgn in { -1, 1 } do
			d(
				"Course",
				Vector3.new(size.X + 0.6, 0.32, 0.3),
				CFrame.new(centre.X, courseY, centre.Z + sgn * (hz + 0.15)),
				courseColor,
				Enum.Material.Concrete
			)
		end
		if left > 0.1 then
			d(
				"Course",
				Vector3.new(0.3, 0.32, left),
				CFrame.new(outX - 0.15, courseY, centre.Z - hz + left / 2),
				courseColor,
				Enum.Material.Concrete
			)
		end
		if right > 0.1 then
			d(
				"Course",
				Vector3.new(0.3, 0.32, right),
				CFrame.new(outX - 0.15, courseY, centre.Z + hz - right / 2),
				courseColor,
				Enum.Material.Concrete
			)
		end
	end
	local streakColor = color:Lerp(Color3.new(0, 0, 0), 0.5)
	for k = 1, math.floor(size.X / 9) do
		for _, sgn in { -1, 1 } do
			local x = centre.X
				- hx
				+ ((k * 9 + seed + (if sgn > 0 then 4 else 0)) % math.max(1, math.floor(size.X - 2)))
				+ 1
			local len = size.Y * (0.25 + ((seed + k * 5) % 4) * 0.08)
			local streak = d(
				"Streak",
				Vector3.new(0.9, len, 0.04),
				CFrame.new(x, top - 1 - len / 2, centre.Z + sgn * (hz + 0.03)),
				streakColor
			)
			streak.Transparency = 0.72
		end
	end
	-- Gutters along the sides, downpipes at the back corners.
	for _, sgn in { -1, 1 } do
		d(
			"Gutter",
			Vector3.new(size.X + 1, 0.35, 0.4),
			CFrame.new(centre.X, top - 0.2, centre.Z + sgn * (hz + 0.75)),
			trimColor,
			Enum.Material.Metal
		)
		d(
			"Downpipe",
			Vector3.new(0.4, size.Y + 0.6, 0.4),
			CFrame.new(centre.X + hx - 0.8, centre.Y + 0.3, centre.Z + sgn * (hz + 0.6)),
			trimColor,
			Enum.Material.Metal
		)
		d(
			"Shoe",
			Vector3.new(0.7, 0.3, 0.4),
			CFrame.new(centre.X + hx - 1.05, base + 0.15, centre.Z + sgn * (hz + 0.6)),
			trimColor,
			Enum.Material.Metal
		)
	end
	-- Services on one side: meter box with conduit, and a wall-mounted AC unit at the back.
	local sideZ = centre.Z - hz - 0.3
	d(
		"MeterBox",
		Vector3.new(1.3, 1.7, 0.5),
		CFrame.new(centre.X - hx + 3, base + 4.2, sideZ),
		Color3.fromRGB(120, 124, 120),
		Enum.Material.Metal
	)
	d(
		"MeterGlass",
		Vector3.new(0.6, 0.6, 0.06),
		CFrame.new(centre.X - hx + 3, base + 4.4, sideZ - 0.27),
		Color3.fromRGB(200, 210, 200),
		Enum.Material.Glass
	)
	d(
		"Conduit",
		Vector3.new(0.2, size.Y - 5.2, 0.2),
		CFrame.new(centre.X - hx + 3, base + 5 + (size.Y - 5.2) / 2, sideZ + 0.05),
		trimColor,
		Enum.Material.Metal
	)
	if size.Z > 14 then
		local acZ = centre.Z + hz * 0.45
		local acY = base + math.max(8.6, size.Y - 3.2)
		d(
			"WallAC",
			Vector3.new(1.3, 1.6, 2.6),
			CFrame.new(centre.X + hx + 0.65, acY, acZ),
			Color3.fromRGB(176, 176, 170),
			Enum.Material.Metal
		)
		for k = -2, 2 do
			d(
				"WallACGrille",
				Vector3.new(0.06, 1.2, 0.12),
				CFrame.new(centre.X + hx + 1.32, acY, acZ + k * 0.42),
				trimColor,
				Enum.Material.Metal
			)
		end
		local stain =
			d("ACStain", Vector3.new(0.05, 3.5, 1.2), CFrame.new(centre.X + hx + 0.04, acY - 2.6, acZ), streakColor)
		stain.Transparency = 0.6
	end
	-- A fixed ladder up the back.
	if size.Y >= 9 then
		local lz = centre.Z - hz * 0.6
		for _, sgn in { -1, 1 } do
			d(
				"LadderRail",
				Vector3.new(0.14, size.Y + 1.2, 0.14),
				CFrame.new(centre.X + hx + 0.45, centre.Y + 0.6, lz + sgn * 0.7),
				trimColor,
				Enum.Material.Metal
			)
		end
		for k = 0, math.floor((size.Y - 2) / 1.1) do
			d(
				"LadderRung",
				Vector3.new(0.1, 0.1, 1.4),
				CFrame.new(centre.X + hx + 0.45, base + 2 + k * 1.1, lz),
				trimColor,
				Enum.Material.Metal
			)
		end
	end
	if size.X * size.Z > 320 then
		for i, frac in { 0.35, -0.3 } do
			local unit = d(
				"RoofUnit",
				Vector3.new(4, 2.2, 3),
				CFrame.new(centre.X + hx * frac, top + 1.1, centre.Z + hz * (if i == 1 then 0.3 else -0.25)),
				Color3.fromRGB(150, 152, 150),
				Enum.Material.Metal
			)
			for k = -1, 1 do
				StopKit.deco(
					refs,
					"RoofUnitGrille",
					Vector3.new(0.12, 1.6, 0.2),
					refs.frame:ToObjectSpace(unit.CFrame) * CFrame.new(-2.02, 0, k * 0.8),
					trimColor,
					Enum.Material.Metal,
					m
				)
			end
		end
	end
	local zone = StopKit.part(refs, {
		name = "IndoorZone",
		size = size - Vector3.new(1, 0, 1),
		cf = CFrame.new(centre),
		transparency = 1,
		collide = false,
		query = false,
	}, m)
	zone:SetAttribute("Indoor", name)
	table.insert(refs.interior, zone)
	return m
end

-- A ceiling light with a switchable bulb (for blink and off anomalies).
function StopKit.ceilingLight(refs: StopRefs, pos: Vector3, color: Color3?, range: number?, parent: Instance?): BasePart
	local bulb = StopKit.part(refs, {
		name = "CeilingLight",
		size = Vector3.new(4, 0.3, 1),
		cf = CFrame.new(pos),
		color = color or C.Fluor,
		material = Enum.Material.Neon,
		collide = false,
	}, parent)
	Build.light(bulb, "Point", color or C.Fluor, 1.2, range or 20, false)
	return bulb
end

-- A simple waist-height box (counter, shelf, crate). Optional loot point on top.
function StopKit.box(
	refs: StopRefs,
	name: string,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	parent: Instance?
): Part
	return StopKit.part(refs, {
		name = name,
		size = size,
		cf = cf,
		color = color,
		material = material or Enum.Material.Wood,
	}, parent)
end

export type FigureOpts = { skin: Color3?, pants: Color3?, height: number?, apron: Color3? }

-- A blocky, faceless standing figure (clerks, Rosie, regulars). `cf` is the floor point
-- under the figure, facing -Z. Returns the model; its PrimaryPart is the torso.
function StopKit.figure(
	refs: StopRefs,
	name: string,
	cf: CFrame,
	shirt: Color3,
	parent: Instance?,
	opts: FigureOpts?
): Model
	local o: FigureOpts = opts or {}
	local h = o.height or 1
	local skin = o.skin or Color3.fromRGB(196, 168, 140)
	local pants = o.pants or Color3.fromRGB(40, 40, 46)
	local m = Build.model(parent or refs.model, name)
	local function piece(pname: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
		return StopKit.part(refs, {
			name = pname,
			size = size * h,
			cf = cf * CFrame.new(offset.Position * h) * offset.Rotation,
			color = color,
			material = material or Enum.Material.SmoothPlastic,
			collide = false,
			query = true,
		}, m)
	end
	for _, side in { -0.5, 0.5 } do
		piece("Leg", Vector3.new(0.9, 2.6, 0.9), CFrame.new(side, 1.3, 0), pants, Enum.Material.Fabric)
		piece("Arm", Vector3.new(0.8, 2.4, 0.8), CFrame.new(side * 3.0, 3.9, 0), shirt, Enum.Material.Fabric)
		piece("Hand", Vector3.new(0.7, 0.6, 0.7), CFrame.new(side * 3.0, 2.5, 0), skin)
	end
	local torso = piece("Torso", Vector3.new(2.2, 2.6, 1.1), CFrame.new(0, 3.9, 0), shirt, Enum.Material.Fabric)
	if o.apron then
		piece("Apron", Vector3.new(1.9, 2.4, 0.1), CFrame.new(0, 3.5, -0.6), o.apron, Enum.Material.Fabric)
	end
	piece("Neck", Vector3.new(0.6, 0.4, 0.6), CFrame.new(0, 5.35, 0), skin)
	local head = piece("Head", Vector3.new(1.3, 1.5, 1.3), CFrame.new(0, 6.3, 0), skin)
	head.Shape = Enum.PartType.Block
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.05, 1, 1.05)
	mesh.Parent = head
	piece("Hair", Vector3.new(1.4, 0.5, 1.4), CFrame.new(0, 7.0, 0.05), Color3.fromRGB(40, 30, 24))
	piece("HairBack", Vector3.new(1.4, 0.9, 0.35), CFrame.new(0, 6.5, 0.55), Color3.fromRGB(40, 30, 24))
	for _, side in { -0.5, 0.5 } do
		piece("Shoe", Vector3.new(0.95, 0.4, 1.3), CFrame.new(side, 0.2, -0.15), Color3.fromRGB(22, 20, 20))
		piece(
			"Cuff",
			Vector3.new(0.85, 0.3, 0.85),
			CFrame.new(side * 3.0, 2.85, 0),
			shirt:Lerp(Color3.new(0, 0, 0), 0.25),
			Enum.Material.Fabric
		)
	end
	piece("Belt", Vector3.new(2.25, 0.3, 1.15), CFrame.new(0, 2.7, 0), Color3.fromRGB(30, 26, 24))
	piece(
		"Collar",
		Vector3.new(1.3, 0.25, 0.9),
		CFrame.new(0, 5.15, -0.05),
		shirt:Lerp(Color3.new(1, 1, 1), 0.2),
		Enum.Material.Fabric
	)
	m.PrimaryPart = torso
	return m
end

-- A parked sedan, nose toward -Z. `cf` is the ground point under its middle.
function StopKit.car(refs: StopRefs, name: string, cf: CFrame, color: Color3, parent: Instance?): Model
	local m = Build.model(parent or refs.model, name)
	local function piece(
		pname: string,
		size: Vector3,
		offset: Vector3,
		c: Color3,
		material: Enum.Material?,
		extra: any?
	): Part
		local props: Build.PartProps = {
			name = pname,
			size = size,
			cf = cf * CFrame.new(offset),
			color = c,
			material = material or Enum.Material.SmoothPlastic,
		}
		if extra then
			for k, v in extra do
				(props :: any)[k] = v
			end
		end
		return StopKit.part(refs, props, m)
	end
	local body = piece("Body", Vector3.new(6.4, 2.2, 15), Vector3.new(0, 2.1, 0), color, Enum.Material.SmoothPlastic)
	body.Reflectance = 0.08
	piece("Cabin", Vector3.new(5.8, 2, 7.4), Vector3.new(0, 4.2, 0.8), color)
	piece("Windshield", Vector3.new(5.6, 1.8, 0.2), Vector3.new(0, 4.2, -3.0), C.Glass, Enum.Material.Glass, {
		transparency = 0.35,
	})
	piece("RearWindow", Vector3.new(5.6, 1.7, 0.2), Vector3.new(0, 4.2, 4.6), C.Glass, Enum.Material.Glass, {
		transparency = 0.35,
	})
	for _, side in { -1, 1 } do
		piece(
			"SideWindow",
			Vector3.new(0.2, 1.5, 6.6),
			Vector3.new(side * 2.95, 4.25, 0.8),
			C.Glass,
			Enum.Material.Glass,
			{
				transparency = 0.4,
				collide = false,
			}
		)
		for _, z in { -4.8, 4.6 } do
			local wheel = piece(
				"Wheel",
				Vector3.new(1.1, 2.6, 2.6),
				Vector3.new(side * 2.9, 1.3, z),
				C.Black,
				Enum.Material.Rubber
			)
			wheel.Shape = Enum.PartType.Cylinder
		end
		local head = piece(
			"Headlight",
			Vector3.new(1.3, 0.6, 0.2),
			Vector3.new(side * 2.1, 2.4, -7.55),
			C.White,
			Enum.Material.Glass,
			{
				collide = false,
			}
		)
		local _ = head
		piece(
			"Taillight",
			Vector3.new(1.3, 0.5, 0.2),
			Vector3.new(side * 2.1, 2.5, 7.55),
			Color3.fromRGB(120, 20, 20),
			Enum.Material.Neon,
			{
				collide = false,
			}
		)
	end
	piece("Plate", Vector3.new(2, 0.6, 0.1), Vector3.new(0, 1.6, 7.55), Color3.fromRGB(230, 230, 210), nil, {
		collide = false,
	})
	-- Detail: bumpers, grille, raked glass, hubcaps, mirrors, door seams and handles.
	local dark = Color3.fromRGB(26, 26, 30)
	local chrome = Color3.fromRGB(180, 184, 188)
	local function trim(
		pname: string,
		size: Vector3,
		offset: CFrame,
		c: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	)
		StopKit.deco(refs, pname, size, cf * offset, c, material, m, shape)
	end
	for _, z in { -7.65, 7.65 } do
		trim("Bumper", Vector3.new(6.6, 0.7, 0.4), CFrame.new(0, 1.3, z), dark, Enum.Material.Rubber)
	end
	trim("Grille", Vector3.new(2.4, 0.6, 0.12), CFrame.new(0, 2.3, -7.56), dark)
	trim("GrilleBar", Vector3.new(2.3, 0.08, 0.14), CFrame.new(0, 2.3, -7.58), chrome, Enum.Material.Metal)
	-- Raked windscreen and rear glass: wedges over the cabin ends.
	local hood = StopKit.wedge(refs, {
		name = "WindscreenRake",
		size = Vector3.new(5.6, 2, 1.6),
		cf = cf * CFrame.new(0, 4.2, -3.75),
		color = C.Glass,
		material = Enum.Material.Glass,
		transparency = 0.35,
		collide = false,
	}, m)
	hood.CanQuery = false
	local rear = StopKit.wedge(refs, {
		name = "RearRake",
		size = Vector3.new(5.6, 2, 1.2),
		cf = cf * CFrame.new(0, 4.2, 5.1) * CFrame.Angles(0, math.pi, 0),
		color = color,
		collide = false,
	}, m)
	rear.CanQuery = false
	for _, side in { -1, 1 } do
		for _, z in { -4.8, 4.6 } do
			trim(
				"Hubcap",
				Vector3.new(0.12, 1.5, 1.5),
				CFrame.new(side * 3.47, 1.3, z),
				chrome,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
			trim("WheelArch", Vector3.new(0.1, 0.4, 3.2), CFrame.new(side * 3.22, 2.75, z), dark)
		end
		trim("Mirror", Vector3.new(0.6, 0.45, 0.3), CFrame.new(side * 3.3, 3.6, -2.5), dark)
		trim("DoorSeam", Vector3.new(0.06, 2, 0.08), CFrame.new(side * 3.22, 2.4, 0.9), dark)
		for _, z in { -1.2, 2.9 } do
			trim("Handle", Vector3.new(0.08, 0.15, 0.6), CFrame.new(side * 3.24, 2.85, z), chrome, Enum.Material.Metal)
		end
		trim("Indicator", Vector3.new(0.6, 0.3, 0.12), CFrame.new(side * 2.8, 1.9, -7.56), Color3.fromRGB(230, 140, 40))
	end
	m.PrimaryPart = body
	return m
end

-- A door, cabinet or bin a player can open with a prompt. Returns the prompt.
function StopKit.openable(part: BasePart, action: string, object: string?, hold: number?): ProximityPrompt
	return Build.prompt(part, action, object, hold or 0.4, 7, "OpenPrompt")
end

-- The default pieces almost every stop wants.
function StopKit.basics(refs: StopRefs, title: string, lotDepth: number, z0: number, z1: number)
	StopKit.lot(refs, lotDepth, z0, z1)
	StopKit.sidewalk(refs, -60, 60)
	StopKit.shelter(refs, title)
	StopKit.approachLights(refs)
	refs.passengerSpot = StopKit.marker(refs, "PassengerSpot", CFrame.new(6, 3, -2))
end

return StopKit
