--!strict
-- EventController (M16): Trend-Mechaniken im Client.
-- * Wind Rush: Pille oben rechts mit Countdown (aus der Serveruhr, wie MutationLogic.rush), beim Start ein großes Banner.
-- * Freunde-Bonus in derselben Pille.
-- * Index: Knopf neben dem Zahnrad, Panel mit allen Mutationen (entdeckt/??? , Anzahl im Park, Quelle).
-- * Effekte: neue Mutation an einer Turbine → Funkenregen + Klang; Rainbow-Blätter wechseln die Farbe (10 Hz).
-- Der Server entscheidet alles; der Client zeigt nur Attribute (Dex, MutCounts, Friends, MutFactor) und Modell-Attribut Mut.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)
local EventClock = require(Shared.EventClock)
local SettingsController = require(script.Parent.SettingsController)

local EventController = {}

local PANEL = Color3.fromRGB(52, 72, 196)
local GOLD = Color3.fromRGB(255, 200, 40)
local RUSH = Color3.fromRGB(255, 90, 220)
local MEGA = Color3.fromRGB(150, 70, 255) -- M20: Mega Storm
local TEXT = Color3.fromRGB(255, 255, 255)
local MUTED = Color3.fromRGB(205, 210, 255)
local OUTLINE = Color3.fromRGB(16, 20, 54)
local FONT = Enum.Font.FredokaOne
local BODY = Enum.Font.BuilderSansBold
local SHADE = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 196, 210))

