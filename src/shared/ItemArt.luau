--!strict
-- Detailed looks for items. Every item is still one invisible box (its size from
-- Config.Items) that the game picks up, carries and throws; ItemArt.dress hangs the
-- visible model off it. The same models show in the hotbar icons.
--
-- Parts are welded to the box and weightless, so they follow it whether it is anchored
-- on a shelf, held in a hand, riding the bus or flying through the air.

local ItemArt = {}

local METAL = Enum.Material.Metal
local PLASTIC = Enum.Material.SmoothPlastic
local GLASS = Enum.Material.Glass
local NEON = Enum.Material.Neon
local FABRIC = Enum.Material.Fabric

local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball

-- Cylinders run along X; these turn them to run along Y or Z.
local UP = CFrame.Angles(0, 0, math.rad(90))
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0)

type Bit = (
	name: string,
	size: Vector3,
	at: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?
) -> BasePart

local function maker(root: BasePart, folder: Instance): Bit
	return function(name, size, at, color, material, shape, transparency)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape or Enum.PartType.Block
		p.Size = size
		p.CFrame = root.CFrame * at
		p.Color = color
		p.Material = material or PLASTIC
		p.Transparency = transparency or 0
		p.Anchored = false
		p.Massless = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = size.Magnitude > 0.3
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CollisionGroup = root.CollisionGroup
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = p
		weld.Parent = p
		p.Parent = folder
		return p
	end
end

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local LOOKS: { [string]: (bit: Bit, size: Vector3) -> () } = {}

LOOKS.flashlight = function(bit, s)
	local len = s.Z
	bit("Body", Vector3.new(len * 0.62, 0.32, 0.32), CFrame.new(0, 0, len * 0.08) * ALONG_Z, c(38, 38, 42), METAL, CYL)
	for i = 0, 2 do
		bit(
			"Grip",
			Vector3.new(0.05, 0.345, 0.345),
			CFrame.new(0, 0, len * 0.18 + i * 0.12) * ALONG_Z,
			c(20, 20, 22),
			PLASTIC,
			CYL
		)
	end
	bit("Neck", Vector3.new(0.12, 0.36, 0.36), CFrame.new(0, 0, -len * 0.24) * ALONG_Z, c(52, 52, 58), METAL, CYL)
	bit("Head", Vector3.new(len * 0.2, 0.42, 0.42), CFrame.new(0, 0, -len * 0.36) * ALONG_Z, c(46, 46, 52), METAL, CYL)
	bit("Bezel", Vector3.new(0.04, 0.44, 0.44), CFrame.new(0, 0, -len * 0.47) * ALONG_Z, c(160, 160, 165), METAL, CYL)
	bit(
		"Lens",
		Vector3.new(0.03, 0.34, 0.34),
		CFrame.new(0, 0, -len * 0.48) * ALONG_Z,
		c(255, 240, 200),
		NEON,
		CYL,
		0.2
	)
	bit("Tail", Vector3.new(0.08, 0.34, 0.34), CFrame.new(0, 0, len * 0.46) * ALONG_Z, c(160, 160, 165), METAL, CYL)
	bit("Switch", Vector3.new(0.1, 0.06, 0.18), CFrame.new(0, 0.17, -len * 0.05), c(150, 40, 30))
	bit("Lanyard", Vector3.new(0.03, 0.03, 0.3), CFrame.new(0, -0.12, len * 0.58), c(30, 60, 120), FABRIC)
end

LOOKS.ticket = function(bit, s)
	bit("Paper", Vector3.new(s.X, 0.02, s.Z), CFrame.identity, c(236, 226, 192))
	bit("Band", Vector3.new(s.X * 0.22, 0.025, s.Z), CFrame.new(-s.X * 0.32, 0, 0), c(180, 50, 40))
	bit("Stub", Vector3.new(0.01, 0.026, s.Z * 0.9), CFrame.new(s.X * 0.22, 0, 0), c(150, 140, 120))
	for i = -1, 1 do
		bit("Print", Vector3.new(s.X * 0.4, 0.026, 0.035), CFrame.new(0, 0, i * s.Z * 0.18), c(70, 64, 58))
	end
	bit("Punch", Vector3.new(0.03, 0.08, 0.08), CFrame.new(s.X * 0.36, 0, 0) * UP, c(20, 18, 16), PLASTIC, CYL)
end

