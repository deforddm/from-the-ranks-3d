class_name DB
extends RefCounted
## The squad, the foes, the Deck and the battle grounds of Book One's prologue,
## carried over from From the Ranks (src/014_data.js and src/039_prologue.js).

const SQUAD_ORDER := ["sgt", "brisk", "kettle", "tuft", "ohl"]

const TPL := {
	"sgt": {"name": "", "role": "Sergeant", "col": Color("#d6a24a"), "hp": 22, "ac": 14, "atk": 4, "dmg": [1, 8, 2], "rng": 1, "mv": 4, "init": 1,
		"st": {"might": 2, "wits": 2, "guile": 1}, "ab": ["rally", "shove"], "god": "Fener",
		"origin": "Unta, Quon Tali", "age": 34,
		"bio": "Eleven years in the marines, three of them under Dujek. Knows which orders to follow slowly and which to follow at a run, and has never once confused the two in front of an officer.",
		"gear": ["Malazan longsword, notched twice", "A knife nobody has seen drawn", "Pay ledger, waterproofed", "Second Army whistle, no longer used"],
		"kit": {"skin": Color("#c99a78"), "hair": Color("#3a2a1e"), "cloth": Color("#5a4632"), "trim": Color("#d6a24a"), "helm": "cap", "weapon": "sword", "shield": true, "build": 1.0}},
	"brisk": {"name": "Brisk", "role": "Corporal · Heavy infantry", "col": Color("#cfc6b4"), "hp": 26, "ac": 16, "atk": 4, "dmg": [1, 8, 2], "rng": 1, "mv": 3, "init": 0,
		"st": {"might": 3, "wits": 0, "guile": 0}, "ab": ["bash"], "god": "Hood",
		"origin": "Cawn, Quon Tali", "age": 29,
		"bio": "Heavy infantry turned marine, which she considers a demotion in everything but pay. Believes in shields, rations, and very little else. Says fewer words in a week than Kettle does before breakfast.",
		"gear": ["Short spear, iron-shod", "Rimmed shield that has stopped more than spears", "A letter from Tav, three years old, sealed", "Hardtack, an unreasonable quantity"],
		"kit": {"skin": Color("#b98a66"), "hair": Color("#5b3f28"), "cloth": Color("#6b6152"), "trim": Color("#cfc6b4"), "helm": "full", "weapon": "spear", "shield": true, "build": 1.15}},
	"kettle": {"name": "Kettle", "role": "Sapper · Moranth munitions", "col": Color("#e07a45"), "hp": 16, "ac": 13, "atk": 3, "dmg": [1, 8, 0], "rng": 5, "mv": 4, "init": 2,
		"st": {"might": 1, "wits": 2, "guile": 2}, "ab": ["sharper", "burner", "cusser"], "god": "Oponn",
		"origin": "Falar, the Strike Isles", "age": 26,
		"bio": "Falari, red-haired under the soot, with the sapper's habit of standing a little too close to things that are about to explode. Counts munitions the way priests count prayers, and with the same expression.",
		"gear": ["Heavy crossbow with a munitions cradle", "Munitions ledger, every one accounted for", "A stoppered phial of acid, carried upright", "A spoon she will not explain"],
		"kit": {"skin": Color("#e2b494"), "hair": Color("#a8401c"), "cloth": Color("#5d3a26"), "trim": Color("#e07a45"), "helm": "none", "weapon": "crossbow", "shield": false, "build": 0.9}},
	"tuft": {"name": "Tuft", "role": "Squad mage · Meanas", "col": Color("#a08de0"), "hp": 14, "ac": 12, "atk": 4, "dmg": [1, 6, 1], "rng": 4, "mv": 4, "init": 1,
		"st": {"might": 0, "wits": 2, "guile": 3}, "ab": ["lash", "phantom", "mockra"], "magic": true, "god": "Shadowthrone",
		"origin": "Malaz City, the Mouse Quarter", "age": 19,
		"bio": "Shadow-lash at range, illusions up close, and a battered Deck of Dragons in her sleeve that she reads when she thinks no one is watching, which is a thing a Meanas mage should be better at judging.",
		"gear": ["Deck of Dragons, wooden cards, the paint worn from the House of Shadow", "A grey ribbon", "A cadre badge she does not wear"],
		"kit": {"skin": Color("#d9b8a0"), "hair": Color("#1e1a1c"), "cloth": Color("#55545a"), "trim": Color("#a08de0"), "helm": "hood", "weapon": "none", "shield": false, "build": 0.82}},
	"ohl": {"name": "Ohl", "role": "Healer · Denul", "col": Color("#7fb394"), "hp": 16, "ac": 13, "atk": 2, "dmg": [1, 6, 0], "rng": 1, "mv": 4, "init": 0,
		"st": {"might": 1, "wits": 3, "guile": 0}, "ab": ["mend", "wash"], "magic": true, "god": "Soliel",
		"origin": "Ehrlitan, Seven Cities", "age": 58,
		"bio": "Old and patient, out of Seven Cities. Says Denul is less a warren than a standing argument with Hood, and that he is losing it one soldier at a time, but slowly.",
		"gear": ["A cudgel he calls a walking stick", "The list. Oilcloth. Two hundred and eleven names", "Tea, and the means to make it anywhere"],
		"kit": {"skin": Color("#8a6247"), "hair": Color("#cfc8bb"), "cloth": Color("#8c8270"), "trim": Color("#7fb394"), "helm": "none", "weapon": "club", "shield": false, "build": 0.95, "beard": true}},
}

