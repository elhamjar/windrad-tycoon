--!strict
-- NpcData (M13): Bewohner von Breezeport. Server (NpcService) baut die Figuren, Client (DialogController) zeigt die
-- Dialoge. Reine Daten, keine Instanzen. Texte im Spiel auf Englisch.
-- at = { x, z }, face = Blickrichtung { dx, dz }; path = Wegpunkte { x, z } im Kreis (dann läuft die Figur).
-- Farben als { r, g, b }. hat: "hardhat" | "tophat" | "cap" | nil.
-- Dialog: Knoten mit text und choices; eine Wahl hat go (nächster Knoten) oder action:
--   "close" | "upgrades:build" | "upgrades:upkeep" | "upgrades:market" | "visit:home" | "visit:lounge".

export type Choice = { text: string, go: string?, action: string? }
export type Node = { text: string, choices: { Choice } }
export type Npc = {
	id: string,
	name: string,
	role: string,
	skin: { number },
	shirt: { number },
	pants: { number },
	hat: string?,
	at: { number },
	face: { number },
	path: { { number } }?,
	speed: number?,
	nodes: { [string]: Node },
}

local NpcData = {}

NpcData.ACTIONS = { "close", "upgrades:build", "upgrades:upkeep", "upgrades:market", "visit:home", "visit:lounge" }

local BYE: Choice = { text = "Bye!", action = "close" }

