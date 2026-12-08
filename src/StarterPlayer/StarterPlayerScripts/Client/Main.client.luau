--!strict
-- Einstiegspunkt des Clients.

local Controllers = script.Parent:WaitForChild("Controllers")
local HudController = require(Controllers.HudController)
local RotorController = require(Controllers.RotorController)
local GullController = require(Controllers.GullController)
local ArcadeController = require(Controllers.ArcadeController)
local NightController = require(Controllers.NightController)
local ShipController = require(Controllers.ShipController)
local WeatherController = require(Controllers.WeatherController)
local AmbientController = require(Controllers.AmbientController)

HudController.start()
RotorController.start()
GullController.start()
ArcadeController.start()
NightController.start()
ShipController.start()
WeatherController.start()
AmbientController.start()
