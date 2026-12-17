local require <const> = require
local voxel <const> = require "ext.material.voxel"

global <const> none

local ctx <const> = ...

return voxel.make(ctx, 3, voxel.hooks_stack, "voxel-stack", 960)
