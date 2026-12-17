local require <const> = require
local voxel <const> = require "ext.material.voxel"

global <const> none

local ctx <const> = ...

return voxel.make(ctx, 2, voxel.hooks_add, "voxel-add")
