-- Nachbildung der Roblox-Umgebung für die Offline-Tests. run_tests.sh hängt dahinter die Module
-- als Lader-Funktionen (__loaders.X) und dann _cases.luau.
local Shared = {}
local game = { GetService = function() return { WaitForChild = function() return Shared end } end }
local script = { Parent = Shared }
local __mods = {}
local __loaders = {}
local Color3 = { fromRGB = function(r, g, b) return { r, g, b } end } -- nur für WindConfig.SKINS

-- Deterministischer Ersatz für Roblox `Random` (LCG), nur NextNumber() wie von WindModel genutzt.
local function newRng(seed)
	local s = seed % 2147483647
	return {
		NextNumber = function(_self)
			s = (s * 48271) % 2147483647
			return s / 2147483647
		end,
	}
end
