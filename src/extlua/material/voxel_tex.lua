local require <const> = require
local voxel <const> = require "ext.material.voxel"

global <const> none

local ctx <const> = ...

voxel.set_id(5, ctx.id)

local textures = voxel.textures
if not textures then
	textures = {}
	voxel.textures = textures
end
local k = 0

local m <const> = {}

function m:reset()
	k = 0
end

function m:submit()
end

function m:draw(ptr, n, tv)
	for _ = 1, n do
		k = k % 7 + 1
		textures[k] = tv
	end
end

return { cobj = m }
