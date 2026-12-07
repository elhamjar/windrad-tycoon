--!strict
-- Einstiegspunkt des Clients.

local Controllers = script.Parent:WaitForChild("Controllers")
local HudController = require(Controllers.HudController)
local RotorController = require(Controllers.RotorController)

HudController.start()
RotorController.start()
