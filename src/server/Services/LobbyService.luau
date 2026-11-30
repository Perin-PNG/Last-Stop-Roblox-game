--!strict
-- The lobby: the Hollow County Transit depot platform at night. Stand in the boarding bay
-- to queue. A countdown starts as soon as one rider is in the bay; it drops to 3 seconds
-- when everyone in the lobby is in it or the bus is full.
--
-- In "Combined" servers (Studio, or before the real PlaceIds are set) the run starts right
-- here. In a Lobby place, MatchmakingService teleports the group to a Route server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Build = require(Shared.Util.Build)
local Net = require(Shared.Net)
local Place = require(Shared.Place)
local Log = require(Shared.Log)

local Seed = require(Shared.Util.Seed)

local Builders = script.Parent.Parent:WaitForChild("Builders")
local RoadBuilder = require(Builders:WaitForChild("RoadBuilder"))
local BusBuilder = require(Builders:WaitForChild("BusBuilder"))
local StopKit = require(Builders:WaitForChild("StopKit"))

local Registry = require(script.Parent.Parent:WaitForChild("Registry"))

local Tuning = Config.Tuning.Lobby
local C = Build.Colors

local LobbyService = {}

LobbyService.spawn = nil :: SpawnLocation?
LobbyService.zone = nil :: BasePart?

local PlayerState: any
local Director: any
local World: any
local RunState: Folder

local countdownEnds: number? = nil

local function origin(): CFrame
	return CFrame.new(Tuning.Origin)
end

local function P(model: Instance, props: Build.PartProps): Part
	local p = table.clone(props)
	p.cf = origin() * (props.cf or CFrame.identity)
	if p.group == nil then
		p.group = "World"
	end
	return Build.part(model, p)
end

-- A decoration part in depot space.
local function D(
	model: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?
): Part
	return P(model, {
		name = name,
		size = size,
		cf = cf,
		color = color,
		material = material or Enum.Material.SmoothPlastic,
		shape = shape,
		transparency = transparency,
		collide = false,
		query = false,
	})
end

local STEEL = Color3.fromRGB(58, 60, 66)
local HCTA_BLUE = Color3.fromRGB(30, 70, 120)
local AMBER = Color3.fromRGB(255, 190, 80)

