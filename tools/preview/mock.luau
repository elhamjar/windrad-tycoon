-- Minimale Roblox-Nachbildung für die Welt-Vorschau (nur was WorldBuilder/TownBuilder/TurbineBuilder/ParkVisuals
-- brauchen). preview.sh hängt die Module als __loaders an und ruft dann _scene.luau, das die Teile ausgibt.
-- Koordinaten wie in Roblox (Y oben). Ausgabe je Teil eine Zeile, Format siehe emit().

local __mods = {}
local __loaders = {}

-- Vector3 -------------------------------------------------------------------------------------------------------
local V3 = {}
V3.__index = function(v, k)
	if k == "X" then return rawget(v, 1) elseif k == "Y" then return rawget(v, 2) elseif k == "Z" then return rawget(v, 3)
	elseif k == "Magnitude" then return math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2)
	elseif k == "Unit" then local m = math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2) return setmetatable({ v[1] / m, v[2] / m, v[3] / m }, V3)
	end
	return nil
end
local function v3(x, y, z) return setmetatable({ x or 0, y or 0, z or 0 }, V3) end
V3.__add = function(a, b) return v3(a[1] + b[1], a[2] + b[2], a[3] + b[3]) end
V3.__sub = function(a, b) return v3(a[1] - b[1], a[2] - b[2], a[3] - b[3]) end
V3.__mul = function(a, b)
	if type(a) == "number" then return v3(a * b[1], a * b[2], a * b[3]) end
	if type(b) == "number" then return v3(a[1] * b, a[2] * b, a[3] * b) end
	return v3(a[1] * b[1], a[2] * b[2], a[3] * b[3])
end
V3.__div = function(a, b) return v3(a[1] / b, a[2] / b, a[3] / b) end
V3.__unm = function(a) return v3(-a[1], -a[2], -a[3]) end
local Vector3 = { new = v3, zero = v3(0, 0, 0), one = v3(1, 1, 1), xAxis = v3(1, 0, 0), yAxis = v3(0, 1, 0), zAxis = v3(0, 0, 1) }

-- CFrame: p + R (Spalten = rechts, oben, hinten) ---------------------------------------------------------------------
local CF = {}
local function cf(p, R) return setmetatable({ p = p, R = R }, CF) end
local I3 = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
local function mm(A, B)
	local C = { {}, {}, {} }
	for i = 1, 3 do for j = 1, 3 do
		C[i][j] = A[i][1] * B[1][j] + A[i][2] * B[2][j] + A[i][3] * B[3][j]
	end end
	return C
end
local function mv(A, v) return v3(A[1][1] * v[1] + A[1][2] * v[2] + A[1][3] * v[3], A[2][1] * v[1] + A[2][2] * v[2] + A[2][3] * v[3],
	A[3][1] * v[1] + A[3][2] * v[2] + A[3][3] * v[3]) end
CF.__index = function(c, k)
	if k == "Position" then return c.p elseif k == "X" then return c.p[1] elseif k == "Y" then return c.p[2] elseif k == "Z" then return c.p[3]
	elseif k == "LookVector" then return v3(-c.R[1][3], -c.R[2][3], -c.R[3][3])
	elseif k == "Rotation" then return cf(v3(), c.R)
	elseif k == "Inverse" then return function(self)
		local T = { { self.R[1][1], self.R[2][1], self.R[3][1] }, { self.R[1][2], self.R[2][2], self.R[3][2] }, { self.R[1][3], self.R[2][3], self.R[3][3] } }
		return cf(-mv(T, self.p), T) end
	end
	return nil
end
CF.__mul = function(a, b)
	if getmetatable(b) == V3 then return a.p + mv(a.R, b) end
	return cf(a.p + mv(a.R, b.p), mm(a.R, b.R))
end
CF.__add = function(a, v) return cf(a.p + v, a.R) end
local function rx(t) return { { 1, 0, 0 }, { 0, math.cos(t), -math.sin(t) }, { 0, math.sin(t), math.cos(t) } } end
local function ry(t) return { { math.cos(t), 0, math.sin(t) }, { 0, 1, 0 }, { -math.sin(t), 0, math.cos(t) } } end
local function rz(t) return { { math.cos(t), -math.sin(t), 0 }, { math.sin(t), math.cos(t), 0 }, { 0, 0, 1 } } end
local CFrame = {}
function CFrame.new(x, y, z)
	if getmetatable(x) == V3 then return cf(x, I3) end
	return cf(v3(x, y, z), I3)
