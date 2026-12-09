--!strict
-- SettingsController (M15): Musik und Klänge (Audio-API) plus Einstellungs-Panel oben rechts
-- (Musik an/aus, Klänge an/aus, Promo-Code einlösen über RedeemCode).
-- Klänge: Klick auf jeden GUI-Knopf, Kasse beim Ausgeben (Money sinkt), Glocke bei grünen Meldungen.
-- shortcut: Schalter gelten nur für die Sitzung (nicht gespeichert); bei Bedarf ins Schema übernehmen.

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local Remotes = require(Shared.Remotes)

local SettingsController = {}

-- Gleiche Simulator-Optik wie HudController: satte Flächen mit Verlauf, dicker dunkler Rand, weiße Schrift mit Kontur
local PANEL = Color3.fromRGB(52, 72, 196)
local ACCENT = Color3.fromRGB(64, 206, 76)
local SKY = Color3.fromRGB(48, 160, 245)
local ORANGE = Color3.fromRGB(255, 150, 28)
local TEXT = Color3.fromRGB(255, 255, 255)
local MUTED = Color3.fromRGB(128, 134, 150)
local OUTLINE = Color3.fromRGB(16, 20, 54)
local FONT_BOLD = Enum.Font.FredokaOne
local SHADE = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 196, 210))
local MUSIC_VOLUME, SFX_VOLUME = 0.25, 0.6

local musicOn, sfxOn = true, true
local output: AudioDeviceOutput
local sfx: { [string]: AudioPlayer } = {}
local music: AudioPlayer

local function player(asset: string, volume: number): AudioPlayer
	local p = Instance.new("AudioPlayer")
	p.Asset = asset
	p.Volume = volume
	local wire = Instance.new("Wire")
	wire.SourceInstance = p
	wire.TargetInstance = output
	wire.Parent = p
	p.Parent = output
	return p
end

local function play(name: string)
	local p = sfx[name]
	if sfxOn and p then
		p.TimePosition = 0
		p:Play()
	end
end

SettingsController.play = play -- M16: EventController (Mutation, Wind Rush)

