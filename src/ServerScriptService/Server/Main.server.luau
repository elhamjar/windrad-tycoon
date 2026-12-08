--!strict
-- Einstiegspunkt des Servers. Reihenfolge:
-- 1. Remotes anlegen (Clients warten darauf), Welt und Plots bauen
-- 2. DataService zuerst (legt beim Beitritt das Profil an und lädt)
-- 3. ParkService registriert sich bei PlotService.onAssigned, bevor PlotService.init Plots vergibt
-- 4. Mietautos und Stadtbewohner (M13)

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local Services = script.Parent:WaitForChild("Services")
local DataService = require(Services.DataService)
local ParkService = require(Services.ParkService)
local PlotService = require(Services.PlotService)
local WorldBuilder = require(Services.WorldBuilder)
local CarService = require(Services.CarService)
local NpcService = require(Services.NpcService)

-- Realistische Oberflächen (KI-Texturen als MaterialVariants) stehen in default.project.json → MaterialService
Remotes.init()
local plots = WorldBuilder.build()
DataService.init()
ParkService.init()
PlotService.init(plots)
CarService.init(WorldBuilder.LAND_TOP) -- vor den NPCs: legt die Kollisionsgruppen an
NpcService.init(WorldBuilder.LAND_TOP)

print("[WindradTycoon] Server bereit")

-- M9: Prüfliste vor der Veröffentlichung, nur in Studio
if game:GetService("RunService"):IsStudio() then
	local ReleaseCheck = require(Services.ReleaseCheck)
	local okHttp, http = pcall(function()
		return game:GetService("HttpService").HttpEnabled
	end)
	for _, issue in ReleaseCheck.issues({ maxPlayers = game:GetService("Players").MaxPlayers, httpEnabled = okHttp and http or nil }) do
		warn("[Release check] " .. issue)
	end
end
