--!strict
-- Ragdoll a character by swapping its Motor6Ds for loose ball sockets, and back.
-- The server calls this so everyone sees the limp body; the character's own client puts
-- its humanoid into the Physics state while the "Ragdoll" attribute is set.

local Ragdoll = {}

local SOCKET = "RagdollSocket"
local NOCOLLIDE = "RagdollNoCollide"

local function attachmentName(motor: Motor6D): string
	return "Ragdoll_" .. motor.Name
end

local function isRootJoint(motor: Motor6D): boolean
	return motor.Name == "Root" or motor.Name == "RootJoint"
end

function Ragdoll.set(character: Model, on: boolean)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if on and humanoid then
		-- Before any joint goes slack, so the humanoid never counts itself dead.
		if humanoid:GetAttribute("RagdollNeck") == nil then
			humanoid:SetAttribute("RagdollNeck", humanoid.RequiresNeck)
		end
		humanoid.RequiresNeck = false
	end
	for _, d in character:GetDescendants() do
		if not d:IsA("Motor6D") or isRootJoint(d) then
			continue
		end
		local motor = d :: Motor6D
		local part0, part1 = motor.Part0, motor.Part1
		if not part0 or not part1 then
			continue
		end
		if on then
			if not motor:FindFirstChild(SOCKET) then
				local a0 = Instance.new("Attachment")
				a0.Name = attachmentName(motor)
				a0.CFrame = motor.C0
				a0.Parent = part0
				local a1 = Instance.new("Attachment")
				a1.Name = attachmentName(motor)
				a1.CFrame = motor.C1
				a1.Parent = part1
				local socket = Instance.new("BallSocketConstraint")
				socket.Name = SOCKET
				socket.Attachment0 = a0
				socket.Attachment1 = a1
				socket.LimitsEnabled = true
				socket.UpperAngle = 55
				socket.TwistLimitsEnabled = true
				socket.TwistLowerAngle = -35
				socket.TwistUpperAngle = 35
				socket.Parent = motor
				local nc = Instance.new("NoCollisionConstraint")
				nc.Name = NOCOLLIDE
				nc.Part0 = part0
				nc.Part1 = part1
				nc.Parent = motor
			end
			motor.Enabled = false
		else
			for _, child in motor:GetChildren() do
				if child.Name == SOCKET or child.Name == NOCOLLIDE then
					child:Destroy()
				end
			end
			for _, part in { part0, part1 } do
				local a = part:FindFirstChild(attachmentName(motor))
				if a and a:IsA("Attachment") then
					a:Destroy()
				end
			end
			motor.Enabled = true
		end
	end
	if humanoid and not on then
		local was = humanoid:GetAttribute("RagdollNeck")
		humanoid.RequiresNeck = if typeof(was) == "boolean" then was else true
		humanoid:SetAttribute("RagdollNeck", nil)
	end
	character:SetAttribute("Ragdoll", if on then true else nil)
end

return Ragdoll
