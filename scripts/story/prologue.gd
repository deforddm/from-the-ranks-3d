class_name Prologue
extends RefCounted
## Book One, prologue: Tattersail's job in the tunnels under Pale. Carried over from From the Ranks
## (src/039_prologue.js), node for node. A node is built when it is shown, so its text can read the
## last roll (who rolled, and how it went) and the flags the playthrough has set.
##
## A node: {sp, scene, txt, ch, fx, card, after}. A choice: {t, go, req, fx, tag, check:[stat, dc, only],
## edges, near, clean, fumble, fail, trick}. go is a node id, a Dictionary action for main.gd
## ({do: battle|explore|cards|finish}), or empty to close the conversation.

func f(k: String) -> Variant:
	return Game.f(k)

func fs(k: String, v: Variant = 1) -> void:
	Game.fset(k, v)

func roll_who() -> String:
	return str(Game.last_roll.get("who", ""))

## text that depends on who rolled: by({"tuft": "...", "_": "..."})
func by(m: Dictionary) -> String:
	var w := roll_who()
	if w != "" and m.has(w):
		return m[w]
	return m.get("_", "")

func sq(id: String) -> bool:
	return Game.in_squad(id)

func you(id: String) -> String:
	return "you" if id == "" or id == "sgt" else Game.name_of(id)

func your(id: String) -> String:
	return "your" if id == "" or id == "sgt" else Game.name_of(id) + "'s"

func flag_who(k: String) -> String:
	var w = Game.f(k)
	if typeof(w) == TYPE_STRING and DB.TPL.has(w) and sq(w):
		return w
	return ""

# ------------------------------------------------------------------ the tent

func tat_rest() -> Array:
	var c: Array = [{"t": "\"We'll bring it back.\"", "go": "tat_end"}]
	if not f("askedJ"):
		c.append({"t": "Ask what's actually in the journal.", "check": ["wits", 12], "fx": func(): fs("askedJ"),
			"near": {"t": "She answers. Then she reties the oilcloth on a bundle of her own, slowly, three turns and a tuck, so you can watch how it's done. She will know if Varrow's has been opened.", "fx": func(): fs("p_tatKnots")},
			"clean": {"t": "\"Look at the dates,\" she adds, almost to herself. \"Not the words. The dates.\"", "fx": func(): fs("p_tatDates")},
			"go": "tat_wits_ok", "fail": "tat_wits_fail"})
	if not f("p_foldTried"):
		c.append({"t": "Watch her hands as she folds a bad card back into the spread.", "check": ["wits", 15], "trick": "fold", "fx": func(): fs("p_foldTried"),
			"edges": func(id): return [["a Deck of her own, up her sleeve", 1]] if id == "tuft" else [],
			"go": "p_fold_ok", "fail": "p_fold_fail"})
	if not f("paid"):
		c.append({"t": "\"Tunnels under a fallen city. That's the kind of job that fills pits.\"", "fx": func(): fs("paid"), "go": "tat_pay"})
	return c