LOOKS.transfers = function(bit, s)
	for i = 0, 2 do
		local at = CFrame.new(i * 0.03, i * 0.018, -i * 0.025) * CFrame.Angles(0, math.rad(i * 6 - 6), 0)
		bit("Slip", Vector3.new(s.X, 0.016, s.Z), at, c(196, 222, 250))
		bit("Stripe", Vector3.new(s.X, 0.02, s.Z * 0.18), at * CFrame.new(0, 0, -s.Z * 0.3), c(60, 110, 200))
	end
end

LOOKS.battery = function(bit, s)
	local h, d = s.Y, math.min(s.X, s.Z)
	bit("Cell", Vector3.new(h * 0.86, d, d), CFrame.new(0, -h * 0.03, 0) * UP, c(225, 160, 40), PLASTIC, CYL)
	bit(
		"Base",
		Vector3.new(h * 0.26, d * 1.01, d * 1.01),
		CFrame.new(0, -h * 0.33, 0) * UP,
		c(28, 28, 30),
		PLASTIC,
		CYL
	)
	bit(
		"Label",
		Vector3.new(h * 0.18, d * 1.015, d * 1.015),
		CFrame.new(0, h * 0.12, 0) * UP,
		c(240, 236, 226),
		PLASTIC,
		CYL
	)
	bit("Top", Vector3.new(0.04, d * 0.98, d * 0.98), CFrame.new(0, h * 0.4, 0) * UP, c(190, 190, 196), METAL, CYL)
	bit("Nub", Vector3.new(0.08, d * 0.34, d * 0.34), CFrame.new(0, h * 0.45, 0) * UP, c(200, 200, 206), METAL, CYL)
end

LOOKS.fuel = function(bit, s)
	local red = c(165, 28, 26)
	bit("Body", Vector3.new(s.X, s.Y * 0.82, s.Z), CFrame.new(0, -s.Y * 0.09, 0), red, PLASTIC)
	-- The pressed X on each face.
	for side = -1, 1, 2 do
		for k = -1, 1, 2 do
			bit(
				"Press",
				Vector3.new(s.X * 0.95, 0.07, 0.02),
				CFrame.new(0, -s.Y * 0.09, side * (s.Z / 2 + 0.005))
					* CFrame.Angles(0, 0, k * math.atan2(s.Y * 0.7, s.X)),
				c(130, 20, 18)
			)
		end
	end
	bit("Seam", Vector3.new(s.X * 1.02, 0.06, s.Z * 1.02), CFrame.new(0, s.Y * 0.32, 0), c(120, 18, 16))
	-- Three-bar handle.
	for i = -1, 1 do
		bit("Grip", Vector3.new(0.1, s.Y * 0.16, 0.1), CFrame.new(i * s.X * 0.22, s.Y * 0.4, 0), red)
	end
	bit("Handle", Vector3.new(s.X * 0.6, 0.1, 0.18), CFrame.new(0, s.Y * 0.48, 0), red)
	bit(
		"Spout",
		Vector3.new(s.Y * 0.18, 0.2, 0.2),
		CFrame.new(-s.X * 0.4, s.Y * 0.42, 0) * CFrame.Angles(0, 0, math.rad(60)),
		c(28, 28, 30),
		PLASTIC,
		CYL
	)
	bit(
		"Cap",
		Vector3.new(0.08, 0.24, 0.24),
		CFrame.new(-s.X * 0.45, s.Y * 0.5, 0) * CFrame.Angles(0, 0, math.rad(60)),
		c(220, 180, 40),
		PLASTIC,
		CYL
	)
	bit(
		"Warning",
		Vector3.new(s.X * 0.4, s.Y * 0.18, 0.02),
		CFrame.new(s.X * 0.18, -s.Y * 0.3, -s.Z / 2 - 0.012),
		c(230, 200, 60)
	)
end

