--!strict
-- WindModel: gemeinsames Wetter je Server (updateWind/updateEvents/pickKind/dayPrice, Original Z. 1006, 1204–1253).
-- * step: Grundwind ohne Ereignisse (state.wind). Ihn nutzen auch Parks, die Ereignisse noch nicht treffen.
-- * stepEvents: Ereignisplan mit Vorhersage (nextKind im Voraus) und Ereigniswind (state.live).
-- * hourAt/dayPrice: Spieluhr und Strompreis-Faktor.
-- Ohne Jahreszeiten. Zufall kommt von außen (Roblox `Random` oder ein Test-Ersatz), damit Tests deterministisch sind.

local WindConfig = require(script.Parent.Config.WindConfig)

local WindModel = {}

export type Kind = "defect" | "storm" | "calm" | "none"

export type State = {
	wind: number, -- Grundwind
	target: number,
	untilTarget: number, -- s bis zum nächsten Ziel
	live: number, -- Wind mit Ereignis (ohne Ereignis folgt er dem Grundwind)
	offset: number, -- live − wind nach einem Ereignis, klingt ab
	event: Kind?, -- laufendes Ereignis mit Dauer (storm/calm)
	eventLeft: number,
	eventTarget: number,
	nextKind: Kind, -- Vorhersage
	untilEvent: number,
}

local KINDS: { Kind } = { "defect", "storm", "calm", "none" }

local function between(rng: Random, range: { number }): number
	return range[1] + rng:NextNumber() * (range[2] - range[1])
end

-- Gewichtete Auswahl (pickKind), ohne Jahreszeiten und Standortfaktoren (Cuxhaven: alle 1).
function WindModel.pickKind(rng: Random): Kind
	local total = 0
	for _, kind in KINDS do
		total += WindConfig.EVENT_WEIGHTS[kind]
	end
	local r = rng:NextNumber() * total
	for _, kind in KINDS do
		r -= WindConfig.EVENT_WEIGHTS[kind]
		if r < 0 then
			return kind :: Kind
		end
	end
	return "none"
end

function WindModel.new(rng: Random): State
	return {
		wind = WindConfig.HOME_WIND,
		target = WindConfig.HOME_WIND,
		untilTarget = 0,
		live = WindConfig.HOME_WIND,
		offset = 0,
		event = nil,
		eventLeft = 0,
		eventTarget = 0,
		nextKind = WindModel.pickKind(rng),
		untilEvent = WindConfig.EVENT_FIRST_S,
	}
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

-- Nach step aufrufen. Liefert das Ereignis, das in diesem Schritt fällig wurde (auch defect), sonst nil.
-- Ein Sturm/eine Flaute startet nicht, solange schon ein Ereignis läuft (wie im Original).
function WindModel.stepEvents(state: State, dt: number, rng: Random): Kind?
	if state.event then
		state.eventLeft -= dt
		if state.eventLeft <= 0 then
			state.event, state.eventLeft = nil, 0
		end
	end
	local fired: Kind? = nil
	state.untilEvent -= dt
	if state.untilEvent <= 0 then
		local kind: Kind = state.nextKind
		state.nextKind = WindModel.pickKind(rng)
		state.untilEvent = between(rng, { WindConfig.EVENT_MIN_S, WindConfig.EVENT_MAX_S })
		if kind == "defect" then
			fired = "defect"
		elseif kind ~= "none" and not state.event then
			state.event = kind :: Kind -- Narrowing macht sonst string daraus
			state.eventLeft = between(rng, WindConfig.EVENT_DUR[kind])
			state.eventTarget = between(rng, WindConfig.EVENT_WIND[kind])
			fired = kind :: Kind
		end
	end
	-- Ereigniswind: nähert sich dem Ereignisziel (mit Böen), danach wieder dem Grundwind
	if state.event then
		local live = state.live + (state.eventTarget - state.live) * math.min(1, dt * WindConfig.APPROACH)
			+ (rng:NextNumber() - 0.5) * math.sqrt(dt) * WindConfig.GUST
		state.live = math.clamp(live, 0, WindConfig.WIND_MAX)
		state.offset = state.live - state.wind
	else
		-- Abstand zum Grundwind klingt ab; der Grundwind bewegt sich weiter, live = wind + Abstand
		local offset = state.offset * (1 - math.min(1, dt * WindConfig.APPROACH))
		state.offset = if math.abs(offset) < 0.1 then 0 else offset
		state.live = math.clamp(state.wind + state.offset, 0, WindConfig.WIND_MAX)
	end
	return fired
end

-- Vorhersage wie im Original: nur Sturm/Flaute, nur ohne laufendes Ereignis, FORECAST_S (mit LiDAR: window) vorher.
function WindModel.forecast(state: State, window: number?): (Kind?, number)
	if state.event == nil and (state.nextKind == "storm" or state.nextKind == "calm")
		and state.untilEvent <= (window or WindConfig.FORECAST_S) then
		return state.nextKind, math.max(0, math.ceil(state.untilEvent))
	end
	return nil, 0
end

-- Spielstunde 0..24 aus einer Zeit in Sekunden (Server-Uhr, für alle gleich).
function WindModel.hourAt(t: number): number
	return (t / WindConfig.HOUR_S) % 24
end

-- Strompreis-Faktor zur Stunde h, linear zwischen den vollen Stunden (dayPrice).
function WindModel.dayPrice(h: number): number
	local curve = WindConfig.PRICE_CURVE
	local hour = h % 24
	local i = math.floor(hour)
	local a, b = curve[i + 1], curve[(i + 1) % 24 + 1]
	return a + (b - a) * (hour - i)
end

return WindModel
