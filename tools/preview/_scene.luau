-- Szene für die Vorschau: Welt bauen, Plots 4 und 5 voll ausgebaut mit 32 Turbinen, Plot 6 mit 8.
__mods.WindConfig = __loaders.WindConfig()
Shared.Config = { WindConfig = __mods.WindConfig }
__mods.PlotLayout = __loaders.PlotLayout()
__mods.TurbineBuilder = __loaders.TurbineBuilder()
__mods.CarBuilder = __loaders.CarBuilder()
__mods.TownBuilder = __loaders.TownBuilder()
__mods.WorldBuilder = __loaders.WorldBuilder()
__mods.ParkVisuals = __loaders.ParkVisuals()
local plots = __mods.WorldBuilder.build()
for i, n in { [4] = 32, [5] = 32, [6] = 8 } do
	local plot = plots[i]
	__mods.ParkVisuals.sync(plot, { cable = 8, pv = 5, bat = 5, ely = 3, port = 3, heli = 1 })
	local px = __mods.PlotLayout.plotX(i)
	for k = 1, n do
		local x, z = __mods.PlotLayout.slot(k)
		__mods.TurbineBuilder.build(k, CFrame.new(px + x, 0, z), plot:FindFirstChild("Turbines"))
	end
end
emit()
