local render = require "soluna.render"
local matext = require "soluna.material.ext"
local matsakura = require "ext.material.sakura"

local ctx = ...

matsakura.set_material_id(ctx.id)

local inst_buffer = render.buffer {
	type = "vertex",
	label = "extlua-sakura-instance",
	size = matsakura.instance_size * ctx.settings.draw_instance,
}

local bindings = render.bindings()
bindings:vbuffer(0, inst_buffer)
bindings:sampler(0, render.sampler {
	label = "extlua-sakura-sampler",
	min_filter = "linear",
	mag_filter = "linear",
	wrap_u = "edge",
	wrap_v = "edge",
})

local cobj = matext.new {
	id = ctx.id,
	instance_size = matsakura.instance_size,
	inst_buffer = inst_buffer,
	transient_buffer = ctx.transient_buffer,
	bindings = bindings,
	uniform_slot = 0,
	sr_buffer = ctx.sr_buffer,
	sprite_bank = ctx.bank_ptr,
	texture_view_slot = 0,
	hooks = matsakura.hooks,
	blend = false,
	label = "extlua-sakura-pipeline",
}

local textures = matsakura.textures
if not textures then
	textures = {}
	matsakura.textures = textures
end

local material = {}

function material:reset()
	cobj:reset()
	for i = 1, #textures do
		textures[i] = nil
	end
end

function material:submit(ptr, n)
	cobj:submit(ptr, n)
end

function material:draw(ptr, n, tv, pass)
	for i = 1, 3 do
		bindings:view(i, matsakura.view(textures[i] or tv))
		textures[i] = nil
	end
	cobj:draw(ptr, n, tv, pass)
end

return { cobj = material }
