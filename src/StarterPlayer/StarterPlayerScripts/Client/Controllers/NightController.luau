--!strict
-- NightController: Tag und Nacht im Bild nach der Spieluhr (WindModel.hourAt, für alle gleich) und die
-- Nachtkennzeichnung der Windräder wie in echt: rote Gefahrenfeuer („Feuer W, rot“) blinken nachts
-- synchron im Takt 1 s an, 0,5 s aus, 1 s an, 1,5 s aus. Tagsüber bleiben sie aus.
-- Nur lokal: Lighting.ClockTime und die Feuer (Tag „AviationLight“, gebaut von TurbineBuilder).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindModel = require(Shared.WindModel)

local NightController = {}

local DUSK, DAWN = 18.5, 6.0 -- Feuer an ab Dämmerung, aus nach Sonnenaufgang
local ON = Color3.fromRGB(255, 34, 24)
local OFF = Color3.fromRGB(70, 16, 16)

-- Takt „Feuer W, rot“ (4 s): an 0–1, aus 1–1.5, an 1.5–2.5, aus 2.5–4
local function blinkOn(t: number): boolean
	local phase = t % 4
	return phase < 1 or (phase >= 1.5 and phase < 2.5)
end

local function isNight(hour: number): boolean
	return hour >= DUSK or hour < DAWN
end

local function setLight(p: Instance, on: boolean)
	if p:IsA("BasePart") then
		p.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Color = if on then ON else OFF
	end
end

function NightController.start()
	local lit = false
	CollectionService:GetInstanceAddedSignal("AviationLight"):Connect(function(p: Instance)
		setLight(p, lit) -- neue Turbine übernimmt den aktuellen Zustand
	end)
	RunService.Heartbeat:Connect(function()
		local now = Workspace:GetServerTimeNow()
		local hour = WindModel.hourAt(now)
		if math.abs(Lighting.ClockTime - hour) > 0.01 then
			Lighting.ClockTime = hour
		end
		local want = isNight(hour) and blinkOn(now)
		if want ~= lit then
			lit = want
			for _, p in CollectionService:GetTagged("AviationLight") do
				setLight(p, lit)
			end
		end
	end)
end

return NightController
