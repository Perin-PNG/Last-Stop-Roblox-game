--!nocheck
-- Offline preview of the game's code-built models, without Studio.
--
--   lune run tools/preview/preview.luau <target> [out.json]
--
-- Loads the repo's modules in a small fake Roblox (Lune's roblox library plus the few
-- methods the builders use), runs one builder and writes every part as JSON. Then
-- tools/preview/render.py draws that JSON to a PNG. Targets: bus, lobby, stop:<id>,
-- road, passenger, entity:<id>. Only for looking at geometry; nothing here runs in game.

local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local process = require("@lune/process")
local task = require("@lune/task")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3

local ROOT = process.cwd

-- Signals and events the builders connect to: do nothing here.
local function fakeSignal()
	return {
		Connect = function()
			return { Disconnect = function() end, Connected = true }
		end,
		Once = function()
			return { Disconnect = function() end }
		end,
		Wait = function() end,
	}
end
for _, name in
	{
		"Triggered",
		"Touched",
		"TouchEnded",
		"Changed",
		"ChildAdded",
		"ChildRemoved",
		"DescendantAdded",
		"Destroying",
		"AncestryChanged",
		"PromptShown",
		"PromptHidden",
		"Event",
		"MouseButton1Click",
		"Activated",
		"Completed",
	}
do
	pcall(roblox.implementProperty, "Instance", name, function()
		return fakeSignal()
	end)
end

for _, class in { "BasePart", "Part", "WedgePart", "CornerWedgePart", "Seat", "VehicleSeat", "TrussPart", "SpawnLocation" } do
	pcall(roblox.implementProperty, class, "Position", function(self)
		return self.CFrame.Position
	end, function(self, v)
		self.CFrame = CFrame.new(v) * self.CFrame.Rotation
	end)
end

roblox.implementMethod("Instance", "WaitForChild", function(self, name)
	local child = self:FindFirstChild(name)
	if not child then
		error("WaitForChild: no " .. tostring(name) .. " in " .. self:GetFullName())
	end
	return child
end)
roblox.implementMethod("Instance", "GetPropertyChangedSignal", function()
	return fakeSignal()
end)
roblox.implementMethod("Instance", "GetAttributeChangedSignal", function()
	return fakeSignal()
end)

local function partsOf(inst)
	local out = {}
	if inst:IsA("BasePart") then
		table.insert(out, inst)
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

roblox.implementMethod("Instance", "GetPivot", function(self)
	if self:IsA("BasePart") then
		return self.CFrame
	end
	if self.PrimaryPart then
		return self.PrimaryPart.CFrame
	end
	local ok, pivot = pcall(function()
		return self.WorldPivot
	end)
	if ok and pivot and pivot ~= CFrame.identity then
		return pivot
	end
	local parts = partsOf(self)
	if #parts > 0 then
		return CFrame.new(parts[1].Position)
	end
	return CFrame.identity
end)
roblox.implementMethod("Instance", "PivotTo", function(self, cf)
	local from = self:GetPivot()
	local delta = cf * from:Inverse()
	for _, p in partsOf(self) do
		p.CFrame = delta * p.CFrame
	end
	pcall(function()
		self.WorldPivot = cf
	end)
end)
roblox.implementMethod("Instance", "SetPrimaryPartCFrame", function(self, cf)
	self:PivotTo(cf)
end)
roblox.implementMethod("Instance", "GetBoundingBox", function(self)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, p in partsOf(self) do
		local h = p.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local w = p.CFrame * Vector3.new(h.X * sx, h.Y * sy, h.Z * sz)
					lo = lo:Min(w)
					hi = hi:Max(w)
				end
			end
		end
	end
	return CFrame.new((lo + hi) / 2), hi - lo
end)
roblox.implementMethod("Instance", "GetExtentsSize", function(self)
	local _, size = self:GetBoundingBox()
	return size
end)
roblox.implementMethod("Instance", "ScaleTo", function() end)
roblox.implementMethod("Instance", "SetNetworkOwner", function() end)
roblox.implementMethod("Instance", "BreakJoints", function() end)
roblox.implementMethod("Instance", "Play", function() end)
roblox.implementMethod("Instance", "Stop", function() end)
roblox.implementMethod("Instance", "Emit", function() end)
roblox.implementMethod("Instance", "Fire", function() end)
roblox.implementMethod("Instance", "Sit", function() end)
roblox.implementMethod("Instance", "MoveTo", function() end)
roblox.implementMethod("Instance", "LoadAnimation", function()
	return { Play = function() end, Stop = function() end, AdjustSpeed = function() end }
end)

