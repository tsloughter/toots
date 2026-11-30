extends "res://scripts/level.gd"
## Level 3, Bighorn Ledges: the level that goes up instead of along. The new
## things are pale slabs that drop away under Toots, and boulders coming off
## the cliffs. The first climb is over a meadow, so a slip only costs the
## climb; by the third shelf there is nothing underneath at all.
## The table formats are described in scripts/level.gd.

const GROUND := [
	[-16, 24, 0.0],      # the meadow at the foot
	[24, 46, 11.0],      # first shelf
	[46, 58, 8.0],       # the dip under the first crumbling slabs
	[58, 78, 11.0],
	[78, 98, 24.0],      # second shelf
	[132, 152, 28.0],    # third shelf, across the gulf
	[152, 176, 44.0],    # the top
]

const LEDGES := [
	[19, 2.0, 3], [12, 4.0, 3], [19, 6.0, 3], [12, 8.0, 3], [19, 10.0, 3],     # the first ladder
	[73, 13.2, 3], [73, 17.2, 3], [75, 22.9, 2],                             # the second, between the slabs
	[60, 18.4, 2],                                                           # the pie shelf
	[107, 25.4, 2], [123.5, 27.6, 2],                                        # the gulf
	[140.5, 37.0, 3], [146.5, 42.6, 2],                                      # the chimney
]

const CRUMBLES := [
	[49.5, 11.0, 3], [54.5, 11.0, 3],                    # over the dip: a fall here is three units
	[66.5, 15.2, 2], [66.5, 19.2, 2], [72.5, 21.1, 2],
	[101.5, 24.6, 3], [112.5, 26.2, 3], [118, 27.0, 2], [128.5, 28.0, 2],
	[146.5, 39.0, 2], [140.5, 41.0, 2],
]

const MOVERS := [
	["ledge", 147, 30.2, 3, 0, 5.2, 5.0],        # the lift at the foot of the chimney
]

const ROCKFALLS := [
	[88, 33.0, 24.0, 3.2, 0.0],
	[143.5, 51.0, 28.0, 2.8, 1.0],               # down the middle of the chimney
	[158, 53.0, 44.0, 2.6, 0.5],
]

const ENEMIES := [
	["beaver", -4, 0.0, -10, 1],
	["ram", 8, 0.0, 2, 16],
	["ram", 38, 11.0, 31, 45],
	["beaver", 52, 8.0, 47, 57],
	["porcupine", 63, 11.0, 60, 66],
	["ram", 93, 24.0, 90, 97],
	["eagle", 115, 31.6, 102, 128],
	["ram", 141, 28.0, 138, 144],
	["ram", 148, 28.0, 145, 151],
	["ram", 165, 44.0, 161, 174],
]

const BEANS := [Vector2(70, 16.0), Vector2(112.5, 29.6)]
const PIES := [Vector2(60, 19.5)]

const CHECKPOINTS := [Vector2(26, 11.0), Vector2(80, 24.0), Vector2(134, 28.0)]
const START := Vector2(-8, 0.0)
const GOAL := Vector2(169, 44.0)
const SNOW_LINE := 36.0

const HINTS := [
	[4, 22, "Up you go. A little toot at the top of each jump helps."],
	[40, 50, "Pale slabs don't hold for long. Keep moving!"],
	[78, 87, "Boulders teeter before they drop. Wait for it, then run."],
	[132, 142, "Nothing underneath from here on. Ride the ledge up."],
]


func berries() -> Array:
	var out: Array = []
	_row(out, -2, 2, 1.0, 2.0)
	for l in [[19, 2.0], [12, 4.0], [19, 6.0], [12, 8.0], [19, 10.0]]:
		_row(out, l[0] - 1, l[0] + 1, l[1] + 1.0, 1.0)
	_row(out, 30, 34, 12.0, 2.0)
	_row(out, 48.5, 55.5, 12.0, 1.0)
	_row(out, 72, 74, 14.2, 1.0)
	_row(out, 66, 67, 16.2, 1.0)
	_row(out, 72, 74, 18.2, 1.0)
	_row(out, 59.5, 60.5, 20.8, 1.0)
	_row(out, 66, 67, 20.2, 1.0)
	_row(out, 82, 86, 25.0, 2.0)
	_arc(out, 98, 107, 26.0, 1.4, 4)
	_arc(out, 108, 123, 27.4, 2.0, 6)
	_arc(out, 124, 132, 28.8, 1.2, 3)
	_col(out, 147, 31.6, 36.4, 4)
	_row(out, 139.5, 141.5, 38.0, 1.0)
	_row(out, 146, 147, 40.0, 1.0)
	_row(out, 140, 141, 42.0, 1.0)
	_row(out, 154, 156, 45.0, 1.0)
	return out