LOOKS.fragment = function(bit, s)
	local paper = c(232, 220, 186)
	bit("Paper", Vector3.new(s.X, 0.02, s.Z), CFrame.identity, paper)
	bit(
		"Torn",
		Vector3.new(s.X * 0.3, 0.02, s.Z * 0.22),
		CFrame.new(s.X * 0.42, 0, s.Z * 0.44) * CFrame.Angles(0, math.rad(30), 0),
		paper
	)
	bit("Fold", Vector3.new(0.012, 0.024, s.Z), CFrame.new(0, 0, 0), c(200, 188, 155))
	-- A route drawn in ink, ending at a red mark.
	local pts = {
		Vector3.new(-0.45, 0, 0.3),
		Vector3.new(-0.2, 0, 0.1),
		Vector3.new(0.05, 0, 0.18),
		Vector3.new(0.25, 0, -0.12),
		Vector3.new(0.4, 0, -0.3),
	}
	for i = 1, #pts - 1 do
		local a = Vector3.new(pts[i].X * s.X, 0, pts[i].Z * s.Z)
		local b = Vector3.new(pts[i + 1].X * s.X, 0, pts[i + 1].Z * s.Z)
		local mid = (a + b) / 2
		bit("Ink", Vector3.new(0.03, 0.025, (b - a).Magnitude), CFrame.lookAt(mid, mid + (b - a)), c(50, 44, 70))
	end
	local x = Vector3.new(0.4 * s.X, 0, -0.3 * s.Z)
	for k = -1, 1, 2 do
		bit(
			"Mark",
			Vector3.new(0.035, 0.028, 0.18),
			CFrame.new(x) * CFrame.Angles(0, k * math.rad(45), 0),
			c(190, 30, 30)
		)
	end
	bit("Glow", Vector3.new(s.X * 1.02, 0.01, s.Z * 1.02), CFrame.new(0, -0.015, 0), c(255, 236, 190), NEON, nil, 0.55)
end

LOOKS.bottle = function(bit, s)
	local glass = c(60, 115, 72)
	local d = math.min(s.X, s.Z)
	bit("Body", Vector3.new(s.Y * 0.58, d, d), CFrame.new(0, -s.Y * 0.2, 0) * UP, glass, GLASS, CYL, 0.25)
	bit(
		"Liquid",
		Vector3.new(s.Y * 0.4, d * 0.86, d * 0.86),
		CFrame.new(0, -s.Y * 0.27, 0) * UP,
		c(120, 70, 30),
		GLASS,
		CYL,
		0.2
	)
	bit("Shoulder", Vector3.new(d, d, d), CFrame.new(0, s.Y * 0.08, 0), glass, GLASS, BALL, 0.25)
	bit("Neck", Vector3.new(s.Y * 0.3, d * 0.36, d * 0.36), CFrame.new(0, s.Y * 0.28, 0) * UP, glass, GLASS, CYL, 0.25)
	bit("Cap", Vector3.new(0.07, d * 0.4, d * 0.4), CFrame.new(0, s.Y * 0.45, 0) * UP, c(170, 150, 80), METAL, CYL)
	bit(
		"Label",
		Vector3.new(s.Y * 0.24, d * 1.02, d * 1.02),
		CFrame.new(0, -s.Y * 0.18, 0) * UP,
		c(230, 220, 190),
		PLASTIC,
		CYL
	)
end

LOOKS.book = function(bit, s)
	local cover = c(110, 38, 38)
	bit("Back", Vector3.new(s.X, s.Y, 0.04), CFrame.new(0, 0, s.Z / 2 - 0.02), cover)
	bit("Front", Vector3.new(s.X, s.Y, 0.04), CFrame.new(0, 0, -s.Z / 2 + 0.02), cover)
	bit("Spine", Vector3.new(0.05, s.Y, s.Z), CFrame.new(-s.X / 2 + 0.025, 0, 0), c(90, 30, 30))
	bit("Pages", Vector3.new(s.X - 0.08, s.Y - 0.08, s.Z - 0.07), CFrame.new(0.02, 0, 0), c(232, 224, 200))
	for i = -1, 1, 2 do
		bit(
			"Rule",
			Vector3.new(0.055, 0.03, s.Z * 1.01),
			CFrame.new(-s.X / 2 + 0.025, i * s.Y * 0.35, 0),
			c(200, 170, 80),
			METAL
		)
	end
	bit(
		"Title",
		Vector3.new(s.X * 0.5, s.Y * 0.08, 0.01),
		CFrame.new(0.05, s.Y * 0.2, -s.Z / 2 - 0.002),
		c(200, 170, 80),
		METAL
	)
	bit(
		"Ribbon",
		Vector3.new(0.06, s.Y * 0.2, 0.01),
		CFrame.new(s.X * 0.2, -s.Y / 2 - s.Y * 0.08, 0),
		c(150, 20, 30),
		FABRIC
	)
end

