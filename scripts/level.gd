extends RefCounted
## What every level is made of. Each file in scripts/levels/ extends this and
## fills in the tables below as constants (GROUND, LEDGES, ...); a table a level
## leaves out is simply empty. Everything lives on the z=0 plane: x is distance
## along the trail, y is altitude.
##
## Rule of thumb for Toots: a plain jump clears ~5 units across or ~2.2 up, and
## a jump with a whole tank of gas ~14 across or ~9 up. tools/check_levels.gd
## works out whether the summit can be reached and how much gas the tightest
## hop on the way needs.
##
## GROUND       [x_start, x_end, top_y]              solid ground; widths should be multiples of 2
## LEDGES       [x_center, top_y, width 2|3|4]       floating ledges: jump up through them
## MOVERS       [model, x, y, width, dx, dy, secs]   a ledge that drifts to (x + dx, y + dy) and back
##                                                   every `secs`; model is "ledge" or "log"
## CRUMBLES     [x_center, top_y, width 2|3]         a slab that drops away soon after Toots lands on it
## WATER        [x_start, x_end, surface_y]          a creek between two banks. Toots can't swim
## ICE          [x_start, x_end]                     ground too slippery to stop or turn on quickly
## WIND         [x0, x1, y0, y1, push_x, push_y]     a box of moving air. push_y > 0 is a thermal that
##                                                   carries Toots up; push_x shoves him along
## ROCKFALLS    [x, y_from, y_to, secs, offset]      a boulder drops from y_from to y_to every `secs`
## BOLTER       [x_top, x_bottom, secs]              a stretch the Slide-Rock Bolter comes down every
##                                                   `secs` while Toots is on it
## ENEMIES      [kind, x, y, a, b]
##     beaver, ram, porcupine    walk between x = a and x = b
##     eagle, diver              fly between a and b at altitude y; a diver swoops at Toots
##     trout                     leaps out of the water at x; y is the surface, a how high it
##                               gets, b the seconds between leaps
##     squirrel                  sits at (x, y) and throws pine cones while Toots is between a and b
## BEANS        Vector2          a can of beans: a full tank at once, even in mid-air
## PIES         Vector2          huckleberry pie: one heart back
## PEPPERS      Vector2          a red-hot chili: for a few seconds nothing can hurt Toots and
##                               whatever he touches goes flying, porcupines included
## CHECKPOINTS  Vector2
## HINTS        [x_from, x_to, text]
## START, GOAL  Vector2
## SNOW_LINE    the altitude the grass turns white at

## The levels in trail order, as the map numbers them.
const FILES := ["huckleberry_meadow", "beaver_creek", "bighorn_ledges", "porcupine_flats", "eagle_pass",
		"bolters_slide"]

var ground: Array = []
var ledges: Array = []
var movers: Array = []
var crumbles: Array = []
var water: Array = []
var ice: Array = []
var wind: Array = []
var rockfalls: Array = []
var bolter: Array = []
var enemies: Array = []
var beans: Array = []
var pies: Array = []
var peppers: Array = []
var checkpoints: Array = []
var hints: Array = []
var start := Vector2.ZERO
var goal := Vector2.ZERO
var snow_line := 1e9


static func count() -> int:
	return FILES.size()


static func open(index: int) -> RefCounted:
	return load("res://scripts/levels/%s.gd" % FILES[clampi(index, 0, FILES.size() - 1)]).new()


func _init() -> void:
	var tables: Dictionary = get_script().get_script_constant_map()
	for key in tables:
		var member := String(key).to_lower()
		if member != "files" and member in self:
			set(member, tables[key])


func berries() -> Array:
	## Huckleberries, as a list of Vector2. Levels build theirs with _row, _col and _arc.
	return []


func surface(x: float) -> float:
	## The top of the ground at x, or of the nearer bank if x is over a gap.
	var best := 0.0
	var nearest := 1e9
	for seg in ground:
		var gap := maxf(maxf(seg[0] - x, x - seg[1]), 0.0)
		if gap < nearest:
			nearest = gap
			best = seg[2]
	return best


func ground_at(x: float) -> float:
	## The top of the ground at x, or -INF over a gap.
	var top := -INF
	for seg in ground:
		if x >= seg[0] and x <= seg[1]:
			top = maxf(top, seg[2])
	return top


static func _row(out: Array, x0: float, x1: float, y: float, step := 1.5) -> void:
	var x := x0
	while x <= x1 + 0.001:
		out.append(Vector2(x, y))
		x += step


static func _col(out: Array, x: float, y0: float, y1: float, count_: int) -> void:
	for i in count_:
		out.append(Vector2(x, lerpf(y0, y1, i / float(count_ - 1))))


static func _arc(out: Array, x0: float, x1: float, y: float, height: float, count_: int) -> void:
	for i in count_:
		var t := (i + 0.5) / count_
		out.append(Vector2(lerpf(x0, x1, t), y + height * 4.0 * t * (1.0 - t)))
