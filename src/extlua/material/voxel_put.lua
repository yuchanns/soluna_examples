local require <const> = require

local render <const> = require "soluna.render"
local matext <const> = require "soluna.material.ext"
local voxel <const> = require "ext.material.voxel"

global <const> none

local ctx <const> = ...

local textures = voxel.textures
if not textures then
	textures = {}
	voxel.textures = textures
end

function voxel.make(mctx, slot, hooks, label, vertices)
	voxel.set_id(slot, mctx.id)
	local size <const> = voxel.instance_size
	local inst <const> = render.buffer {
		type = "vertex",
		label = label,
		size = size * mctx.settings.draw_instance,
	}
	local bind <const> = render.bindings()
	bind:vbuffer(0, inst)
	bind:sampler(0, render.sampler {
		label = label,
		min_filter = "nearest",
		mag_filter = "nearest",
		wrap_u = "edge",
		wrap_v = "edge",
	})
	local cobj <const> = matext.new {
		id = mctx.id,
		instance_size = size,
		vertex_count = vertices,
		inst_buffer = inst,
		transient_buffer = mctx.transient_buffer,
		bindings = bind,
		uniform_slot = 0,
		sr_buffer = mctx.sr_buffer,
		sprite_bank = mctx.bank_ptr,
		texture_view_slot = 0,
		hooks = hooks,
		blend = false,
		label = label,
	}
	local base = 0
	local m <const> = {}
	function m:reset()
		cobj:reset()
		base = 0
	end
	function m:submit(ptr, n)
		cobj:submit(ptr, n)
	end
	function m:draw(ptr, n, tv, pass)
		for i = 1, 7 do
			bind:view(i, voxel.view(textures[i]))
		end
		cobj:draw(ptr, 1, tv, pass)
		if n > 1 then
			bind:voffset(0, (base + 1) * size)
			bind:apply()
			render.draw(0, vertices or 4, n - 1)
			bind:voffset(0, 0)
			bind:base(base + n)
		end
		base = base + n
	end
	return { cobj = m }
end

return voxel.make(ctx, 0, voxel.hooks_put, "voxel-put")