local function chunky(obj: GuiObject, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = obj
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = OUTLINE
	s.Thickness = 3
	s.Parent = obj
	local g = Instance.new("UIGradient")
	g.Color = SHADE
	g.Rotation = 90
	g.Parent = obj
end

local function text(parent: Instance, size: UDim2, textSize: number, font: Enum.Font?): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = size
	l.BackgroundTransparency = 1
	l.Font = font or FONT
	l.TextSize = textSize
	l.TextColor3 = TEXT
	l.TextStrokeColor3 = OUTLINE
	l.TextStrokeTransparency = 0
	l.TextWrapped = true
	l.Parent = parent
	return l
end

local function clock(s: number): string
	s = math.max(0, math.floor(s))
	return ("%d:%02d"):format(s // 60, s % 60)
end

-- M20: Zeitplan aus Shared/EventClock (gleich wie auf dem Server); Serverzeit über GetServerTimeNow
local function rushState(): (boolean, number)
	return EventClock.rush(math.floor(Workspace:GetServerTimeNow()))
end


local function readJson(name: string): { [string]: any }
	local raw = Players.LocalPlayer:GetAttribute(name)
	if type(raw) ~= "string" then
		return {}
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok and type(value) == "table" then value else {}
end

local function burst(model: Model, color: Color3)
	local hub = model:FindFirstChild("Hub") :: BasePart?
	if not hub then
		return
	end
	local fx = Instance.new("ParticleEmitter")
	fx.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	fx.Color = ColorSequence.new(color)
	fx.LightEmission = 1
	fx.Size = NumberSequence.new(2.5, 0)
	fx.Lifetime = NumberRange.new(1, 1.8)
	fx.Speed = NumberRange.new(12, 24)
	fx.SpreadAngle = Vector2.new(180, 180)
	fx.Rate = 0
	fx.Parent = hub
	fx:Emit(60)
	task.delay(2.5, function()
		fx:Destroy()
	end)
end

local function watchTurbine(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local last = model:GetAttribute("Mut")
	model:GetAttributeChangedSignal("Mut"):Connect(function()
		local now = model:GetAttribute("Mut")
		-- nur echte neue Mutation ("" → id); paint() setzt kurz nil und mutate() wieder die alte
		if last == "" and type(now) == "string" and now ~= "" then
			for _, m in WindConfig.MUTATIONS do
				if m.id == now then
					burst(model, m.color)
					SettingsController.play("success")
				end
			end
		end
		last = now
	end)
end

function EventController.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "Events"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	gui.IgnoreGuiInset = true -- Pille und Index in der Topbar-Zeile neben dem Zahnrad

	-- Wind Rush / Freunde: Pille unter Zahnrad und Index
	local pill = Instance.new("Frame")
	pill.AnchorPoint = Vector2.new(1, 0)
	pill.Position = UDim2.new(1, -228, 0, 12)
	pill.Size = UDim2.fromOffset(176, 44)
	pill.BackgroundColor3 = PANEL
	pill.Parent = gui
	chunky(pill, 22)
	local pillText = text(pill, UDim2.new(1, -12, 1, 0), 16)
	pillText.Position = UDim2.fromOffset(6, 0)
	pillText.TextScaled = true -- mit Freunde-Zusatz wird der Text länger
	local maxText = Instance.new("UITextSizeConstraint")
	maxText.MaxTextSize = 17
	maxText.Parent = pillText
	local pillScale = Instance.new("UIScale")
	pillScale.Parent = pill

	-- großes Banner beim Start eines Rush
	local banner = text(gui, UDim2.new(0.9, 0, 0, 70), 44)
	banner.TextScaled = true
	local bannerMax = Instance.new("UITextSizeConstraint")
	bannerMax.MaxTextSize = 48
	bannerMax.Parent = banner
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.3)
	banner.TextColor3 = RUSH
	banner.Text = "WIND RUSH! ×2 INCOME"
	banner.Visible = false
	local bannerScale = Instance.new("UIScale")
	bannerScale.Parent = banner

	-- Index
	local dexBtn = Instance.new("TextButton")
	dexBtn.AnchorPoint = Vector2.new(1, 0)
	dexBtn.Position = UDim2.new(1, -64, 0, 12)
	dexBtn.Size = UDim2.fromOffset(76, 44)
	dexBtn.BackgroundColor3 = GOLD
	dexBtn.Font = FONT
	dexBtn.TextSize = 18
	dexBtn.TextColor3 = TEXT
	dexBtn.TextStrokeColor3, dexBtn.TextStrokeTransparency = OUTLINE, 0
	dexBtn.Text = "INDEX"
	dexBtn.Parent = gui
	chunky(dexBtn, 12)

	local dex = Instance.new("Frame")
	dex.AnchorPoint = Vector2.new(0.5, 0.5)
	dex.Position = UDim2.fromScale(0.5, 0.5)
	dex.Size = UDim2.fromOffset(340, 76 + #WindConfig.MUTATIONS * 62)
	dex.BackgroundColor3 = PANEL
	dex.Visible = false
	dex.Parent = gui
	chunky(dex, 18)
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(340, 76 + #WindConfig.MUTATIONS * 62)
	local dexFit = Instance.new("UIScale") -- kleine Handys: Panel passt in die Höhe (wie das Glücksrad)
	dexFit.Parent = dex
	sizeLimit.Parent = dex
	local title = text(dex, UDim2.new(1, -60, 0, 40), 26)
	title.Position = UDim2.fromOffset(14, 6)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "Mutation Index"
	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 8)
	close.Size = UDim2.fromOffset(36, 36)
	close.BackgroundColor3 = Color3.fromRGB(230, 56, 70)
	close.Font = FONT
	close.TextSize = 20
	close.TextColor3 = TEXT
	close.TextStrokeColor3, close.TextStrokeTransparency = OUTLINE, 0
	close.Text = "X"
	close.Parent = dex
	chunky(close, 10)
	local summary = text(dex, UDim2.new(1, -28, 0, 22), 15, BODY)
	summary.Position = UDim2.fromOffset(14, 44)
	summary.TextXAlignment = Enum.TextXAlignment.Left
	summary.TextColor3 = MUTED
	local rows: { { name: TextLabel, info: TextLabel, swatch: Frame } } = {}
	for i, _m in WindConfig.MUTATIONS do
		local row = Instance.new("Frame")
		row.Position = UDim2.fromOffset(12, 72 + (i - 1) * 62)
		row.Size = UDim2.new(1, -24, 0, 56)
		row.BackgroundColor3 = Color3.fromRGB(36, 50, 150)
		row.Parent = dex
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 12)
		c.Parent = row
		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.fromOffset(8, 8)
		swatch.Size = UDim2.fromOffset(40, 40)
		swatch.Parent = row
		chunky(swatch, 20)
		local name = text(row, UDim2.new(1, -64, 0, 26), 20)
		name.Position = UDim2.fromOffset(58, 3)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local info = text(row, UDim2.new(1, -64, 0, 22), 14, BODY)
		info.Position = UDim2.fromOffset(58, 29)
		info.TextXAlignment = Enum.TextXAlignment.Left
		info.TextColor3 = MUTED
		info.TextScaled = true -- „… · in park: n“ passt so immer in die Zeile
		local infoMax = Instance.new("UITextSizeConstraint")
		infoMax.MaxTextSize = 14
		infoMax.Parent = info
		rows[i] = { name = name, info = info, swatch = swatch }
	end

	local function renderDex()
		local found = readJson("Dex")
		local counts = readJson("MutCounts")
		local n = 0
		for i, m in WindConfig.MUTATIONS do
			local r = rows[i]
			if found[m.id] then
				n += 1
				r.name.Text = ("%s  ×%s"):format(m.name, tostring(m.mul))
				r.name.TextColor3 = m.color
				r.swatch.BackgroundColor3 = m.color
				r.info.Text = ("%s · in park: %d"):format(m.how, tonumber(counts[m.id]) or 0)
			else
				r.name.Text = ("???  ×%s"):format(tostring(m.mul))
				r.name.TextColor3 = TEXT
				r.swatch.BackgroundColor3 = Color3.fromRGB(60, 64, 90)
				r.info.Text = m.how
			end
		end
		local factor = player:GetAttribute("MutFactor")
		summary.Text = ("Found %d/%d · Index +%d%% income · park ×%s"):format(n, #WindConfig.MUTATIONS,
			math.round(n * WindConfig.DEX_BONUS * 100),
			if type(factor) == "number" then ("%.2f"):format(factor) else "1.00")
	end
	dexBtn.Activated:Connect(function()
		dex.Visible = not dex.Visible
		if dex.Visible then
			local camera = workspace.CurrentCamera
			dexFit.Scale = math.clamp(((if camera then camera.ViewportSize.Y else 800) - 40) / dex.Size.Y.Offset, 0.6, 1)
			renderDex()
		end
	end)
	close.Activated:Connect(function()
		dex.Visible = false
	end)
	for _, name in { "Dex", "MutCounts", "MutFactor" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if dex.Visible then
				renderDex()
			end
		end)
	end

	gui.Parent = playerGui

	-- Pille 2×/s aktualisieren; Banner beim Übergang „aus → an“
	task.spawn(function()
		local wasOn: boolean = (rushState())
		local wasMega: boolean = (EventClock.mega(Workspace:GetServerTimeNow()))
		while true do
			local on, left = rushState()
			-- M20: Mega Storm hat Vorrang; in der Stunde davor zählt die Pille dorthin herunter
			local mega, megaLeft = EventClock.mega(Workspace:GetServerTimeNow())
			local friends = player:GetAttribute("Friends")
			local f = if type(friends) == "number" then math.min(friends, WindConfig.FRIEND_MAX) else 0
			local friendText = if f > 0 then (" · Friends +%d%%"):format(math.round(f * WindConfig.FRIEND_BOOST * 100)) else ""
			if mega then
				pillText.Text = ("MEGA STORM ×%d  %s"):format(WindConfig.MEGA_MUL, clock(megaLeft))
				pill.BackgroundColor3 = MEGA
			elseif on then -- ein laufender Rush geht vor dem Mega-Countdown
				pillText.Text = ("WIND RUSH ×%d  %s%s"):format(WindConfig.RUSH_MUL, clock(left), friendText)
				pill.BackgroundColor3 = RUSH
			elseif megaLeft <= 3600 then
				pillText.Text = ("Mega Storm in %s"):format(clock(megaLeft))
				pill.BackgroundColor3 = MEGA
			else
				pillText.Text = ("Wind Rush in %s%s"):format(clock(left), friendText)
				pill.BackgroundColor3 = if left <= 60 then GOLD else PANEL
			end
			if (on and not wasOn and not mega) or (mega and not wasMega) then
				banner.Text = if mega then ("MEGA STORM! ×%d INCOME"):format(WindConfig.MEGA_MUL)
					else ("WIND RUSH! ×%d INCOME"):format(WindConfig.RUSH_MUL)
				banner.TextColor3 = if mega then MEGA else RUSH
				banner.Visible = true
				bannerScale.Scale = 0.3
				TweenService:Create(bannerScale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
				SettingsController.play("success")
				task.delay(3.5, function()
					banner.Visible = false
				end)
			end
			if on or mega or left <= 10 then -- kurzer Puls, damit man das Event bemerkt
				pillScale.Scale = 1.08
				TweenService:Create(pillScale, TweenInfo.new(0.4), { Scale = 1 }):Play()
			end
			wasOn, wasMega = on, mega
			task.wait(0.5)
		end
	end)

	-- Effekte an Turbinen
	for _, model in CollectionService:GetTagged("Turbine") do
		watchTurbine(model)
	end
	CollectionService:GetInstanceAddedSignal("Turbine"):Connect(watchTurbine)

	-- Rainbow-Blätter: Farbe wandert (10 Hz reicht und kostet kaum etwas)
	task.spawn(function()
		while true do
			local hue = (os.clock() * 0.25) % 1
			local color = Color3.fromHSV(hue, 0.8, 1)
			for _, blade in CollectionService:GetTagged("RainbowBlade") do
				(blade :: BasePart).Color = color
			end
			task.wait(0.1)
		end
	end)
end

return EventController
