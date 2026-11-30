extends "res://scripts/level.gd"
## Level 2, Beaver Creek. The new things are water (Toots can't swim), logs
## that drift across it and trout that jump out of it. Each is met once on its
## own where it is easy, then the creek gets wider and they come together: the
## logs drift further, and the trout leap across the way from one to the next.
## The table formats are described in scripts/level.gd.

const GROUND := [
	[-16, 30, 0.0],      # the bank
	[38, 70, 0.0],
	[86, 104, 1.0],
	[110, 126, 1.0],
	[162, 172, 1.0],     # the beaver dam
	[172, 196, 3.0],
	[240, 284, 3.0],
	[292, 302, 5.0],     # the cascade: each pool a step higher
	[312, 326, 8.0],
	[338, 372, 9.0],     # the spring
]

const WATER := [
	[30, 38, -0.7], [70, 86, -0.7], [104, 110, 0.3], [126, 162, 0.3],
	[196, 240, 2.3], [284, 292, 2.3], [302, 312, 4.3], [326, 338, 7.3],
]

const LEDGES := [
	[34, 0.3, 2],        # a stepping stone, the first time
	[20, 2.0, 3],
	[54, 2.1, 3], [61, 3.9, 2],
	[142, 1.3, 2],       # the one dry spot in the long pool
	[177, 6.2, 3],       # the pie shelf
	[262, 5.2, 3],
	[332, 8.5, 2],
	[350, 11.4, 3],
]

const MOVERS := [
	["log", 74, -0.25, 4, 8, 0, 6.0],
	["log", 131, 0.75, 3, 5, 0, 5.0],
	["log", 148.5, 0.75, 3, 8, 0, 6.0, 0.5],
	["log", 201, 2.75, 4, 13, 0, 9.0],
	["log", 235, 2.75, 4, -13, 0, 9.0],
	["ledge", 307, 5.2, 3, 0, 2.8, 5.0],     # the lift up the falls
]

const ENEMIES := [
	["beaver", 12, 0.0, 6, 18],
	["beaver", 24, 0.0, 19, 29],
	["beaver", 48, 0.0, 41, 56],
	["porcupine", 64, 0.0, 59, 69],
	["beaver", 95, 1.0, 89, 103],
	["trout", 107, 0.3, 2.6, 2.6],
	["beaver", 118, 1.0, 115, 125],
	["trout", 139, 0.3, 2.8, 2.8],
	["trout", 145, 0.3, 3.2, 3.1],
	["beaver", 167, 1.0, 163, 171],
	["beaver", 176, 3.0, 173, 181],
	["beaver", 190, 3.0, 188, 195],
	["trout", 209, 2.3, 3.0, 2.6],
	["trout", 218, 2.3, 3.6, 2.9],
	["trout", 227, 2.3, 3.0, 2.4],
	["ram", 254, 3.0, 246, 268],
	["beaver", 278, 3.0, 274, 283],
	["trout", 288, 2.3, 3.2, 2.2],
	["beaver", 297, 5.0, 293, 301],
	["trout", 304, 4.3, 3.0, 2.7],
	["ram", 320, 8.0, 314, 325],
	["trout", 329, 7.3, 3.0, 2.4],
	["trout", 335, 7.3, 3.0, 2.4],
	["eagle", 350, 13.6, 342, 358],
]

const BEANS := [Vector2(78, 3.2), Vector2(142, 4.8), Vector2(218, 6.6), Vector2(307, 10.6)]
const PIES := [Vector2(177, 7.3)]

const CHECKPOINTS := [Vector2(112, 1.0), Vector2(186, 3.0), Vector2(272, 3.0)]
const START := Vector2(0, 0.0)
const GOAL := Vector2(362, 9.0)

const HINTS := [
	[24, 37, "Toots can't swim. Hop across on the stone."],
	[64, 85, "Wait for the log, then ride it over."],
	[98, 109, "See the ripples? A trout is about to jump. Bop it, or let it pass."],
	[172, 183, "Huckleberry pie mends a heart."],
	[294, 311, "The ledge goes up the falls. So can you."],
]


func berries() -> Array:
	var out: Array = []
	_row(out, 3, 9, 1.0)
	_row(out, 19, 21, 3.0, 1.0)
	_arc(out, 30, 38, 1.3, 1.6, 4)
	_row(out, 53, 55, 3.1, 1.0)
	_row(out, 60.5, 61.5, 4.9, 1.0)
	_row(out, 74, 82, 1.2, 2.0)
	_row(out, 90, 99, 2.0)
	_arc(out, 104, 110, 2.0, 2.4, 4)
	_row(out, 131, 136, 2.0, 2.5)
	_row(out, 141.5, 142.5, 2.4, 1.0)
	_row(out, 149, 156, 2.0, 2.3)
	_col(out, 171.2, 2.2, 4.4, 3)
	_row(out, 176, 178, 8.6, 1.0)
	_row(out, 203, 233, 4.0, 3.0)
	_arc(out, 213, 223, 5.0, 2.4, 5)
	_row(out, 246, 252, 4.0)
	_row(out, 261, 263, 6.2, 1.0)
	_arc(out, 284, 292, 4.2, 2.2, 4)
	_col(out, 307, 6.6, 9.4, 3)
	_row(out, 315, 321, 9.0)
	_arc(out, 326, 338, 9.4, 2.0, 6)
	_row(out, 349, 351, 12.4, 1.0)
	_row(out, 356, 360, 10.0, 2.0)
	return out
