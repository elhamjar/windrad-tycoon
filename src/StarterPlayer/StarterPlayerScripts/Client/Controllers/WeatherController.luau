--!strict
-- WeatherController: Wetter des eigenen Parks in 3D, nur lokal. Spieler-Attribut Event: "storm" | "calm" | "".
-- Sturm: Regen um die Kamera, dunkle Wolken, hohe Wellen, Blitze. Flaute: Dunst, glattes Wasser. Übergänge weich.
-- Kein Ton (keine Asset-IDs im Repo).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local WeatherController = {}

type Look = { density: number, haze: number, waves: number, waveSpeed: number, cover: number, rain: number, dim: number }
local LOOKS: { [string]: Look } = {
	clear = { density = 0.3, haze = 1.4, waves = 0.15, waveSpeed = 10, cover = 0.45, rain = 0, dim = 0 },
	storm = { density = 0.48, haze = 2.6, waves = 0.6, waveSpeed = 28, cover = 0.92, rain = 1, dim = 0.45 },
	calm = { density = 0.42, haze = 3.2, waves = 0.03, waveSpeed = 4, cover = 0.2, rain = 0, dim = 0.05 },
}

function WeatherController.start()
	local me = Players.LocalPlayer
	local terrain = Workspace.Terrain
	local clouds = terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Parent = terrain
	local rainPart = Instance.new("Part")
	rainPart.Name = "RainEmitter"
	rainPart.Anchored, rainPart.CanCollide, rainPart.CanTouch, rainPart.CanQuery = true, false, false, false
	rainPart.Transparency = 1
	rainPart.Size = Vector3.new(140, 1, 140)
	rainPart.Parent = Workspace
	local rain = Instance.new("ParticleEmitter")
	rain.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	rain.EmissionDirection = Enum.NormalId.Bottom
	rain.Speed = NumberRange.new(70, 90)
	rain.Lifetime = NumberRange.new(0.8, 1)
	rain.Size = NumberSequence.new(0.12)
	rain.Squash = NumberSequence.new(2.8) -- lange Striche statt Funken
	rain.Color = ColorSequence.new(Color3.fromRGB(200, 214, 230))
	rain.Transparency = NumberSequence.new(0.45)
	rain.LightInfluence = 1
	rain.Rate = 0
	rain.Parent = rainPart

	local cur: Look = table.clone(LOOKS.clear)
	local baseBrightness = Lighting.Brightness
	local flash, nextFlash = 0, 0
	RunService.RenderStepped:Connect(function(dt: number)
		local event = me:GetAttribute("Event")
		local target = LOOKS[if event == "storm" or event == "calm" then event else "clear"]
		local k = 1 - math.exp(-dt / 3) -- etwa 3 s Übergang
		for key, value in target do
			(cur :: any)[key] += (value - (cur :: any)[key]) * k
		end
		local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
		if atmo then
			atmo.Density, atmo.Haze = cur.density, cur.haze
		end
		terrain.WaterWaveSize, terrain.WaterWaveSpeed = cur.waves, cur.waveSpeed
		clouds.Cover = cur.cover
		clouds.Density = 0.5 + cur.rain * 0.4
		clouds.Color = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(70, 76, 86), cur.rain)
		local camera = Workspace.CurrentCamera
		if camera then
			rainPart.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 45, 0))
		end
		rain.Rate = cur.rain * 900
		-- Blitz: nur im vollen Sturm, kurzer heller Moment
		local now = os.clock()
		if cur.rain > 0.8 and now > nextFlash then
			flash = 1
			nextFlash = now + 4 + math.random() * 8
		end
		flash = math.max(0, flash - dt * 6)
		Lighting.Brightness = baseBrightness * (1 - cur.dim) + flash * 4
	end)
end

return WeatherController
