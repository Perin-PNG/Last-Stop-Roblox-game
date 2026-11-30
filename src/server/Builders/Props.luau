--!strict
-- Furniture and fittings the stop builders share: shelves of books, tables and chairs,
-- counters, beds, hinged doors with prompts, lit windows, fences, trees and lockers. All
-- positions are in stop-frame coordinates (see StopKit).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StopKit = require(script.Parent:WaitForChild("StopKit"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Build = require(Shared.Util.Build)
local Config = require(Shared.Config)
local Registry = require(script.Parent.Parent:WaitForChild("Registry"))

local C = Build.Colors

local Props = {}

local BOOK_COLORS = {
	Color3.fromRGB(110, 40, 36),
	Color3.fromRGB(40, 60, 90),
	Color3.fromRGB(60, 80, 50),
	Color3.fromRGB(150, 120, 70),
	Color3.fromRGB(70, 50, 70),
	Color3.fromRGB(180, 170, 150),
	Color3.fromRGB(30, 30, 34),
}

local function shade(c: Color3, k: number): Color3
	return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
end

-- A bookcase `length` long along its local Z, facing -X. `cf` is the floor point.
function Props.shelf(
	refs: StopKit.StopRefs,
	cf: CFrame,
	length: number,
	height: number?,
	parent: Instance?,
	seed: number?
): Model
	local h = height or 9
	local m = Build.model(parent or refs.model, "Shelf")
	local wood = C.Wood
	local dark = shade(wood, 0.55)
	StopKit.part(refs, {
		name = "Back",
		size = Vector3.new(0.4, h, length),
		cf = cf * CFrame.new(0.9, h / 2, 0),
		color = dark,
		material = Enum.Material.Wood,
	}, m)
	for _, s in { -1, 1 } do
		StopKit.part(refs, {
			name = "Side",
			size = Vector3.new(2.2, h, 0.4),
			cf = cf * CFrame.new(0, h / 2, s * (length / 2 - 0.2)),
			color = wood,
			material = Enum.Material.Wood,
		}, m)
		-- Face trim down each upright.
		StopKit.deco(
			refs,
			"Stile",
			Vector3.new(0.12, h, 0.55),
			cf * CFrame.new(-1.12, h / 2, s * (length / 2 - 0.22)),
			shade(wood, 1.12),
			Enum.Material.Wood,
			m
		)
	end
	-- Crown on top, kick plate at the floor.
	StopKit.deco(
		refs,
		"Crown",
		Vector3.new(2.6, 0.35, length + 0.4),
		cf * CFrame.new(-0.1, h + 0.17, 0),
		shade(wood, 1.1),
		Enum.Material.Wood,
		m
	)
	StopKit.deco(
		refs,
		"CrownLip",
		Vector3.new(2.8, 0.14, length + 0.6),
		cf * CFrame.new(-0.12, h + 0.4, 0),
		wood,
		Enum.Material.Wood,
		m
	)
	StopKit.deco(
		refs,
		"Kick",
		Vector3.new(0.15, 0.55, length - 0.4),
		cf * CFrame.new(-1.0, 0.28, 0),
		dark,
		Enum.Material.Wood,
		m
	)
	local rows = math.max(2, math.floor(h / 2.2))
	local rng = Random.new(seed or math.floor(cf.Position.X * 7 + cf.Position.Z * 13))
	for r = 0, rows - 1 do
		local y = 0.3 + r * (h - 0.6) / rows
		StopKit.part(refs, {
			name = "Board",
			size = Vector3.new(2.2, 0.25, length - 0.4),
			cf = cf * CFrame.new(0, y, 0),
			color = wood,
			material = Enum.Material.Wood,
		}, m)
		StopKit.deco(
			refs,
			"Edge",
			Vector3.new(0.1, 0.3, length - 0.4),
			cf * CFrame.new(-1.12, y, 0),
			shade(wood, 1.15),
			Enum.Material.Wood,
			m
		)
		-- Books in short runs of a few spines each, with gaps, the odd one leaning and the
		-- odd stack lying flat, so a shelf reads as books from across the room.
		local z = -length / 2 + 0.6
		local limit = length / 2 - 0.8
		while z < limit do
			local roll = rng:NextNumber()
			if roll < 0.08 then
				-- A flat stack.
				local n = rng:NextInteger(2, 4)
				local w = rng:NextNumber(1.1, 1.5)
				local top = y + 0.12
				for _ = 1, n do
					local th = rng:NextNumber(0.18, 0.3)
					StopKit.deco(
						refs,
						"Book",
						Vector3.new(1.5, th, w),
						cf
							* CFrame.new(-0.05, top + th / 2, z + w / 2)
							* CFrame.Angles(0, rng:NextNumber(-0.15, 0.15), 0),
						BOOK_COLORS[rng:NextInteger(1, #BOOK_COLORS)],
						Enum.Material.SmoothPlastic,
						m
					)
					top += th
				end
				z += w + rng:NextNumber(0.2, 0.6)
			else
				local run = math.min(rng:NextNumber(1.2, 3.2), limit - z)
				local zz = z
				while zz < z + run - 0.15 do
					local w = math.min(rng:NextNumber(0.35, 0.9), z + run - zz)
					local bookH = rng:NextNumber(1.1, 1.75)
					local color = BOOK_COLORS[rng:NextInteger(1, #BOOK_COLORS)]
					StopKit.deco(
						refs,
						"Book",
						Vector3.new(rng:NextNumber(1.4, 1.7), bookH, w - 0.03),
						cf * CFrame.new(-0.1, y + 0.12 + bookH / 2, zz + w / 2),
						color,
						Enum.Material.SmoothPlastic,
						m
					)
					if rng:NextNumber() < 0.35 then
						-- A pale band across the spine: the title.
						StopKit.deco(
							refs,
							"Title",
							Vector3.new(0.04, 0.22, w - 0.06),
							cf * CFrame.new(-0.9, y + 0.12 + bookH * 0.7, zz + w / 2),
							shade(color, 1.8),
							Enum.Material.SmoothPlastic,
							m
						)
					end
					zz += w
				end
				z += run
				if rng:NextNumber() < 0.18 and z < limit - 0.8 then
					-- One leaning against the end of the run.
					local bookH = rng:NextNumber(1.1, 1.5)
					StopKit.deco(
						refs,
						"Book",
						Vector3.new(1.5, bookH, 0.35),
						cf
							* CFrame.new(-0.1, y + 0.12, z + 0.2)
							* CFrame.Angles(math.rad(-24), 0, 0)
							* CFrame.new(0, bookH / 2, 0.2),
						BOOK_COLORS[rng:NextInteger(1, #BOOK_COLORS)],
						Enum.Material.SmoothPlastic,
						m
					)
					z += 0.7
				end
				z += rng:NextNumber(0.1, 0.9)
			end
		end
	end
	return m
end

function Props.table(refs: StopKit.StopRefs, cf: CFrame, size: Vector3?, color: Color3?, parent: Instance?): Model
	local s = size or Vector3.new(4, 3, 6)
	local m = Build.model(parent or refs.model, "Table")
	local wood = color or C.Wood
	local top = StopKit.part(refs, {
		name = "Top",
		size = Vector3.new(s.X, 0.3, s.Z),
		cf = cf * CFrame.new(0, s.Y, 0),
		color = wood,
		material = Enum.Material.Wood,
	}, m)
	-- A darker edge band and an apron under the top.
	StopKit.deco(
		refs,
		"TopEdge",
		Vector3.new(s.X + 0.1, 0.12, s.Z + 0.1),
		cf * CFrame.new(0, s.Y - 0.12, 0),
		shade(wood, 0.7),
		Enum.Material.Wood,
		m
	)
	for _, x in { -1, 1 } do
		StopKit.deco(
			refs,
			"Apron",
			Vector3.new(0.15, 0.45, s.Z - 0.8),
			cf * CFrame.new(x * (s.X / 2 - 0.35), s.Y - 0.38, 0),
			shade(wood, 0.8),
			Enum.Material.Wood,
			m
		)
	end
	for _, z in { -1, 1 } do
		StopKit.deco(
			refs,
			"Apron",
			Vector3.new(s.X - 0.8, 0.45, 0.15),
			cf * CFrame.new(0, s.Y - 0.38, z * (s.Z / 2 - 0.35)),
			shade(wood, 0.8),
			Enum.Material.Wood,
			m
		)
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			StopKit.part(refs, {
				name = "Leg",
				size = Vector3.new(0.3, s.Y, 0.3),
				cf = cf * CFrame.new(x * (s.X / 2 - 0.3), s.Y / 2, z * (s.Z / 2 - 0.3)),
				color = C.DarkMetal,
				material = Enum.Material.Metal,
			}, m)
			StopKit.deco(
				refs,
				"Foot",
				Vector3.new(0.42, 0.12, 0.42),
				cf * CFrame.new(x * (s.X / 2 - 0.3), 0.06, z * (s.Z / 2 - 0.3)),
				C.Black,
				Enum.Material.Rubber,
				m
			)
		end
	end
	m.PrimaryPart = top
	return m
end

function Props.chair(refs: StopKit.StopRefs, cf: CFrame, color: Color3?, parent: Instance?): Model
	local m = Build.model(parent or refs.model, "Chair")
	local wood = color or C.Wood
	local seat = StopKit.part(refs, {
		name = "Seat",
		size = Vector3.new(1.8, 0.3, 1.8),
		cf = cf * CFrame.new(0, 1.8, 0),
		color = wood,
		material = Enum.Material.Wood,
	}, m)
	StopKit.deco(
		refs,
		"Cushion",
		Vector3.new(1.55, 0.18, 1.5),
		cf * CFrame.new(0, 2.03, -0.05),
		shade(wood, 0.6),
		Enum.Material.Fabric,
		m
	)
	-- Back: two uprights, a top rail and two slats.
	StopKit.part(refs, {
		name = "Back",
		size = Vector3.new(1.8, 0.4, 0.25),
		cf = cf * CFrame.new(0, 3.7, 0.8),
		color = wood,
		material = Enum.Material.Wood,
	}, m)
	for _, x in { -1, 1 } do
		StopKit.deco(
			refs,
			"Upright",
			Vector3.new(0.22, 2.0, 0.25),
			cf * CFrame.new(x * 0.79, 2.9, 0.8),
			shade(wood, 0.9),
			Enum.Material.Wood,
			m
		)
	end
	for i = 1, 2 do
		StopKit.deco(
			refs,
			"Slat",
			Vector3.new(1.35, 0.18, 0.15),
			cf * CFrame.new(0, 2.2 + i * 0.45, 0.8),
			shade(wood, 0.95),
			Enum.Material.Wood,
			m
		)
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			StopKit.part(refs, {
				name = "Leg",
				size = Vector3.new(0.2, 1.8, 0.2),
				cf = cf * CFrame.new(x * 0.75, 0.9, z * 0.75),
				color = C.DarkMetal,
				material = Enum.Material.Metal,
			}, m)
		end
		StopKit.deco(
			refs,
			"Stretcher",
			Vector3.new(0.1, 0.1, 1.4),
			cf * CFrame.new(x * 0.75, 0.5, 0),
			C.DarkMetal,
			Enum.Material.Metal,
			m
		)
	end
	m.PrimaryPart = seat
	return m
end

function Props.counter(
	refs: StopKit.StopRefs,
	cf: CFrame,
	size: Vector3,
	color: Color3?,
	top: Color3?,
	parent: Instance?
): Part
	local body = StopKit.part(refs, {
		name = "Counter",
		size = size,
		cf = cf * CFrame.new(0, size.Y / 2, 0),
		color = color or C.Wood,
		material = Enum.Material.Wood,
	}, parent)
	StopKit.part(refs, {
		name = "CounterTop",
		size = Vector3.new(size.X + 0.4, 0.25, size.Z + 0.4),
		cf = cf * CFrame.new(0, size.Y + 0.12, 0),
		color = top or Color3.fromRGB(190, 185, 170),
		material = Enum.Material.Marble,
	}, parent)
	local base = color or C.Wood
	-- A dark kick band round the foot, a chrome-ish edge under the top and panel seams
	-- down the two long faces.
	StopKit.deco(
		refs,
		"Kick",
		Vector3.new(size.X + 0.06, 0.5, size.Z + 0.06),
		cf * CFrame.new(0, 0.25, 0),
		shade(base, 0.35),
		Enum.Material.SmoothPlastic,
		parent
	)
	StopKit.deco(
		refs,
		"TopTrim",
		Vector3.new(size.X + 0.46, 0.08, size.Z + 0.46),
		cf * CFrame.new(0, size.Y - 0.02, 0),
		C.Metal,
		Enum.Material.Metal,
		parent
	)
	local long = if size.X >= size.Z then "X" else "Z"
	local span = if long == "X" then size.X else size.Z
	local depth = if long == "X" then size.Z else size.X
	local panels = math.max(1, math.floor(span / 3.2))
	for side = -1, 1, 2 do
		for i = 1, panels - 1 do
			local along = -span / 2 + span * i / panels
			local pos = if long == "X"
				then Vector3.new(along, size.Y / 2 + 0.2, side * (depth / 2 + 0.02))
				else Vector3.new(side * (depth / 2 + 0.02), size.Y / 2 + 0.2, along)
			local sz = if long == "X"
				then Vector3.new(0.08, size.Y - 1.0, 0.04)
				else Vector3.new(0.04, size.Y - 1.0, 0.08)
			StopKit.deco(refs, "Seam", sz, cf * CFrame.new(pos), shade(base, 0.6), Enum.Material.Wood, parent)
		end
	end
	return body
end

function Props.bed(refs: StopKit.StopRefs, cf: CFrame, sheet: Color3?, parent: Instance?): Model
	local m = Build.model(parent or refs.model, "Bed")
	local sheetColor = sheet or Color3.fromRGB(200, 195, 185)
	local frame = StopKit.part(refs, {
		name = "Frame",
		size = Vector3.new(5, 1.0, 8),
		cf = cf * CFrame.new(0, 1.1, 0),
		color = C.Wood,
		material = Enum.Material.Wood,
	}, m)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			StopKit.deco(
				refs,
				"Leg",
				Vector3.new(0.4, 0.7, 0.4),
				cf * CFrame.new(x * 2.25, 0.35, z * 3.75),
				shade(C.Wood, 0.7),
				Enum.Material.Wood,
				m
			)
		end
	end
	StopKit.part(refs, {
		name = "Mattress",
		size = Vector3.new(4.8, 0.9, 7.6),
		cf = cf * CFrame.new(0, 2, 0),
		color = sheetColor,
		material = Enum.Material.Fabric,
	}, m)
	-- A blanket over the foot two-thirds, turned down at the top, hanging over the sides.
	local blanket = shade(sheetColor, 0.55)
	StopKit.deco(
		refs,
		"Blanket",
		Vector3.new(5.1, 0.18, 5.2),
		cf * CFrame.new(0, 2.5, -1.2) * CFrame.Angles(0, math.rad(1.5), 0),
		blanket,
		Enum.Material.Fabric,
		m
	)
	StopKit.deco(
		refs,
		"Fold",
		Vector3.new(5.1, 0.28, 0.7),
		cf * CFrame.new(0, 2.58, 1.5),
		shade(sheetColor, 0.95),
		Enum.Material.Fabric,
		m
	)
	for _, x in { -1, 1 } do
		StopKit.deco(
			refs,
			"Drape",
			Vector3.new(0.14, 1.1, 5.2),
			cf * CFrame.new(x * 2.55, 2.0, -1.2),
			blanket,
			Enum.Material.Fabric,
			m
		)
	end
	for _, x in { -1, 1 } do
		StopKit.deco(
			refs,
			"Pillow",
			Vector3.new(1.9, 0.55, 1.3),
			cf * CFrame.new(x * 1.05, 2.72, 3.05) * CFrame.Angles(math.rad(-8), x * 0.06, 0),
			C.White,
			Enum.Material.Fabric,
			m
		)
	end
	StopKit.part(refs, {
		name = "Headboard",
		size = Vector3.new(5, 3.5, 0.4),
		cf = cf * CFrame.new(0, 2.4, 4.1),
		color = C.Wood,
		material = Enum.Material.Wood,
	}, m)
	StopKit.deco(
		refs,
		"HeadPanel",
		Vector3.new(3.9, 2.2, 0.08),
		cf * CFrame.new(0, 2.6, 3.88),
		shade(C.Wood, 0.75),
		Enum.Material.Wood,
		m
	)
	for _, x in { -1, 1 } do
		StopKit.deco(
			refs,
			"Post",
			Vector3.new(0.5, 4.4, 0.5),
			cf * CFrame.new(x * 2.55, 2.2, 4.1),
			shade(C.Wood, 0.85),
			Enum.Material.Wood,
			m
		)
		StopKit.deco(
			refs,
			"Finial",
			Vector3.new(0.6, 0.6, 0.6),
			cf * CFrame.new(x * 2.55, 4.55, 4.1),
			shade(C.Wood, 0.85),
			Enum.Material.Wood,
			m,
			Enum.PartType.Ball
		)
		StopKit.deco(
			refs,
			"FootPost",
			Vector3.new(0.45, 2.4, 0.45),
			cf * CFrame.new(x * 2.55, 1.2, -4.0),
			shade(C.Wood, 0.85),
			Enum.Material.Wood,
			m
		)
	end
	StopKit.deco(
		refs,
		"Footboard",
		Vector3.new(4.7, 1.2, 0.3),
		cf * CFrame.new(0, 1.9, -4.0),
		C.Wood,
		Enum.Material.Wood,
		m
	)
	m.PrimaryPart = frame
	return m
end

-- A tall metal locker. Crouching beside it hides you from sight-based threats.
function Props.locker(refs: StopKit.StopRefs, cf: CFrame, color: Color3?, parent: Instance?): Part
	local paint = color or Color3.fromRGB(70, 90, 100)
	local body = StopKit.part(refs, {
		name = "Locker",
		size = Vector3.new(2.6, 7.5, 2.6),
		cf = cf * CFrame.new(0, 3.75, 0),
		color = paint,
		material = Enum.Material.Metal,
	}, parent)
	-- Front (-X): the door's seam, its hinges, a handle, a number plate and louvres.
	local f = -1.31
	StopKit.deco(
		refs,
		"DoorSeam",
		Vector3.new(0.04, 7.0, 0.06),
		cf * CFrame.new(f, 3.85, 1.15),
		shade(paint, 0.4),
		Enum.Material.Metal,
		parent
	)
	StopKit.deco(
		refs,
		"DoorSeam",
		Vector3.new(0.04, 7.0, 0.06),
		cf * CFrame.new(f, 3.85, -1.15),
		shade(paint, 0.4),
		Enum.Material.Metal,
		parent
	)
	StopKit.deco(
		refs,
		"DoorSeam",
		Vector3.new(0.04, 0.06, 2.3),
		cf * CFrame.new(f, 0.35, 0),
		shade(paint, 0.4),
		Enum.Material.Metal,
		parent
	)
	StopKit.deco(
		refs,
		"DoorSeam",
		Vector3.new(0.04, 0.06, 2.3),
		cf * CFrame.new(f, 7.35, 0),
		shade(paint, 0.4),
		Enum.Material.Metal,
		parent
	)
	for _, y in { 1.4, 6.3 } do
		StopKit.deco(
			refs,
			"Hinge",
			Vector3.new(0.1, 0.5, 0.12),
			cf * CFrame.new(f - 0.03, y, -1.1),
			C.DarkMetal,
			Enum.Material.Metal,
			parent
		)
	end
	StopKit.deco(
		refs,
		"Handle",
		Vector3.new(0.18, 0.9, 0.16),
		cf * CFrame.new(f - 0.08, 3.8, 0.8),
		C.Metal,
		Enum.Material.Metal,
		parent
	)
	StopKit.deco(
		refs,
		"Latch",
		Vector3.new(0.12, 0.3, 0.3),
		cf * CFrame.new(f - 0.05, 3.25, 0.8),
		C.DarkMetal,
		Enum.Material.Metal,
		parent
	)
	StopKit.deco(
		refs,
		"Plate",
		Vector3.new(0.04, 0.3, 0.6),
		cf * CFrame.new(f - 0.02, 5.6, 0),
		Color3.fromRGB(200, 190, 160),
		Enum.Material.Metal,
		parent
	)
	for i = 0, 3 do
		StopKit.part(refs, {
			name = "Vent",
			size = Vector3.new(0.05, 0.15, 1.4),
			cf = cf * CFrame.new(f, 6.4 - i * 0.35, 0),
			color = C.Black,
			collide = false,
		}, parent)
		StopKit.deco(
			refs,
			"Vent",
			Vector3.new(0.05, 0.15, 1.4),
			cf * CFrame.new(f, 1.6 - i * 0.35, 0),
			C.Black,
			Enum.Material.SmoothPlastic,
			parent
		)
	end
	-- A dent and a run of rust near the foot.
	StopKit.deco(
		refs,
		"Rust",
		Vector3.new(0.04, 1.2, 0.5),
		cf * CFrame.new(f - 0.01, 0.9, -0.6),
		Color3.fromRGB(90, 55, 35),
		Enum.Material.CorrodedMetal,
		parent
	)
	return body
end

export type Door = {
	part: BasePart,
	prompt: ProximityPrompt,
	isOpen: () -> boolean,
	set: (open: boolean) -> (),
	changed: BindableEvent,
}

-- A door hinged at its -Z edge, closed across the opening at `cf` (the floor point at its
-- middle, facing -X). Anyone can open or close it; each swing makes noise.
function Props.door(
	refs: StopKit.StopRefs,
	cf: CFrame,
	width: number,
	height: number,
	color: Color3?,
	parent: Instance?,
	label: string?
): Door
	local closed = refs.frame * cf * CFrame.new(0, height / 2, 0)
	local hinge = closed * CFrame.new(0, 0, -width / 2)
	local part = Build.part(parent or refs.model, {
		name = "Door",
		size = Vector3.new(0.35, height, width),
		cf = closed,
		color = color or C.Wood,
		material = Enum.Material.Wood,
		group = "World",
	})
	Build.part(part, {
		name = "Knob",
		size = Vector3.new(0.5, 0.3, 0.3),
		cf = closed * CFrame.new(-0.3, -0.4, width / 2 - 0.5),
		color = C.Metal,
		material = Enum.Material.Metal,
		collide = false,
		group = "World",
	})
	local open = false
	local changed = Instance.new("BindableEvent")
	changed.Parent = part
	local prompt = Build.prompt(part, "Open", label or "Door", 0, 7, "DoorPrompt")
	local function set(value: boolean)
		if open == value then
			return
		end
		open = value
		local swing = hinge * CFrame.Angles(0, if value then math.rad(100) else 0, 0) * CFrame.new(0, 0, width / 2)
		part.CFrame = swing
		for _, d in part:GetChildren() do
			if d:IsA("BasePart") then
				d.CFrame = swing * CFrame.new(-0.3, -0.4, width / 2 - 0.5)
			end
		end
		part.CanCollide = not value
		prompt.ActionText = if value then "Close" else "Open"
		local Noise = Registry.find("NoiseService")
		if Noise then
			Noise.post(part.Position, Config.Tuning.Noise.DoorRadius, "door")
		end
		changed:Fire(value)
	end
	prompt.Triggered:Connect(function(player: Player)
		local PlayerState = Registry.find("PlayerStateService")
		if PlayerState and not PlayerState.isHealthy(player) then
			return
		end
		set(not open)
	end)
	return {
		part = part,
		prompt = prompt,
		isOpen = function()
			return open
		end,
		set = set,
		changed = changed,
	}
end

-- A window pane with warm light behind it (lit) or dark glass, in a frame with a cross
-- mullion. A lit one has a half-drawn curtain.
function Props.window(refs: StopKit.StopRefs, cf: CFrame, size: Vector2, lit: boolean, parent: Instance?): Part
	local pane = StopKit.part(refs, {
		name = "Window",
		size = Vector3.new(0.2, size.Y, size.X),
		cf = cf,
		color = if lit then Color3.fromRGB(255, 214, 150) else Color3.fromRGB(16, 20, 26),
		material = if lit then Enum.Material.Neon else Enum.Material.Glass,
		transparency = if lit then 0.15 else 0.2,
		collide = false,
	}, parent)
	if lit then
		local light = Build.light(pane, "Surface", C.Warm, 0.8, 18, false) :: SurfaceLight
		light.Face = Enum.NormalId.Left
	else
		pane.Reflectance = 0.2
	end
	StopKit.part(refs, {
		name = "Frame",
		size = Vector3.new(0.3, 0.25, size.X + 0.4),
		cf = cf * CFrame.new(0, -size.Y / 2 - 0.1, 0),
		color = C.White,
		collide = false,
	}, parent)
	local trim = Color3.fromRGB(205, 200, 188)
	StopKit.deco(
		refs,
		"FrameTop",
		Vector3.new(0.3, 0.22, size.X + 0.4),
		cf * CFrame.new(0, size.Y / 2 + 0.1, 0),
		trim,
		Enum.Material.Wood,
		parent
	)
	for _, s in { -1, 1 } do
		StopKit.deco(
			refs,
			"FrameSide",
			Vector3.new(0.3, size.Y + 0.4, 0.2),
			cf * CFrame.new(0, 0, s * (size.X / 2 + 0.1)),
			trim,
			Enum.Material.Wood,
			parent
		)
	end
	StopKit.deco(refs, "Mullion", Vector3.new(0.26, size.Y, 0.12), cf, trim, Enum.Material.Wood, parent)
	StopKit.deco(
		refs,
		"Transom",
		Vector3.new(0.26, 0.12, size.X),
		cf * CFrame.new(0, size.Y * 0.12, 0),
		trim,
		Enum.Material.Wood,
		parent
	)
	StopKit.deco(
		refs,
		"Sill",
		Vector3.new(0.6, 0.14, size.X + 0.7),
		cf * CFrame.new(-0.2, -size.Y / 2 - 0.27, 0),
		trim,
		Enum.Material.Wood,
		parent
	)
	if lit then
		-- Behind the glass, a curtain pulled most of the way across one side.
		local seed = math.floor(math.abs(cf.Position.X * 3 + cf.Position.Z * 7)) % 2
		local side = if seed == 0 then -1 else 1
		StopKit.deco(
			refs,
			"Curtain",
			Vector3.new(0.08, size.Y, size.X * 0.42),
			cf * CFrame.new(0.3, 0, side * size.X * 0.29),
			Color3.fromRGB(120, 54, 44),
			Enum.Material.Fabric,
			parent
		).Transparency =
			0.15
	end
	return pane
end

-- A run of fence posts and rails from `a` to `b` (floor points), weathered: capped posts
-- that lean a little, a kick board, and here and there a brace.
function Props.fence(refs: StopKit.StopRefs, a: Vector3, b: Vector3, color: Color3?, parent: Instance?)
	local m = Build.model(parent or refs.model, "Fence")
	local d = b - a
	local len = d.Magnitude
	if len < 0.5 then
		return
	end
	local wood = color or C.Wood
	local cf = CFrame.lookAt(a, b)
	local posts = math.max(1, math.floor(len / 6))
	local rng = Random.new(math.floor(a.X * 11 + a.Z * 17 + b.X * 3))
	for i = 0, posts do
		local lean = CFrame.Angles(math.rad(rng:NextNumber(-3, 3)), 0, math.rad(rng:NextNumber(-3, 3)))
		local postCf = cf * CFrame.new(0, 0, -len * i / posts) * lean
		StopKit.part(refs, {
			name = "Post",
			size = Vector3.new(0.4, 4, 0.4),
			cf = postCf * CFrame.new(0, 2, 0),
			color = shade(wood, rng:NextNumber(0.75, 1.0)),
			material = Enum.Material.WoodPlanks,
		}, m)
		StopKit.deco(
			refs,
			"Cap",
			Vector3.new(0.55, 0.15, 0.55),
			postCf * CFrame.new(0, 4.07, 0),
			shade(wood, 0.6),
			Enum.Material.Wood,
			m
		)
		if i < posts and rng:NextNumber() < 0.25 then
			local bay = len / posts
			local brace = math.sqrt(bay * bay + 2.6 * 2.6)
			StopKit.deco(
				refs,
				"Brace",
				Vector3.new(0.18, 0.3, brace),
				cf * CFrame.new(0.05, 2.3, -len * i / posts - bay / 2) * CFrame.Angles(math.atan2(2.6, bay), 0, 0),
				shade(wood, 0.8),
				Enum.Material.WoodPlanks,
				m
			)
		end
	end
	for _, y in { 1.4, 3.2 } do
		StopKit.part(refs, {
			name = "Rail",
			size = Vector3.new(0.25, 0.4, len),
			cf = cf * CFrame.new(0, y, -len / 2),
			color = wood,
			material = Enum.Material.WoodPlanks,
		}, m)
	end
	StopKit.deco(
		refs,
		"Kick",
		Vector3.new(0.15, 0.5, len),
		cf * CFrame.new(0.05, 0.35, -len / 2),
		shade(wood, 0.65),
		Enum.Material.WoodPlanks,
		m
	)
end

-- A crooked, half-bare tree: a tapering trunk in three bends, root flares, branches that
-- fork, and a few dark, ragged clumps of leaves.
function Props.tree(refs: StopKit.StopRefs, pos: Vector3, height: number?, parent: Instance?)
	local h = height or 22
	local m = Build.model(parent or refs.model, "Tree")
	local rng = Random.new(math.floor(pos.X * 13 + pos.Z * 29))
	local bark = Color3.fromRGB(50, 40, 32)
	local spin = rng:NextNumber(0, math.pi * 2)
	-- Trunk: three cylinders, each a little thinner and bent a little further over.
	local at = CFrame.new(pos) * CFrame.Angles(0, spin, 0)
	local radius = math.max(0.9, h * 0.055)
	local lengths = { h * 0.38, h * 0.3, h * 0.22 }
	local tops: { CFrame } = {}
	for i, l in lengths do
		local bend = CFrame.Angles(math.rad(rng:NextNumber(-7, 7)), 0, math.rad(rng:NextNumber(-9, 9)))
		at = at * bend
		local r = radius * (1 - (i - 1) * 0.25)
		local piece = StopKit.part(refs, {
			name = "Trunk",
			size = Vector3.new(l + r * 0.4, r * 2, r * 2),
			cf = at * CFrame.new(0, l / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = shade(bark, 1 - (i - 1) * 0.06),
			material = Enum.Material.Wood,
			shape = Enum.PartType.Cylinder,
			collide = i == 1,
		}, m)
		if i > 1 then
			piece.CanQuery = false
			piece.CastShadow = true
		end
		at = at * CFrame.new(0, l, 0)
		table.insert(tops, at)
	end
	-- Root flares.
	for k = 1, 4 do
		local yaw = k * math.pi / 2 + rng:NextNumber(-0.4, 0.4)
		StopKit.deco(
			refs,
			"Root",
			Vector3.new(radius * 1.1, radius * 1.2, radius * 2.6),
			CFrame.new(pos)
				* CFrame.Angles(0, spin + yaw, 0)
				* CFrame.new(0, radius * 0.3, radius * 1.1)
				* CFrame.Angles(math.rad(-28), 0, 0),
			shade(bark, 0.85),
			Enum.Material.Wood,
			m
		)
	end
	-- Branches off the upper two bends, each with a fork.
	local tips: { Vector3 } = {}
	for i = 1, 6 do
		local from = tops[if i <= 2 then 1 elseif i <= 4 then 2 else 3]
		local l = h * rng:NextNumber(0.22, 0.34)
		local r = math.max(0.18, radius * 0.32)
		local base = from
			* CFrame.new(0, -rng:NextNumber(0, h * 0.06), 0)
			* CFrame.Angles(0, i * 2.4 + rng:NextNumber(-0.3, 0.3), 0)
			* CFrame.Angles(math.rad(rng:NextNumber(42, 68)), 0, 0)
		StopKit.deco(
			refs,
			"Branch",
			Vector3.new(l, r * 2, r * 2),
			base * CFrame.new(0, l / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			shade(bark, 0.92),
			Enum.Material.Wood,
			m,
			Enum.PartType.Cylinder
		)
		local tip = base * CFrame.new(0, l, 0)
		local twig = l * 0.55
		local fork = tip * CFrame.Angles(math.rad(rng:NextNumber(-35, 35)), 0, math.rad(rng:NextNumber(-35, 35)))
		StopKit.deco(
			refs,
			"Twig",
			Vector3.new(twig, r * 1.1, r * 1.1),
			fork * CFrame.new(0, twig / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			shade(bark, 0.88),
			Enum.Material.Wood,
			m,
			Enum.PartType.Cylinder
		)
		table.insert(tips, (fork * CFrame.new(0, twig, 0)).Position)
	end
	-- Ragged clumps on some tips and a thin crown, each a few overlapping lumps, so the
	-- tree reads as dying rather than bare and never as a lollipop.
	local leaf = Color3.fromRGB(28, 40, 28)
	local function clump(centre: Vector3, s: number, lumps: number)
		for _ = 1, lumps do
			local k = s * rng:NextNumber(0.45, 0.7)
			local offset = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.5, 0.6), rng:NextNumber(-1, 1))
				* s
				* 0.45
			StopKit.part(refs, {
				name = "Leaves",
				size = Vector3.new(k, k, k),
				cf = CFrame.new(centre + offset),
				color = shade(leaf, rng:NextNumber(0.75, 1.2)),
				material = Enum.Material.Grass,
				shape = Enum.PartType.Ball,
				collide = false,
				query = false,
				transparency = 0.05,
			}, m)
		end
	end
	for i, tip in tips do
		if i % 2 == 0 or rng:NextNumber() < 0.3 then
			clump(tip, h * rng:NextNumber(0.14, 0.2), 3)
		end
	end
	clump(tops[3].Position + Vector3.new(0, h * 0.03, 0), h * 0.26, 5)
end

-- A row of parked cars between z0 and z1 at depth x, noses toward the curb.
function Props.parkedCars(refs: StopKit.StopRefs, x: number, z0: number, z1: number, every: number, seed: number)
	local rng = Random.new(seed)
	local colors = {
		Color3.fromRGB(80, 30, 30),
		Color3.fromRGB(40, 50, 70),
		Color3.fromRGB(150, 150, 145),
		Color3.fromRGB(30, 30, 32),
		Color3.fromRGB(70, 80, 60),
	}
	local z = z0
	local n = 0
	while z <= z1 do
		if rng:NextNumber() < 0.7 then
			n += 1
			StopKit.car(
				refs,
				"Parked" .. n,
				CFrame.new(x, 0.5, z) * CFrame.Angles(0, math.rad(90), 0),
				colors[rng:NextInteger(1, #colors)]
			)
			StopKit.hidingSpot(refs, CFrame.new(x - 9, 3, z))
		end
		z += every
	end
end

-- Down whoever is within `radius` of `pos` and healthy (Hazards, ambushers).
function Props.downNear(pos: Vector3, radius: number, cause: string): number
	local PlayerState = Registry.find("PlayerStateService")
	if not PlayerState then
		return 0
	end
	local n = 0
	for _, player in Players:GetPlayers() do
		local root = PlayerState.rootOf(player)
		if root and (root.Position - pos).Magnitude <= radius and PlayerState.isHealthy(player) then
			PlayerState.down(player, cause)
			n += 1
		end
	end
	return n
end

return Props
