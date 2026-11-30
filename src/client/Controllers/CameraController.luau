--!strict
-- Locked first person during runs (for scares and the mirror rule), third person in the
-- lobby. Spectating (Static players) hands the camera to SpectateController. Also adds a
-- gentle head bob (a setting) and lowers the view when crouched, and applies the field of
-- view, camera sensitivity and brightness settings.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent
local State = require(Client:WaitForChild("State"))
local Registry = require(Client:WaitForChild("Registry"))

local CameraController = {}

local player = Players.LocalPlayer
CameraController.spectating = false
-- A scripted scene (the Driver throwing you off) owns the camera while this is set.
CameraController.cinematic = false

local function wantFirstPerson(): boolean
	local state = State.mine("State")
	if
		CameraController.cinematic
		or CameraController.spectating
		or state == "Static"
		or state == "Lobby"
		or state == nil
	then
		return false
	end
	return true
end

local function apply()
	if wantFirstPerson() then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		player.CameraMinZoomDistance = 0.5
	else
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMaxZoomDistance = 14
		player.CameraMinZoomDistance = if CameraController.spectating then 6 else 4
	end
end

function CameraController.refresh()
	apply()
end

local bob = 0
local offset = Vector3.zero
local wantBob = true
local fov = 70
-- Another controller (the camera viewfinder) can take over the field of view.
CameraController.fovOverride = nil :: number?
local calibration: ColorCorrectionEffect

-- Feel: a field-of-view kick while sprinting, a dip when you land from a fall that springs
-- back, and a slight roll into strafes. The dip and roll follow the head bob setting.
local sprintKick = 0
local land = 0
local landVel = 0
local fallSpeed = 0
local roll = 0
local watched: Humanoid? = nil
local stateConn: RBXScriptConnection? = nil

local function watchLanding(humanoid: Humanoid)
	if watched == humanoid then
		return
	end
	watched = humanoid
	if stateConn then
		stateConn:Disconnect()
	end
	stateConn = humanoid.StateChanged:Connect(function(old: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
		if new == Enum.HumanoidStateType.Landed and old == Enum.HumanoidStateType.Freefall then
			-- Relative to anything you stand on (the bus floor moves with you).
			local strength = math.clamp((fallSpeed - 18) / 60, 0, 1)
			if strength > 0 and wantBob then
				landVel = -(4 + strength * 14)
			end
			fallSpeed = 0
		end
	end)
end

local function step(dt: number)
	local character = State.character()
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	watchLanding(humanoid)
	local root = humanoid.RootPart
	if root and humanoid.FloorMaterial == Enum.Material.Air then
		fallSpeed = math.max(fallSpeed, -root.AssemblyLinearVelocity.Y)
	end
	local target = Vector3.zero
	local kick = 0
	if wantFirstPerson() then
		local stance = State.mine("Stance")
		local moving = humanoid.MoveDirection.Magnitude > 0.1 and humanoid.FloorMaterial ~= Enum.Material.Air
		if stance == "Crouch" then
			target += Vector3.new(0, -1.6, 0)
		end
		if moving and wantBob then
			local rate = if stance == "Sprint" then 13 else 8
			local amount = if stance == "Sprint" then 0.14 else 0.07
			bob += dt * rate
			target += Vector3.new(math.cos(bob * 0.5) * amount, math.abs(math.sin(bob)) * amount, 0)
		end
		if moving and stance == "Sprint" then
			kick = 6
		end
	end
	offset = offset:Lerp(target, math.min(1, dt * 10))
	-- Landing spring: critically damped back to zero.
	local k, damping = 120, 22
	landVel += (-k * land - damping * landVel) * dt
	land = math.clamp(land + landVel * dt, -1.2, 0.4)
	humanoid.CameraOffset = offset + Vector3.new(0, land, 0)
	sprintKick += (kick - sprintKick) * math.min(1, dt * 6)
	local camera = workspace.CurrentCamera
	local want = CameraController.fovOverride or (fov + sprintKick)
	if camera and math.abs(camera.FieldOfView - want) > 0.05 then
		camera.FieldOfView = want
	end
end

-- After the camera scripts place the camera: lean a little into sideways movement.
local function rollStep(dt: number)
	local camera = workspace.CurrentCamera
	local character = State.character()
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not camera or not humanoid then
		return
	end
	local want = 0
	if wantBob and wantFirstPerson() and humanoid.FloorMaterial ~= Enum.Material.Air then
		want = -humanoid.MoveDirection:Dot(camera.CFrame.RightVector) * 1.1
	end
	roll += (want - roll) * math.min(1, dt * 8)
	if math.abs(roll) > 0.01 then
		camera.CFrame *= CFrame.Angles(0, 0, math.rad(roll))
	end
end

local function applySetting(key: string, value: any)
	if key == "headBob" then
		wantBob = value ~= false
	elseif key == "fov" and type(value) == "number" then
		fov = math.clamp(value, 70, 90)
	elseif key == "sensitivity" and type(value) == "number" then
		UserInputService.MouseDeltaSensitivity = math.clamp(value, 0.2, 3)
	elseif key == "brightness" and type(value) == "number" then
		calibration.Brightness = math.clamp(value, -0.2, 0.2)
	end
end

function CameraController:Start()
	calibration = Instance.new("ColorCorrectionEffect")
	calibration.Name = "Calibration"
	calibration.Parent = Lighting
	local settings = Registry.get("SettingsController")
	for _, key in { "headBob", "fov", "sensitivity", "brightness" } do
		applySetting(key, settings.get(key))
	end
	settings.changed:Connect(applySetting)
	State.watchMine("State", function()
		apply()
	end)
	player.CharacterAdded:Connect(function()
		task.defer(apply)
	end)
	RunService.RenderStepped:Connect(step)
	RunService:BindToRenderStep("CameraRoll", Enum.RenderPriority.Camera.Value + 1, rollStep)
end

return CameraController
