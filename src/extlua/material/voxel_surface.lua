local require <const> = require
local voxel <const> = require "ext.material.voxel"

global <const> none

local ctx <const> = ...

return voxel.make(ctx, 1, voxel.hooks_surface, "voxel-surface")