end
function CFrame.Angles(a, b, c) return cf(v3(), mm(mm(rx(a), ry(b)), rz(c))) end
CFrame.fromEulerAnglesXYZ = CFrame.Angles
function CFrame.fromEulerAnglesYXZ(a, b, c) return cf(v3(), mm(mm(ry(b), rx(a)), rz(c))) end
function CFrame.lookAt(p, t)
	local f = (t - p).Unit
	local up = v3(0, 1, 0)
	local r = v3(f[2] * up[3] - f[3] * up[2], f[3] * up[1] - f[1] * up[3], f[1] * up[2] - f[2] * up[1])
	local rm = r.Magnitude
	r = if rm < 1e-6 then v3(1, 0, 0) else r / rm
	local u = v3(r[2] * f[3] - r[3] * f[2], r[3] * f[1] - r[1] * f[3], r[1] * f[2] - r[2] * f[1])
	return cf(p, { { r[1], u[1], -f[1] }, { r[2], u[2], -f[2] }, { r[3], u[3], -f[3] } })
end
CFrame.identity = cf(v3(), I3)

-- Farben, Enums, Rest -------------------------------------------------------------------------------------------
local C3 = {}
C3.__index = function(c, k)
	if k == "R" then return c[1] elseif k == "G" then return c[2] elseif k == "B" then return c[3]
	elseif k == "Lerp" then return function(a, b, t) return setmetatable({ a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }, C3) end
	end
	return nil
end
local Color3 = {}
function Color3.new(r, g, b) return setmetatable({ r or 0, g or 0, b or 0 }, C3) end
function Color3.fromRGB(r, g, b) return Color3.new(r / 255, g / 255, b / 255) end
function Color3.fromHSV(h, s, v)
	local i = math.floor(h * 6)
	local f = h * 6 - i
	local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
	local m = i % 6
	local r, g, b
	if m == 0 then r, g, b = v, t, p elseif m == 1 then r, g, b = q, v, p elseif m == 2 then r, g, b = p, v, t
	elseif m == 3 then r, g, b = p, q, v elseif m == 4 then r, g, b = t, p, v else r, g, b = v, p, q end
	return Color3.new(r, g, b)
end
local Enum = setmetatable({}, { __index = function(_, cat)
	return setmetatable({}, { __index = function(_, name) return { Name = name, EnumType = cat } end })
end })
local UDim2 = { new = function() return {} end, fromOffset = function() return {} end, fromScale = function() return {} end }
local UDim = { new = function() return {} end }
local Vector2 = { new = function() return {} end }
local NumberRange = { new = function() return {} end }
local NumberSequence = { new = function() return {} end }
local ColorSequence = { new = function() return {} end }
local Random = {}
function Random.new(seed)
	local s = (seed or 1) % 2147483647
	if s <= 0 then s = 1 end
	local function nx() s = (s * 48271) % 2147483647 return s / 2147483647 end
	return {
		NextNumber = function(_, a, b) a = a or 0 b = b or 1 return a + (b - a) * nx() end,
		NextInteger = function(_, a, b) return a + math.floor(nx() * (b - a + 1)) end,
	}
end

-- Instanzen -------------------------------------------------------------------------------------------------------
local all = {}
local Inst = {}
local PART = { Part = true, WedgePart = true, SpawnLocation = true, MeshPart = true, CornerWedgePart = true, TrussPart = true }
local methods = {}
function methods:IsA(c) return self.ClassName == c or (c == "BasePart" and PART[self.ClassName]) or c == "Instance" end
function methods:GetChildren() local t = {} for _, c in self.__children do table.insert(t, c) end return t end
function methods:GetDescendants() local t = {} local function rec(o) for _, c in o.__children do table.insert(t, c) rec(c) end end rec(self) return t end
function methods:FindFirstChild(n, recursive)
	for _, c in self.__children do if c.Name == n then return c end end
	if recursive then for _, c in self.__children do local f = c:FindFirstChild(n, true) if f then return f end end end
	return nil
end
function methods:FindFirstChildOfClass(c) for _, ch in self.__children do if ch.ClassName == c then return ch end end return nil end
function methods:FindFirstChildWhichIsA(c) for _, ch in self.__children do if ch:IsA(c) then return ch end end return nil end
function methods:WaitForChild(n) return self:FindFirstChild(n) end
function methods:SetAttribute(k, v) self.__attr[k] = v end
function methods:GetAttribute(k) return self.__attr[k] end
function methods:ClearAllChildren() for _, c in self:GetChildren() do c:Destroy() end end
function methods:Destroy() self.Parent = nil self.__dead = true end
function methods:GetFullName() return self.Name end
function methods:PivotTo(c) self.CFrame = c end
function methods:GetPivot() return self.CFrame or (self.PrimaryPart and self.PrimaryPart.CFrame) or CFrame.new(0, 0, 0) end
function methods:SetMaterialColor() end
function methods:FillBlock(c, size, mat) table.insert(all, { __terrain = "block", CFrame = c, Size = size, Material = mat }) end
function methods:FillBall(p, r, mat) table.insert(all, { __terrain = "ball", CFrame = CFrame.new(p), Size = v3(r * 2, r * 2, r * 2), Material = mat }) end
function methods:Clone() return Inst.new(self.ClassName) end
Inst.__index = function(o, k)
	local m = methods[k]
	if m then return m end
	local raw = rawget(o, "__props")[k]
	if raw ~= nil then return raw end
	if k == "Position" then local c = rawget(o, "__props").CFrame return c and c.p or v3() end
	if k == "Orientation" then return v3() end
	for _, c in rawget(o, "__children") do if c.Name == k then return c end end -- Kind per Name wie in Roblox
	return nil
