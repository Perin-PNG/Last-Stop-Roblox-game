-- lune run tools/preview/preview.luau rigs out.json : a standing, a seated and a true-shape rig.
return function(stage, moduleAt, _target)
	local Rig = moduleAt({ "ServerScriptService", "Server", "Builders", "PassengerRig" })
	local look = { skin = Color3.fromRGB(196, 168, 140), shirt = Color3.fromRGB(70, 90, 60), pants = Color3.fromRGB(40, 40, 46) }
	Rig.standing(stage, "Standing", CFrame.new(0, 0, 0), look)
	local seat = Instance.new("Part")
	seat.Size = Vector3.new(1.6, 0.6, 1.8)
	seat.CFrame = CFrame.new(5, 1.4, 0)
	seat.Parent = stage
	Rig.seated(stage, "Seated", seat, { skin = look.skin, shirt = Color3.fromRGB(140, 60, 50), pants = look.pants, hat = Color3.fromRGB(30, 30, 60) })
	Rig.trueShape(stage, "True", CFrame.new(-6, 0, 0))
end