LOOKS.flare = function(bit, s)
	local d = math.min(s.X, s.Z)
	bit("Tube", Vector3.new(s.Y * 0.78, d, d), CFrame.new(0, -s.Y * 0.08, 0) * UP, c(220, 50, 40), PLASTIC, CYL)
	bit(
		"Band",
		Vector3.new(s.Y * 0.1, d * 1.02, d * 1.02),
		CFrame.new(0, -s.Y * 0.3, 0) * UP,
		c(25, 25, 25),
		PLASTIC,
		CYL
	)
	bit(
		"Label",
		Vector3.new(s.Y * 0.22, d * 1.02, d * 1.02),
		CFrame.new(0, s.Y * 0.02, 0) * UP,
		c(240, 230, 210),
		PLASTIC,
		CYL
	)
	bit(
		"Cap",
		Vector3.new(s.Y * 0.16, d * 1.08, d * 1.08),
		CFrame.new(0, s.Y * 0.4, 0) * UP,
		c(240, 240, 236),
		PLASTIC,
		CYL
	)
	bit("Striker", Vector3.new(0.03, d * 0.7, d * 0.7), CFrame.new(0, s.Y * 0.49, 0) * UP, c(60, 50, 45), PLASTIC, CYL)
end

LOOKS.polaroid = function(bit, s)
	local shell = c(232, 228, 216)
	bit("Body", Vector3.new(s.X, s.Y * 0.8, s.Z * 0.75), CFrame.new(0, -s.Y * 0.1, s.Z * 0.1), shell)
	bit("Top", Vector3.new(s.X * 0.9, s.Y * 0.22, s.Z * 0.55), CFrame.new(0, s.Y * 0.38, s.Z * 0.15), shell)
	bit("Face", Vector3.new(s.X * 0.98, s.Y * 0.5, 0.02), CFrame.new(0, -s.Y * 0.2, -s.Z * 0.28), c(30, 30, 32))
	local stripes = { c(220, 60, 50), c(240, 150, 40), c(240, 210, 60), c(60, 160, 90), c(50, 120, 200) }
	for i, col in stripes do
		bit(
			"Stripe",
			Vector3.new(0.05, s.Y * 0.32, 0.025),
			CFrame.new(-s.X * 0.3 + i * 0.06, s.Y * 0.06, -s.Z * 0.28),
			col
		)
	end
	bit(
		"Barrel",
		Vector3.new(s.Z * 0.35, s.Y * 0.5, s.Y * 0.5),
		CFrame.new(s.X * 0.12, -s.Y * 0.12, -s.Z * 0.38) * ALONG_Z,
		c(26, 26, 28),
		PLASTIC,
		CYL
	)
	bit(
		"Lens",
		Vector3.new(0.02, s.Y * 0.36, s.Y * 0.36),
		CFrame.new(s.X * 0.12, -s.Y * 0.12, -s.Z * 0.56) * ALONG_Z,
		c(40, 60, 90),
		GLASS,
		CYL,
		0.1
	)
	bit(
		"Flash",
		Vector3.new(s.X * 0.22, s.Y * 0.12, 0.02),
		CFrame.new(-s.X * 0.25, s.Y * 0.4, -s.Z * 0.13),
		c(230, 236, 240),
		NEON,
		nil,
		0.4
	)
	bit("Shutter", Vector3.new(0.12, 0.12, 0.05), CFrame.new(-s.X * 0.38, s.Y * 0.1, -s.Z * 0.3), c(200, 40, 40))
	bit("Slot", Vector3.new(s.X * 0.7, 0.03, 0.05), CFrame.new(0, -s.Y * 0.48, -s.Z * 0.2), c(20, 20, 20))
end

