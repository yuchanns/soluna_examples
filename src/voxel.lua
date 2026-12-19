-- A complete first floor. Orbit around the player while the world stays put.
local soluna = require("soluna")
local ltask = require("ltask")
local file = require("soluna.file")
local datalist = require("soluna.datalist")
local lit = require("ext.material.voxel")
local font = require("soluna.font")
local mattext = require("soluna.material.text")
local quad = require("soluna.material.quad")

local args = ...
local batch = args.batch
local PATH <const> = "asset/voxel/"
local scene = datalist.parse(file.load(PATH .. "scene.dl"))
local W <const>, H <const> = 800, 450
local RISE <const> = 43.47767245
local PUT <const>, SURFACE <const>, ADD <const>, STACK <const>, LAYERS <const> = 0, 1, 2, 3, 4
local DROP <const>, CACHE <const>, LAMP <const>, LIT <const> = 6, 7, 8, 9
local BRIGHT <const>, BLUR_H <const>, BLUR_V <const>, GRADE <const> = 10, 11, 12, 13
local floor <const> = math.floor
local function round(x) return floor(x + 0.5) end

-- The eight columns in a model sheet are consecutive levels, not camera views.
local function load()
	local bundle = { { name = "tiles", filename = PATH .. "tiles.png" } }
	-- Each row holds eight albedo frames followed by the matching normals.
	bundle[#bundle + 1] = { name = "actor", filename = PATH .. "actor.png" }
	for _, m in ipairs(scene.models) do
		bundle[#bundle + 1] = { name = m.name, filename = PATH .. m.name .. ".png", x = m.x, y = m.y }
	end
	bundle[#bundle + 1] = { name = "sun", filename = PATH .. "sun.png" }
	local sprites = soluna.load_sprites(bundle)
	-- Pack the column, row offset and half-height into one exact float.
	for _, f in ipairs(scene.frames) do
		f.rect = (f[1] // f[3]) | (f[2] << 4) | ((f[4] // 2) << 15)
	end
	for _, m in ipairs(scene.models) do
		m.id = sprites[m.name]
	end
	return sprites.actor, sprites.sun, sprites.tiles
end

local actor, sunMask, tiles = load()
local HW <const>, HH <const> = W // 2, H // 2
local function target(w, h)
	local pass, sprite = soluna.target { width = w, height = h }
	return { pass = pass, sprite = sprite }
end

local dummy = target(4, 4)
local scenePass, s0, s1, s2, s3 = soluna.target { width = W, height = H, colors = 4, depth = 0 }
local surface, alb, nrm, emi = { sprite = s0 }, { sprite = s1 }, { sprite = s2 }, { sprite = s3 }
local drop = target(W, H)
local lamp = target(W, H)
-- Static sheets can survive many frames at one yaw. Only vegetation
-- needs to be redrawn as the wind moves. Slots are local to each atlas.
for _, b in ipairs(scene.buildings) do
	if b[5] & 18 ~= 0 then scene.models[b[4]].wind = true end
end
local function atlas(animated)
	local list = {}
	for _, m in ipairs(scene.models) do
		if (m.wind == true) == animated then
			m.cell = #list
			list[#list + 1] = m
		end
	end
	local a = target(2048, 288 * math.ceil(#list / 8))
	a.models = list
	return a
end
local cache, foliage = atlas(false), atlas(true)
local lit_buf = target(W, H)
local bloom_a = target(HW, HH)
local bloom_b = target(HW, HH)
local final = target(W, H)

local function texs(list)
	local t = {}
	for i = 1, 7 do
		t[i] = lit.tex((list[i] or dummy).sprite)
	end
	return table.concat(t)
end

local TEX_NONE <const> = texs({})
local TEX_SCENE <const> = texs({ dummy, dummy, cache, foliage })
local TEX_DROP <const> = texs({ surface })
local TEX_LAMP <const> = texs({ surface, dummy, dummy, nrm, emi })
local TEX_LIT <const> = texs({ surface, dummy, alb, nrm, drop, emi, lamp })
local TEX_BRIGHT <const> = texs({ lit_buf, emi, alb })
local TEX_BLUR_H <const> = texs({ bloom_a })
local TEX_BLUR_V <const> = texs({ bloom_b })
local TEX_GRADE <const> = texs({ lit_buf, bloom_a })

local function param(slot, k, a, b, c, d)
	return lit.param(slot, k * 2, a, b, dummy.sprite) .. lit.param(slot, k * 2 + 1, c, d, dummy.sprite)
end

local presets = { scene.tod[4], scene.tod[5], scene.tod[6], scene.tod[2] }
local angle, preset, now = 0, 1, 0

-- Advance through the adjacent skies, so day to night passes through
-- sunset and the return trip passes through dawn. Reversing mid-fade
-- continues from the displayed sky. The shadow mask uses the same phase.
local phase, shadowPhase = 0, 0
local sky = {}
local colors = { "sun", "lit", "shade", "sh_tint", "gain", "lift" }
local scalars = { "emi", "bg_lum", "sh_str", "lamp_g", "win_g", "bloom", "expo", "sat", "vig" }
for _, k in ipairs(colors) do sky[k] = {} end

local function daylight(dt)
	local delta = (preset - 1 - phase) % 4
	if delta > 2 then delta = delta - 4 end
	local step = dt / 3.6
	if math.abs(delta) <= step then
		phase = preset - 1
		shadowPhase = phase
		return presets[preset]
	end
	phase = (phase + (delta > 0 and step or -step)) % 4
	local i = floor(phase)
	local a, b = presets[i + 1], presets[(i + 1) % 4 + 1]
	local t = phase - i
	t = t * t * (3 - 2 * t)
	shadowPhase = i + t
	for _, k in ipairs(scalars) do
		sky[k] = a[k] + (b[k] - a[k]) * t
	end
	for _, k in ipairs(colors) do
		local u, v, out = a[k], b[k], sky[k]
		for n = 1, 3 do
			out[n] = u[n] + (v[n] - u[n]) * t
		end
	end
	return sky
end

-- Both arrangements follow the same 16 bars. Keep playing through a
-- change of light, including reversals and the wrap from dawn to day.
soluna.load_sounds(PATH .. "sounds.dl")
local dayMusic = assert(soluna.play_sound "day")
local nightMusic = assert(soluna.play_sound("night", { volume = 0 }))
dayMusic:seek(0)
nightMusic:seek(0)
local mix = 0
local function music()
	local darkness = 1 - math.abs(phase - 2) * 0.5
	if darkness == mix then return end
	mix = darkness
	dayMusic:set_volume(math.cos(mix * math.pi * 0.5))
	nightMusic:set_volume(math.sin(mix * math.pi * 0.5))
end

local spinning, study, mapOpen = false, false, false
local byName = {}
for i, m in ipairs(scene.models) do
	byName[m.name] = m
	m.slot = i - 1
	m.placements = {}
	m.count = 0
end
local sample = byName.facade_timber_ew
local slices, spread = sample.layers, true

-- Movement uses a fixed world grid. Convert physical keys into the nearest
-- walk direction in the current view. The actual camera angle stays continuous.
local stair
local player, camera, keys = {}, {}, {}
local route, queue, prev = {}, {}, {}
local count, speed, gait, heading, foot = 0, 0, 0, 1, 0
local function clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end
local entry = true
local function cycleModel(delta)
	sample = scene.models[(sample.slot + delta) % #scene.models + 1]
	slices = sample.layers
end

local function reset()
	keys = {}
	angle, preset, spinning, study, mapOpen = 0, 1, false, false, false
	sample = byName.facade_timber_ew
	slices, spread = sample.layers, true
	count, speed, gait, heading, foot = 0, 0, 0, 1, 0
	local x, y = scene.start[1], scene.start[2]
	player.x, player.y, player.tx, player.ty = x, y, x, y
	player.goalX, player.onSteps = x, false
	camera.x, camera.y = x + 1.68, y + 1.68
	entry = true
	camera.vx, camera.vy = 0, 0
end
reset()

local function walkable(x, y)
	if x < 0 or x >= 80 or y < 0 or y >= 21 then return false end
	local code = scene.grid[y + 1]:byte(x + 1)
	return code ~= 32 and code ~= 35 and code ~= 70 and code ~= 62
end

-- The down stair is a dead end on this floor. Its top tread faces west.
-- Treat the other edges as solid, including when cutting a diagonal corner.
local function downStair(x, y)
	return x == stair[1] and y == stair[2]
end

local function canStep(x, y, dx, dy)
	if downStair(x, y) then return dx == -1 and dy == 0 end
	if downStair(x + dx, y + dy) then return dx == 1 and dy == 0 end
	return walkable(x + dx, y + dy) and (dx == 0 or dy == 0 or (walkable(x, y + dy) and walkable(x + dx, y)))
end

-- The generated level contains no gameplay state. A tap requests the closest
-- reachable tile, via a shortest path that cannot cross a solid corner.
local dirs = { 1, 0, 0, 1, -1, 0, 0, -1, 1, 1, -1, 1, -1, -1, 1, -1 }
local function goTo(tx, ty)
	local origin = player.ty * 80 + player.tx
	for i = 1, #queue do
		prev[queue[i]] = nil
	end
	queue[1], prev[origin] = origin, origin
	local first, last, best, cost = 1, 1, origin, math.huge
	while first <= last do
		local id = queue[first]
		first = first + 1
		local x, y = id % 80, id // 80
		local d = (x - tx) ^ 2 + (y - ty) ^ 2
		if d < cost then
			best, cost = id, d
		end
		if d == 0 then break end
		for i = 1, 16, 2 do
			local dx, dy = dirs[i], dirs[i + 1]
			local nextId = id + dx + dy * 80
			if not prev[nextId] and canStep(x, y, dx, dy) then
				last = last + 1
				queue[last], prev[nextId] = nextId, id
			end
		end
	end
	count = 0
	while best ~= origin do
		count = count + 1
		route[count] = best
		best = prev[best]
	end
end

local function held(k1, k2) return (keys[k1] or keys[k2]) and 1 or 0 end

local function nextStep()
	local x, y = player.tx, player.ty
	local du, dv = held(68, 262) - held(65, 263), held(83, 264) - held(87, 265)
	local dx, dy
	if du ~= 0 or dv ~= 0 then
		count = 0
		local a = math.atan(dv, du) - math.rad(angle) - math.pi * 0.25
		dx, dy = round(math.cos(a)), round(math.sin(a))
		if not canStep(x, y, dx, dy) then
			if dx == 0 or dy == 0 then return false end
			if canStep(x, y, dx, 0) then
				dy = 0
			elseif canStep(x, y, 0, dy) then
				dx = 0
			else
				return false
			end
		end
	elseif count > 0 then
		local id = route[count]
		count = count - 1
		dx, dy = id % 80 - x, id // 80 - y
	else
		return false
	end
	player.tx, player.ty = x + dx, y + dy
	-- Keep route IDs integral. The sixth tread is 18 voxels past the tile centre.
	local descending = downStair(player.tx, player.ty)
	player.onSteps = descending or downStair(x, y)
	player.goalX = player.tx + (descending and 18 / byName.stairs_down.scale or 0)
	heading = round(math.atan(dy, dx) * 4 / math.pi)
	return true
end

-- Clamp the follow point in map space before the spring. Its velocity is
-- feed-forward for steady running. Integrating in small steps keeps the
-- settling motion consistent across frame rates. Rotation is independent.
local function follow(p, v, x, dx, dt)
	local a = 72 * (x - p) + 11 * (clamp(dx, -6, 6) - v)
	v = v + a * dt
	return p + v * dt, v
end

-- Hold the opening shot while the hero walks down from the stairs.
-- Stop following each axis independently near the ends of the level.
local function focus(x, y)
	if entry then
		local dx, dy = x - scene.start[1], y - scene.start[2]
		if dx >= 1.68 or dy >= 1.68 or dx < -0.99 then
			entry = false
		else
			return scene.start[1] + 1.68, scene.start[2] + 1.68
		end
	end
	return clamp(x, 7, 72), clamp(y, math.min(5.68, y + 2.9), math.max(15, y - 2.9))
end

-- A landing on frames 1 and 5 of the eight-frame stride. The floor
-- marks in the level grid come from the same tiles used for drawing.
local function stepSounds(gait)
	local function surface(name)
		local prefix = gait .. "_" .. name
		return { prefix .. "1", prefix .. "2", prefix .. "3" }
	end
	return { w = surface("wood"), e = surface("earth"), ["-"] = surface("gravel"), stone = surface("stone") }
end
local walking, running = stepSounds("walk"), stepSounds("run")
local footfalls = {
	{ pitch = 0.95, volume = 0.93 },
	{ pitch = 1.03, volume = 0.84 },
	{ pitch = 0.99, volume = 1.0 },
	{ pitch = 1.06, volume = 0.87 },
	{ pitch = 0.93, volume = 0.95 },
	{ pitch = 1.01, volume = 0.91 },
}
local function land()
	local x, y = round(player.x) + 1, round(player.y) + 1
	local surface = scene.grid[y]:sub(x, x)
	local takes = speed > 3.6 and running or walking
	local clips = takes[surface] or takes.stone
	local sound = clips[foot % #clips + 1]
	foot = foot % #footfalls + 1
	soluna.play_sound(sound, footfalls[foot])
end

local function advance(dt)
	local p, c = player, camera
	while dt > 0 do
		local step = math.min(dt, 1 / 120)
		dt = dt - step
		local ox, oy = focus(p.x, p.y)
		if p.x ~= p.goalX or p.y ~= p.ty or nextStep() then
			if p.onSteps then
				speed = 1.35
			else
				local desired = (keys[340] or keys[344] or count > 0) and 5.6 or 3.0
				speed = clamp(desired, math.max(2.2, speed - step * 10), math.max(2.2, speed + step * 12))
			end
			local dx, dy = p.goalX - p.x, p.ty - p.y
			local dist = math.sqrt(dx * dx + dy * dy)
			local t = math.min(speed * step / dist, 1)
			p.x, p.y = p.x + dx * t, p.y + dy * t
			if t == 1 then
				p.x, p.y = p.goalX, p.ty
			end
			local stride = gait + dist * t * (p.onSteps and 0.92 or 0.38)
			if floor(gait * 2 - 0.25) ~= floor(stride * 2 - 0.25) then land() end
			gait = stride % 1
		else
			speed = 0
		end
		local x, y = focus(p.x, p.y)
		c.x, c.vx = follow(c.x, c.vx, x, (x - ox) / step, step)
		c.y, c.vy = follow(c.y, c.vy, y, (y - oy) / step, step)
	end
end

local X, Y, px, py, pz
local xClip, yClip
local function project(x, y, z)
	x, y = x - camera.x, y - camera.y
	return 400 + X * x + Y * y, 240 + (X * y - Y * x) * 0.5 - z * RISE
end

-- The level is much wider than the view. Index by map column once and
-- group model placements by sheet to avoid texture changes between instances.
local function columns(list)
	local result = {}
	for _, item in ipairs(list) do
		local k = floor(item[1])
		local col = result[k]
		if not col then
			col = {}
			result[k] = col
		end
		col[#col + 1] = item
	end
	return result
end

local terrain = columns(scene.ground)
local props = columns(scene.buildings)
local visible = {}
local function gather()
	local n = 0
	local center = floor(camera.x)
	for k = center - 22, center + 22 do
		local col = terrain[k]
		if col then
			for _, o in ipairs(col) do
				local x, y = project(o[1], o[2], 0)
				if x > xClip - 40 and x < W - xClip + 40 and y > yClip - 50 and y < H - yClip + 40 then
					n = n + 1
					visible[n] = o
					o.x, o.y = x, y
				end
			end
		end
		col = props[k]
		if col then
			for _, b in ipairs(col) do
				local x, y = project(b[1], b[2], b[3])
				if
					x > xClip - b.radius
					and x < W - xClip + b.radius
					and y > yClip - b.radius
					and y < H - yClip + b.high
				then
					local m = b.model
					if b.open then
						local near = (b[1] - player.x) ^ 2 + (b[2] - player.y) ^ 2 < 1.7
						if near and not b.isOpen then soluna.play_sound "door" end
						b.isOpen = near
						if near then m = b.open end
					end
					m.count = m.count + 1
					m.placements[m.count] = b
					b.x, b.y = x, y
				end
			end
		end
	end
	return n
end

for _, o in ipairs(scene.ground) do
	o.u, o.v = 32768 + round(o[3] * 128), 32768 + round(o[4] * 128)
	o.rect = scene.frames[o[5]].rect
end
for _, b in ipairs(scene.buildings) do
	local m = scene.models[b[4]]
	b.model = m
	if m.name == "closed_door_ew" then
		b.open = byName.open_door_ew
	elseif m.name == "closed_door_ns" then
		b.open = byName.open_door_ns
	end
	b.radius = b[5] & 2 ~= 0 and 105 or 62
	b.high = b.radius * 0.6 + (m.z + m.layers) * RISE / m.scale
	b.flags = 16384 | b[5]
	if b[5] & 18 ~= 0 then b.flags = b.flags | 8192 end
end

-- The same crop applies to every camera angle. Compile these parameter
-- packets once, outside the rendering loop.
do
	local bounds = datalist.parse(file.load(PATH .. "bounds.dl"))
	for _, m in ipairs(scene.models) do
		local b = bounds[m.name]
		local packets = {}
		for i = 1, #b, 4 do
			packets[#packets + 1] = param(PUT, i // 4, b[i], b[i+1] or 0, b[i+2] or 0, b[i+3] or 0)
		end
		m.bounds = table.concat(packets)
	end
end

-- At each arbitrary yaw, rasterize each visible model just once. Use the
-- same packed sheet and the same shader directly for the exploded view.
local function rasterize(sheet, c, s, wind)
	local rotated = angle ~= sheet.yaw
	local dirty = rotated or (wind and now - sheet.time >= 0.1)
	if not dirty then
		for _, m in ipairs(sheet.models) do
			if m.count > 0 and not m.cached then
				dirty = true
				break
			end
		end
		if not dirty then return end
	end
	sheet.yaw, sheet.time = angle, now
	batch:pass(sheet.pass)
	batch:add(TEX_NONE)
	batch:add(param(PUT, 7, c, s, 1, 0))
	batch:add(param(PUT, 6, now, 0, 0, 160))
	for _, m in ipairs(sheet.models) do
		m.cached = m.count > 0 or (not rotated and not wind and m.cached)
		if m.cached then
			local slot = m.cell
			batch:add(m.bounds)
			batch:add(
				lit.push(
					STACK,
					CACHE,
					wind and 8448 or 256,
					m.id,
					128 + 256 * (slot % 8),
					204 + 288 * (slot // 8),
					0,
					m.layers,
					m.scale
				)
			)
		end
	end
end

-- Geometry changes only on a new pose, camera move, level change or wind tick.
-- Keep water, light flicker, sun transitions and UI on the real frame clock.
local last = {}
local function surfaces()
	local a = math.rad(angle)
	local c, s = math.cos(a), math.sin(a)
	X, Y = 35.5 * (c - s), -35.5 * (c + s)
	local dir = (1 - heading - round(angle / 45)) % 8
	local frame = speed == 0 and floor(now * 5.5) % 4 or ((speed > 3.6 and 12 or 4) + floor(gait * 8))
	if not study and last.angle == angle and now - foliage.time < .1
		and last.x == camera.x and last.y == camera.y and last.u == player.x and last.v == player.y
		and last.frame == frame and last.dir == dir and last.clipX == xClip and last.clipY == yClip then
		return dir, false
	end
	last.angle = not study and angle or nil
	last.x, last.y, last.u, last.v = camera.x, camera.y, player.x, player.y
	last.dir, last.frame, last.clipX, last.clipY = dir, frame, xClip, yClip
	local n = 0
	if not study then
		n = gather()
		rasterize(cache, c, s, false)
		rasterize(foliage, c, s, true)
	end
	if player.onSteps then
		-- Follow the pitch of the stone treads (4.5 voxels down per nine
		-- across). Use the same height for depth, lighting and foot shadow.
		local scale = byName.stairs_down.scale
		pz = math.min(0, (stair[1] - player.x) * 0.5 - 14 / scale)
	else
		local dx, dy = math.abs(player.x - scene.start[1]), math.abs(player.y - scene.start[2])
		pz = math.max(0, 1 - math.max(dx, dy) * 1.65) * 0.31
	end
	px, py = project(player.x, player.y, pz)
	-- Keep the cutaway at ground level so the foreground can hide the legs.
	local cutY = py + math.min(pz, 0) * RISE
	local row = frame * 64
	local sideX = 2048 | (Y < 0 and 0 or 4096)
	local sideY = 2048 | (X > 0 and 8192 or 12288)
	-- One depth-tested pass writes height/flags, albedo, normals and emission together.
	batch:pass(scenePass)
	batch:add(TEX_SCENE)
	local lift = study and spread and 15 or 0
	local height = sample.layers * RISE / sample.scale
	local gaps = ((sample.layers - 1) // 18) * lift
	local magnify = study
			and math.min(6, (329 - gaps) / (height + math.max(sample.x, sample.y) * 62 / sample.scale))
		or 1
	batch:add(param(SURFACE, 7, c, s, magnify, lift))
	batch:add(param(SURFACE, 6, now, px, cutY, study and slices or 160))
	batch:add(param(SURFACE, 5, math.max(0, pz), dir * 64, row, scene.frames[1][3]))
	for i = 1, n do
		local o = visible[i]
		local f = o[6]
		batch:add(lit.push(SURFACE, 1, f, tiles, o.x, o.y, o.rect, o.u, o.v))
		if f & 512 ~= 0 then
			batch:add(lit.push(SURFACE, 1, f | sideX, tiles, o.x, o.y, o.rect, o.u, o.v))
			batch:add(lit.push(SURFACE, 1, f | sideY, tiles, o.x, o.y, o.rect, o.u, o.v))
		end
	end
	if study then
		batch:add(
			lit.push(
				LAYERS,
				1,
				256,
				sample.id,
				400,
				226 + (height * magnify + gaps) / 2,
				0,
				sample.layers,
				sample.scale
			)
		)
	else
		batch:add(lit.push(SURFACE, 1, 4, actor, round(px) - 32, round(py) - 62, pz, 64, 64))
		-- Group placements by sheet to keep texture changes out of the inner loop.
		for _, m in ipairs(scene.models) do
			for i = 1, m.count do
				local b = m.placements[i]
				batch:add(
					lit.push(
						SURFACE,
						1,
						b.flags,
						m.id,
						b.x,
						b.y,
						m.z + b[3] * m.scale,
						m.cell * 256 + m.layers,
						m.scale
					)
				)
			end
			m.count = 0
		end
	end
	return dir, true
end

local sunX, sunY
local function shadows(t, dir)
	local c, s = math.cos(math.rad(angle)), math.sin(math.rad(angle))
	sunX, sunY = c * t.sun[1] - s * t.sun[2], s * t.sun[1] + c * t.sun[2]
	local x, y = sunX / t.sun[3], sunY / t.sun[3]
	batch:pass(drop.pass)
	batch:add(TEX_DROP)
	local u, v = round(px) + 0.5, round(py) - 1 - ((dir >= 2 and dir <= 6) and 2 or 0)
	batch:add(param(PUT, 4, u, v, pz, study and 0 or 1))
	batch:add(param(PUT, 5, 35.5 * (x - y), 17.75 * (x + y) - RISE, 2.25, 0))
	batch:add(param(PUT, 6, camera.x, camera.y, shadowPhase, 2))
	batch:add(param(PUT, 7, X, Y, px, py))
	batch:add(lit.push(PUT, DROP, 0, sunMask, 0, 0, 0, W, H))
end

local function lights(t)
	batch:pass(lamp.pass)
	batch:add(TEX_LAMP)
	if study then return end
	for _, p in ipairs(scene.pools) do
		local intensity = p.inten * (p.kind == "win" and t.win_g or t.lamp_g)
		local eu, ev = project(p.x, p.y, p.ez)
		local u, v = eu + p.u, ev + p.v
		if intensity > 0.005 and u + p.rx > 0 and v + p.ry > 0 and u - p.rx < W and v - p.ry < H then
			if p.kind == "candle" then
				intensity = intensity * (1 + 0.06 * math.sin(now * 14 + p.tick) + 0.04 * math.sin(now * 27))
			elseif p.kind == "lamp" then
				intensity = intensity * (1 + 0.025 * math.sin(now * 6 + p.tick))
			end
			batch:add(param(ADD, 5, u, v, p.rx, p.ry))
			batch:add(param(ADD, 6, p.col[1], p.col[2], p.col[3], intensity))
			batch:add(param(ADD, 7, p.z, eu, ev, p.ez))
			batch:add(lit.push(ADD, LAMP, 0, dummy.sprite, u - p.rx - 1, v - p.ry - 1, 0, 2 * p.rx + 2, 2 * p.ry + 2))
		end
	end
end

local scale, sx, sy, zoom, left, top
local function resize(w, h)
	scale = math.max(0.01, math.min(w / W, h / H))
	-- Pixel art stays on integer pixels on common desktop displays.
	zoom = math.max(math.ceil(scale), round(scale * 1.25))
	if zoom > 1.62 * scale then zoom = scale * 1.25 end
	left, top = round((w - W * zoom) / 2), round((h - H * zoom) / 2)
	xClip = math.max(0, -left / zoom - 45)
	yClip = math.max(0, -top / zoom - 45)
	sx, sy = round((w - W * scale) / 2), round((h - H * scale) / 2)
end
resize(args.width, args.height)

local function relight(tt)
	-- 5. LIT pass: v7 real height-proportional 2D shadows + 2-step penumbra + material shadow hues + warm pools
	local ao_str = 0.45 + 0.35 * tt.bg_lum
	batch:pass(lit_buf.pass)
	batch:add(TEX_LIT)
	batch:add(
		param(PUT, 0, now, 0, tt.sh_str, ao_str)
			.. param(PUT, 1, sunX, sunY, tt.sun[3], tt.emi)
			.. param(PUT, 2, tt.lit[1], tt.lit[2], tt.lit[3], tt.bg_lum)
			.. param(PUT, 3, tt.shade[1], tt.shade[2], tt.shade[3], 0)
			.. param(PUT, 4, tt.sh_tint[1], tt.sh_tint[2], tt.sh_tint[3], 0)
			.. lit.push(PUT, LIT, 0, dummy.sprite, 0, 0, 0, W, H)
	)

	-- 6. Half-res emissive/water bloom (400x225)
	batch:pass(bloom_a.pass)
	batch:add(TEX_BRIGHT)
	batch:add(lit.push(PUT, BRIGHT, 0, dummy.sprite, 0, 0, 0, HW, HH))

	batch:pass(bloom_b.pass)
	batch:add(TEX_BLUR_H)
	batch:add(lit.push(PUT, BLUR_H, 0, dummy.sprite, 0, 0, 0, HW, HH))

	batch:pass(bloom_a.pass)
	batch:add(TEX_BLUR_V)
	batch:add(lit.push(PUT, BLUR_V, 0, dummy.sprite, 0, 0, 0, HW, HH))

	-- 7. Final sakura-style grade + 4x4 Bayer dither (800x450)
	batch:pass(final.pass)
	batch:add(TEX_GRADE)
	batch:add(
		param(PUT, 0, tt.bloom, tt.expo, tt.sat, tt.vig)
			.. param(PUT, 1, tt.gain[1], tt.gain[2], tt.gain[3], 0)
			.. param(PUT, 2, tt.lift[1], tt.lift[2], tt.lift[3], 0)
			.. param(PUT, 4, 0, 0, 0, 0)
			.. lit.push(PUT, GRADE, 0, dummy.sprite, 0, 0, 0, W, H)
	)

	batch:pass(1)
	if study then
		batch:layer(scale, sx, sy)
	else
		batch:layer(zoom, left, top)
	end
	batch:add(final.sprite)
	batch:layer()
end

local face = soluna.platform == "wasm" and "asset/font/arial.ttf" or "../website/public/fonts/arial.ttf"
font.import(assert(file.load(face)))
local fontid = font.name("Arial") or font.name("")
local text = mattext.block(font.cobj(), fontid, 14, 0xffffedcd, "CV")
local controls = { "Day", "Dusk", "Night", "Dawn", "Orbit", "Tour", "Layers", "Reset", "Map" }
local labels = {}
for i, label in ipairs(controls) do
	labels[i] = text(label, 74, 26)
end
local dim = quad.quad(74, 26, 0xdc18202c)
local selected = quad.quad(74, 26, 0xff805437)
local line = quad.quad(W, 34, 0xdd101828)
local hint = text(
	"Drag to orbit     /     Tap to run     /     WASD or arrows to walk     /     Shift to run     /     Q and E to turn",
	W,
	26
)
local chart, fountain = {}, {}
local panel = quad.quad(748, 269, 0xf3111c28)
local marker = quad.quad(11, 11, 0xffff8243)
local pathDot = quad.quad(4, 4, 0xffe9bc79)
local title = text("FIRST FLOOR     /     Select a destination to run there", 720, 26)
local legend =
	text("Orange    You             Blue    Fountain             Gold    Stairs             M    Close map", 720, 26)
local colors = { ["#"] = 0xff314155, ["-"] = 0xff5b797b, ["F"] = 0xff4dd6fa, ["<"] = 0xfff6da83, [">"] = 0xfff6da83 }
for y, line in ipairs(scene.grid) do
	for x = 1, #line do
		local k = line:sub(x, x)
		if k ~= " " then
			chart[#chart + 1] = { quad.quad(9, 9, colors[k] or 0xff91a69c), 40 + (x - 1) * 9, 129 + (y - 1) * 9 }
		end
		if k == "F" then fountain = { x - 1, y - 1 } end
		if k == ">" then stair = { x - 1, y - 1 } end
	end
end

-- Project the listener-to-fountain vector onto the camera's right axis.
-- The sound follows the player, even when the camera stops at a map edge.
local water = assert(soluna.play_sound "fountain")
local volume, pan = 0, 0
local function fountainSound()
	local dx, dy = fountain[1] - player.x, fountain[2] - player.y
	local d2 = dx * dx + dy * dy
	if d2 >= 49 and volume == 0 then return end
	local amount = clamp((7 - math.sqrt(d2)) / 6, 0, 1)
	local v = 0.82 * amount * amount * (3 - 2 * amount)
	if volume ~= v then
		volume = v
		water:set_volume(v)
	end
	if v > 0 then
		local p = clamp((dx * X + dy * Y) / 190, -0.72, 0.72)
		if p ~= pan then
			pan = p
			water:set_pan(p)
		end
	end
end

local function hud()
	batch:layer(scale, sx, sy)
	batch:add(line, 0, 0)
	for i, label in ipairs(labels) do
		local x = 6 + (i - 1) * 77
		local on = i == preset
			or (i == 5 and spinning)
			or (i == 6 and count > 0)
			or (i == 7 and study)
			or (i == 9 and mapOpen)
		batch:add(on and selected or dim, x, 4)
		batch:add(i == 6 and count > 0 and text("Stop", 74, 26) or label, x, 4)
	end
	batch:add(text(string.format("%05.1f deg", angle % 360), 94, 26), 700, 4)
	batch:add(line, 0, H - 34)
	if study then
		batch:add(text("<   Prev", 90, 30), 6, 40)
		batch:add(text("Next   >", 90, 30), 704, 40)
		batch:add(text(sample.name:gsub("_", " "), 272, 24), 264, 38)
		local w = round(520 * slices / sample.layers)
		batch:add(text(spread and "Join" or "Split", 100, 26), 0, H - 30)
		batch:add(quad.quad(520, 4, 0xff42495c), 110, H - 19)
		batch:add(quad.quad(w, 4, 0xffefa85c), 110, H - 19)
		batch:add(quad.quad(8, 18, 0xffffedcd), 106 + w, H - 26)
		batch:add(text(string.format("%d / %d slices", slices, sample.layers), 156, 26), 640, H - 30)
	else
		batch:add(hint, 0, H - 30)
	end
	if mapOpen then
		batch:add(panel, 26, 89)
		batch:add(title, 40, 96)
		for _, cell in ipairs(chart) do
			batch:add(cell[1], cell[2], cell[3])
		end
		for i = 1, count do
			local id = route[i]
			batch:add(pathDot, 42 + id % 80 * 9, 131 + id // 80 * 9)
		end
		batch:add(marker, 39 + round(player.x * 9), 128 + round(player.y * 9))
		batch:add(legend, 40, 324)
	end
	batch:layer()
end

local function select_control(i)
	if i <= 4 then
		preset = i
	elseif i == 5 then
		spinning, mapOpen = not spinning, false
	elseif i == 6 then
		mapOpen, study = false, false
		if count > 0 then
			count = 0
		elseif (player.tx - fountain[1]) ^ 2 + (player.ty - fountain[2]) ^ 2 <= 1 then
			goTo(stair[1], stair[2])
		else
			goTo(fountain[1], fountain[2])
		end
	elseif i == 7 then
		study, mapOpen = not study, false
	elseif i == 8 then
		reset()
	elseif i == 9 then
		mapOpen, study = not mapOpen, false
	end
end

local drag, mx, my, x0, y0, yaw = nil, 0, 0
local function slider(x) slices = clamp(round(((x - sx) / scale - 110) * sample.layers / 520), 1, sample.layers) end

local function move(x, y)
	if drag == "tap" and ((x - x0) ^ 2 + (y - y0) ^ 2) > 9 * scale ^ 2 then drag = "orbit" end
	if drag == "orbit" then
		angle = (yaw + (x - x0) * 270 / (W * scale)) % 360
	elseif drag == "slider" then
		slider(x)
	end
	mx, my = x, y
end

local function press(x, y)
	mx, my = x, y
	local u, v = (x - sx) / scale, (y - sy) / scale
	drag = nil
	if u < 0 or v < 0 or u >= W or v >= H then return end
	if v < 34 then
		if u >= 6 and u < 699 then select_control((u - 6) // 77 + 1) end
	elseif mapOpen then
		if u >= 40 and u < 760 and v >= 129 and v < 318 then goTo((u - 40) // 9, (v - 129) // 9) end
		mapOpen = false
	elseif study and v < 84 and (u < 115 or u > 685) then
		cycleModel(u < 115 and -1 or 1)
	elseif study and v >= H - 40 then
		if u < 100 then
			spread = not spread
		else
			drag = "slider"
			slider(x)
		end
	else
		spinning = false
		x0, y0, yaw, drag = x, y, angle, "tap"
	end
end

local function release(x, y)
	if x and y then move(x, y) end
	if drag == "tap" and not study and X then
		local u, v = (mx - left) / zoom - 400, 2 * ((my - top) / zoom - 240)
		local den = X * X + Y * Y
		goTo(round(camera.x + (u * X - v * Y) / den), round(camera.y + (u * Y + v * X) / den))
	end
	drag = nil
end

local callback = {
	mouse_move = move,
	touch_begin = press,
	touch_moved = move,
	touch_end = release,
	touch_cancelled = function() drag = nil end,
	window_resize = resize,
}
function callback.mouse_button(button, down)
	if button == 0 then
		if down == 1 then
			press(mx, my)
		else
			release()
		end
	end
end

function callback.key(code, state)
	keys[code] = state ~= 0
	if state ~= 1 then return end
	if code >= 49 and code <= 52 then
		select_control(code - 48)
	elseif code == 32 then
		select_control(5)
	elseif code == 84 then
		select_control(6)
	elseif code == 76 then
		select_control(7)
	elseif code == 82 then
		select_control(8)
	elseif code == 77 then
		select_control(9)
	elseif code == 81 or code == 69 then
		spinning = false
	elseif study and (code == 263 or code == 262) then
		cycleModel(code == 263 and -1 or 1)
	elseif code == 256 then
		mapOpen, study, spinning, count = false, false, false, 0
	elseif code == 87 or code == 65 or code == 83 or code == 68 or (code >= 262 and code <= 265) then
		if not study and not mapOpen then
			count = 0
			if player.x == player.goalX and player.y == player.ty then nextStep() end
		end
	end
end

local start = ltask.counter()
function callback.frame()
	local t = ltask.counter() - start
	local dt = clamp(t - now, 0, 0.2)
	now = t
	if not mapOpen then
		local turn = spinning and 18 or 92 * (held(69) - held(81))
		angle = (angle + turn * dt) % 360
		if not study then advance(dt) end
	end
	local dir, changed = surfaces()
	local light = daylight(dt)
	music()
	fountainSound()
	if changed or last.phase ~= shadowPhase then
		shadows(light, dir)
		last.phase = shadowPhase
	end
	lights(light)
	relight(light)
	hud()
end

return callback
