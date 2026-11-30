--!strict
-- The Driver's throw-off, as one shared timeline. The server, the rider being thrown and
-- everyone watching build the same plan from the same numbers, so the Driver is in the
-- same place on every screen and the server knows when the throw lands.
--
-- Positions are in the bus's local frame: floor top at y = 0, the front at -Z and the
-- doors on +X (see BusBuilder).

local DriverThrow = {}

DriverThrow.Seat = Vector3.new(-3.4, 0, -25.2)
DriverThrow.FrontDoorZ = -21.5
DriverThrow.MiddleDoorZ = 1.5
DriverThrow.Walk = 9.5 -- studs per second, unhurried
DriverThrow.Drag = 7.5
DriverThrow.RiseTime = 1.3
DriverThrow.GrabTime = 0.9
DriverThrow.WindupTime = 0.6
DriverThrow.LingerTime = 1.1
DriverThrow.SitTime = 1.1
-- Where the rider's root hangs, lifted by the collar at arm's length in front of him.
DriverThrow.Hold = CFrame.new(0, 3.9, -2.3)
-- Thrown: speed out of the door and up.
DriverThrow.ThrowOut = 46
DriverThrow.ThrowUp = 24

export type Segment = {
	t0: number,
	t1: number,
	from: Vector3,
	to: Vector3,
	yaw: number, -- the way the Driver faces (radians, 0 = facing -Z)
	pose: string, -- "rise" | "walk" | "grab" | "drag" | "windup" | "linger" | "sit"
}

export type Plan = {
	segments: { Segment },
	victimZ: number,
	doorZ: number,
	grabAt: number,
	throwAt: number,
	doneAt: number,
}

local function yawOf(dir: Vector3): number
	return math.atan2(-dir.X, -dir.Z)
end

-- Build the timeline for a rider standing at bus-local z.
function DriverThrow.plan(rawZ: number): Plan
	local victimZ = math.clamp(rawZ, -17.5, 24)
	local doorZ = if math.abs(victimZ - DriverThrow.FrontDoorZ) <= math.abs(victimZ - DriverThrow.MiddleDoorZ)
		then DriverThrow.FrontDoorZ
		else DriverThrow.MiddleDoorZ
	local segments: { Segment } = {}
	local t = 0
	local here = DriverThrow.Seat
	local facing = 0
	local function hold(seconds: number, pose: string, yaw: number?)
		facing = yaw or facing
		table.insert(segments, { t0 = t, t1 = t + seconds, from = here, to = here, yaw = facing, pose = pose })
		t += seconds
	end
	local function go(to: Vector3, speed: number, pose: string, backwards: boolean?)
		local d = to - here
		if d.Magnitude < 0.05 then
			return
		end
		local seconds = d.Magnitude / speed
		facing = yawOf(if backwards then -d else d)
		table.insert(segments, { t0 = t, t1 = t + seconds, from = here, to = to, yaw = facing, pose = pose })
		t += seconds
		here = to
	end
	local exitCab = Vector3.new(-1.5, 0, -23.4)
	local aisleFront = Vector3.new(0, 0, -21.6)
	local grabSpot = Vector3.new(0, 0, victimZ - 2.4)
	local doorAisle = Vector3.new(0, 0, doorZ)
	local doorSpot = Vector3.new(1.3, 0, doorZ)

	hold(DriverThrow.RiseTime, "rise", 0)
	go(exitCab, DriverThrow.Walk, "walk")
	go(aisleFront, DriverThrow.Walk, "walk")
	go(grabSpot, DriverThrow.Walk, "walk")
	hold(DriverThrow.GrabTime, "grab", math.pi) -- turn to face the rider, toward the rear
	local grabEnd = t
	-- Carry the rider to the door, held out in front.
	go(doorAisle, DriverThrow.Drag, "drag")
	go(doorSpot, DriverThrow.Drag, "drag")
	hold(DriverThrow.WindupTime, "windup", yawOf(Vector3.new(1, 0, 0)))
	local throwAt = t
	hold(DriverThrow.LingerTime, "linger")
	go(doorAisle, DriverThrow.Walk, "walk")
	go(aisleFront, DriverThrow.Walk, "walk")
	go(exitCab, DriverThrow.Walk, "walk")
	go(DriverThrow.Seat, DriverThrow.Walk, "walk")
	hold(DriverThrow.SitTime, "sit", 0)
	return {
		segments = segments,
		victimZ = victimZ,
		doorZ = doorZ,
		grabAt = grabEnd - DriverThrow.GrabTime,
		throwAt = throwAt,
		doneAt = t,
	}
end

-- Where the Driver stands at time t: position, facing, pose, the pose's own progress
-- (0 to 1) and time since the walk began (for the stride).
function DriverThrow.sample(plan: Plan, t: number): (Vector3, number, string, number)
	local segments = plan.segments
	local seg = segments[#segments]
	local index = #segments
	for i, s in segments do
		if t < s.t1 then
			seg = s
			index = i
			break
		end
	end
	local span = math.max(1e-3, seg.t1 - seg.t0)
	local a = math.clamp((t - seg.t0) / span, 0, 1)
	local pos = seg.from:Lerp(seg.to, a)
	-- Turn smoothly into each new heading.
	local yaw = seg.yaw
	local prev = segments[index - 1]
	if prev then
		local turnTime = math.min(0.35, span)
		local k = math.clamp((t - seg.t0) / turnTime, 0, 1)
		k = k * k * (3 - 2 * k)
		local delta = (seg.yaw - prev.yaw + math.pi) % (2 * math.pi) - math.pi
		yaw = prev.yaw + delta * k
	end
	return pos, yaw, seg.pose, a
end

return DriverThrow