LOOKS.medkit = function(bit, s)
	bit("Case", Vector3.new(s.X, s.Y * 0.9, s.Z), CFrame.new(0, -s.Y * 0.05, 0), c(232, 232, 228))
	bit("Lid", Vector3.new(s.X * 1.02, 0.06, s.Z * 1.02), CFrame.new(0, s.Y * 0.18, 0), c(200, 200, 196))
	for side = -1, 1, 2 do
		bit(
			"CrossV",
			Vector3.new(s.X * 0.12, s.Y * 0.46, 0.02),
			CFrame.new(0, -s.Y * 0.05, side * (s.Z / 2 + 0.01)),
			c(200, 30, 30)
		)
		bit(
			"CrossH",
			Vector3.new(s.X * 0.36, s.Y * 0.14, 0.02),
			CFrame.new(0, -s.Y * 0.05, side * (s.Z / 2 + 0.01)),
			c(200, 30, 30)
		)
	end
	for k = -1, 1, 2 do
		bit(
			"Latch",
			Vector3.new(0.1, 0.16, 0.04),
			CFrame.new(k * s.X * 0.32, s.Y * 0.16, -s.Z / 2 - 0.02),
			c(150, 150, 156),
			METAL
		)
		bit("Post", Vector3.new(0.06, 0.12, 0.06), CFrame.new(k * s.X * 0.18, s.Y * 0.5, 0), c(40, 40, 44))
	end
	bit("Handle", Vector3.new(s.X * 0.42, 0.07, 0.09), CFrame.new(0, s.Y * 0.56, 0), c(40, 40, 44))
end

LOOKS.coffee = function(bit, s)
	local d = math.min(s.X, s.Z)
	bit(
		"Cup",
		Vector3.new(s.Y * 0.8, d * 0.86, d * 0.86),
		CFrame.new(0, -s.Y * 0.08, 0) * UP,
		c(240, 236, 228),
		PLASTIC,
		CYL
	)
	bit(
		"Sleeve",
		Vector3.new(s.Y * 0.32, d * 0.9, d * 0.9),
		CFrame.new(0, -s.Y * 0.06, 0) * UP,
		c(140, 95, 55),
		FABRIC,
		CYL
	)
	bit("Lid", Vector3.new(0.07, d * 0.95, d * 0.95), CFrame.new(0, s.Y * 0.34, 0) * UP, c(30, 30, 32), PLASTIC, CYL)
	bit("Dome", Vector3.new(0.06, d * 0.7, d * 0.7), CFrame.new(0, s.Y * 0.4, 0) * UP, c(36, 36, 38), PLASTIC, CYL)
	bit("Sip", Vector3.new(0.05, 0.03, 0.12), CFrame.new(0, s.Y * 0.43, -d * 0.24), c(10, 10, 10))
end

LOOKS.food = function(bit, s)
	local wrap = c(210, 120, 40)
	bit("Bar", Vector3.new(s.X * 0.82, s.Y * 0.7, s.Z), CFrame.identity, wrap)
	for k = -1, 1, 2 do
		bit("Crimp", Vector3.new(s.X * 0.09, s.Y * 0.3, s.Z * 1.08), CFrame.new(k * s.X * 0.455, 0, 0), c(190, 100, 30))
	end
	bit("Label", Vector3.new(s.X * 0.4, s.Y * 0.72, s.Z * 0.5), CFrame.new(-s.X * 0.05, 0, 0), c(60, 30, 20))
	bit("Logo", Vector3.new(s.X * 0.2, s.Y * 0.74, s.Z * 0.2), CFrame.new(-s.X * 0.05, 0, 0), c(240, 210, 70))
end

LOOKS.keys = function(bit, s)
	local brass = c(205, 180, 90)
	local r = s.X * 0.26
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		bit(
			"Ring",
			Vector3.new(0.03, 0.03, r * 0.66),
			CFrame.new(math.cos(a) * r - s.X * 0.15, 0, math.sin(a) * r) * CFrame.Angles(0, -a, 0),
			c(180, 180, 186),
			METAL
		)
	end
	for i, ang in { 20, -35 } do
		local at = CFrame.new(-s.X * 0.15, 0, 0)
			* CFrame.Angles(0, math.rad(ang), 0)
			* CFrame.new(r + 0.18, 0.01 * i, 0)
		bit("Bow", Vector3.new(0.04, 0.16, 0.16), at * UP, brass, METAL, CYL)
		bit("Blade", Vector3.new(0.26, 0.03, 0.06), at * CFrame.new(0.2, 0, 0), brass, METAL)
		bit("Bit", Vector3.new(0.08, 0.03, 0.05), at * CFrame.new(0.27, 0, 0.04), brass, METAL)
	end
	bit("Fob", Vector3.new(0.16, 0.05, 0.24), CFrame.new(-s.X * 0.15 - r - 0.06, 0, 0), c(160, 40, 40))
end

