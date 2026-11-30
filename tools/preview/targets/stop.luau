-- lune run tools/preview/preview.luau stop out.json <stopId> [tier]
-- Builds one stop at the origin, with a strip of road in front of it.
local process = require("@lune/process")

return function(stage, moduleAt, _target)
	local id = process.args[3] or "generic"
	local tier = tonumber(process.args[4] or "2") or 2
	local Seed = moduleAt({ "ReplicatedStorage", "Shared", "Util", "Seed" })
	local builder = moduleAt({ "ServerScriptService", "Server", "Builders", "Stops", id })
	local ctx = { rng = Seed.new(7):child(id), tier = tier, stopIndex = 3, id = id, loopCheck = nil }
	builder(stage, CFrame.new(0, 0, 0), ctx, string.upper(id))
	local ok, Road = pcall(moduleAt, { "ServerScriptService", "Server", "Builders", "RoadBuilder" })
	if ok and Road and Road.surface then
		local points = {}
		for i = -20, 20 do
			table.insert(points, CFrame.new(-14, 0, i * 6))
		end
		local ok2, err = pcall(Road.surface, stage, points); if not ok2 then print("road:", err) end
	end
end
