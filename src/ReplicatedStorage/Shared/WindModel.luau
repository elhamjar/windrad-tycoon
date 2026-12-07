--!strict
-- WindModel: gemeinsamer Wind je Server ohne Ereignisse und Jahreszeiten (updateWind, Original Z. 1247).
-- Zufall kommt von außen (Roblox `Random` oder ein Test-Ersatz), damit Tests deterministisch sind.

local WindConfig = require(script.Parent.Config.WindConfig)

local WindModel = {}

export type State = {
	wind: number,
	target: number,
	untilTarget: number, -- s bis zum nächsten Ziel
}

function WindModel.new(): State
	return { wind = WindConfig.HOME_WIND, target = WindConfig.HOME_WIND, untilTarget = 0 }
end

function WindModel.step(state: State, dt: number, rng: Random) -- Tests reichen ein Objekt mit NextNumber() (0 ≤ x < 1) herein
	state.untilTarget -= dt
	if state.untilTarget <= 0 then
		local spread = WindConfig.TARGET_SPREAD
		state.target = math.max(0, WindConfig.HOME_WIND - spread + (rng:NextNumber() + rng:NextNumber()) * spread)
		state.untilTarget = WindConfig.TARGET_MIN_S + rng:NextNumber() * (WindConfig.TARGET_MAX_S - WindConfig.TARGET_MIN_S)
	end
	local wind = state.wind + (state.target - state.wind) * math.min(1, dt * WindConfig.APPROACH)
		+ (rng:NextNumber() - 0.5) * math.sqrt(dt) * WindConfig.GUST
	state.wind = math.clamp(wind, 0, WindConfig.WIND_MAX)
end

return WindModel