-- A fake place: ReplicatedStorage.Shared and ServerScriptService.Server mirror src/.
local game = Instance.new("DataModel")
local workspace = game:GetService("Workspace")

local sourceOf = {} -- ModuleScript -> path

local function mount(dir, parent, name)
	local initPath = dir .. "/init.luau"
	local node
	if fs.isFile(initPath) then
		node = Instance.new("ModuleScript")
		sourceOf[node] = initPath
	else
		node = Instance.new("Folder")
	end
	node.Name = name
	node.Parent = parent
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			mount(path, node, entry)
		elseif entry ~= "init.luau" and entry:match("%.luau$") then
			local base = entry:gsub("%.luau$", "")
			if not base:match("%.server$") and not base:match("%.client$") then
				local m = Instance.new("ModuleScript")
				m.Name = base
				m.Parent = node
				sourceOf[m] = path
			end
		end
	end
	return node
end

mount(ROOT .. "/src/shared", game:GetService("ReplicatedStorage"), "Shared")
mount(ROOT .. "/src/server", game:GetService("ServerScriptService"), "Server")
local packages = Instance.new("Folder")
packages.Name = "Packages"
packages.Parent = game:GetService("ReplicatedStorage")

-- Services the builders touch that Lune doesn't know as services.
local fakeServices = {
	RunService = {
		IsStudio = function()
			return true
		end,
		IsServer = function()
			return true
		end,
		IsClient = function()
			return false
		end,
		Heartbeat = fakeSignal(),
		PreSimulation = fakeSignal(),
		RenderStepped = fakeSignal(),
		Stepped = fakeSignal(),
	},
	TweenService = {
		Create = function()
			return { Play = function() end, Completed = fakeSignal(), Cancel = function() end }
		end,
	},
	CollectionService = {
		AddTag = function(_, inst, tag)
			inst:AddTag(tag)
		end,
		GetTagged = function()
			return {}
		end,
		GetInstanceAddedSignal = fakeSignal,
	},
	PhysicsService = {
		RegisterCollisionGroup = function() end,
		IsCollisionGroupRegistered = function()
			return true
		end,
		CollisionGroupSetCollidable = function() end,
	},
	Debris = { AddItem = function() end },
}

local gameProxy = setmetatable({}, {
	__index = function(_, key)
		if key == "GetService" then
			return function(_, name)
				if fakeServices[name] then
					return fakeServices[name]
				end
				return game:GetService(name)
			end
		end
		if key == "Workspace" then
			return workspace
		end
		local v = game[key]
		if type(v) == "function" then
			return function(_, ...)
				return v(game, ...)
			end
		end
		return v
	end,
})

local cache = {}
local requireModule

local function makeEnv(scriptInst)
	local env = {
		script = scriptInst,
		game = gameProxy,
		workspace = workspace,
		Instance = Instance,
		Vector3 = Vector3,
		Vector2 = roblox.Vector2,
		CFrame = CFrame,
		Color3 = roblox.Color3,
		ColorSequence = roblox.ColorSequence,
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		NumberRange = roblox.NumberRange,
		UDim = roblox.UDim,
		UDim2 = roblox.UDim2,
		Rect = roblox.Rect,
		BrickColor = roblox.BrickColor,
		PhysicalProperties = roblox.PhysicalProperties,
		Font = roblox.Font,
		Ray = roblox.Ray,
		Region3 = roblox.Region3,
		Enum = roblox.Enum,
		TweenInfo = {
			new = function(...)
				return { ... }
			end,
		},
		Random = {
			new = function(seed)
				local state = seed or 1
				local function nextNumber()
					state = (state * 1103515245 + 12345) % 2147483648
					return state / 2147483648
				end
				return {
					NextNumber = function(_, a, b)
						a = a or 0
						b = b or 1
						return a + (b - a) * nextNumber()
					end,
					NextInteger = function(_, a, b)
						return math.floor(a + (b - a + 1) * nextNumber())
					end,
				}
			end,
		},
		task = task,
		-- Lune can't read BasePart.Position (no default), so sources are rewritten to call these.
		__pos = function(x)
			if typeof(x) == "Instance" and x:IsA("BasePart") then
				return x.CFrame.Position
			end
			return x.Position
		end,
		__setpos = function(x, v)
			if typeof(x) == "Instance" and x:IsA("BasePart") then
				x.CFrame = CFrame.new(v) * x.CFrame.Rotation
			else
				x.Position = v
			end
		end,
		require = function(target)
			if type(target) == "string" then
				return require(target)
			end
			return requireModule(target)
		end,
		warn = function(...)
			print("[warn]", ...)
		end,
		tick = os.clock,
		DateTime = {
			now = function()
				return { UnixTimestamp = os.time(), UnixTimestampMillis = os.time() * 1000 }
			end,
		},
	}
	return setmetatable(env, { __index = _G })
