extends "res://scripts/level.gd"
## Level 6, The Bolter's Slide: the last climb, and an exam. Three times the
## trail crosses the chute the Slide-Rock Bolter comes down, and each time
## there is less to hide on: perches all the way up the first, two on the
## second and ice under foot, none on the third and holes in the ground.
## Between the crossings is one room for each level before it: ice, a creek,
## crumbling ledges, a porcupine flat and a gulf of thermals.
## The table formats are described in scripts/level.gd.

const GROUND := [
	[-16, 30, 0.0],
	[30, 50, 2.0], [50, 70, 4.0], [70, 90, 6.0], [90, 110, 8.0],         # the first crossing
	[110, 164, 8.0],     # a breather, then the ice
	[192, 204, 9.0],     # the far bank of the creek
	[204, 224, 10.0], [224, 244, 12.0], [244, 264, 14.0], [264, 280, 16.0],  # the second crossing
	[280, 296, 16.0],
	[296, 344, 32.0],    # up the ledges, onto the flat
	[380, 404, 44.0],    # across the thermals
	[404, 420, 46.0], [426, 440, 48.0], [446, 460, 50.0], [466, 480, 52.0],  # the third crossing
	[484, 516, 54.0],    # the top of the Rockies
]

const WATER := [[164, 192, 7.3]]
const ICE := [[126, 164], [204, 280], [404, 480]]

## [x_top, x_bottom, secs between slides]
const BOLTER := [[108, 30, 7.0], [278, 204, 6.0], [480, 404, 4.6]]

const LEDGES := [
	[42, 5.0, 3], [62, 7.0, 3], [82, 9.0, 3], [100, 11.0, 3],            # somewhere to be when it comes
	[150, 11.0, 2],
	[234, 15.2, 2], [262, 17.2, 2],
	[285, 20.2, 2], [291, 26.2, 2], [291.5, 30.2, 2],
	[318, 35.4, 2],
	[398, 47.4, 2],
]

const CRUMBLES := [
	[291, 18.2, 2], [291, 22.2, 2], [285, 24.2, 2], [285, 28.2, 2],
	[364, 40.0, 2],
]

const MOVERS := [
	["log", 170, 7.75, 3, 6, 0, 5.0],
	["log", 186.5, 7.75, 3, -6, 0, 5.0, 0.25],
]

const ROCKFALLS := [[288, 38.0, 16.0, 2.6, 0.0]]

const WIND := [
	[350, 356, 25.0, 46.0, 0.0, 7.5],
	[369, 375, 30.0, 52.0, 0.0, 7.5],
]

const ENEMIES := [
	["beaver", 14, 0.0, 6, 24],
	["beaver", 56, 4.0, 52, 68],
	["ram", 96, 8.0, 92, 106],
	["porcupine", 140, 8.0, 134, 146],
	["squirrel", 150, 11.0, 130, 163],
	["beaver", 156, 8.0, 150, 162],
	["trout", 166.5, 7.3, 3.0, 2.7],
	["trout", 178.5, 7.3, 3.2, 2.4],
	["trout", 190, 7.3, 3.0, 2.7],
	["porcupine", 215, 10.0, 208, 222],
	["ram", 254, 14.0, 247, 262],
	["porcupine", 304, 32.0, 300, 308],
	["porcupine", 314, 32.0, 310, 318],
	["squirrel", 318, 35.4, 298, 332],
	["porcupine", 324, 32.0, 320, 328],
	["diver", 364, 50.0, 357, 371],
	["ram", 433, 48.0, 429, 438],
	["porcupine", 453, 50.0, 448, 458],
]

const BEANS := [Vector2(178.5, 11.6), Vector2(288, 25.2), Vector2(442, 53.6)]
const PIES := [Vector2(398, 48.5)]
const PEPPERS := [Vector2(299, 33.3)]

const CHECKPOINTS := [Vector2(114, 8.0), Vector2(282, 16.0), Vector2(388, 44.0)]
const START := Vector2(0, 0.0)
const GOAL := Vector2(506, 54.0)
const SNOW_LINE := 7.0

const HINTS := [
	[16, 40, "When the ground shakes, the Bolter is coming. Get up on a ledge!"],
	[60, 80, "No ledge near? Jump and toot right over the top of it."],
	[122, 134, "Ice. Toots is slow to start and slower to stop."],
	[200, 214, "Fewer ledges up here. Over the top it is."],
	[400, 414, "Last stretch. Nowhere to hide."],
]


func berries() -> Array:
	var out: Array = []
	_row(out, 4, 10, 1.0, 2.0)
	for l in [[42, 5.0], [62, 7.0], [82, 9.0], [100, 11.0], [234, 15.2], [262, 17.2]]:
		_row(out, l[0] - 1, l[0] + 1, l[1] + 1.0, 1.0)
	_row(out, 34, 106, 0.0, 6.0)
	for i in out.size():
		if out[i].y == 0.0:
			out[i].y = surface(out[i].x) + 1.0
	_row(out, 128, 134, 9.0, 2.0)
	_row(out, 171, 175, 9.0, 2.0)
	_arc(out, 176, 181, 9.4, 2.0, 3)
	_row(out, 181.5, 185.5, 9.0, 2.0)
	_row(out, 210, 222, 11.0, 4.0)
	_row(out, 246, 250, 15.0, 2.0)
	_col(out, 288, 19.4, 30.6, 5)
	_row(out, 302, 326, 33.0, 4.0)
	_col(out, 353, 34.0, 44.0, 4)
	_row(out, 363.5, 364.5, 41.0, 1.0)
	_col(out, 372, 40.0, 50.0, 4)
	_arc(out, 420, 426, 48.6, 1.8, 3)
	_arc(out, 440, 446, 50.6, 1.8, 3)
	_arc(out, 460, 466, 52.6, 1.8, 3)
	_row(out, 490, 500, 55.0, 2.0)
	return out