local function startMusic()
	local list = WindConfig.SOUNDS.music
	local index = math.random(#list)
	music = player(list[index], MUSIC_VOLUME)
	music.Ended:Connect(function()
		index = index % #list + 1
		music.Asset = list[index]
		if musicOn then
			music:Play()
		end
	end)
	music:Play()
end

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

-- Dicker Rand plus Verlauf (oben heller); Schriftkontur setzt der Aufrufer
local function chunky(parent: GuiObject, r: number)
	corner(parent, r)
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = OUTLINE
	s.Thickness = 3
	s.Parent = parent
	local g = Instance.new("UIGradient")
	g.Color = SHADE
	g.Rotation = 90
	g.Parent = parent
end

local function buildPanel(playerGui: PlayerGui)
	local gui = Instance.new("ScreenGui")
	gui.Name = "Settings"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.IgnoreGuiInset = true -- Knöpfe in der Topbar-Zeile (rechts ist sie auf allen Geräten frei)

	local gear = Instance.new("TextButton")
	gear.Name = "Gear"
	gear.AnchorPoint = Vector2.new(1, 0)
	gear.Position = UDim2.new(1, -12, 0, 12)
	gear.Size = UDim2.fromOffset(44, 44)
	gear.BackgroundColor3 = SKY
	gear.Text = "⚙"
	gear.TextSize = 26
	gear.TextColor3 = TEXT
	gear.TextStrokeColor3, gear.TextStrokeTransparency = OUTLINE, 0
	gear.Font = FONT_BOLD
	gear.Parent = gui
	chunky(gear, 12)

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, 64)
	panel.Size = UDim2.fromOffset(240, 196)
	panel.BackgroundColor3 = PANEL
	panel.BackgroundTransparency = 0.04
	panel.Visible = false
	panel.Parent = gui
	chunky(panel, 16)
	local pad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[side] = UDim.new(0, 10)
	end
	pad.Parent = panel
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = panel

	local function toggle(order: number, label: string, get: () -> boolean, set: (boolean) -> ())
		local b = Instance.new("TextButton")
		b.LayoutOrder = order
		b.Size = UDim2.new(1, 0, 0, 36)
		b.Font = FONT_BOLD
		b.TextSize = 18
		b.TextColor3 = TEXT
		b.TextStrokeColor3, b.TextStrokeTransparency = OUTLINE, 0
		b.Parent = panel
		chunky(b, 10)
		local function render()
			b.Text = ("%s: %s"):format(label, if get() then "ON" else "OFF")
			b.BackgroundColor3 = if get() then ACCENT else MUTED
		end
		b.Activated:Connect(function()
			set(not get())
			render()
		end)
		render()
	end
	toggle(1, "Music", function() return musicOn end, function(on: boolean)
		musicOn = on
		if on then music:Play() else music:Stop() end
	end)
	toggle(2, "Sounds", function() return sfxOn end, function(on: boolean)
		sfxOn = on
	end)

	local box = Instance.new("TextBox")
	box.LayoutOrder = 3
	box.Size = UDim2.new(1, 0, 0, 36)
	box.BackgroundColor3 = Color3.fromRGB(22, 28, 86)
	box.PlaceholderText = "Enter code"
	box.Text = ""
	box.ClearTextOnFocus = false
	box.Font = FONT_BOLD
	box.TextSize = 18
	box.TextColor3 = TEXT
	box.PlaceholderColor3 = Color3.fromRGB(170, 180, 230)
	box.Parent = panel
	chunky(box, 10)
	local redeem = Instance.new("TextButton")
	redeem.LayoutOrder = 4
	redeem.Size = UDim2.new(1, 0, 0, 36)
	redeem.BackgroundColor3 = ORANGE
	redeem.Text = "Redeem code"
	redeem.Font = FONT_BOLD
	redeem.TextSize = 18
	redeem.TextColor3 = TEXT
	redeem.TextStrokeColor3, redeem.TextStrokeTransparency = OUTLINE, 0
	redeem.Parent = panel
	chunky(redeem, 10)
	local function send()
		local code = box.Text
		if #code > 0 and #code <= 32 then
			Remotes.event("RedeemCode"):FireServer(code)
			box.Text = ""
		end
	end
	redeem.Activated:Connect(send)
	box.FocusLost:Connect(function(enter: boolean)
		if enter then
			send()
		end
	end)

	gear.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
	gui.Parent = playerGui
end

function SettingsController.start()
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	output = Instance.new("AudioDeviceOutput")
	output.Name = "WindAudio"
	output.Parent = SoundService
	sfx.click = player(WindConfig.SOUNDS.click, SFX_VOLUME)
	sfx.buy = player(WindConfig.SOUNDS.buy, SFX_VOLUME)
	sfx.success = player(WindConfig.SOUNDS.success, SFX_VOLUME)
	startMusic()
	buildPanel(playerGui)

	-- Klick auf jeden Knopf (auch später gebaute Panels)
	local function hook(d: Instance)
		if d:IsA("GuiButton") then
			d.Activated:Connect(function()
				play("click")
			end)
		end
	end
	for _, d in playerGui:GetDescendants() do
		hook(d)
	end
	playerGui.DescendantAdded:Connect(hook)

	local last = localPlayer:GetAttribute("Money")
	localPlayer:GetAttributeChangedSignal("Money"):Connect(function()
		local now = localPlayer:GetAttribute("Money")
		if type(now) == "number" and type(last) == "number" and now < last then
			play("buy")
		end
		last = now
	end)
	Remotes.event("Notify").OnClientEvent:Connect(function(_text: string, kind: string)
		if kind == "success" then
			play("success")
		end
	end)
end

return SettingsController
