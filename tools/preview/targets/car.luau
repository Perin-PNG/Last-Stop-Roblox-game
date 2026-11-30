-- lune run tools/preview/preview.luau car out.json : a parked car and a standing figure.
return function(stage, moduleAt, _target)
	local StopKit = moduleAt({ "ServerScriptService", "Server", "Builders", "StopKit" })
	local refs = StopKit.new("preview", stage, CFrame.new())
	StopKit.car(refs, "Car", CFrame.new(0, 0, 0), Color3.fromRGB(120, 30, 34))
	StopKit.figure(refs, "Figure", CFrame.new(8, 0, 0), Color3.fromRGB(60, 90, 140), nil, { apron = Color3.fromRGB(230, 230, 220) })
end
