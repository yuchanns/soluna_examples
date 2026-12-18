local require <const> = require
local voxel <const> = require "ext.material.voxel"

global <const> none

local ctx <const> = ...

return voxel.make(ctx, 4, voxel.hooks_layers, "voxel-layers", 960)
