-- lune run tools/preview/preview.luau items out.json : every item, dressed, on a table, scaled up 4x.
return function(stage, moduleAt, _target)
	local ItemArt = moduleAt({ "ReplicatedStorage", "Shared", "ItemArt" })
	local Items = moduleAt({ "ReplicatedStorage", "Shared", "Config" }).Items.Items
	local ids = {}
	for id in Items do
		if id ~= "water_can" then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	for i, id in ids do
		local def = Items[id]
		local col = (i - 1) % 6
		local row = math.floor((i - 1) / 6)
		local root = Instance.new("Part")
		root.Size = def.size
		root.CFrame = CFrame.new(col * 2.2, def.size.Y / 2, row * 2.2)
		root.Color = def.color
		root.Parent = stage
		ItemArt.dress(root, id)
	end
end
