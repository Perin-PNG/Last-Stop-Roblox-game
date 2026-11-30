--!strict
-- Tiny UI helpers so every screen looks the same. All sizes use Scale + offsets that work
-- on phones; text uses TextScaled with a size constraint.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Gui = {}

Gui.Font = Enum.Font.BuilderSansMedium
Gui.FontBold = Enum.Font.BuilderSansBold
Gui.FontHeavy = Enum.Font.BuilderSansExtraBold
Gui.FontMono = Enum.Font.RobotoMono
Gui.Colors = {
	Text = Color3.fromRGB(235, 232, 222),
	Dim = Color3.fromRGB(150, 150, 150),
	Panel = Color3.fromRGB(14, 15, 20),
	Accent = Color3.fromRGB(255, 176, 64),
	Danger = Color3.fromRGB(230, 70, 60),
	Good = Color3.fromRGB(90, 210, 120),
	Info = Color3.fromRGB(110, 170, 255),
}

function Gui.playerGui(): PlayerGui
	return Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
end

function Gui.screen(name: string, order: number?, ignoreInset: boolean?): ScreenGui
	local existing = Gui.playerGui():FindFirstChild(name)
	if existing and existing:IsA("ScreenGui") then
		return existing
	end
	local sg = Instance.new("ScreenGui")
	sg.Name = name
	sg.ResetOnSpawn = false
	sg.DisplayOrder = order or 1
	sg.IgnoreGuiInset = ignoreInset or false
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.Parent = Gui.playerGui()
	return sg
end

function Gui.frame(parent: Instance, props: { [string]: any }?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Gui.Colors.Panel
	f.BackgroundTransparency = 0.25
	f.BorderSizePixel = 0
	if props then
		for k, v in props do
			(f :: any)[k] = v
		end
	end
	-- Visible panels get a faint edge and a little shade toward the bottom, so they read as
	-- objects rather than flat boxes. Only panels in the panel colour; Gui.stroke later
	-- replaces the edge.
	if f.BackgroundTransparency < 0.9 and f.BackgroundColor3 == Gui.Colors.Panel then
		local edge = Instance.new("UIStroke")
		edge.Name = "Edge"
		edge.Color = Color3.new(1, 1, 1)
		edge.Transparency = 0.9
		edge.Thickness = 1
		edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		edge.Parent = f
		local shade = Instance.new("UIGradient")
		shade.Name = "Shade"
		shade.Rotation = 90
		shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 205))
		shade.Parent = f
	end
	f.Parent = parent
	return f
end

function Gui.corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = parent
end

function Gui.stroke(parent: Instance, color: Color3?, thickness: number?)
	local edge = parent:FindFirstChild("Edge")
	if edge then
		edge:Destroy()
	end
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.fromRGB(70, 70, 80)
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