LOOKS.radio = function(bit, s)
	bit("Case", Vector3.new(s.X, s.Y * 0.88, s.Z), CFrame.new(0, -s.Y * 0.06, 0), c(58, 58, 60))
	bit("Trim", Vector3.new(s.X * 1.02, 0.04, s.Z * 1.02), CFrame.new(0, s.Y * 0.2, 0), c(170, 170, 175), METAL)
	for i = 0, 4 do
		bit(
			"Grille",
			Vector3.new(s.X * 0.75, 0.025, 0.02),
			CFrame.new(0, -s.Y * 0.38 + i * 0.07, -s.Z / 2 - 0.005),
			c(25, 25, 27)
		)
	end
	bit(
		"Dial",
		Vector3.new(0.04, 0.2, 0.2),
		CFrame.new(s.X * 0.22, s.Y * 0.06, -s.Z / 2 - 0.02) * ALONG_Z,
		c(200, 200, 205),
		METAL,
		CYL
	)
	bit(
		"Band",
		Vector3.new(s.X * 0.32, 0.1, 0.015),
		CFrame.new(-s.X * 0.15, s.Y * 0.07, -s.Z / 2 - 0.005),
		c(220, 200, 140),
		NEON,
		nil,
		0.3
	)
	bit("Led", Vector3.new(0.05, 0.05, 0.02), CFrame.new(s.X * 0.35, s.Y * 0.3, -s.Z / 2 - 0.005), c(255, 40, 30), NEON)
	bit(
		"Antenna",
		Vector3.new(s.Y * 0.8, 0.04, 0.04),
		CFrame.new(s.X * 0.38, s.Y * 0.75, 0) * UP,
		c(190, 190, 195),
		METAL,
		CYL
	)
	bit("Tip", Vector3.new(0.07, 0.07, 0.07), CFrame.new(s.X * 0.38, s.Y * 1.15, 0), c(190, 190, 195), METAL, BALL)
end

LOOKS.film = function(bit, s)
	bit("Box", Vector3.new(s.X, s.Y, s.Z), CFrame.identity, c(36, 36, 38))
	bit("Label", Vector3.new(s.X * 1.01, s.Y * 0.4, s.Z * 0.5), CFrame.new(0, 0, -s.Z * 0.1), c(240, 200, 60))
	bit("Edge", Vector3.new(s.X * 0.9, 0.02, s.Z * 0.9), CFrame.new(0, s.Y / 2 + 0.005, 0), c(180, 180, 186), METAL)
	bit("Tab", Vector3.new(0.12, s.Y * 0.6, 0.04), CFrame.new(0, 0, s.Z / 2 + 0.02), c(200, 50, 40))
end

LOOKS.headphones = function(bit, s)
	local pink = c(230, 120, 170)
	local r = s.X * 0.42
	-- The band: an arc of short pieces over the top.
	for i = 0, 8 do
		local a = math.rad(-80 + i * 20)
		local at = CFrame.new(math.sin(a) * r, math.cos(a) * r - s.Y * 0.1, 0) * CFrame.Angles(0, 0, -a)
		bit("Band", Vector3.new(r * 0.38, 0.06, 0.14), at, pink)
	end
	for k = -1, 1, 2 do
		bit("Cup", Vector3.new(0.16, s.Y * 0.42, s.Y * 0.42), CFrame.new(k * r, -s.Y * 0.22, 0), pink, PLASTIC, CYL)
		bit(
			"Pad",
			Vector3.new(0.08, s.Y * 0.38, s.Y * 0.38),
			CFrame.new(k * (r - 0.1), -s.Y * 0.22, 0),
			c(30, 30, 32),
			FABRIC,
			CYL
		)
		bit("Yoke", Vector3.new(0.04, s.Y * 0.2, 0.06), CFrame.new(k * r, -s.Y * 0.02, 0), c(200, 200, 205), METAL)
	end
end

-- Some items have more than one name for one look.
local ALIAS: { [string]: string } = { water_can = "fuel" }

function ItemArt.has(id: string): boolean
	return LOOKS[ALIAS[id] or id] ~= nil
end

-- Dress an item's box with its detailed model. The box turns invisible but stays the
-- thing that is picked up and collides. Safe to call twice.
function ItemArt.dress(root: BasePart, id: string): boolean
	local look = LOOKS[ALIAS[id] or id]
	if not look or root:FindFirstChild("Art") then
		return false
	end
	local folder = Instance.new("Folder")
	folder.Name = "Art"
	folder.Parent = root
	look(maker(root, folder), root.Size)
	root.Transparency = 1
	return true
end

return ItemArt
