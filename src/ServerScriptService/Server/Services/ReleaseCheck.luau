--!strict
-- M9: Prüfliste vor der Veröffentlichung (reine Logik, offline getestet). Main ruft sie nur in Studio auf
-- und schreibt jeden Treffer als Warnung ins Output. Was nur im Creator Dashboard geht, steht in der Testliste.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local WindConfig = require(Shared.Config.WindConfig)

local ReleaseCheck = {}

export type State = { maxPlayers: number, httpEnabled: boolean? }

function ReleaseCheck.issues(state: State): { string }
	local out = {}
	if state.maxPlayers ~= WindConfig.PLOT_COUNT then
		table.insert(out, ("Max Players is %d, the map has %d plots"):format(state.maxPlayers, WindConfig.PLOT_COUNT))
	end
	if state.httpEnabled == true then
		table.insert(out, "HttpEnabled is on; the game does not need it")
	end
	if WindConfig.SKIN_PASS_ID == 0 then
		table.insert(out, "SKIN_PASS_ID is 0: Paint Shop pass and its skins are hidden")
	end
	local missing = 0
	for _, s in WindConfig.SITES do
		if s.placeId == 0 then
			missing += 1
		end
	end
	if missing > 0 then
		table.insert(out, ("%d of %d sites have no place ID: travel stays in this server"):format(missing, #WindConfig.SITES))
	end
	return out
end

return ReleaseCheck
