extends "res://scripts/level.gd"
## Level 4, Porcupine Flats: nearly all of it has ground under it, and almost
## none of that ground is safe to stand on. Porcupines can't be stomped, so the
## flats are crossed from perch to perch, and the new arrival, the squirrel,
## sits on the perches throwing pine cones. The chili pepper turns the tables
## for a few seconds. Later the porcupines move onto the landings.
## The table formats are described in scripts/level.gd.

const GROUND := [
	[-16, 104, 0.0],
	[110, 180, 0.0],     # the fields
	[190, 204, 1.0],     # landings with something waiting on each
	[212, 226, 2.0],
	[236, 300, 2.0],     # the pine-cone gauntlet
	[308, 322, 3.0],
	[332, 350, 4.0],
	[356, 368, 5.5],     # nowhere to put a foot down
	[374, 410, 6.5],
]

const LEDGES := [
	[30, 3.0, 2],                                        # the first squirrel's perch
	[58, 2.6, 3], [70, 2.6, 3], [82, 2.6, 3],            # the way over, for anyone who missed the pepper
	[116, 2.4, 3], [126, 3.4, 2], [136, 2.4, 3], [146, 4.2, 2], [156, 2.6, 3], [166, 3.6, 2], [175, 2.4, 3],
	[185, 5.6, 2],                                       # the pie, over the first real pit
	[250, 5.4, 2], [259, 8.6, 2], [270, 5.4, 2], [288, 6.0, 2],
	[315, 6.2, 2],
	[362, 8.4, 2],
	[380, 9.3, 2],
]

const ENEMIES := [
	["porcupine", 14, 0.0, 8, 20],
	["squirrel", 30, 3.0, 18, 42],
	["porcupine", 54, 0.0, 52, 57],
	["porcupine", 60, 0.0, 58, 63],
	["porcupine", 66, 0.0, 64, 69],
	["porcupine", 72, 0.0, 70, 75],
	["porcupine", 78, 0.0, 76, 81],
	["porcupine", 84, 0.0, 82, 87],
	["beaver", 97, 0.0, 93, 102],
	["porcupine", 115, 0.0, 113, 118],
	["porcupine", 122, 0.0, 119, 124],
	["porcupine", 129, 0.0, 125, 130],
	["porcupine", 133, 0.0, 131, 136],
	["porcupine", 140, 0.0, 137, 142],
	["porcupine", 147, 0.0, 143, 148],
	["porcupine", 151, 0.0, 149, 154],
	["porcupine", 158, 0.0, 155, 160],
	["porcupine", 165, 0.0, 161, 166],
	["porcupine", 169, 0.0, 167, 172],
	["porcupine", 176, 0.0, 173, 178],
	["squirrel", 146, 4.2, 128, 162],
	["eagle", 134, 7.6, 120, 150],
	["porcupine", 197, 1.0, 192, 203],
	["ram", 220, 2.0, 215, 225],
	["porcupine", 247, 2.0, 242, 252],
	["squirrel", 250, 5.4, 240, 262],
	["porcupine", 262, 2.0, 256, 268],
	["squirrel", 270, 5.4, 258, 282],
	["porcupine", 278, 2.0, 272, 284],
	["squirrel", 288, 6.0, 276, 298],
	["porcupine", 292, 2.0, 286, 298],
	["porcupine", 315, 3.0, 310, 321],
	["squirrel", 315, 6.2, 300, 330],
	["eagle", 327, 8.6, 319, 336],
	["ram", 344, 4.0, 339, 349],
	["porcupine", 359.5, 5.5, 357, 362],
	["porcupine", 365, 5.5, 363, 367],
	["squirrel", 380, 9.3, 352, 392],
]

const BEANS := [Vector2(126, 6.4), Vector2(270, 8.8)]
const PIES := [Vector2(185, 6.7)]
const PEPPERS := [Vector2(47, 1.3), Vector2(259, 9.7)]

const CHECKPOINTS := [Vector2(90, 0.0), Vector2(238, 2.0), Vector2(334, 4.0)]
const START := Vector2(0, 0.0)
const GOAL := Vector2(400, 6.5)

const HINTS := [
	[20, 40, "Squirrels throw pine cones. Keep moving, or bop them off their perch."],
	[41, 52, "A chili pepper! Red-hot Toots runs straight through anything. Go, go, go!"],
	[108, 120, "No stomping porcupines. Cross from perch to perch."],
	[184, 196, "Pick your moment: land when it has walked away."],
]


func berries() -> Array:
	var out: Array = []
	_row(out, 3, 6, 1.0)
	_row(out, 29.5, 30.5, 4.6, 1.0)
	_row(out, 52, 84, 1.0, 4.0)
	for x in [58, 70, 82, 116, 136, 156, 175]:
		_row(out, x - 1, x + 1, 3.6 if x < 100 else 3.5, 1.0)
	_row(out, 125.5, 126.5, 4.4, 1.0)
	_row(out, 165.5, 166.5, 4.6, 1.0)
	_arc(out, 104, 110, 1.2, 2.0, 3)
	_arc(out, 180, 190, 2.0, 2.4, 4)
	_arc(out, 204, 212, 3.0, 2.2, 4)
	_arc(out, 226, 236, 3.4, 2.4, 4)
	_row(out, 258.5, 259.5, 11.0, 1.0)
	_row(out, 244, 296, 3.0, 4.0)
	_arc(out, 300, 308, 4.0, 2.2, 4)
	_arc(out, 322, 332, 5.0, 2.4, 4)
	_arc(out, 350, 362, 6.4, 3.4, 5)
	_arc(out, 363, 374, 8.4, 1.6, 4)
	_row(out, 384, 392, 7.5, 2.0)
	return out