end

function requireModule(inst)
	if cache[inst] ~= nil then
		return cache[inst]
	end
	local path = sourceOf[inst]
	assert(path, "not a module: " .. inst:GetFullName())
	local source = fs.readFile(path)
	source = source:gsub("([%w_][%w_%.]*)%.Position%s*=%s*([^=\n][^\n]*)", "__setpos(%1, %2)")
	source = source:gsub("([%w_][%w_%.]*)%.Position([^%w_])", function(obj, after)
		return "__pos(" .. obj .. ")" .. after
	end)
	local chunk = luau.load(source, { debugName = path, environment = makeEnv(inst) })
	local result = chunk()
	cache[inst] = result
	return result
end

local function moduleAt(pathParts)
	local node = game:GetService(pathParts[1])
	for i = 2, #pathParts do
		node = node:FindFirstChild(pathParts[i])
		assert(node, "missing " .. table.concat(pathParts, "."))
	end
	return requireModule(node)
end

-- Run a target --------------------------------------------------------------------------

local target = process.args[1] or "bus"
local outPath = process.args[2] or "preview.json"

local stage = Instance.new("Folder")
stage.Name = "Preview"
stage.Parent = workspace

if target == "bus" then
	local BusBuilder = moduleAt({ "ServerScriptService", "Server", "Builders", "BusBuilder" })
	BusBuilder.build(stage, CFrame.new(0, 0, 0))
elseif target == "passenger" then
	local Rig = moduleAt({ "ServerScriptService", "Server", "Builders", "PassengerRig" })
	local fn = Rig.standing or Rig.build
	assert(fn, "PassengerRig has no standing/build")
	fn(stage, "Preview", CFrame.new(0, 0, 0), {})
else
	local custom = ROOT .. "/tools/preview/targets/" .. target:gsub(":", "_") .. ".luau"
	assert(fs.isFile(custom), "unknown target " .. target)
	local chunk = luau.load(fs.readFile(custom), { debugName = custom, environment = makeEnv(nil) })
	chunk()(stage, moduleAt, target)
end

-- Dump ----------------------------------------------------------------------------------

local function enumName(e)
	local s = tostring(e)
	return s:match("%.([%w_]+)$") or s
end

local parts = {}
local lights = {}
for _, d in stage:GetDescendants() do
	if d:IsA("BasePart") then
		local shape = "Block"
		if d.ClassName == "WedgePart" then
			shape = "Wedge"
		elseif d.ClassName == "CornerWedgePart" then
			shape = "CornerWedge"
		elseif d:IsA("Part") then
			shape = enumName(d.Shape)
		end
		local mesh = d:FindFirstChildWhichIsA("SpecialMesh")
		if mesh then
			local mt = enumName(mesh.MeshType)
			if mt == "Sphere" then
				shape = "Ball"
			elseif mt == "Cylinder" then
				shape = "Cylinder"
			elseif mt == "Wedge" then
				shape = "Wedge"
			end
		end
		local c = d.Color
		local hasGui = false
		for _, g in d:GetChildren() do
			if g:IsA("SurfaceGui") or g:IsA("Decal") or g:IsA("Texture") then
				hasGui = true
			end
		end
		table.insert(parts, {
			name = d.Name,
			path = d:GetFullName(),
			shape = shape,
			size = { d.Size.X, d.Size.Y, d.Size.Z },
			cf = { d.CFrame:GetComponents() },
			color = { c.R, c.G, c.B },
			transparency = d.Transparency,
			material = enumName(d.Material),
			gui = hasGui,
		})
	elseif d:IsA("Light") and d.Parent and d.Parent:IsA("BasePart") then
		local c = d.Color
		table.insert(lights, {
			kind = d.ClassName,
			pos = { d.Parent.CFrame.Position.X, d.Parent.CFrame.Position.Y, d.Parent.CFrame.Position.Z },
			color = { c.R, c.G, c.B },
			range = d.Range,
			brightness = d.Brightness,
		})
	end
end
fs.writeFile(outPath, serde.encode("json", { parts = parts, lights = lights }))
print(`preview: {#parts} parts, {#lights} lights -> {outPath}`)