NpcData.LIST = {
	{
		id = "mayor", name = "Mayor Gale", role = "Mayor of Breezeport", hat = "tophat",
		skin = { 232, 190, 160 }, shirt = { 40, 60, 110 }, pants = { 40, 44, 52 },
		at = { 8, -148 }, face = { 0, 1 },
		nodes = {
			start = { text = "Welcome to Breezeport! Every light in this town runs on wind from the parks along the coast.", choices = {
				{ text = "What should I do first?", go = "first" }, { text = "What's in town?", go = "town" }, BYE } },
			first = { text = "Claim a plot on the coast, buy turbines and keep them spinning. When one breaks, repair it before it eats your profits.", choices = {
				{ text = "And then?", go = "next" }, { text = "Thanks!", action = "close" } } },
			next = { text = "Spend your earnings at the Upgrade Market right here. Bigger rotors, stronger generators, taller towers – it all adds up.", choices = {
				{ text = "Open the market", action = "upgrades:build" }, BYE } },
			town = { text = "Market hall to the west, stalls to the east, the old mill in the park behind me. Cars are free at the rental stands by the coast road.", choices = {
				{ text = "Take me to my park", action = "visit:home" }, BYE } },
		},
	},
	{
		id = "marta", name = "Marta", role = "Upgrade Market", skin = { 198, 150, 120 }, shirt = { 38, 198, 178 }, pants = { 60, 64, 72 },
		at = { -40.5, -166 }, face = { 1, 0 },
		nodes = {
			start = { text = "Hi there! Rotors, generators, towers, cables – what are we upgrading today?", choices = {
				{ text = "Show me the upgrades", action = "upgrades:build" }, { text = "Any advice?", go = "tip" }, { text = "Just looking.", action = "close" } } },
			tip = { text = "Upgrade the rotor early: it catches more wind at every speed. Cables start to matter once your park gets big.", choices = {
				{ text = "Show me the upgrades", action = "upgrades:build" }, { text = "Thanks!", action = "close" } } },
		},
	},
	{
		id = "rusty", name = "Rusty", role = "Repair Depot", hat = "cap", skin = { 240, 200, 170 }, shirt = { 226, 84, 84 }, pants = { 50, 60, 90 },
		at = { 42.5, -160 }, face = { -1, 0 },
		nodes = {
			start = { text = "Salt, storms and seagulls – turbines don't stay pretty for long.", choices = {
				{ text = "How do I keep them running?", go = "keep" }, { text = "Show upkeep upgrades", action = "upgrades:upkeep" }, BYE } },
			keep = { text = "Repair broken turbines fast and add service ships. A maintenance contract does the boring work for you, and insurance helps when a storm gets nasty.", choices = {
				{ text = "Show upkeep upgrades", action = "upgrades:upkeep" }, { text = "Got it!", action = "close" } } },
		},
	},
	{
		id = "penny", name = "Penny", role = "Power Exchange", skin = { 150, 104, 80 }, shirt = { 240, 200, 70 }, pants = { 70, 70, 80 },
		at = { 42.5, -182 }, face = { -1, 0 },
		nodes = {
			start = { text = "Power prices change every day. Sell smart and the same wind earns you more.", choices = {
				{ text = "How does it work?", go = "how" }, { text = "Open the market", action = "upgrades:market" }, BYE } },
			how = { text = "Sign a power contract when the offer looks good, store energy in batteries, and turn spare power into hydrogen to sell later.", choices = {
				{ text = "Open the market", action = "upgrades:market" }, { text = "Thanks!", action = "close" } } },
		},
	},
	{
		id = "henk", name = "Old Henk", role = "Miller", hat = "cap", skin = { 236, 196, 168 }, shirt = { 236, 226, 206 }, pants = { 96, 80, 60 },
		at = { 5, -258 }, face = { 0, 1 },
		nodes = {
			start = { text = "This mill ground flour for a hundred years before your turbines showed up. Same wind, new tricks.", choices = {
				{ text = "Tell me about the mill", go = "mill" }, { text = "Do you like the turbines?", go = "like" }, BYE } },
			mill = { text = "Four sails, a cap that turns into the wind, and a lot of patience. One modern turbine makes more power in a minute than this mill did in a week.", choices = {
				{ text = "Do you like the turbines?", go = "like" }, BYE } },
			like = { text = "Honestly? They're quieter than my old millstones. And they paid for the new roof on the bakery.", choices = {
				{ text = "Ha! See you, Henk.", action = "close" } } },
		},
	},
	{
		id = "skye", name = "Skye", role = "Kid with a pinwheel", skin = { 224, 172, 140 }, shirt = { 240, 150, 60 }, pants = { 86, 142, 196 },
		at = { -20, -245 }, face = { 1, 0 }, speed = 9,
		path = { { -20, -245 }, { 20, -245 }, { 40, -250 }, { 42, -292 }, { 20, -300 }, { -20, -300 }, { -42, -292 }, { -46, -255 } },
		nodes = {
			start = { text = "Look at my pinwheel! It spins faster when the wind comes from the sea!", choices = {
				{ text = "Where does the wind come from?", go = "wind" }, { text = "Bye, Skye!", action = "close" } } },
			wind = { text = "Always the sea! That's why all the parks are on the coast. In a big storm the turbines stop to stay safe – my mom says so.", choices = {
				{ text = "Smart kid.", action = "close" } } },
		},
	},
	{
		id = "jo", name = "Engineer Jo", role = "Field Engineer", hat = "hardhat", skin = { 120, 84, 64 }, shirt = { 240, 120, 40 }, pants = { 50, 56, 66 },
		at = { 10, -356 }, face = { 0, 1 },
		nodes = {
			start = { text = "Hard hat zone! Just kidding. Want some tips from the field?", choices = {
				{ text = "Yes, please", go = "tips1" }, BYE } },
			tips1 = { text = "Storms bring big money – and big damage. Above cut-out speed the turbines shut down to protect themselves.", choices = {
				{ text = "More tips", go = "tips2" }, { text = "Thanks!", action = "close" } } },
			tips2 = { text = "Hire managers so your park builds and repairs while you're busy. When you max out, repowering gives you a fresh start with a bonus.", choices = {
				{ text = "Thanks, Jo!", action = "close" } } },
		},
	},
	{
		id = "tom", name = "Taxi Tom", role = "Car Rental", hat = "cap", skin = { 250, 214, 186 }, shirt = { 240, 200, 70 }, pants = { 40, 44, 52 },
		at = { -11, -93 }, face = { 0, -1 },
		nodes = {
			start = { text = "Need a ride? Grab a car at the stand – free for everyone in Breezeport. Or I can drop you off somewhere.", choices = {
				{ text = "Take me to my park", action = "visit:home" }, { text = "Take me to the AFK Lounge", action = "visit:lounge" },
				{ text = "How do I drive?", go = "drive" }, { text = "No thanks", action = "close" } } },
			drive = { text = "W and S for gas and brake, A and D to steer, Space to hop out. On a phone, use the stick. Don't drive into the sea!", choices = {
				{ text = "Got it!", action = "close" } } },
		},
	},
	{
		id = "breeze", name = "Breeze", role = "Jogger", skin = { 200, 150, 110 }, shirt = { 38, 198, 178 }, pants = { 30, 30, 36 },
		at = { 68.5, -117 }, face = { 0, -1 }, speed = 14,
		path = { { 68.5, -117 }, { 68.5, -211.5 }, { 199.5, -211.5 }, { 199.5, -117 } },
		nodes = {
			start = { text = "*huff* Can't stop... gotta beat... my record!", choices = {
				{ text = "Any tips?", go = "tip" }, { text = "Go, go, go!", action = "close" } } },
			tip = { text = "Need a break? Stand in the AFK Lounge... the treadmills pay a bonus! *huff*", choices = {
				{ text = "Thanks!", action = "close" } } },
		},
	},
	{
		id = "nell", name = "Nell", role = "Neighbor", skin = { 236, 200, 176 }, shirt = { 130, 110, 190 }, pants = { 90, 96, 110 },
		at = { -68.5, -224.5 }, face = { -1, 0 }, speed = 7,
		path = { { -68.5, -224.5 }, { -199.5, -224.5 }, { -199.5, -319.5 }, { -68.5, -319.5 } },
		nodes = {
			start = { text = "Oh, hello! I walk this block every day – best view of the hills and the big turbines.", choices = {
				{ text = "Anything new in town?", go = "news" }, BYE } },
			news = { text = "Everyone's chasing the server goal together. When the whole town earns enough, everybody gets a bonus!", choices = {
				{ text = "Nice!", action = "close" } } },
		},
	},
} :: { Npc }

function NpcData.get(id: string): Npc?
	for _, npc in NpcData.LIST do
		if npc.id == id then
			return npc
		end
	end
	return nil
end

return NpcData