func node(id: String) -> Dictionary:
	match id:
		"intro_tat":
			return {"sp": "Tattersail · cadre mage", "scene": "tent", "card": ["orb", true], "ch": tat_rest(), "txt":
"""The tent smells of candle smoke and wet canvas. The mage doesn't look up from the cards laid out across her camp table.

"Sergeant {sgt}. Not a Bridgeburner. Good. The Bridgeburners have enough people watching them."

"Varrow was cadre. He went into the sapper tunnels under the north quarter the night before the assault, and when the sky came down, the tunnels came down with it. Nobody has gone back for him." She turns a card and doesn't like it. "He carried a satchel. His journal is in it. I want it brought to me. To *me*, Sergeant, and to no one who asks nicely along the way.\""""}
		"tat_wits_ok":
			return {"sp": "Tattersail", "scene": "tent", "ch": tat_rest(), "fx": func(): fs("knowStakes"), "txt":
				by({"ohl": "Ohl asks it, gently, the way he asks a man where it hurts when he already knows.",
					"tuft": "Tuft asks it, from just inside the flap, in the flat cadre way of asking that isn't quite a question.",
					"kettle": "\"Is it maps?\" Kettle asks. \"Tell me it's maps. I'm good with maps.\"",
					"sgt": "You ask it.", "_": "{who} asks it."})
				+ "\n\nShe studies " + by({"sgt": "you", "_": "{who}"}) + " over the cards, long enough to decide something." + by({"tuft": " Longer than she has looked at anyone else in the tent.", "_": ""})
				+ "\n\n\"Timing. Who ordered what, and when, the night the Second died. Varrow was a careful man. He wrote things down.\"\n\n"
				+ by({"tuft": "Tuft, having asked, has gone very still.", "_": "Behind you, Tuft has gone very still."})}
		"tat_wits_fail":
			return {"sp": "Tattersail", "scene": "tent", "ch": tat_rest(), "fx": func(): fs("p_tatKnots"), "txt":
				by({"ohl": "Ohl asks it, gently. It comes out sounding like a diagnosis, and she doesn't care for it.",
					"tuft": "Tuft asks it, from the flap, too quietly and too exactly, the way the cadre ask.",
					"kettle": "\"Is it maps?\" Kettle asks. \"Tell me it's maps.\" It is the wrong question in the wrong tent.",
					"sgt": "You ask it, and hear it come out as curiosity, which is the wrong thing to bring into a cadre tent.",
					"_": "{who} asks it, and it comes out as curiosity, which is the wrong thing to bring into a cadre tent."})
				+ "\n\n\"Paper, Sergeant. It's full of paper.\" She takes a strip of oilcloth off the table and ties it round a bundle of her own without hurrying: three turns and a tuck. \"Varrow's satchel is tied like that. I'll know if it's been opened.\"\n\nThe cards offer you nothing more, and neither does she."}
		"p_fold_ok":
			return {"sp": "Tattersail", "scene": "tent", "ch": tat_rest(), "txt":
				"She turns another card, and doesn't like that one either, and her fingers take it back into the spread so smoothly that you'd swear it never came up. Another comes up in its place. She likes it no better.\n\n"
				+ by({"tuft": "Tuft has been watching her hands, not the cards. Later, in the lee of Pell's wagon, she does it once with her own Deck, badly, and then again, not badly. \"It lets her,\" she says, to the cards. \"It might let me. Sometimes.\"",
					"ohl": "Ohl has been watching her hands the way he watches a surgeon's, for the moment the knife goes in. \"It's a stitch,\" he says later, outside, pleased with himself. \"Under, over, and the cut never shows. I'll show the child. She'll pretend she knew.\"",
					"kettle": "Kettle has been watching her hands the way she watches a timer. \"That's a *palm*,\" she breathes, outside, delighted. \"A card-sharp's palm. A cadre mage.\" She makes Tuft let her try it in the lee of Pell's wagon, until Tuft takes the Deck back and does it herself, properly, to make her stop.",
					"sgt": "You've been watching her hands, not the cards. Under, over, and the turned card is simply not there any more. You think you could do it, if a card ever came up that you couldn't live with. You think Tuft could do it better.",
					"_": "{who} has been watching her hands, not the cards. Under, over, and the turned card is simply not there any more."})
				+ "\n\n\"Don't stare, Sergeant.\" She lays the next card. \"It's the only trick the cadre teach, and we don't teach it. The Deck lets me. Mostly. It may not let you.\""}
		"p_fold_fail":
			return {"sp": "Tattersail", "scene": "tent", "ch": tat_rest(), "fx": func(): fs("p_foldFail"), "txt":
				"She turns another card, doesn't like it, and it goes back into the spread under " + by({"sgt": "your", "_": "{who}'s"}) + " eyes without ever seeming to move. Another comes up.\n\nShe lays one hand flat over the cards and keeps it there. \"Don't watch the Deck do that,\" she says, not unkindly. \"It notices. They talk to each other, Decks.\""
				+ ("\n\nIn the flap, Tuft pulls her sleeve down over her own." if sq("tuft") else "")}
		"tat_pay":
			return {"sp": "Tattersail", "scene": "tent", "ch": tat_rest(), "fx": _pay, "txt":
				"\"It is exactly that kind of job.\" A purse lands on the table beside the cards. \"Which is why you're being paid for it, and why I asked for a squad with a sapper.\""}
		"tat_end":
			return {"sp": "Tattersail", "scene": "tent", "txt":
				"\"The tunnel mouth is by the north wall. There are grey cloaks near the crater. If one of them talks to you, you're on grave detail.\"\n\nShe's back to her cards before you reach the flap. \"Go.\"",
				"ch": [{"t": "Leave the tent", "go": {"do": "explore", "first": true}}]}
		"tat_map":
			return {"sp": "Tattersail", "scene": "tent", "txt": "\"North wall, Sergeant. The cards aren't getting any better while you stand there.\"", "ch": [{"t": "Leave"}]}

		# -------------------------------------------------------------- the camp
		"pell":
			var inv: Dictionary = Game.S["inv"]
			var sil := int(Game.S["silver"])
			return {"sp": "Quartermaster Pell", "scene": "camp", "at": "pell", "txt":
				("Pell has a wagon, a ledger, and a week's worth of being asked for things in his face. \"Moranth don't give these away, and neither do I.\"\n\n" if not f("pellMet") else "Pell waits with the ledger open. ")
				+ "You carry %d silver." % sil, "fx": func(): fs("pellMet"),
				"ch": [
					{"t": "Sharper, 6 silver", "tag": "have %d" % int(inv["sharper"]), "req": func(): return int(Game.S["silver"]) >= 6, "fx": func(): _buy("sharper", 6), "go": "pell"},
					{"t": "Burner, 5 silver", "tag": "have %d" % int(inv["burner"]), "req": func(): return int(Game.S["silver"]) >= 5, "fx": func(): _buy("burner", 5), "go": "pell"},
					{"t": "Healing salve, 5 silver", "tag": "have %d" % int(inv["salve"]), "req": func(): return int(Game.S["silver"]) >= 5, "fx": func(): _buy("salve", 5), "go": "pell"},
					{"t": "\"Got any cussers?\"", "req": func(): return not f("askedCusser"), "fx": func(): fs("askedCusser"), "go": "pell_cusser"},
					{"t": "Leave"}]}
		"pell_cusser":
			return {"sp": "Quartermaster Pell", "scene": "camp", "at": "pell", "txt": "\"Cussers.\" He laughs without moving his face. \"Your sapper's already got one, and I'd take it off her if I thought I'd live through the conversation.\"", "ch": [{"t": "Back", "go": "pell"}]}
		"garrow":
			return {"sp": "Garrow · Second Army", "scene": "camp", "at": "garrow", "fx": func(): fs("garrow"), "txt":
				"A soldier of the Second sits by the burial pits with his helmet in his lap, counting the pits under his breath. His armour is scorched in a pattern that looks almost like handprints.",
				"ch": [{"t": "Share your water with him.", "fx": func(): Game.loy("ohl", 1), "go": "garrow_saw"},
					{"t": "\"What did you see that night?\"", "go": "garrow_saw"},
					{"t": "Leave him be."}]}
		"garrow_saw":
			return {"sp": "Garrow", "scene": "camp", "at": "garrow", "fx": func(): fs("knowDeserters"), "txt":
				"\"The sky opened. Not the Spawn. *Ours.* I watched the cadre tents light up like lanterns, one after another.\" He turns the helmet over. \"Some of my lot went down the north tunnels last night. Moreau's section. They're after dead officers' purses. If you run into them, tell them Garrow says the Fist is still counting heads. They might think twice.\"",
				"ch": [{"t": "\"We will.\""}]}
		"garrow_again":
			return {"sp": "Garrow", "scene": "camp", "at": "garrow", "ch": [{"t": "Leave"}], "txt":
				("He isn't counting the pits any more. He's sitting with his helmet on and his back to them, watching the north wall.\n\n\"One of Moreau's came up out of the rubble an hour ago,\" he says, without looking round. \"Asking after me. By name.\" He settles the helmet. \"I'm still here. I'd like that to go on being true.\"")
				if f("p_garrowCrossed") else "He's still counting the pits. He's lost his place twice since you last passed."}
		"claw":
			return {"sp": "A grey cloak", "scene": "camp", "at": "claw", "fx": func(): fs("clawMet"), "txt":
				"A man in a grey cloak stands at the crater's lip, watching the violet shimmer at the bottom where the ground still hasn't decided whether to be ground. His boots are clean. Nobody's boots are clean.\n\n\"Fine night for a walk, Sergeant. Business in the north quarter?\"",
				"ch": [{"t": "Give him the grave-detail story.", "check": ["guile", 13], "edges": func(_id): return [["lime from the burial pits on your boots", 1]] if f("garrow") else [],
						"near": {"t": "He believes it. He also looks at each of you in turn before he goes, the way a clerk looks at a page he means to copy out later.", "fx": func(): fs("p_clawFaces")},
						"go": "claw_fooled", "fail": "claw_doubt"},
					{"t": "\"Who's asking?\"", "go": "claw_noone"},
					{"t": "Say nothing and keep walking.", "fx": func(): Game.loy("brisk", 1), "go": "claw_silent"}]}
		"claw_fooled":
			return {"sp": "A grey cloak", "scene": "camp", "at": "claw", "fx": func(): fs("clawFooled"), "ch": [{"t": "Move on"}], "txt":
				by({"tuft": "\"Grave detail,\" says Tuft, before you can, in a voice so ordinary it is barely there. She keeps her eyes on the crater and measures it for shovels.",
					"kettle": "\"Grave detail,\" says Kettle, who has never once been on grave detail, with total confidence, and adds that the Fist wants the north quarter done by morning, which she personally thinks is optimistic.",
					"sgt": "\"Grave detail,\" you say.", "_": "\"Grave detail,\" says {who}."})
				+ "\n\n\"Grim work. Hood keeps a long ledger.\" He looks back into the crater. When you glance over again, he isn't there."
				+ by({"tuft": "\n\nTuft doesn't let her breath go until the rubble line.", "_": ""})}
		"claw_doubt":
			return {"sp": "A grey cloak", "scene": "camp", "at": "claw", "fx": _claw_doubt, "ch": [{"t": "Move on"}], "txt":
				by({"tuft": "\"Grave detail,\" says Tuft, a breath too quickly, and he looks at her properly, the way nobody should ever look at a mage.",
					"kettle": "\"Grave detail,\" says Kettle, and then, because the silence goes on, \"Lots of graves. Big detail. We're the detail.\"",
					"sgt": "\"Grave detail,\" you say, and hear it land wrong.", "_": "\"Grave detail,\" says {who}, and it lands wrong."})
				+ "\n\n\"Of course.\" He smiles like a man writing something down. \"Carry on.\""}
		"claw_noone":
			return {"sp": "A grey cloak", "scene": "camp", "at": "claw", "txt": "\"No one, Sergeant. It's a worthy ambition. You should try it.\"", "ch": [{"t": "Move on"}]}
		"claw_silent":
			return {"sp": "A grey cloak", "scene": "camp", "at": "claw", "txt": "You walk past. You can feel him not watching you all the way to the rubble line.", "ch": [{"t": "Move on"}]}
		"claw_again":
			return {"sp": "A grey cloak", "scene": "camp", "at": "claw", "txt": "He's still at the crater. He doesn't look at you, which is worse.", "ch": [{"t": "Leave"}]}

		# -------------------------------------------------------------- the tunnel mouth
		"mouth":
			var drawn: bool = str(Game.S.get("card", "")) != "" or bool(f("noCard"))
			if drawn:
				return {"sp": "North wall · tunnel mouth", "scene": "camp", "at": "mouth", "txt": "The shoring beams creak in a wind that isn't blowing. Kettle has her lantern lit. Brisk has her shield up.",
					"ch": [{"t": "Descend", "go": "approach"}, {"t": "Not yet"}]}
			return {"sp": "North wall · tunnel mouth", "scene": "camp", "at": "mouth", "txt":
				"The tunnel mouth is a black slot in the rubble, shored with scavenged beams. Tuft crouches beside it and slides a battered Deck of Dragons out of her sleeve.\n\n\"For luck,\" she says, which is not what a Deck is for.",
				"ch": [{"t": "Let her draw a card.", "req": func(): return sq("tuft"), "go": {"do": "cards"}},
					{"t": "\"No readings. We go.\"", "fx": _no_card, "go": "approach"},
					{"t": "Not yet"}]}
		"card":
			var c: Dictionary = DB.CARDS.get(str(Game.S.get("card", "oponn")), DB.CARDS["oponn"])
			return {"sp": "The Deck of Dragons", "scene": "camp", "at": "mouth", "card": [str(Game.S.get("card", "oponn")), true],
				"txt": ("Tuft lays the reading out on the rubble. Three cards refuse her. The fourth does not.\n\n\"They talk to each other,\" she says, not looking at anyone. \"Decks.\"" if f("p_foldFail") else "Tuft lays the reading out on the rubble. Two cards refuse her. The third does not.")
					+ "\n\n[b]" + str(c["name"]) + "[/b] · " + str(c["fx"]) + "\n\n" + str(c["txt"]),
				"ch": [{"t": "Descend", "go": "approach"}]}

		# -------------------------------------------------------------- the north sapper tunnel
		"approach":
			return {"sp": "North sapper tunnel", "scene": "tunnel", "txt":
				"Forty paces in, lamplight. Voices. Four figures crouch around a collapsed timber, prying at something with a spear-butt: Malazan kit, company badges cut off. Deserters.\n\nThey haven't seen you yet.",
				"ch": [
					{"t": "Call Moreau by name, and give them Garrow's word.", "req": func(): return bool(f("knowDeserters")), "fx": func(): fs("garrowWord"), "check": ["guile", 14],
						"edges": func(_id): return [["Garrow's word", 4]],
						"near": {"t": _moreau_near_text, "fx": _moreau_near},
						"go": "desert_flee", "fail": "p_desert_named"},
					{"t": "Talk them down.", "check": ["guile", 14], "edges": func(id): return [["her satchel does half the talking", 1]] if id == "kettle" else [],
						"near": {"t": func(): return "Two of them go. The crossbow stayed on " + you(roll_who()) + " for the whole of the talking, and it is still there afterwards, behind the eyes: −1 on the next check.", "fx": func(): Game.S["rattled"][roll_who()] = 1},
						"go": "desert_half", "fail": "desert_fight"},
					{"t": "Hit them before they know you're here.", "go": {"do": "battle", "id": "deserters", "opts": {"surprise": "p"}}},
					{"t": "Kettle rolls a sharper in first.", "tag": "uses 1 sharper", "req": func(): return int(Game.S["inv"]["sharper"]) > 0 and sq("kettle"),
						"fx": _sharper_first,
						"go": {"do": "battle", "id": "deserters", "opts": {"pre": true}}}]}
		"desert_flee":
			return {"sp": "North sapper tunnel", "scene": "tunnel", "fx": _flee_xp, "ch": [{"t": "Press on", "go": "deep1"}], "txt":
				by({"tuft": "\"Moreau.\" Tuft doesn't raise her voice; she doesn't have to. \"Garrow says the Fist is still counting heads.\" Every head in the lamplight turns the wrong way, looking for her.",
					"kettle": "\"Moreau!\" Kettle, cheerfully, as if hailing a barge. She gives them Garrow's word, and adds that he says hello. A pause. \"He didn't say hello.\"",
					"brisk": "\"Moreau.\" Brisk, in the regiment voice, the one that carries down a line of shields, and then Garrow's word, every syllable of it.",
					"sgt": "\"Moreau!\" Your voice goes down the tunnel ahead of you, and Garrow's word goes after it.",
					"_": "\"Moreau!\" {who} calls down the tunnel, and gives them Garrow's word."})
				+ "\n\nThe lamp swings round. A long silence, then a thin voice: \"Garrow's alive?\" Then boots, running, the other way. One of them leaves the lamp behind.\n\nBrisk watches them go. \"Malazans running from Malazans. Hood's laughing somewhere.\""}
		"p_desert_named":
			return {"sp": "North sapper tunnel", "scene": "tunnel", "fx": func(): fs("p_garrowCrossed"),
				"ch": [{"t": "Fight", "go": {"do": "battle", "id": "deserters", "opts": {"drop": [0]}}}], "txt":
				by({"tuft": "\"Moreau.\" Tuft gives them Garrow's word too softly, and it comes out sounding like a question.",
					"kettle": "\"Moreau!\" Kettle, at the top of her voice, and Garrow's word after it. It echoes. It goes on echoing.",
					"brisk": "\"Moreau.\" Brisk gives them Garrow's word in the voice for reading out charges. It sounds like an arrest.",
					"sgt": "\"Moreau!\" you call, and give them Garrow's word. It comes out sounding like an arrest.",
					"_": "\"Moreau!\" {who} calls, and gives them Garrow's word. It sounds like an arrest."})
				+ "\n\nThe lamp swings round. A long silence, then a thin voice: \"Garrow's alive?\" And another, not thin at all: \"Then Garrow's got a mouth on him.\"\n\nOne of them is already running, back the way you came, toward the surface, with somewhere to be. The other three come for you."}
		"desert_half":
			return {"sp": "North sapper tunnel", "scene": "tunnel", "fx": func(): fs("p_desertHalf"),
				"ch": [{"t": "Fight", "go": {"do": "battle", "id": "deserters", "opts": {"drop": [0, 2]}}}], "txt":
				by({"tuft": "Tuft steps into the light with empty hands and talks to them low and level. Nothing sudden. She tells them the roof is coming down. She sounds like someone who would know.",
					"kettle": "Kettle steps into the light with her hands empty and her satchel very much not, and explains, with total confidence, which of the beams over their heads she has already wired. None of them. She is very specific about which.",
					"sgt": "You step into the light with empty hands and a sergeant's voice.",
					"_": "{who} steps into the light with empty hands and talks, low and level, about the Fist, and the gallows, and the long way round."})
				+ " Two of them look at each other, then at your sapper's satchel, and back away into the dark. The other two have come too far to go back."}
		"desert_fight":
			return {"sp": "North sapper tunnel", "scene": "tunnel", "fx": func(): fs("p_deserterWords"),
				"ch": [{"t": "Fight", "go": {"do": "battle", "id": "deserters", "opts": {}}}], "txt":
				by({"tuft": "Tuft steps into the light and starts to talk, low and level, and one of them laughs at how young she is.",
					"kettle": "Kettle steps into the light and explains which of the beams she's wired. She gets as far as the third beam.",
					"sgt": "You step into the light with empty hands and a sergeant's voice, and the sergeant's voice is the wrong thing to have brought.",
					"_": "{who} steps into the light and starts to talk, and gets about four words in."})
				+ "\n\n\"Second Army,\" one of them says. He's grey under the dirt, and his badge is cut off, and the cut is clean. \"We *were* Second Army. Go and ask your High Mage where the rest of it went.\"\n\nThe lamp swings round. Someone cocks a crossbow."}
		"deep1":
			var noisy := ""
			if f("noisy"):
				noisy = " It isn't waking up. It's been awake since your sharper went off, and it's been waiting."
				if sq("brisk") and sq("kettle"):
					noisy += "\n\n\"Sapper,\" says Brisk. Just that.\n\n\"I *know*,\" says Kettle. \"I know. Next time I'll knock.\""
			return {"sp": "Collapsed junction", "scene": "dark", "txt":
				"Thirty paces on, the sapper tunnel ends in a chamber where three passages met before the ceiling came down. The lantern reaches just far enough to show you Varrow, or what's left of him, pinned under a beam with one hand still wrapped in a satchel strap.\n\nThe air between here and there is wrong: cold, and too dark, as if the lantern light has to push through water. \"Kurald Galain,\" Tuft whispers. \"The Spawn's warren leaked down here. Meanas will love it. Denul won't.\"\n\nThe dark between you and Varrow moves, the way water moves when something under it does. Further in, something shifts its weight. Something big." + noisy,
				"ch": [{"t": "Go straight for the satchel.", "go": {"do": "battle", "id": "stone", "opts": {"surprise": "e"}}},
					{"t": "\"Form up. Shields front.\"", "go": {"do": "battle", "id": "stone", "opts": {"surprise": "p"}}}]}
		"journal":
			return {"sp": "Collapsed junction", "scene": "dark", "fx": func(): fs("gotSatchel"), "txt":
				"Varrow's satchel is heavy with oilcloth-wrapped pages. The top sheet is dated the night of the assault." + (" The oilcloth is tied three turns and a tuck. Tattersail will know." if f("p_tatKnots") else ""),
				"ch": [{"t": "Read it by lantern light.", "check": ["wits", 13],
						"edges": func(_id): return _journal_edges(),
						"near": {"t": "The top page tears along its fold as it comes free of the oilcloth. It reads. It doesn't go back in whole.", "fx": func(): fs("p_pageTorn")},
						"fumble": {"t": func(): return "The lantern tips. A corner of the top sheet browns and curls before " + ("Ohl slaps it out with his bare hand" if sq("ohl") else "someone slaps it out") + ".", "fx": func(): fs("p_scorched")},
						"go": "journal_read", "fail": "journal_blur"},
					{"t": "\"Leave it closed. Not our business.\"", "fx": _left_closed, "go": "journal_closed"}]}
		"journal_read":
			return {"sp": "Varrow's journal", "scene": "dark", "fx": _read_fx, "ch": [{"t": "Close it. Head for the surface.", "go": "final" if f("clawFooled") else "claw2"}], "txt":
				by({"ohl": "Ohl holds the page out at arm's length to the lantern, squinting, and reads it aloud in a low voice, and stops.",
					"tuft": "Tuft takes the page before anyone can tell her not to. She reads it once. She reads it again.",
					"kettle": "Kettle reads it with a finger under each line and her lips moving, the way she reads a Moranth seal.",
					"sgt": "Varrow's hand is small and careful.", "_": "{who} reads it by the lantern. Varrow's hand is small and careful."})
				+ " Times. Positions. An order relayed through the High Mage's staff that moved the cadre forward, and a line underlined twice:\n\n*Moved before the Spawn attacked. Not after.*\n\n"
				+ by({"tuft": "Tuft stops breathing. Then she starts again, and hands you the page by one corner, turned the right way up for you.", "_": "Behind you, Tuft stops breathing. Then she starts again."})
				+ ("\n\n*Ask your High Mage where the rest of it went.* You hear it again anyway." if f("p_deserterWords") else "")}
		"journal_blur":
			return {"sp": "Varrow's journal", "scene": "dark", "fx": func(): fs("partial"), "ch": [{"t": "Head for the surface.", "go": "final" if f("clawFooled") else "claw2"}], "txt":
				by({"ohl": "Ohl peels the oilcloth back with a healer's fingers, and it isn't enough.",
					"tuft": "Tuft has the pages before anyone can stop her, and her hands are not steady, and it isn't enough.",
					"kettle": "Kettle opens it the way she'd open a crate that might be primed, and it isn't enough.",
					"sgt": "You open it as carefully as you know how, and it isn't enough.",
					"_": "{who} opens it as carefully as anyone could, and it isn't enough."})
				+ " Water has got in under the oilcloth. The ink has run, pages of it, too wet to read, except for one name that keeps surfacing like a drowned man: *Tayschrenn.*"
				+ ("\n\n*Ask your High Mage*, the deserter said. Here is the High Mage's name, in a dead man's hand." if f("p_deserterWords") else "")}
		"journal_closed":
			return {"sp": "Collapsed junction", "scene": "dark", "ch": [{"t": "Head for the surface.", "go": "final" if f("clawFooled") else "claw2"}], "txt":
				"You buckle the satchel shut. Brisk grunts her approval. Tuft looks at the satchel the whole way up." + (" *Ask your High Mage where the rest of it went.* She doesn't ask anyone anything. She looks at the satchel." if f("p_deserterWords") else "")}

		# -------------------------------------------------------------- the grey cloak, again
		"claw2":
			var liar := flag_who("p_clawLiar")
			var at := Game.name_of(liar) if liar != "" and liar != "sgt" else "you"
			var t := ""
			if f("clawMet"):
				t = "The grey cloak from the crater is waiting at the tunnel mouth, leaning on the shoring as if he's been part of it since the siege. His boots are still clean.\n\n\"Grave detail,\" he says pleasantly" + ("" if f("p_clawDoubt") else ", though nobody said those words to him at the crater") + ". \"Find anything heavy? I'd be glad to carry it.\""
			else:
				t = "A man in a grey cloak is waiting at the tunnel mouth, leaning on the shoring as if he's been part of it since the siege. His boots are clean, in a city where nothing is.\n\n\"Grave detail,\" he says pleasantly, before you can. \"Find anything heavy? I'd be glad to carry it.\""
			if f("p_clawDoubt"):
				t += "\n\nHe says *grave detail* to %s, not to the squad, and lets %s see him enjoy it. He has caught one story from the Fourth tonight. He is in the mood for another." % [at, at]
			return {"sp": "A grey cloak", "scene": "camp", "at": "mouth", "fx": func(): fs("clawMet"), "txt": t,
				"ch": [{"t": "Hand it over.", "go": "claw_took"},
					{"t": "Close ranks. It's for the cadre.", "check": ["might", 14], "edges": func(_id): return [["you've read what's in it", 1]] if f("knowTruth") else [],
						"near": {"t": _claw_near_text, "fx": func(): fs("p_clawNamed", roll_who() if roll_who() != "" else "sgt")}, "go": "claw_withdraw", "fail": "claw_marked"},
					{"t": "Let Kettle hand him \"the satchel.\"", "req": func(): return sq("kettle"), "check": ["guile", 13, "kettle"], "edges": func(_id): return [["he caught one story already tonight", -2]] if f("p_clawDoubt") else [],
						"near": {"t": "He takes it. He also takes a long look at Kettle, the kind that ends up in a ledger under a heading.", "fx": func(): fs("p_kettleLooked")},
						"go": "claw_decoy", "fail": "claw_decoy_fail"}]}
		"claw_took":
			return {"sp": "A grey cloak", "scene": "camp", "at": "mouth", "fx": _gave_claw, "ch": [{"t": "Report to Tattersail", "go": "final"}], "txt":
				"He takes the satchel without looking inside. \"The Empress thanks you, Sergeant.\" He's gone before you can decide whether that was a joke. Tuft won't look at you."}
		"claw_withdraw":
			return {"sp": "A grey cloak", "scene": "camp", "at": "mouth", "fx": func(): Game.loy("brisk", 1), "ch": [{"t": "Report to Tattersail", "go": "final"}], "txt":
				by({"brisk": "Brisk's shield comes up, and the squad comes up behind it without being told. \"For the cadre,\" she says. It's the most she's said all night.",
					"kettle": "Kettle steps up beside the shield with her crossbow cradled and a sharper in the cradle, and smiles at him, which is worse.",
					"sgt": "\"It's for the cadre,\" you say, and the squad closes ranks behind the word.",
					"_": "\"It's for the cadre,\" says {who}, and the squad closes ranks behind the word."})
				+ "\n\nFive marines. One Claw. A narrow place full of beams that might come down. He does the arithmetic out loud: \"Another time, then.\"\n\nWhen he's gone, Brisk lowers her shield about an inch."}
		"claw_marked":
			return {"sp": "A grey cloak", "scene": "camp", "at": "mouth", "fx": _marked, "ch": [{"t": "Report to Tattersail", "go": "final"}], "txt":
				by({"brisk": "Brisk's shield comes up. He looks at it, and at her, and past her to you, and you understand that the shield was never the part of this he was interested in.",
					"sgt": "\"It's for the cadre,\" you say, and the squad closes up, and he looks at the squad, and then only at you.",
					"_": "\"It's for the cadre,\" says {who}, and the squad closes up, and he looks past {who}, and past the squad, and only at you."})
				+ "\n\n\"Of course it is.\" He steps aside with a little bow. You have the distinct feeling of having been entered into a ledger, in a very neat hand."}
		"claw_decoy":
			return {"sp": "A grey cloak", "scene": "camp", "at": "mouth", "fx": _decoy, "ch": [{"t": "Report to Tattersail", "go": "final"}], "txt":
				"Kettle hands over a satchel, *a* satchel anyway, with the sullen reluctance of a woman surrendering her life's work. He walks off with it under his arm.\n\nIt's her munitions ledger. \"He can have it,\" she says. \"I know where every cusser is anyway.\""}
		"claw_decoy_fail":
			return {"sp": "A grey cloak", "scene": "camp", "at": "mouth", "fx": func(): fs("p_decoyCaught"), "txt":
				"He opens it on the spot. \"Munitions counts,\" he says. \"Charming.\" He hands it back to Kettle. His eyes don't smile. \"The real one, Sergeant.\"",
				"ch": [{"t": "Hand it over.", "go": "claw_took"},
					{"t": "Refuse him. Let him see the shields.", "check": ["might", 15], "edges": func(_id): return [["you've read what's in it", 1]] if f("knowTruth") else [],
						"near": {"t": _claw_near_text, "fx": func(): fs("p_clawNamed", roll_who() if roll_who() != "" else "sgt")}, "go": "claw_withdraw", "fail": "claw_marked"}]}

		# -------------------------------------------------------------- back in the tent
		"final":
			if f("gaveClaw"):
				return {"sp": "Tattersail", "scene": "tent", "card": ["herald", true], "txt":
					"Tattersail hears you out without looking up. When you finish she turns a single card: the Herald of High House Death.\n\n\"Then the High Mage will have it by morning,\" she says. \"Go and get some sleep, Sergeant. Somebody should.\"",
					"ch": [{"t": "Leave the tent", "go": {"do": "finish", "kind": "claw"}}]}
			var read: bool = bool(f("knowTruth")) or bool(f("partial"))
			var marks: Array = []
			if f("p_tatKnots"):
				marks.append("She looks at the knots before she looks at you. Three turns and a tuck, retied by someone who doesn't know the cadre way. \"You opened it,\" she says. It isn't a question." if read else "She looks at the knots before she looks at you. Three turns and a tuck, untouched. Something in her shoulders comes down an inch.")
			if f("p_pageTorn"):
				marks.append("One page comes away in her hand, torn along its fold. She looks at the tear, and at the line underlined twice beside it, and puts the page back very carefully, on top.")
			if f("p_scorched"):
				marks.append("She touches the scorched corner of the top sheet with one finger. \"You nearly saved me a decision,\" she says.")
			return {"sp": "Tattersail", "scene": "tent", "txt":
				"Back in the tent, the cards are exactly where she left them. Tattersail takes the satchel in both hands, quickly, and holds it against her." + ("\n\n" + " ".join(marks) if marks.size() > 0 else "")
				+ "\n\n\"You came back with all five,\" she says. \"That's a nice touch.\"",
				"ch": [{"t": "\"It's yours. We never saw it.\"", "go": {"do": "finish", "kind": "given"}},
					{"t": "\"We read it. Moved before the Spawn attacked, not after.\"", "req": func(): return bool(f("knowTruth")), "go": "final_told"},
					{"t": "\"Burn it. Knowing things gets soldiers killed.\"", "go": "final_burn"}]}
		"final_told":
			return {"sp": "Tattersail", "scene": "tent", "fx": func(): Game.loy("tuft", 1), "ch": [{"t": "Leave the tent", "go": {"do": "finish", "kind": "told"}}], "txt":
				"She's quiet for long enough that the candle gutters.\n\n\"Then you understand why it came to me and not to him.\" She lays a card face-down on the satchel. \"Forget the underlined part, Sergeant, for your squad's sake. I'll remember it for all of us.\""}
		"final_burn":
			return {"sp": "Tattersail", "scene": "tent", "fx": _burn, "ch": [{"t": "Leave the tent", "go": {"do": "finish", "kind": "burned"}}], "txt":
				"Ohl nods. Tuft doesn't. Tattersail looks at you like a woman revising an estimate.\n\n\"That's a soldier's answer,\" she says, and holds the first page to the candle herself. \"It's not a wrong one. It just isn't the one Varrow died for.\""}
	return {"sp": "", "txt": "(Nothing here: " + id + ")", "ch": [{"t": "Leave"}]}

