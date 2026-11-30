--!strict
-- Interaction prompts, drawn in the game's own style instead of Roblox's default: a dark
-- tag beside the thing, the key to press in a cap that fills while you hold, the action in
-- white and what it's on in grey above it, and a thin bar along the bottom for long holds.
-- On touch screens the whole tag is the button (tap, or press and hold).
--
-- Fuel pours show a stream from your hand into the cap while you hold.
--
-- Also hides every prompt while this player is Static, and every prompt but the Recovery
-- bay's while they're Down (the server ignores the rest anyway).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent
local Gui = require(Client:WaitForChild("Gui"))
local State = require(Client:WaitForChild("State"))

local PromptController = {}

local player = Players.LocalPlayer
local Colors = Gui.Colors

type Shown = {
	prompt: ProximityPrompt,
	gui: BillboardGui,
	fill: Frame,
	bar: Frame,
	cap: Frame,
	group: CanvasGroup,
	holdStart: number?,
	conns: { RBXScriptConnection },
}
local shown: { [ProximityPrompt]: Shown } = {}

local GAMEPAD: { [string]: string } = {
	ButtonA = "A",
	ButtonB = "B",
	ButtonX = "X",
	ButtonY = "Y",
	ButtonL1 = "LB",
	ButtonR1 = "RB",
	ButtonL2 = "LT",
	ButtonR2 = "RT",
	DPadUp = "\u{2191}",
	DPadDown = "\u{2193}",
}

local POURS = { PourPrompt = true, FeedPrompt = true }

local function keyLabel(prompt: ProximityPrompt, input: Enum.ProximityPromptInputType): string
	if input == Enum.ProximityPromptInputType.Touch then
		return "TAP"
	elseif input == Enum.ProximityPromptInputType.Gamepad then
		local name = prompt.GamepadKeyCode.Name
		return GAMEPAD[name] or name
	end
	local key = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
	if key == "" then
		key = prompt.KeyboardKeyCode.Name
	end
	return string.upper(key)
end

local function label(parent: Instance, text: string, size: number, color: Color3, font: Enum.Font): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextColor3 = color
	l.Font = font
	l.TextSize = size
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Parent = parent
	return l
end

-- Fuel: a thin amber stream from your hand to the cap while you hold.
local pourStream: { part: Part, emitter: ParticleEmitter, conn: RBXScriptConnection }? = nil

local function stopPour()
	local s = pourStream
	if s then
		s.conn:Disconnect()
		s.emitter.Enabled = false
		local p = s.part
		task.delay(1, function()
			p:Destroy()
		end)
		pourStream = nil
	end
end

local function startPour(prompt: ProximityPrompt)
	stopPour()
	local target = prompt.Parent
	local character = State.character()
	if not target or not character then
		return
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand or not hand:IsA("BasePart") then
		return
	end
	local part = Instance.new("Part")
	part.Name = "PourStream"
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(200, 150, 60), Color3.fromRGB(150, 100, 30))
	emitter.LightEmission = 0.2
	emitter.Size = NumberSequence.new(0.18, 0.08)
	emitter.Transparency = NumberSequence.new(0.2, 0.7)
	emitter.Lifetime = NumberRange.new(0.35, 0.45)
	emitter.Rate = 90
	emitter.Speed = NumberRange.new(6, 7)
	emitter.SpreadAngle = Vector2.new(3, 3)
	emitter.Acceleration = Vector3.new(0, -25, 0)
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Parent = part
	part.Parent = workspace.CurrentCamera
	local conn = RunService.RenderStepped:Connect(function()
		local to: Vector3? = nil
		if target:IsA("BasePart") then
			to = target.Position
		elseif target:IsA("Attachment") then
			to = target.WorldPosition
		end
		if to and hand.Parent then
			local from = hand.Position + Vector3.new(0, 0.3, 0)
			if (to - from).Magnitude > 0.1 then
				part.CFrame = CFrame.lookAt(from, to)
			end
		end
	end)
	pourStream = { part = part, emitter = emitter, conn = conn }
end