function Gui.label(parent: Instance, text: string, props: { [string]: any }?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextColor3 = Gui.Colors.Text
	l.Font = Gui.Font
	l.TextScaled = true
	l.TextWrapped = true
	l.Size = UDim2.fromScale(1, 1)
	if props then
		for k, v in props do
			if k ~= "MaxText" then
				(l :: any)[k] = v
			end
		end
	end
	local maxSize = (props and props.MaxText) or 28
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = maxSize
	c.MinTextSize = 9
	c.Parent = l
	l.Parent = parent
	return l
end

-- Buttons come in four looks. Secondary is the default; pass Variant in props for the
-- others. Each is a raised key: a lit top edge, a darker lip along the bottom that
-- disappears when pressed, a lift on hover and an amber ring when a gamepad selects it.
local VARIANTS: { [string]: { fill: Color3, text: Color3, edge: Color3, edgeT: number, fillT: number } } = {
	secondary = {
		fill = Color3.fromRGB(32, 35, 45),
		text = Color3.fromRGB(232, 229, 220),
		edge = Color3.fromRGB(255, 255, 255),
		edgeT = 0.86,
		fillT = 0,
	},
	primary = {
		fill = Color3.fromRGB(236, 156, 52),
		text = Color3.fromRGB(26, 18, 8),
		edge = Color3.fromRGB(255, 214, 150),
		edgeT = 0.45,
		fillT = 0,
	},
	danger = {
		fill = Color3.fromRGB(168, 44, 38),
		text = Color3.fromRGB(250, 236, 232),
		edge = Color3.fromRGB(255, 150, 140),
		edgeT = 0.6,
		fillT = 0,
	},
	ghost = {
		fill = Color3.fromRGB(16, 17, 22),
		text = Color3.fromRGB(232, 229, 220),
		edge = Color3.fromRGB(255, 255, 255),
		edgeT = 0.78,
		fillT = 0.45,
	},
}

local function darker(c: Color3, k: number): Color3
	return c:Lerp(Color3.new(0, 0, 0), k)
end

-- Restyle a button made by Gui.button (tabs use this to show which one is open).
function Gui.setVariant(b: TextButton, name: string)
	local v = VARIANTS[name] or VARIANTS.secondary
	b:SetAttribute("Variant", name)
	b.BackgroundColor3 = v.fill
	b.BackgroundTransparency = v.fillT
	b.TextColor3 = v.text
	local edge = b:FindFirstChild("Edge")
	if edge and edge:IsA("UIStroke") then
		edge.Color = v.edge
		edge.Transparency = v.edgeT
		edge:SetAttribute("Rest", v.edgeT)
	end
	local lip = b:FindFirstChild("Lip")
	if lip and lip:IsA("Frame") then
		lip.BackgroundColor3 = darker(v.fill, 0.55)
		lip.BackgroundTransparency = if name == "ghost" then 1 else 0
	end
end

function Gui.button(parent: Instance, text: string, onClick: () -> (), props: { [string]: any }?): TextButton
	local variant = (props and props.Variant) or "secondary"
	local b = Instance.new("TextButton")
	b.BorderSizePixel = 0
	b.Text = text
	b.Font = Gui.FontBold
	b.TextScaled = true
	b.AutoButtonColor = false
	b.Size = UDim2.new(1, 0, 0, 36)
	b.ClipsDescendants = false
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = (props and props.MaxText) or 17
	c.MinTextSize = 10
	c.Parent = b
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 5)
	pad.PaddingBottom = UDim.new(0, 7)
	pad.Parent = b
	Gui.corner(b, 8)
	local edge = Instance.new("UIStroke")
	edge.Name = "Edge"
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Thickness = 1
	edge.Parent = b
	-- Light from above: brighter at the top of the key.
	local shade = Instance.new("UIGradient")
	shade.Name = "Shade"
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 196, 200))
	shade.Parent = b
	-- The lip: the key's darker underside, shown as a band along the bottom.
	local lip = Instance.new("Frame")
	lip.Name = "Lip"
	lip.AnchorPoint = Vector2.new(0, 1)
	lip.Position = UDim2.new(0, -10, 1, 7)
	lip.Size = UDim2.new(1, 20, 0, 3)
	lip.BorderSizePixel = 0
	lip.ZIndex = b.ZIndex
	lip.Parent = b
	local lipCorner = Instance.new("UICorner")
	lipCorner.CornerRadius = UDim.new(0, 3)
	lipCorner.Parent = lip
	-- A thin lit line across the top, like light catching the edge.
	local sheen = Instance.new("Frame")
	sheen.Name = "Sheen"
	sheen.Position = UDim2.fromOffset(-4, -4)
	sheen.Size = UDim2.new(1, 8, 0, 1)
	sheen.BackgroundColor3 = Color3.new(1, 1, 1)
	sheen.BackgroundTransparency = 0.82
	sheen.BorderSizePixel = 0
	sheen.ZIndex = b.ZIndex
	sheen.Parent = b
	-- Hover lift, laid over the fill so callers keep control of BackgroundColor3.
	local glow = Instance.new("Frame")
	glow.Name = "Hover"
	glow.Position = UDim2.fromOffset(-10, -5)
	glow.Size = UDim2.new(1, 20, 1, 12)
	glow.BackgroundColor3 = Color3.new(1, 1, 1)
	glow.BackgroundTransparency = 1
	glow.BorderSizePixel = 0
	glow.ZIndex = b.ZIndex
	Gui.corner(glow, 8)
	glow.Parent = b
	-- Gamepad selection: an amber ring.
	local ring = Instance.new("Frame")
	ring.BackgroundTransparency = 1
	ring.Size = UDim2.new(1, 6, 1, 6)
	ring.Position = UDim2.fromOffset(-3, -3)
	Gui.corner(ring, 10)
	local ringStroke = Instance.new("UIStroke")
	ringStroke.Color = Gui.Colors.Accent
	ringStroke.Thickness = 2
	ringStroke.Parent = ring
	b.SelectionImageObject = ring
	local scale = Instance.new("UIScale")
	scale.Parent = b

	Gui.setVariant(b, variant)
	if props then
		for k, v in props do
			if k ~= "MaxText" and k ~= "Variant" then
				(b :: any)[k] = v
			end
		end
		if props.BackgroundColor3 then
			lip.BackgroundColor3 = darker(props.BackgroundColor3, 0.55)
		end
	end

	local quick = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local function rest(): number
		return (edge:GetAttribute("Rest") :: number?) or 0.86
	end
	local function press(down: boolean)
		TweenService:Create(scale, quick, { Scale = if down then 0.97 else 1 }):Play()
		lip.Visible = not down
		pad.PaddingTop = UDim.new(0, if down then 7 else 5)
		pad.PaddingBottom = UDim.new(0, if down then 5 else 7)
	end
	b.MouseEnter:Connect(function()
		TweenService:Create(glow, quick, { BackgroundTransparency = 0.92 }):Play()
		TweenService:Create(edge, quick, { Transparency = math.max(0.2, rest() - 0.3) }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(glow, quick, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(edge, quick, { Transparency = rest() }):Play()
		press(false)
	end)
	b.MouseButton1Down:Connect(function()
		press(true)
	end)
	b.MouseButton1Up:Connect(function()
		press(false)
	end)
	b.Activated:Connect(onClick)
	b.Parent = parent
	return b
end

function Gui.list(parent: Instance, padding: number?, horizontal: boolean?): UIListLayout
	local l = Instance.new("UIListLayout")
	l.Padding = UDim.new(0, padding or 6)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
	l.Parent = parent
	return l
end

function Gui.pad(parent: Instance, px: number)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, px)
	p.PaddingRight = UDim.new(0, px)
	p.PaddingTop = UDim.new(0, px)
	p.PaddingBottom = UDim.new(0, px)
	p.Parent = parent
end

-- "1:05" style time.
function Gui.clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

return Gui