# ------------------------------------------------------------------ effects that need more than a line

func _pay() -> void:
	Game.S["silver"] = int(Game.S["silver"]) + 10
	Game.note("+10 silver", "good")
	Game.loy("brisk", 1)
	Sfx.play("coin")

func _buy(item: String, cost: int) -> void:
	Game.S["silver"] = int(Game.S["silver"]) - cost
	Game.S["inv"][item] = int(Game.S["inv"][item]) + 1
	Game.note("Bought a %s." % ("healing salve" if item == "salve" else item), "good")
	Sfx.play("coin")

func _no_card() -> void:
	fs("noCard")
	Game.loy("brisk", 1)
	Game.loy("tuft", -1)

func _claw_doubt() -> void:
	fs("p_clawDoubt")
	fs("p_clawLiar", roll_who() if roll_who() != "" else "sgt")

func _moreau_near_text() -> String:
	var p := int(f("p_moreauPaid"))
	if p > 0:
		return "They go. The last of them stops at the edge of the light with his hand out, and Garrow's word turns out to be worth %s silver to a man with a long way to run." % ["", "one", "two", "three"][p]
	return "They go. The last of them stops where the lamplight gives out, with his hand out, finds nothing worth taking, and spits on %s boots instead. It stays with %s: −1 on the next check." % [your(roll_who()), you(roll_who())]