local function hide(prompt: ProximityPrompt)
	local s = shown[prompt]
	if not s then
		return
	end
	shown[prompt] = nil
	for _, c in s.conns do
		c:Disconnect()
	end
	if POURS[prompt.Name] then
		stopPour()
	end
	local gui = s.gui
	local fade = TweenService:Create(s.group, TweenInfo.new(0.12), { GroupTransparency = 1 })
	fade:Play()
	task.delay(0.13, function()
		gui:Destroy()
	end)
end

local function show(prompt: ProximityPrompt, input: Enum.ProximityPromptInputType)
	hide(prompt)
	local adornee = prompt.Parent
	if not adornee or not (adornee:IsA("BasePart") or adornee:IsA("Attachment") or adornee:IsA("Model")) then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "Prompt"
	gui.Adornee = adornee
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromOffset(340, 56)
	gui.SizeOffset = Vector2.new(0.5, 0)
	gui.StudsOffset = Vector3.new(0, 0.5, 0)
	gui.ResetOnSpawn = false
	gui.ClipsDescendants = false

	-- A CanvasGroup so the whole tag fades together.
	local group = Instance.new("CanvasGroup")
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundTransparency = 1
	group.GroupTransparency = 1
	group.Parent = gui

	local button = Instance.new("TextButton")
	button.Name = "Tag"
	button.Text = ""
	button.AutoButtonColor = false
	button.AutomaticSize = Enum.AutomaticSize.X
	button.Size = UDim2.fromScale(0, 1)
	button.BackgroundColor3 = Colors.Panel
	button.BackgroundTransparency = 0.18
	button.Parent = group
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Transparency = 0.86
	stroke.Thickness = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = button
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 10)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = button

	-- The key cap, which fills from the bottom while you hold.
	local cap = Instance.new("Frame")
	cap.Name = "Key"
	cap.LayoutOrder = 1
	cap.Size = UDim2.fromOffset(38, 38)
	cap.BackgroundColor3 = Color3.fromRGB(235, 232, 222)
	cap.BackgroundTransparency = 0.88
	cap.ClipsDescendants = true
	cap.Parent = button
	local capCorner = Instance.new("UICorner")
	capCorner.CornerRadius = UDim.new(0, 6)
	capCorner.Parent = cap
	local capStroke = Instance.new("UIStroke")
	capStroke.Color = Colors.Text
	capStroke.Transparency = 0.4
	capStroke.Thickness = 1.5
	capStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	capStroke.Parent = cap
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.AnchorPoint = Vector2.new(0, 1)
	fill.Position = UDim2.fromScale(0, 1)
	fill.Size = UDim2.fromScale(1, 0)
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = Colors.Accent
	fill.BackgroundTransparency = 0.25
	fill.Parent = cap
	local key = label(cap, keyLabel(prompt, input), 16, Colors.Text, Gui.FontBold)
	key.Size = UDim2.fromScale(1, 1)
	key.TextXAlignment = Enum.TextXAlignment.Center
	key.ZIndex = 2
	if #key.Text > 3 then
		key.TextSize = 11
	end

	local words = Instance.new("Frame")
	words.LayoutOrder = 2
	words.BackgroundTransparency = 1
	words.AutomaticSize = Enum.AutomaticSize.X
	words.Size = UDim2.fromOffset(0, 38)
	words.Parent = button
	local wordList = Instance.new("UIListLayout")
	wordList.VerticalAlignment = Enum.VerticalAlignment.Center
	wordList.SortOrder = Enum.SortOrder.LayoutOrder
	wordList.Parent = words
	if prompt.ObjectText ~= "" then
		local object = label(words, string.upper(prompt.ObjectText), 11, Colors.Dim, Gui.Font)
		object.LayoutOrder = 1
		object.AutomaticSize = Enum.AutomaticSize.X
		object.Size = UDim2.fromOffset(0, 14)
	end
	local action = label(words, prompt.ActionText, 17, Colors.Text, Gui.FontBold)
	action.LayoutOrder = 2
	action.AutomaticSize = Enum.AutomaticSize.X
	action.Size = UDim2.fromOffset(0, 20)

	-- Long holds get a bar along the bottom too.
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.new(0, -8, 1, 0)
	bar.Size = UDim2.fromOffset(0, 2)
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = Colors.Accent
	bar.Visible = prompt.HoldDuration > 0
	bar.Parent = button

	gui.Parent = Gui.playerGui()
	local s: Shown =
		{ prompt = prompt, gui = gui, fill = fill, bar = bar, cap = cap, group = group, holdStart = nil, conns = {} }
	shown[prompt] = s
	TweenService:Create(group, TweenInfo.new(0.15), { GroupTransparency = 0 }):Play()

	-- Touch: the tag is the button.
	if input == Enum.ProximityPromptInputType.Touch or prompt.ClickablePrompt then
		table.insert(
			s.conns,
			button.InputBegan:Connect(function(io: InputObject)
				if
					io.UserInputType == Enum.UserInputType.Touch
					or io.UserInputType == Enum.UserInputType.MouseButton1
				then
					prompt:InputHoldBegin()
				end
			end)
		)
		table.insert(
			s.conns,
			button.InputEnded:Connect(function(io: InputObject)
				if
					io.UserInputType == Enum.UserInputType.Touch
					or io.UserInputType == Enum.UserInputType.MouseButton1
				then
					prompt:InputHoldEnd()
				end
			end)
		)
	end
	table.insert(
		s.conns,
		prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
			action.Text = prompt.ActionText
		end)
	)
	table.insert(
		s.conns,
		RunService.RenderStepped:Connect(function()
			local progress = 0
			if s.holdStart and prompt.HoldDuration > 0 then
				progress = math.clamp((os.clock() - s.holdStart) / prompt.HoldDuration, 0, 1)
			end
			fill.Size = UDim2.fromScale(1, progress)
			bar.Size = UDim2.new(progress, 22, 0, 2)
		end)
	)