end
Inst.__newindex = function(o, k, v)
	local props = rawget(o, "__props")
	if k == "Parent" then
		local old = props.Parent
		if old then local list = rawget(old, "__children") for i, c in list do if c == o then table.remove(list, i) break end end end
		props.Parent = v
		if v then table.insert(rawget(v, "__children"), o) end
	elseif k == "Position" then
		local c = props.CFrame or CFrame.new(0, 0, 0)
		props.CFrame = cf(v, c.R)
	else
		props[k] = v
	end
end
function Inst.new(class)
	local o = setmetatable({ __props = { ClassName = class, Name = class, Transparency = 0, Shape = Enum.PartType.Block,
		Size = v3(4, 1, 2), Color = Color3.new(0.64, 0.64, 0.64), Material = Enum.Material.Plastic }, __children = {}, __attr = {} }, Inst)
	rawset(o, "__dead", false)
	table.insert(all, o)
	return o
end
local Instance = { new = Inst.new }

local Workspace = Inst.new("Workspace")
Workspace.Name = "Workspace"
local Terrain = Inst.new("Terrain")
Terrain.Name = "Terrain"
Terrain.Parent = Workspace
local services = { Workspace = Workspace, Lighting = Inst.new("Lighting"), ReplicatedStorage = Inst.new("ReplicatedStorage"),
	CollectionService = { AddTag = function() end, RemoveTag = function() end, HasTag = function() return false end },
	Players = { GetPlayers = function() return {} end } }
local game = { GetService = function(_, n) return services[n] or Inst.new(n) end }
local workspace = Workspace
local Shared = Inst.new("Folder")
local script = { Parent = Shared }
local task = { spawn = function(f, ...) f(...) end, defer = function(f, ...) f(...) end, wait = function() return 0 end }

local function inWorkspace(o)
	local p = o.Parent
	while p do
		if p == Workspace then return true end
		p = p.Parent
	end
	return false
end

local function fmt(n) return string.format("%.3f", n) end
-- Zeile: class|shape|mesh|px,py,pz|sx,sy,sz|R(9)|r,g,b|material|transparency
local function emit()
	local out = {}
	for _, o in all do
		local t = rawget(o, "__terrain")
		if t then
			local c, s = o.CFrame, o.Size
			table.insert(out, table.concat({ "Terrain", t, "-", fmt(c.p[1]) .. "," .. fmt(c.p[2]) .. "," .. fmt(c.p[3]),
				fmt(s[1]) .. "," .. fmt(s[2]) .. "," .. fmt(s[3]), "1,0,0,0,1,0,0,0,1", "0,0,0", o.Material.Name, "0" }, "|"))
		elseif PART[o.ClassName] and not rawget(o, "__dead") and inWorkspace(o) and o.Transparency < 1 then
			local c = o.CFrame or CFrame.new(0, 0, 0)
			local s, col = o.Size, o.Color
			local mesh = o:FindFirstChildOfClass("SpecialMesh")
			local R = c.R
			table.insert(out, table.concat({ o.ClassName, o.Shape.Name, if mesh then mesh.MeshType.Name else "-",
				fmt(c.p[1]) .. "," .. fmt(c.p[2]) .. "," .. fmt(c.p[3]), fmt(s[1]) .. "," .. fmt(s[2]) .. "," .. fmt(s[3]),
				table.concat({ fmt(R[1][1]), fmt(R[1][2]), fmt(R[1][3]), fmt(R[2][1]), fmt(R[2][2]), fmt(R[2][3]), fmt(R[3][1]), fmt(R[3][2]), fmt(R[3][3]) }, ","),
				fmt(col[1]) .. "," .. fmt(col[2]) .. "," .. fmt(col[3]), o.Material.Name, fmt(o.Transparency) }, "|"))
		end
	end
	print(table.concat(out, "\n"))
end