const FOES := {
	"deserter": {"name": "Deserter", "hp": 11, "ac": 12, "atk": 3, "dmg": [1, 6, 1], "rng": 1, "mv": 4, "init": 1, "verb": "hacks at",
		"kit": {"skin": Color("#b48a6a"), "hair": Color("#2e241c"), "cloth": Color("#4a4136"), "trim": Color("#7d6a52"), "helm": "cap", "weapon": "sword", "shield": false, "build": 1.0}},
	"xbow": {"name": "Deserter crossbow", "hp": 8, "ac": 11, "atk": 3, "dmg": [1, 8, 0], "rng": 5, "mv": 3, "init": 2, "verb": "shoots at",
		"kit": {"skin": Color("#c49878"), "hair": Color("#40301f"), "cloth": Color("#463c30"), "trim": Color("#6a5a44"), "helm": "none", "weapon": "crossbow", "shield": false, "build": 0.95}},
	"moreau": {"name": "Moreau", "hp": 18, "ac": 14, "atk": 4, "dmg": [1, 8, 2], "rng": 1, "mv": 4, "init": 2, "verb": "cuts at", "leader": true,
		"kit": {"skin": Color("#a8836a"), "hair": Color("#8d8a86"), "cloth": Color("#3e3a34"), "trim": Color("#9a8f80"), "helm": "full", "weapon": "sword", "shield": true, "build": 1.08}},
	"shade": {"name": "Shade", "hp": 7, "ac": 13, "atk": 3, "dmg": [1, 6, 0], "rng": 1, "mv": 5, "init": 3, "verb": "claws at", "shade": true},
	"stone": {"name": "The Stonebound", "hp": 48, "ac": 14, "atk": 5, "dmg": [2, 6, 2], "rng": 1, "mv": 3, "init": 0, "boss": true, "verb": "hammers", "stone": true},
}

const CARDS := {
	"oponn": {"name": "Oponn, the Twins", "house": "Unaligned", "hue": Color("#e8c073"),
		"txt": "The jesters of chance, back to back. \"The Lady's pulling,\" Tuft says. \"For now.\"", "fx": "+1 to your squad's attacks, throws and skill checks this chapter."},
	"obelisk": {"name": "Obelisk", "house": "Unaligned", "hue": Color("#bdb3a3"),
		"txt": "A standing stone, unaligned and older than anyone's gods. \"Something endures,\" Tuft says, as if that were good news.", "fx": "+4 maximum health for every squadmate this chapter."},
	"knight": {"name": "Knight of High House Dark", "house": "High House Dark", "hue": Color("#7d7fc9"),
		"txt": "A tall figure with a black sword, turned away. Tuft puts the card back fast. \"He's watching the city. Not us. Probably.\"", "fx": "Enemies take −1 to hit this chapter."},
	"assassin": {"name": "Assassin of High House Shadow", "house": "High House Shadow", "hue": Color("#9a86e0"),
		"txt": "A figure half in shadow, rope and knives. Tuft grins for the first time in days.", "fx": "Your squad lands critical hits on 19–20."},
	"sceptre": {"name": "Sceptre", "house": "Unaligned", "hue": Color("#bdb3a3"), "txt": "A rod of office, tilted, with nobody's hand on it.", "fx": "None. It refuses her."},
	"orb": {"name": "Orb", "house": "Unaligned", "hue": Color("#bdb3a3"), "txt": "A grey sphere hanging in the dark, with a point of light in it that isn't the lamp's.", "fx": "None. It refuses her."},
	"herald": {"name": "Herald of High House Death", "house": "High House Death", "hue": Color("#9fb0a8"), "txt": "A gaunt figure in a hooded robe, a staff of bone.", "fx": ""},
}

