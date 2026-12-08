--!strict
-- DialogController (M13): Gespräch mit Stadtbewohnern. Prompt „Talk“ (Attribut NpcId, NpcService) öffnet unten mittig
-- eine Karte mit Name, Rolle, Text (schreibt sich kurz ein) und Antwortknöpfen aus NpcData. Aktionen: Upgrades-Panel
-- auf einem Tab (HudController.openUpgrades), Visit (eigener Park / Lounge, Server prüft) oder schließen.
-- Schließt sich, wenn man sich mehr als WALK_AWAY studs vom Bewohner entfernt. Rein lokal, kein eigenes Remote.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local NpcData = require(Shared.NpcData)
local Remotes = require(Shared.Remotes)

local HudController = require(script.Parent.HudController)

local DialogController = {}

local SURFACE = Color3.fromRGB(16, 20, 26)
local RAISED = Color3.fromRGB(40, 47, 57)
local ACCENT = Color3.fromRGB(38, 198, 178)
local TEXT = Color3.fromRGB(236, 240, 245)
local MUTED = Color3.fromRGB(148, 158, 172)
local WALK_AWAY = 18
local TYPE_CPS = 90 -- Zeichen je s beim Einschreiben

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function text(parent: Instance, font: Enum.Font, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = font
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.TextWrapped = true
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Size = UDim2.new(1, 0, 0, size + 4)
	l.Parent = parent
	return l
end

function DialogController.start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "Dialog"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 1)
	card.Position = UDim2.new(0.5, 0, 1, -112) -- über dem Knopf-Dock des HUD
	card.Size = UDim2.new(1, -24, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = SURFACE
	card.BackgroundTransparency = 0.08
	card.Visible = false
	card.Parent = gui
	corner(card, 12)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(560, math.huge)
	limit.Parent = card
	local stroke = Instance.new("UIStroke")
	stroke.Color = ACCENT
	stroke.Transparency = 0.4
	stroke.Parent = card
	local pad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[side] = UDim.new(0, 14)
	end
	pad.Parent = card
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = card

	local nameLabel = text(card, Enum.Font.BuilderSansBold, 20, ACCENT)
	nameLabel.LayoutOrder = 1
	local roleLabel = text(card, Enum.Font.BuilderSansMedium, 14, MUTED)
	roleLabel.LayoutOrder = 2
	local body = text(card, Enum.Font.BuilderSansMedium, 18, TEXT)
	body.LayoutOrder = 3
	local choices = Instance.new("Frame")
	choices.BackgroundTransparency = 1
	choices.Size = UDim2.new(1, 0, 0, 0)
	choices.AutomaticSize = Enum.AutomaticSize.Y
	choices.LayoutOrder = 4
	choices.Parent = card
	local choiceList = Instance.new("UIListLayout")
	choiceList.Padding = UDim.new(0, 6)
	choiceList.SortOrder = Enum.SortOrder.LayoutOrder
	choiceList.Parent = choices

	local current: NpcData.Npc? = nil
	local anchor: BasePart? = nil
	local typing = 0

	local function close()
		current, anchor = nil, nil
		card.Visible = false
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(card) then
			GuiService.SelectedObject = nil
		end
	end

	local show: (string) -> ()
	local function act(choice: NpcData.Choice)
		local action = choice.action
		if choice.go then
			show(choice.go)
			return
		end
		close()
		if action and string.sub(action, 1, 9) == "upgrades:" then
			HudController.openUpgrades(string.sub(action, 10))
		elseif action == "visit:home" then
			Remotes.event("Visit"):FireServer(0)
		elseif action == "visit:lounge" then
			Remotes.event("Visit"):FireServer(-1)
		end
	end

	show = function(nodeId: string)
		local npc = current
		local node = npc and npc.nodes[nodeId]
		if not node then
			close()
			return
		end
		body.Text = node.text
		body.MaxVisibleGraphemes = 0
		typing = 0
		for _, c in choices:GetChildren() do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		local first: TextButton? = nil
		for i, choice in node.choices do
			local b = Instance.new("TextButton")
			b.LayoutOrder = i
			b.Size = UDim2.new(1, 0, 0, 40)
			b.BackgroundColor3 = if i == 1 then ACCENT else RAISED
			b.TextColor3 = if i == 1 then Color3.fromRGB(6, 30, 28) else TEXT
			b.Font = Enum.Font.BuilderSansBold
			b.TextSize = 16
			b.Text = choice.text
			b.Parent = choices
			corner(b, 8)
			b.Activated:Connect(function()
				act(choice)
			end)
			first = first or b
		end
		if first and string.match(UserInputService:GetLastInputType().Name, "^Gamepad%d") then
			GuiService.SelectedObject = first
		end
	end

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, who: Player)
		local id = prompt:GetAttribute("NpcId")
		local npc = if who == player and type(id) == "string" then NpcData.get(id) else nil
		local parent = prompt.Parent
		if not npc or not parent or not parent:IsA("BasePart") then
			return
		end
		current, anchor = npc, parent
		nameLabel.Text = npc.name
		roleLabel.Text = npc.role
		card.Visible = true
		show("start")
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		if not card.Visible then
			return
		end
		if body.MaxVisibleGraphemes >= 0 then
			typing += dt * TYPE_CPS
			body.MaxVisibleGraphemes = if typing >= #body.Text then -1 else math.floor(typing)
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not anchor or not anchor.Parent or (root and root:IsA("BasePart") and (root.Position - anchor.Position).Magnitude > WALK_AWAY) then
			close()
		end
	end)
end

return DialogController
