--!strict
-- PlotLayout: Lage der Plots und das feste Aufstellraster der Turbinen. Reine Mathematik in studs.
-- Küste entlang der X-Achse bei z = 0; Land bei z < 0, Meer bei z > 0 (Wind kommt vom Meer).

local WindConfig = require(script.Parent.Config.WindConfig)

local PlotLayout = {}

-- Mitte des Plots i (1..PLOT_COUNT) an der Küstenlinie.
function PlotLayout.plotX(i: number): number
	return (i - (WindConfig.PLOT_COUNT + 1) / 2) * WindConfig.PLOT_PITCH
end

-- Lage von Turbine k (1..MAX_TURBINES) relativ zur Plotmitte: Reihe für Reihe ins Meer hinaus.
function PlotLayout.slot(k: number): (number, number)
	local col = (k - 1) % WindConfig.GRID_COLS
	local row = (k - 1) // WindConfig.GRID_COLS
	local x = (col - (WindConfig.GRID_COLS - 1) / 2) * WindConfig.GRID_SPACING_X
	return x, WindConfig.GRID_FIRST_ROW + row * WindConfig.GRID_SPACING_Z
end

-- M13: Mietauto-Stände (x, z) nördlich der Küstenstraße; Autos stehen mit der Front zur Straße (−Z).
-- Stand 1 vor dem Stadttor, dann je Plot einer 60 studs östlich der Plotmitte (zwischen den Werkshöfen).
function PlotLayout.carStands(): { { x: number, z: number } }
	local stands = { { x = 0, z = -96 } }
	for i = 1, WindConfig.PLOT_COUNT do
		table.insert(stands, { x = PlotLayout.plotX(i) + 60, z = -96 })
	end
	return stands
end

return PlotLayout