## Battle grounds, read top row first: '#' is rock, '.' open floor. Party and foes are [x, y]
## with y counted from the top row, as in the web game.
const BATTLES := {
	"deserters": {"title": "North sapper tunnel", "warren_text": "Warrens steady down here.", "warren": {"meanas": 1.0, "denul": 1.0}, "music": "battle", "light": "lamp",
		"map": ["..#..#..", "........", ".##....#", "........", "...##...", "........", "#.......", "..#..##.", "........", "........"],
		"party": [[3, 8], [4, 8], [2, 9], [5, 9], [3, 9]],
		"foes": [["deserter", 1, 1], ["deserter", 4, 1], ["deserter", 6, 1], ["xbow", 3, 0]], "xp": 100,
		"pre_text": "The timber they were prying at comes down the rest of the way, and the dust comes off every beam with it: nobody shoots into or out of their end of the tunnel until it settles. The bang goes on without it, down the tunnel and round the bend, further than anyone meant it to.",
		"stage2": {"title": "The officers' gallery",
			"map": ["#..##..#", "#......#", "#.#..#.#", "#......#", "#.#..#.#", "#......#", "#.#..#.#", "#......#", "##....##", "#......."],
			"party": [[3, 8], [4, 8], [2, 9], [5, 9], [3, 9]],
			"foes": [["moreau", 3, 1], ["deserter", 1, 3], ["xbow", 5, 0]],
			"waves": [{"round": 2, "foes": [["deserter", 7, 9]], "text": "One of them has come round by the old sapper crawl. He is behind you."}], "xp": 50}},
	"stone": {"title": "The drowned stretch", "warren_text": "Kurald Galain pools here · Meanas stirs · Denul thins", "warren": {"meanas": 1.3, "denul": 0.8}, "dark": true, "music": "dark", "light": "dark",
		"map": ["##....##", "##....##", "........", "##....##", "##.#..##", "##....##", "........", "##....##", "##....##", "##....##"],
		"party": [[3, 8], [4, 8], [2, 9], [5, 9], [4, 9]],
		"foes": [["shade", 2, 0], ["shade", 5, 1], ["shade", 3, 3]],
		"waves": [{"round": 2, "foes": [["shade", 0, 6], ["shade", 7, 6]], "text": "The dark comes out of the side passages, low, on both flanks."}], "xp": 50,
		"stage2": {"title": "Collapsed junction", "warren_text": "Kurald Galain seeps in · Meanas surges · Denul falters", "warren": {"meanas": 1.5, "denul": 0.6},
			"map": ["#......#", "..#..#..", "........", "........", ".#....#.", "........", "...##...", "........", "........", "#......#"],
			"party": [[3, 8], [4, 8], [2, 9], [5, 9], [4, 9]],
			"foes": [["stone", 3, 2], ["shade", 1, 3], ["shade", 6, 3]], "xp": 150}},
}

const LEVELS := [0, 100, 250, 450, 700, 1000, 1400, 1900]

const DIFFS := {
	"story": {"name": "Story", "dc": -2, "foe_hp": 0.75, "foe_atk": -1, "desc": "For the story. Fights forgive a great deal."},
	"soldier": {"name": "Soldier", "dc": 0, "foe_hp": 1.0, "foe_atk": 0, "desc": "As the Fourth would know it. A fight can still go wrong."},
	"bridgeburner": {"name": "Bridgeburner", "dc": 1, "foe_hp": 1.25, "foe_atk": 1, "desc": "Short, ugly and exhausting. Let it show its teeth."},
}

## When the whole squad goes down, the most loyal squadmate's god may answer.
const GODS := {
	"Hood": {"line": "A cold hand closes on Brisk's shoulder and lets go. Not yet, it says. The line goes on.", "boon": "Hood's patience: +2 armour."},
	"Oponn": {"line": "Somewhere a coin spins and lands on its edge. Kettle laughs, which is not the right thing to do, and it works.", "boon": "The Lady's pull: +2 to hit."},
	"Shadowthrone": {"line": "A Hound lies across Tuft's legs for a moment, heavy as a door. When it goes, the dark has decided to like her. She says, later, that it was polite.", "boon": "Shadow's favour: foes −2 to hit."},
	"Soliel": {"line": "Ohl argues with Hood aloud, in Ehrlii, and for once he wins the point.", "boon": "Soliel's mercy: everyone up with full health."},
	"Fener": {"line": "The ground shakes once under the Sergeant's boots, like a hoof coming down.", "boon": "Fener's tread: +2 damage."},
}

static func card_deal(pool: Array) -> String:
	return pool[randi() % pool.size()]