end

-- While you're Down, the only prompt you can use yourself is the Recovery bay's; the rest
-- are switched off here (locally) and back on when you get up.
local downed = false
local switchedOff: { [ProximityPrompt]: boolean } = {}
local DOWNED_OK = { BayPrompt = true }

local function applyDowned(prompt: ProximityPrompt)
	if downed and not DOWNED_OK[prompt.Name] and prompt.Enabled then
		prompt.Enabled = false
		switchedOff[prompt] = true
	end
end

local function setDowned(on: boolean)
	downed = on
	if on then
		for _, d in workspace:GetDescendants() do
			if d:IsA("ProximityPrompt") then
				applyDowned(d)
			end
		end
	else
		for prompt in switchedOff do
			if prompt.Parent then
				prompt.Enabled = true
			end
		end
		table.clear(switchedOff)
	end
end

local function styleCustom(inst: Instance)
	if inst:IsA("ProximityPrompt") then
		inst.Style = Enum.ProximityPromptStyle.Custom
		applyDowned(inst)
	end
end

function PromptController:Start()
	State.watchMine("State", function(state: any)
		ProximityPromptService.Enabled = state ~= "Static"
		if (state == "Downed") ~= downed then
			setDowned(state == "Downed")
		end
	end)
	-- Our style for every prompt in the world.
	workspace.DescendantAdded:Connect(styleCustom)
	for _, d in workspace:GetDescendants() do
		styleCustom(d)
	end
	ProximityPromptService.PromptShown:Connect(show)
	ProximityPromptService.PromptHidden:Connect(hide)
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt: ProximityPrompt, who: Player)
		if who ~= player then
			return
		end
		local s = shown[prompt]
		if s then
			s.holdStart = os.clock()
		end
		if POURS[prompt.Name] then
			startPour(prompt)
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt: ProximityPrompt, who: Player)
		if who ~= player then
			return
		end
		local s = shown[prompt]
		if s then
			s.holdStart = nil
		end
		if POURS[prompt.Name] then
			stopPour()
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, who: Player)
		if who ~= player then
			return
		end
		local s = shown[prompt]
		if s then
			s.holdStart = nil
			-- A quick pulse so you know it took.
			s.cap.BackgroundTransparency = 0.2
			TweenService:Create(s.cap, TweenInfo.new(0.3), { BackgroundTransparency = 0.88 }):Play()
		end
	end)
end

return PromptController
