extends "res://scripts/level.gd"
## Level 5, Eagle Pass: more sky than ground. The new things are wind - thermals
## that carry Toots up for nothing, a headwind that eats his gas, a tailwind
## that throws him further than he can fly - and golden eagles that dive. It
## ends the way the hardest old sky levels did: no ground at all, and a line of
## bean cans to keep him in the air.
## The table formats are described in scripts/level.gd.

const GROUND := [
	[-16, 22, 20.0],
	[22, 46, 12.0],      # the hollow under the first thermal: it catches a fall, and the thermal lifts out of it
	[46, 76, 22.0],
	[86, 104, 22.0],
	[128, 146, 24.0],
	[208, 230, 36.0],    # across the thermals
	[290, 304, 41.0],    # across the crosswind
	[362, 396, 50.0],    # the pass
]

const LEDGES := [
	[164, 30.0, 2],
	[175, 43.2, 2],      # the pie, above the second thermal
	[261, 40.0, 2],
	[337, 47.0, 2],      # the one rest in the bean line
]

const CRUMBLES := [
	[185, 34.0, 2],
	[284, 41.0, 2],
]

const MOVERS := [
	["ledge", 235, 36.5, 3, 8, 0, 6.0],
	["ledge", 252, 37.4, 2, 0, 4.0, 5.0],
	["ledge", 268, 40.5, 3, 9, 0, 6.0, 0.5],
]

const WIND := [
	[30, 38, 12.2, 31.0, 0.0, 7.5],
	[76, 86, 17.0, 36.0, -2.5, 0.0],
	[104, 128, 17.0, 38.0, 5.0, 0.0],
	[150, 156, 13.0, 36.0, 0.0, 7.5],
	[172, 178, 19.0, 40.0, 0.0, 7.5],
	[192, 198, 22.0, 44.0, 0.0, 7.5],
	[230, 290, 30.0, 50.0, -2.5, 0.0],
]

const ENEMIES := [
	["beaver", 10, 20.0, 4, 20],
	["eagle", 54, 26.4, 48, 62],
	["diver", 66, 29.0, 58, 74],
	["beaver", 96, 22.0, 91, 103],
	["porcupine", 141, 24.0, 138, 145],
	["diver", 164, 39.0, 158, 170],
	["diver", 186, 44.5, 180, 192],
	["ram", 223, 36.0, 219, 229],
	["eagle", 250, 45.6, 240, 262],
	["diver", 275, 48.0, 266, 284],
	["ram", 299, 41.0, 295, 303],
	["diver", 322, 54.0, 314, 332],
	["diver", 350, 58.0, 342, 358],
]

const BEANS := [
	Vector2(164, 33.4), Vector2(261, 43.4),
	Vector2(311, 44.5), Vector2(320, 46.5), Vector2(329, 48.5), Vector2(345, 50.5), Vector2(354, 52.5),
]
const PIES := [Vector2(175, 44.3)]

const CHECKPOINTS := [Vector2(90, 22.0), Vector2(216, 36.0), Vector2(292, 41.0)]
const START := Vector2(-6, 20.0)
const GOAL := Vector2(388, 50.0)
const SNOW_LINE := 21.0

const HINTS := [
	[12, 30, "Warm air rising! Jump into it and it carries you up for free."],
	[46, 58, "Golden eagles dive at whatever passes underneath. Don't dawdle."],
	[68, 78, "A headwind. It will take more gas than it looks."],
	[96, 106, "A tailwind! Further than you could ever fly on your own."],
	[292, 306, "No ground from here to the pass. Every can of beans is a full tank."],
]


func berries() -> Array:
	var out: Array = []
	_row(out, 0, 6, 21.0, 2.0)
	_col(out, 34, 14.0, 30.0, 7)
	_row(out, 50, 56, 23.0, 2.0)
	_arc(out, 76, 86, 23.6, 2.6, 5)
	_arc(out, 104, 128, 24.6, 4.0, 9)
	_col(out, 153, 26.0, 35.0, 4)
	_row(out, 163.5, 164.5, 31.0, 1.0)
	_col(out, 175, 30.0, 39.0, 4)
	_row(out, 184.5, 185.5, 35.0, 1.0)
	_col(out, 195, 34.0, 43.0, 4)
	_arc(out, 198, 208, 41.0, 2.0, 4)
	_row(out, 236, 242, 37.6, 2.0)
	_col(out, 252, 38.6, 42.4, 3)
	_row(out, 269, 276, 41.6, 2.3)
	for b in [[311, 44.5], [320, 46.5], [329, 48.5], [345, 50.5], [354, 52.5]]:
		out.append(Vector2(b[0] - 4.5, b[1] - 0.2))
	_row(out, 336.5, 337.5, 48.0, 1.0)
	_row(out, 370, 380, 51.0, 2.0)
	return out