func _moreau_near() -> void:
	var p := mini(3, int(Game.S["silver"]))
	Game.S["silver"] = int(Game.S["silver"]) - p
	fs("p_moreauPaid", p)
	if p == 0:
		Game.S["rattled"][roll_who()] = 1

func _claw_near_text() -> String:
	var w := roll_who()
	if w != "" and w != "sgt":
		return "He goes. But he goes looking at %s, and says \"%s\" on his way past, pleasantly, as if he'd always known it. He was never told it." % [Game.name_of(w), Game.name_of(w)]
	return "He goes. But first he says \"Another time\" to you, specifically, and it sounds like an appointment."

func _flee_xp() -> void:
	Game.gain_xp(100)
	Game.note("+100 experience. Talking them down is soldiering too.", "good")

func _journal_edges() -> Array:
	var e: Array = []
	if f("knowStakes"):
		e.append(["Tattersail told you what to look for", 1])
	if f("p_tatDates"):
		e.append(["\"Look at the dates\"", 1])
	return e

func _read_fx() -> void:
	fs("knowTruth")
	fs("p_reader", roll_who() if roll_who() != "" else "sgt")
	Game.loy("tuft", 1)

func _sharper_first() -> void:
	Game.S["inv"]["sharper"] = int(Game.S["inv"]["sharper"]) - 1
	fs("noisy")

func _gave_claw() -> void:
	fs("gaveClaw")
	Game.loy("tuft", -2)

func _marked() -> void:
	fs("marked")
	fs("markedPale")

func _decoy() -> void:
	fs("decoy")
	Game.loy("kettle", 1)

func _left_closed() -> void:
	Game.loy("brisk", 1)
	Game.loy("tuft", -1)

func _burn() -> void:
	Game.loy("ohl", 1)
	Game.loy("tuft", -1)

## the endings, for the closing page
const ENDINGS := {
	"given": {"title": "Given", "txt": "You handed Tattersail the satchel and said you never saw it. She will carry what is in it alone, for now."},
	"told": {"title": "Told", "txt": "You told Tattersail what Varrow wrote. She asked you to forget it, and will remember it for all of you."},
	"burned": {"title": "Burned", "txt": "You told her to burn it, and she held the first page to the candle herself. A soldier's answer. Not the one Varrow died for."},
	"claw": {"title": "Taken", "txt": "The grey cloak has the satchel. The High Mage will have it by morning, and Tattersail turned the Herald of High House Death."},
}
