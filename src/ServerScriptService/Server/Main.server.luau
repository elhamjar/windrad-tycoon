--!strict
-- Einstiegspunkt des Servers. Reihenfolge:
-- 1. Remotes anlegen (Clients warten darauf), Welt und Plots bauen
-- 2. DataService zuerst (legt beim Beitritt das Profil an und lädt)
-- 3. ParkService registriert sich bei PlotService.onAssigned, bevor PlotService.init Plots vergibt

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local Services = script.Parent:WaitForChild("Services")
local DataService = require(Services.DataService)
local ParkService = require(Services.ParkService)
local PlotService = require(Services.PlotService)
local WorldBuilder = require(Services.WorldBuilder)

Remotes.init()
local plots = WorldBuilder.build()
DataService.init()
ParkService.init()
PlotService.init(plots)

print("[WindradTycoon] Server bereit – M1 Heimatpark")
