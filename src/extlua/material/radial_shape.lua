local render = require "soluna.render"
local matext = require "soluna.material.ext"
local radial = require "ext.material.radial_shape"

local ctx = ...

radial.set_material_id(ctx.id)

local inst_buffer = render.buffer {
	type = "vertex",
	label = "extlua-radial-shape-instance",
	size = radial.instance_size * ctx.settings.draw_instance,
}

local bindings = render.bindings()
bindings:vbuffer(0, inst_buffer)
bindings:view(0, ctx.views.storage)

return {
	cobj = matext.new {
		id = ctx.id,
		instance_size = radial.instance_size,
		inst_buffer = inst_buffer,
		transient_buffer = ctx.transient_buffer,
		bindings = bindings,
		uniform_slot = 0,
		sr_buffer = ctx.sr_buffer,
		hooks = radial.hooks,
		label = "extlua-radial-shape-pipeline",
	}
}
