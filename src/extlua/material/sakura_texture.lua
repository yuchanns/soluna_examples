local matsakura = require "ext.material.sakura"

local ctx = ...

matsakura.set_texture_id(ctx.id)

local textures = matsakura.textures
if not textures then
	textures = {}
	matsakura.textures = textures
end

local material = {}

function material:reset()
	for i = 1, #textures do
		textures[i] = nil
	end
end

function material:submit()
end

function material:draw(ptr, n, tv)
	for _ = 1, n do
		textures[#textures + 1] = tv
	end
end

return { cobj = material }
