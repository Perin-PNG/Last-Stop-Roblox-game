-- lune run tools/preview/preview.luau road out.json [theme] [kind]
-- Builds a stretch of road with scenery: kind is straight (default), curve, tunnel or bridge.
local process = require("@lune/process")

return function(stage, moduleAt, _target)
	local theme = process.args[3] or "woods"
	local kind = process.args[4] or "straight"
	local Seed = moduleAt({ "ReplicatedStorage", "Shared", "Util", "Seed" })
	local Road = moduleAt({ "ServerScriptService", "Server", "Builders", "RoadBuilder" })
	local points = {}
	local cf = CFrame.new(0, 0, 120)
	for i = 0, 50 do
		table.insert(points, cf)
		if kind == "curve" then
			cf = cf * CFrame.Angles(0, math.rad(0.45), 0)
		end
		cf = cf * CFrame.new(0, 0, -6)
	end
	local rng = Seed.new(11)
	if kind == "tunnel" then
		Road.surface(stage, points, { groundLeft = false, groundRight = false, sidewalk = false, shoulder = false })
		Road.tunnel(stage, points)
	elseif kind == "bridge" then
		Road.surface(stage, points, { groundLeft = false, groundRight = false, sidewalk = false, shoulder = false, thick = 3, railings = true })
		Road.bridge(stage, points)
	else
		Road.surface(stage, points, {})
		Road.scenery(stage, points, rng, theme)
		Road.streetlights(stage, points, 140, 0)
	end
end