-- The depot office: a brick block across the back of the platform, with a proper front.
local function office(model: Model)
	P(model, {
		name = "OfficeWall",
		size = Vector3.new(14, 16.5, 64),
		cf = CFrame.new(47, 5.75, 0),
		color = C.Brick,
		material = Enum.Material.Brick,
		cast = true,
	})
	P(model, {
		name = "OfficeRoof",
		size = Vector3.new(16, 1, 66),
		cf = CFrame.new(47, 14.5, 0),
		color = C.DarkMetal,
		material = Enum.Material.Metal,
	})
	local stone = Color3.fromRGB(120, 116, 108)
	D(model, "Plinth", Vector3.new(0.6, 1.6, 64.4), CFrame.new(39.8, 0.8, 0), stone, Enum.Material.Concrete)
	D(model, "Parapet", Vector3.new(14.6, 2, 64.6), CFrame.new(47, 15.9, 0), C.Brick, Enum.Material.Brick)
	D(model, "Coping", Vector3.new(15.2, 0.4, 65.2), CFrame.new(47, 17.1, 0), stone, Enum.Material.Concrete)
	D(model, "Cornice", Vector3.new(0.8, 0.6, 64.6), CFrame.new(39.7, 13.9, 0), stone, Enum.Material.Concrete)
	for z = -30, 30, 10 do
		D(
			model,
			"Pilaster",
			Vector3.new(0.7, 14, 1.6),
			CFrame.new(39.75, 7, z),
			Color3.fromRGB(84, 46, 40),
			Enum.Material.Brick
		)
	end
	for _, z in { -24, -12, 12, 24 } do
		local pane = P(model, {
			name = "OfficeWindow",
			size = Vector3.new(0.2, 4, 6),
			cf = CFrame.new(39.95, 6.5, z),
			color = Color3.fromRGB(255, 214, 150),
			material = Enum.Material.Neon,
			transparency = 0.25,
			collide = false,
		})
		Build.light(pane, "Point", C.Warm, 0.6, 14, false)
		D(
			model,
			"WindowFrame",
			Vector3.new(0.3, 4.6, 6.6),
			CFrame.new(39.9, 6.5, z),
			Color3.fromRGB(40, 40, 42),
			Enum.Material.Metal
		)
		D(
			model,
			"Mullion",
			Vector3.new(0.35, 4, 0.2),
			CFrame.new(39.88, 6.5, z),
			Color3.fromRGB(40, 40, 42),
			Enum.Material.Metal
		)
		D(
			model,
			"Transom",
			Vector3.new(0.35, 0.2, 6),
			CFrame.new(39.88, 7.6, z),
			Color3.fromRGB(40, 40, 42),
			Enum.Material.Metal
		)
		D(model, "OfficeSill", Vector3.new(0.8, 0.3, 6.8), CFrame.new(39.6, 4.3, z), stone, Enum.Material.Concrete)
		D(model, "Lintel", Vector3.new(0.6, 0.6, 7.2), CFrame.new(39.7, 9.1, z), stone, Enum.Material.Concrete)
		-- Blinds half down in some windows.
		if z % 24 == 0 then
			D(
				model,
				"Blind",
				Vector3.new(0.1, 1.6, 5.8),
				CFrame.new(40.1, 7.6, z),
				Color3.fromRGB(200, 190, 160),
				Enum.Material.Fabric
			)
		end
	end
	P(model, {
		name = "OfficeDoor",
		size = Vector3.new(0.3, 8, 4.5),
		cf = CFrame.new(39.9, 4, 0),
		color = Color3.fromRGB(40, 70, 110),
		material = Enum.Material.Metal,
	})
	D(
		model,
		"DoorFrame",
		Vector3.new(0.35, 8.6, 5.3),
		CFrame.new(39.85, 4.3, 0),
		Color3.fromRGB(40, 40, 42),
		Enum.Material.Metal
	)
	D(
		model,
		"DoorGlass",
		Vector3.new(0.1, 2.6, 1.6),
		CFrame.new(39.72, 5.6, 0.8),
		Color3.fromRGB(255, 214, 150),
		Enum.Material.Neon,
		nil,
		0.4
	)
	D(
		model,
		"PushBar",
		Vector3.new(0.25, 0.25, 3),
		CFrame.new(39.7, 3.8, 0),
		Color3.fromRGB(170, 172, 176),
		Enum.Material.Metal
	)
	D(
		model,
		"DoorCanopy",
		Vector3.new(4, 0.4, 7),
		CFrame.new(37.9, 9.3, 0) * CFrame.Angles(0, 0, math.rad(-6)),
		STEEL,
		Enum.Material.Metal
	)
	for _, z in { -3.2, 3.2 } do
		D(
			model,
			"CanopyTie",
			Vector3.new(4.2, 0.12, 0.12),
			CFrame.new(37.9, 10.6, z) * CFrame.Angles(0, 0, math.rad(-32)),
			STEEL,
			Enum.Material.Metal
		)
	end
	local lamp = D(
		model,
		"DoorLamp",
		Vector3.new(1.2, 0.2, 1.2),
		CFrame.new(38, 9, 0),
		Color3.fromRGB(255, 220, 170),
		Enum.Material.Neon
	)
	Build.light(lamp, "Spot", Color3.fromRGB(255, 214, 160), 1.2, 16, false)
	-- A wall clock over the door, stopped at 1:54.
	local clock = CFrame.new(39.6, 11.8, 0) * CFrame.Angles(0, 0, 0)
	D(
		model,
		"ClockRim",
		Vector3.new(0.4, 2.8, 2.8),
		clock,
		Color3.fromRGB(30, 30, 32),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	D(
		model,
		"ClockFace",
		Vector3.new(0.42, 2.4, 2.4),
		clock * CFrame.new(-0.02, 0, 0),
		Color3.fromRGB(236, 232, 218),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	D(
		model,
		"HourHand",
		Vector3.new(0.1, 0.12, 0.7),
		clock * CFrame.new(-0.25, 0.1, 0.25) * CFrame.Angles(math.rad(-30), 0, 0),
		C.Black
	)
	D(
		model,
		"MinuteHand",
		Vector3.new(0.1, 1, 0.1),
		clock * CFrame.new(-0.27, 0.1, -0.35) * CFrame.Angles(math.rad(-36), 0, 0),
		C.Black
	)
	-- The ticket window, shuttered, and wall packs either end.
	D(
		model,
		"TicketWindow",
		Vector3.new(0.2, 2.4, 3.6),
		CFrame.new(39.95, 4.6, -6),
		Color3.fromRGB(16, 18, 20),
		Enum.Material.Glass
	)
	D(
		model,
		"TicketShutter",
		Vector3.new(0.25, 1.4, 3.6),
		CFrame.new(39.9, 5.1, -6),
		Color3.fromRGB(110, 112, 116),
		Enum.Material.DiamondPlate
	)
	D(model, "TicketLedge", Vector3.new(1.4, 0.2, 4), CFrame.new(39.3, 3.3, -6), stone, Enum.Material.Concrete)
	Build.sign(model, {
		name = "TicketSign",
		size = Vector3.new(4, 0.8, 0.1),
		cf = origin() * CFrame.new(39.8, 6.4, -6) * CFrame.Angles(0, math.rad(90), 0),
		color = C.Black,
		collide = false,
		query = false,
		group = "World",
	}, "TICKETS  CLOSED", Enum.NormalId.Front, Color3.fromRGB(200, 60, 50), Enum.Font.Code)
	for _, z in { -30, 30 } do
		D(model, "WallPack", Vector3.new(1, 1.2, 1.6), CFrame.new(39.4, 12.4, z), STEEL, Enum.Material.Metal)
		local pack = D(
			model,
			"WallPackLens",
			Vector3.new(0.2, 0.7, 1.2),
			CFrame.new(38.9, 12.2, z),
			C.Sodium,
			Enum.Material.Neon
		)
		Build.light(pack, "Spot", C.Sodium, 1.4, 30, false)
	end
	D(model, "Drainpipe", Vector3.new(0.5, 16, 0.5), CFrame.new(39.5, 8, -31.6), STEEL, Enum.Material.Metal)
	D(model, "Drainpipe", Vector3.new(0.5, 16, 0.5), CFrame.new(39.5, 8, 31.6), STEEL, Enum.Material.Metal)
	local _, officeSign = Build.sign(model, {
		name = "OfficeSign",
		size = Vector3.new(14, 1.6, 0.3),
		cf = origin() * CFrame.new(39.8, 9.6, -14) * CFrame.Angles(0, math.rad(90), 0),
		color = C.Black,
		group = "World",
	}, "HCTA  ·  DEPOT OFFICE  ·  NO ENTRY", Enum.NormalId.Front, AMBER)
	officeSign.Font = Enum.Font.Code
end

-- The canopy over the platform: cantilevered steel on one row of columns.
local function canopy(model: Model)
	P(model, {
		name = "Canopy",
		size = Vector3.new(30, 1.2, 90),
		cf = CFrame.new(-24, 16, 0),
		color = C.DarkMetal,
		material = Enum.Material.Metal,
		cast = true,
	})
	D(
		model,
		"CanopySoffit",
		Vector3.new(29.6, 0.2, 89.6),
		CFrame.new(-24, 15.32, 0),
		Color3.fromRGB(150, 152, 156),
		Enum.Material.Metal
	)
	-- Blue fascia along the road edge with the company name, and a gutter at the back.
	D(model, "CanopyFascia", Vector3.new(0.6, 2.2, 90.4), CFrame.new(-39.2, 16.1, 0), HCTA_BLUE, Enum.Material.Metal)
	for _, z in { -24, 24 } do
		Build.sign(model, {
			name = "FasciaText",
			size = Vector3.new(36, 1.6, 0.1),
			cf = origin() * CFrame.new(-39.55, 16.1, z) * CFrame.Angles(0, math.rad(90), 0),
			color = HCTA_BLUE,
			transparency = 1,
			collide = false,
			query = false,
			group = "World",
		}, "HOLLOW COUNTY TRANSIT", Enum.NormalId.Back, Color3.fromRGB(235, 235, 230), Enum.Font.GothamBlack)
	end
	D(model, "Gutter", Vector3.new(1, 0.8, 90.4), CFrame.new(-8.7, 15.8, 0), STEEL, Enum.Material.Metal)
	D(model, "Downpipe", Vector3.new(0.5, 15.5, 0.5), CFrame.new(-8.7, 7.9, 45.6), STEEL, Enum.Material.Metal)
	for z = -40, 40, 20 do
		P(model, {
			name = "Column",
			size = Vector3.new(1.2, 16, 1.2),
			cf = CFrame.new(-12, 8, z),
			color = C.DarkMetal,
			material = Enum.Material.Metal,
		})
		D(model, "BasePlate", Vector3.new(2, 0.3, 2), CFrame.new(-12, 0.15, z), STEEL, Enum.Material.Metal)
		D(
			model,
			"ColumnGuard",
			Vector3.new(1.6, 3, 1.6),
			CFrame.new(-12, 1.5, z),
			Color3.fromRGB(230, 200, 40),
			Enum.Material.SmoothPlastic
		)
		D(model, "GuardStripe", Vector3.new(1.65, 0.5, 1.65), CFrame.new(-12, 2.2, z), C.Black)
		D(model, "Capital", Vector3.new(1.8, 0.5, 1.8), CFrame.new(-12, 15.1, z), STEEL, Enum.Material.Metal)
		-- The beam that carries the canopy out over the bay, and its strut.
		D(model, "Cantilever", Vector3.new(29, 1, 0.6), CFrame.new(-24, 14.9, z), STEEL, Enum.Material.Metal)
		D(
			model,
			"Strut",
			Vector3.new(0.5, 14, 0.5),
			CFrame.new(-17.2, 11.3, z) * CFrame.Angles(0, 0, math.rad(-38)),
			STEEL,
			Enum.Material.Metal
		)
		local tube = P(model, {
			name = "Tube",
			size = Vector3.new(1, 0.3, 8),
			cf = CFrame.new(-24, 15.3, z),
			color = C.Fluor,
			material = Enum.Material.Neon,
			collide = false,
		})
		Build.light(tube, "Point", C.Fluor, 1.1, 26, false)
		D(
			model,
			"TubeHousing",
			Vector3.new(1.6, 0.35, 8.6),
			CFrame.new(-24, 15.52, z),
			Color3.fromRGB(190, 192, 196),
			Enum.Material.Metal
		)
		for _, x in { -33, -15 } do
			D(model, "Tube", Vector3.new(0.6, 0.25, 6), CFrame.new(x, 15.25, z), C.Fluor, Enum.Material.Neon)
			D(
				model,
				"TubeHousing",
				Vector3.new(1.1, 0.3, 6.4),
				CFrame.new(x, 15.45, z),
				Color3.fromRGB(190, 192, 196),
				Enum.Material.Metal
			)
		end
	end
end

-- The platform surface: paving joints, a tactile strip at the edge and a step down to the road.
local function platformDetails(model: Model)
	local joint = Color3.fromRGB(74, 74, 76)
	for x = -30, 30, 10 do
		D(model, "PavingJoint", Vector3.new(0.15, 0.04, 120), CFrame.new(x, 0.02, 0), joint, Enum.Material.Concrete)
	end
	for z = -50, 50, 10 do
		D(model, "PavingJoint", Vector3.new(80, 0.04, 0.15), CFrame.new(0, 0.02, z), joint, Enum.Material.Concrete)
	end
	D(
		model,
		"Tactile",
		Vector3.new(2, 0.06, 120),
		CFrame.new(-37.6, 0.03, 0),
		Color3.fromRGB(220, 190, 50),
		Enum.Material.Pebble
	)
	D(
		model,
		"PlatformNose",
		Vector3.new(0.8, 0.7, 120),
		CFrame.new(-39.6, -0.25, 0),
		Color3.fromRGB(140, 140, 138),
		Enum.Material.Concrete
	)
	-- Bay markings on the road: a yellow box and BUS ONLY.
	local yellow = Color3.fromRGB(230, 190, 40)
	for _, z in { -14, 14 } do
		D(model, "BayLine", Vector3.new(16, 0.05, 0.5), CFrame.new(-49, -0.58, z), yellow)
	end
	D(model, "BayLine", Vector3.new(0.5, 0.05, 28), CFrame.new(-57, -0.58, 0), yellow)
	Build.sign(model, {
		name = "BusOnly",
		size = Vector3.new(10, 0.05, 5),
		cf = origin() * CFrame.new(-49, -0.58, 6) * CFrame.Angles(0, math.rad(90), 0),
		color = C.Asphalt,
		transparency = 1,
		collide = false,
		query = false,
		group = "World",
	}, "BUS ONLY", Enum.NormalId.Top, Color3.fromRGB(225, 225, 215), Enum.Font.GothamBlack)
end

-- A slatted bench on two metal frames.
local function bench(model: Model, cf: CFrame)
	for k = -1, 1 do
		D(model, "BenchSlat", Vector3.new(0.6, 0.2, 9), cf * CFrame.new(k * 0.7, 2.1, 0), C.Wood, Enum.Material.Wood)
	end
	D(
		model,
		"BenchBack",
		Vector3.new(0.2, 1.4, 9),
		cf * CFrame.new(1.1, 3, 0) * CFrame.Angles(0, 0, math.rad(-10)),
		C.Wood,
		Enum.Material.Wood
	)
	for _, z in { -4, 4 } do
		D(model, "BenchFrame", Vector3.new(2.2, 2, 0.3), cf * CFrame.new(0, 1, z), STEEL, Enum.Material.Metal)
	end
	P(model, {
		name = "Bench",
		size = Vector3.new(2, 0.6, 9),
		cf = cf * CFrame.new(0, 1.9, 0),
		transparency = 1,
	})
end

-- Set dressing so the depot reads as a real place.
local function dressDepot(model: Model)
	local rng = Random.new(9)
	local seed = Seed.new(9)
	office(model)
	canopy(model)
	platformDetails(model)
	-- Posters on the office wall: house rules and a little lore.
	local posters = {
		{ z = -6, text = "RIDER NOTICE\n\nThe 9N departs\nwhen the bell rings.\nIt does not wait.", color = C.White },
		{
			z = 6,
			text = "MISSING\n\nUnit 6 and all\npassengers.\nLast seen on\nRoute 9N.",
			color = Color3.fromRGB(230, 220, 190),
		},
		{ z = 18, text = "PLEASE\n\nDo not speak to\nthe operator\nwhile the bus\nis in motion.", color = C.White },
		{
			z = -18,
			text = "NIGHT OWL\nSERVICE\n\nEvery stop.\nEvery night.\nUntil dawn.",
			color = Color3.fromRGB(210, 225, 240),
		},
	}
	for _, poster in posters do
		local z = if poster.z == -6 then -9.4 else poster.z
		D(
			model,
			"PosterFrame",
			Vector3.new(0.12, 4.4, 3.4),
			CFrame.new(39.88, 5.5, z),
			Color3.fromRGB(40, 40, 42),
			Enum.Material.Metal
		)
		local _, label = Build.sign(model, {
			name = "Poster",
			size = Vector3.new(3, 4, 0.1),
			cf = origin() * CFrame.new(39.8, 5.5, z) * CFrame.Angles(0, math.rad(90), 0),
			color = poster.color,
			material = Enum.Material.Fabric,
			collide = false,
			group = "World",
		}, poster.text, Enum.NormalId.Front, Color3.fromRGB(30, 28, 26))
		label.Font = Enum.Font.SpecialElite
	end
	-- Sodium streetlights along the road edge, the same ones as on the route.
	for z = -90, 90, 45 do
		RoadBuilder.streetlight(model, origin() * CFrame.new(-60, 0, z), 1)
	end
	-- Bollards along the curb either side of the bay.
	for _, z in { -34, -27, -20, 20, 27, 34 } do
		P(model, {
			name = "Bollard",
			size = Vector3.new(2.6, 0.8, 0.8),
			cf = CFrame.new(-37, 1.3, z) * CFrame.Angles(0, 0, math.rad(90)),
			color = Color3.fromRGB(230, 200, 40),
			material = Enum.Material.SmoothPlastic,
			shape = Enum.PartType.Cylinder,
		})
		D(
			model,
			"BollardBand",
			Vector3.new(0.4, 0.84, 0.84),
			CFrame.new(-37, 2.1, z) * CFrame.Angles(0, 0, math.rad(90)),
			C.Black,
			nil,
			Enum.PartType.Cylinder
		)
		D(
			model,
			"BollardCap",
			Vector3.new(0.8, 0.8, 0.8),
			CFrame.new(-37, 2.6, z),
			Color3.fromRGB(230, 200, 40),
			nil,
			Enum.PartType.Ball
		)
	end
	for _, z in { -36, 36 } do
		P(model, {
			name = "Bin",
			size = Vector3.new(2, 3, 2),
			cf = CFrame.new(-8, 1.5, z),
			color = Color3.fromRGB(40, 70, 50),
			material = Enum.Material.Metal,
		})
		D(
			model,
			"BinLid",
			Vector3.new(2.3, 0.4, 2.3),
			CFrame.new(-8, 3.2, z),
			Color3.fromRGB(30, 54, 40),
			Enum.Material.Metal
		)
		D(model, "BinSlot", Vector3.new(0.1, 0.4, 1.2), CFrame.new(-9.01, 2.6, z), C.Black)
	end
	-- Vending machine: lit front, buttons, coin slot and tray.
	P(model, {
		name = "Vending",
		size = Vector3.new(3, 7, 3.5),
		cf = CFrame.new(37.5, 3.5, 8),
		color = Color3.fromRGB(150, 30, 30),
		material = Enum.Material.SmoothPlastic,
	})
	local glow = P(model, {
		name = "VendingGlass",
		size = Vector3.new(0.1, 4.6, 2.6),
		cf = CFrame.new(35.95, 4.2, 8.2),
		color = Color3.fromRGB(220, 240, 255),
		material = Enum.Material.Neon,
		transparency = 0.35,
		collide = false,
	})
	Build.light(glow, "Point", Color3.fromRGB(200, 225, 255), 0.8, 12, false)
	for row = 0, 3 do
		D(
			model,
			"Shelf",
			Vector3.new(0.12, 0.1, 2.5),
			CFrame.new(35.92, 2.6 + row * 1.15, 8.2),
			Color3.fromRGB(60, 60, 64),
			Enum.Material.Metal
		)
		for col = -1, 1 do
			D(
				model,
				"Can",
				Vector3.new(0.4, 0.4, 0.4),
				CFrame.new(36.2, 2.95 + row * 1.15, 8.2 + col * 0.8),
				Color3.fromRGB(rng:NextInteger(60, 230), rng:NextInteger(40, 200), 50),
				Enum.Material.Metal
			)
		end
	end
	D(
		model,
		"ButtonPanel",
		Vector3.new(0.12, 3, 0.6),
		CFrame.new(35.95, 4.6, 6.6),
		Color3.fromRGB(30, 30, 34),
		Enum.Material.Metal
	)
	for k = 0, 5 do
		D(
			model,
			"Button",
			Vector3.new(0.1, 0.28, 0.3),
			CFrame.new(35.88, 5.6 - k * 0.4, 6.6),
			Color3.fromRGB(240, 210, 120),
			Enum.Material.Neon
		)
	end
	D(model, "CoinSlot", Vector3.new(0.1, 0.4, 0.12), CFrame.new(35.88, 3.4, 6.6), C.Black)
	D(model, "Tray", Vector3.new(0.3, 0.8, 2.2), CFrame.new(35.9, 1.0, 8), C.Black)
	D(
		model,
		"VendingLogo",
		Vector3.new(0.12, 0.8, 3.2),
		CFrame.new(35.93, 6.8, 8),
		Color3.fromRGB(240, 240, 235),
		Enum.Material.Neon
	)
	-- Puddles that catch the light.
	for _ = 1, 9 do
		local x = rng:NextNumber(-34, 30)
		local z = rng:NextNumber(-55, 55)
		P(model, {
			name = "Puddle",
			size = Vector3.new(rng:NextNumber(3, 7), 0.05, rng:NextNumber(2, 5)),
			cf = CFrame.new(x, 0.03, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			color = Color3.fromRGB(20, 26, 30),
			material = Enum.Material.Glass,
			transparency = 0.3,
			reflectance = 0.35,
			collide = false,
			query = false,
		})
	end
	-- Woods behind the office and beyond the road.
	for i = 1, 26 do
		local x = 62 + rng:NextNumber(0, 70)
		local z = -110 + i * 8.5 + rng:NextNumber(-4, 4)
		local at = (origin() * CFrame.new(x, -2.1, z)).Position
		if rng:NextNumber() < 0.6 then
			RoadBuilder.pine(model, at, seed)
		else
			RoadBuilder.tree(model, at, seed)
		end
	end
	for i = 1, 22 do
		local x = -95 - rng:NextNumber(0, 60)
		local z = -110 + i * 10 + rng:NextNumber(-4, 4)
		RoadBuilder.pine(model, (origin() * CFrame.new(x, -0.9, z)).Position, seed)
	end
	for _ = 1, 6 do
		RoadBuilder.bush(
			model,
			(origin() * CFrame.new(rng:NextNumber(55, 60), -2.1, rng:NextNumber(-40, 40))).Position,
			seed
		)
	end
	-- The yard: oil drums and a pallet by the office, floodlight masts at the platform ends.
	for k = 0, 3 do
		D(
			model,
			"Drum",
			Vector3.new(3, 2, 2),
			CFrame.new(35 + (k % 2) * 2.1, 1.5, -40 - math.floor(k / 2) * 2.1) * CFrame.Angles(0, 0, math.rad(90)),
			if k == 2 then Color3.fromRGB(150, 40, 30) else Color3.fromRGB(40, 60, 90),
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	D(model, "Pallet", Vector3.new(4, 0.5, 4), CFrame.new(31, 0.25, -42), C.Wood, Enum.Material.WoodPlanks)
	for _, z in { -58, 58 } do
		D(model, "Mast", Vector3.new(0.8, 26, 0.8), CFrame.new(30, 13, z), STEEL, Enum.Material.Metal)
		for _, dz in { -1.4, 1.4 } do
			local flood = D(
				model,
				"Floodlight",
				Vector3.new(1.6, 1.2, 2),
				CFrame.new(29.4, 25.6, z + dz) * CFrame.Angles(0, 0, math.rad(25)),
				Color3.fromRGB(230, 236, 255),
				Enum.Material.Neon
			)
			if dz > 0 then
				local spot = Build.light(flood, "Spot", Color3.fromRGB(210, 225, 255), 1.6, 70, false) :: SpotLight
				spot.Face = Enum.NormalId.Left
				spot.Angle = 70
			end
		end
	end
	-- A shelter at the north end of the bay, like the ones out on the route.
	local refs = StopKit.new("depot_platform", model, origin() * CFrame.new(-40, 0, 0))
	StopKit.shelter(refs, "BAY 9N", -27)
	-- A spare bus, not in service, parked past the bay.
	local hover = Config.Tuning.Bus.HoverHeight
	local spare = BusBuilder.build(model, origin() * CFrame.new(-50, -0.2 + hover, 52))
	spare.model.Name = "SpareBus"
	spare.model:SetAttribute("HCTA", nil)
	local leaves: { [BasePart]: boolean } = {}
	for _, weld in spare.doorWelds do
		leaves[weld.Part1 :: BasePart] = true
	end
	for _, d in spare.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = not leaves[d]
		end
		if d:IsA("Seat") then
			(d :: Seat).Disabled = true
		elseif d:IsA("Light") then
			d.Enabled = false
		elseif d:IsA("TextLabel") and string.find(d.Text, "NIGHT OWL", 1, true) then
			d.Text = "NOT IN SERVICE"
		end
	end
	spare.driverSeat.Disabled = true
	spare.driverModel:Destroy()
end

local function buildLobby(parent: Instance)
	local model = Build.model(parent, "Depot")
	-- Platform and the bay.
	P(model, {
		name = "Platform",
		size = Vector3.new(80, 2, 120),
		cf = CFrame.new(0, -1, 0),
		color = Color3.fromRGB(96, 96, 98),
		material = Enum.Material.Concrete,
	})
	local roadPoints = {}
	for z = 120, -120, -6 do
		table.insert(roadPoints, origin() * CFrame.new(-60, -0.6, z))
	end
	RoadBuilder.surface(model, roadPoints, { sidewalk = false, groundRight = false })
	P(model, {
		name = "CurbEdge",
		size = Vector3.new(1, 0.3, 120),
		cf = CFrame.new(-39.5, 0.15, 0),
		color = Color3.fromRGB(230, 200, 40),
		material = Enum.Material.SmoothPlastic,
	})
	P(model, {
		name = "Ground",
		size = Vector3.new(400, 1, 400),
		cf = CFrame.new(0, -2.6, 0),
		color = C.Grass,
		material = Enum.Material.Grass,
	})
	-- The boarding bay: painted box at the curb.
	local zone = P(model, {
		name = "BoardingBay",
		size = Vector3.new(14, 0.1, 26),
		cf = CFrame.new(-31, 0.05, 0),
		color = Color3.fromRGB(230, 200, 40),
		material = Enum.Material.Neon,
		transparency = 0.75,
		collide = false,
		query = false,
	})
	LobbyService.zone = zone
	local _, bayLabel = Build.sign(model, {
		name = "BaySign",
		size = Vector3.new(12, 4, 0.4),
		cf = origin() * CFrame.new(-31, 11, -16) * CFrame.Angles(0, math.rad(-90), 0),
		color = C.Black,
		collide = false,
		group = "World",
	}, "BAY 9N\nNIGHT OWL\nSTAND HERE TO BOARD", Enum.NormalId.Front, Color3.fromRGB(255, 190, 80))
	bayLabel.Font = Enum.Font.Code
	-- The departures board.
	local board, label = Build.sign(model, {
		name = "Departures",
		size = Vector3.new(16, 7, 0.6),
		cf = origin() * CFrame.new(10, 8, 0) * CFrame.Angles(0, math.rad(90), 0),
		color = Color3.fromRGB(14, 14, 16),
		group = "World",
	}, "", Enum.NormalId.Front, Color3.fromRGB(255, 190, 80))
	label.Font = Enum.Font.Code
	LobbyService.board = label
	for _, z in { -8.4, 8.4 } do
		P(model, {
			name = "DeparturesPost",
			size = Vector3.new(0.5, 12, 0.5),
			cf = CFrame.new(10, 6, z),
			color = C.DarkMetal,
			material = Enum.Material.Metal,
		})
	end
	local _ = board
	-- Title sign.
	local _, title = Build.sign(model, {
		name = "Title",
		size = Vector3.new(40, 6, 0.6),
		cf = origin() * CFrame.new(30, 14, 0) * CFrame.Angles(0, math.rad(90), 0),
		color = Color3.fromRGB(30, 70, 120),
		group = "World",
	}, string.upper(Config.GameName) .. "\nHOLLOW COUNTY TRANSIT", Enum.NormalId.Front, C.White)
	title.Font = Enum.Font.GothamBlack
	-- The Route Map wall: each player sees their own stamps (RouteMapController).
	local mapCf = CFrame.new(24, 0, -34) * CFrame.Angles(0, math.rad(90), 0)
	for _, side in { -9.6, 9.6 } do
		P(model, {
			name = "RouteMapPost",
			size = Vector3.new(0.6, 12, 0.6),
			cf = mapCf * CFrame.new(side, 6, 0),
			color = Color3.fromRGB(60, 62, 66),
			material = Enum.Material.Metal,
			group = "World",
		})
	end
	local mapBoard = P(model, {
		name = "RouteMap",
		size = Vector3.new(18.6, 9, 0.5),
		cf = mapCf * CFrame.new(0, 7, 0),
		color = Color3.fromRGB(226, 222, 206),
		material = Enum.Material.SmoothPlastic,
		group = "World",
	})
	local mapLight = Build.light(mapBoard, "Surface", Color3.fromRGB(255, 236, 200), 0.6, 10, false) :: SurfaceLight
	mapLight.Face = Enum.NormalId.Front
	-- Benches.
	for _, z in { -30, 30 } do
		bench(model, CFrame.new(-8, 0, z))
	end
	-- Spawn.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = origin() * CFrame.new(10, 0.1, 20)
	spawn.Anchored = true
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = model
	LobbyService.spawn = spawn
	dressDepot(model)
end

LobbyService.board = nil :: TextLabel?

-- For the offline preview (tools/preview).
LobbyService.buildDepot = buildLobby

local function inBay(player: Player): boolean
	local zone = LobbyService.zone
	local root = PlayerState.rootOf(player)
	if not zone or not root then
		return false
	end
	local rel = zone.CFrame:PointToObjectSpace(root.Position)
	return math.abs(rel.X) <= zone.Size.X / 2 and math.abs(rel.Z) <= zone.Size.Z / 2 and rel.Y < 10
end

local function lobbyPlayers(): { Player }
	local out = {}
	for _, player in Players:GetPlayers() do
		if PlayerState.state(player) == "Lobby" and not Director.inRun(player) then
			table.insert(out, player)
		end
	end
	return out
end

function LobbyService.sendToLobby(player: Player)
	local character = player.Character
	local spawn = LobbyService.spawn
	if character and spawn then
		character:PivotTo(spawn.CFrame * CFrame.new(math.random(-4, 4), 3, math.random(-4, 4)))
	end
end

function LobbyService.returnPlayers(players: { Player })
	for _, player in players do
		if player.Parent then
			PlayerState.toLobby(player)
			LobbyService.sendToLobby(player)
			Net.notify(player, "Fade", { seconds = 1 })
		end
	end
end

local function lobbyTick()
	local board = LobbyService.board
	local lobby = lobbyPlayers()
	local queued = {}
	for _, player in lobby do
		if inBay(player) then
			table.insert(queued, player)
		end
	end
	RunState:SetAttribute("QueueCount", #queued)
	local t = workspace:GetServerTimeNow()
	if Director.running then
		countdownEnds = nil
		RunState:SetAttribute("LobbyCountdown", nil)
		if board then
			board.Text = "9N NIGHT OWL\nON ROUTE\nNEXT BUS SOON"
		end
		return
	end
	if #queued == 0 then
		countdownEnds = nil
		RunState:SetAttribute("LobbyCountdown", nil)
		if board then
			board.Text = "9N NIGHT OWL\nBAY 9\nBOARDING"
		end
		return
	end
	local everyone = #queued >= #lobby or #queued >= Config.Tuning.Run.MaxPlayers
	local wanted = t + (if everyone then 3 else Tuning.QueueCountdown)
	if not countdownEnds or wanted < countdownEnds then
		countdownEnds = wanted
	end
	local left = math.max(0, (countdownEnds :: number) - t)
	RunState:SetAttribute("LobbyCountdown", countdownEnds)
	if board then
		board.Text = string.format(
			"9N NIGHT OWL\nDEPARTS IN %d\n%d/%d ABOARD",
			math.ceil(left),
			#queued,
			Config.Tuning.Run.MaxPlayers
		)
	end
	if left <= 0 then
		countdownEnds = nil
		local group = {}
		for i = 1, math.min(#queued, Config.Tuning.Run.MaxPlayers) do
			table.insert(group, queued[i])
		end
		local matchmaking = Registry.find("MatchmakingService")
		if Place.role() == "Lobby" and matchmaking then
			-- From a paid private server, the run is a private run.
			local shop = Registry.find("MonetizationService")
			matchmaking.send(group, { mode = "Standard", party = shop ~= nil and shop.isPrivate() })
		else
			Log.info("Lobby", "Starting a run for", #group)
			Net.notifyList(group, "Fade", { seconds = 1 })
			task.wait(0.4)
			Director.startRun(group, { party = false })
		end
	end
end

function LobbyService:Init()
	PlayerState = Registry.get("PlayerStateService")
	World = Registry.get("WorldService")
	RunState = World.RunState
end

function LobbyService:Start()
	Director = Registry.get("RunDirector")
	if not Place.hasLobby() then
		return
	end
	buildLobby(World.Folders.Lobby)
	local function onCharacter(player: Player)
		task.wait(0.25)
		if not Director.inRun(player) then
			PlayerState.toLobby(player)
			LobbyService.sendToLobby(player)
		end
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function()
			onCharacter(player)
		end)
		if player.Character then
			task.spawn(onCharacter, player)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	task.spawn(function()
		while true do
			task.wait(0.5)
			local result = table.pack(pcall(lobbyTick))
			if not result[1] then
				Log.warn("Lobby", result[2])
			end
		end
	end)
end

return LobbyService
