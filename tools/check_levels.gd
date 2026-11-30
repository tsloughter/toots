extends SceneTree
## Works out, for every level, whether Toots can get from the start to the
## summit, how much gas the tightest hop on the easiest route needs, and a few
## numbers that say how hard the level is. Run it after editing a level:
##
##     flatpak run org.godotengine.Godot --headless --path . -s tools/check_levels.gd [-- 3 --plan]
##
## A number checks only that level. --plan also writes the route it found to
## .shots/plan_<n>.json, which `--moves=bot` plays back in the real game (see
## scripts/autoplay.gd). --maps draws each level, with that route on it, to
## docs/maps/<n>_<name>.svg.
##
## How: it flies Toots through the same sums player.gd does, for a spread of
## ways to play one hop (how fast along, when to start farting, how much gas to
## spend), and joins up every platform that some flight from another can reach.
## Enemies are ignored, except that ground a porcupine patrols doesn't count as
## somewhere to land. So is being quick: movers are tried at the two ends and
## the middle of their run, as if Toots waited for them.

const Level := preload("res://scripts/level.gd")

# copied from scripts/player.gd; check() complains if they drift apart
const SPEED := 7.5
const JUMP_VELOCITY := 12.0
const GRAVITY := 32.0
const MAX_FALL := 22.0
const FART_TIME := 1.15
const FART_RISE := 6.5
const FART_ACCEL := 75.0
const AIR_ACCEL := 34.0
const HALF_WIDTH := 0.38

const DT := 1.0 / 60.0
const ALONG := [1.0, 0.6, 0.25, 0.0]            ## how hard he pushes forward
const RIDE := -1.0              ## or: flat out, but waiting in any thermal until it has carried him to its top
const STARTS := [0.0, 0.25, 0.5, 0.8, 1.2, 1.8] ## seconds into the hop the fart begins
const GAS_STEPS := 10
const REACH_X := 32.0
const REACH_Y := 15.0

var _level: Level
var _nodes: Array = []          ## {kind, poses: [[left, right, top]], at: Vector2 (beans)}
var _calm := {}                 ## flights where no wind blows, by "jumped?": made once
var _windy := {}                ## flights from a spot the wind reaches, by spot
var _maps := false


func _init() -> void:
	var only := -1
	var plan := false
	for a in OS.get_cmdline_user_args():
		if a == "--plan":
			plan = true
		elif a == "--maps":
			_maps = true
		elif a.is_valid_int():
			only = int(a) - 1
	_check_constants()
	var failed := false
	for i in Level.count():
		if only >= 0 and i != only:
			continue
		if not _check(i, plan):
			failed = true
	quit(1 if failed else 0)


func _check_constants() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/player.gd")
	for pair in [["SPEED", SPEED], ["JUMP_VELOCITY", JUMP_VELOCITY], ["GRAVITY", GRAVITY], ["MAX_FALL", MAX_FALL],
			["FART_TIME", FART_TIME], ["FART_RISE", FART_RISE], ["FART_ACCEL", FART_ACCEL], ["AIR_ACCEL", AIR_ACCEL], ["HALF_WIDTH", HALF_WIDTH]]:
		var re := RegEx.new()
		re.compile("const %s := ([0-9.]+)" % pair[0])
		var m := re.search(src)
		if m == null or not is_equal_approx(float(m.get_string(1)), pair[1]):
			push_warning("check_levels.gd: %s here is not what scripts/player.gd has" % pair[0])


# ------------------------------------------------------------------ one level
func _check(index: int, write_plan: bool) -> bool:
	_level = Level.open(index)
	_nodes.clear()
	_windy.clear()
	for g in _level.ground:
		# Ground a porcupine keeps to a short beat on is no place to land: only
		# what is left over counts. (On a long beat it is somewhere else most of
		# the time, and easy to hop over.)
		var spans := [[float(g[0]), float(g[1])]]
		for e in _level.enemies:
			if e[0] != "porcupine" or absf(e[2] - g[2]) > 0.01 or e[4] - e[3] > 6.0:
				continue
			var cut := []
			for s in spans:
				if e[3] - 1.0 > s[0]:
					cut.append([s[0], minf(s[1], e[3] - 1.0)])
				if e[4] + 1.0 < s[1]:
					cut.append([maxf(s[0], e[4] + 1.0), s[1]])
			spans = cut
		for s in spans:
			if s[1] - s[0] >= 2.0:
				_nodes.append({"kind": "ground", "poses": [[s[0], s[1], g[2]]]})
	for l in _level.ledges:
		_nodes.append({"kind": "ledge", "poses": [[l[0] - l[2] * 0.5, l[0] + l[2] * 0.5, l[1]]]})
	for c in _level.crumbles:
		_nodes.append({"kind": "crumble", "poses": [[c[0] - c[2] * 0.5, c[0] + c[2] * 0.5, c[1]]]})
	for i in _level.movers.size():
		var m: Array = _level.movers[i]
		var poses := []
		for u in [0.0, 0.5, 1.0]:
			var cx: float = m[1] + m[4] * u
			poses.append([cx - m[3] * 0.5, cx + m[3] * 0.5, m[2] + m[5] * u, u])
		_nodes.append({"kind": "mover", "poses": poses, "mover": i})
	for b in _level.beans:
		_nodes.append({"kind": "beans", "poses": [], "at": b})

	var first := _node_under(_level.start)
	var last := _node_under(_level.goal)
	var name_: String = Level.FILES[index]
	if first < 0 or last < 0:
		print("%d %s: the %s is not on any ground" % [index + 1, name_, "start" if first < 0 else "goal"])
		return false

	# the easiest route: the one whose hardest hop needs the least gas
	var worst := {}                 ## node -> the most gas any hop on the way to it needs
	var tank := {}                  ## node -> the gas he has when he sets off from it
	var hops := {}
	var came := {}                  ## node -> the link that got there
	var open := [first]
	worst[first] = 0.0
	tank[first] = 1.0
	hops[first] = 0
	var links := {}
	while not open.is_empty():
		var best := 0
		for i in open.size():
			if worst[open[i]] < worst[open[best]] or (worst[open[i]] == worst[open[best]] and hops[open[i]] < hops[open[best]]):
				best = i
		var at: int = open[best]
		open.remove_at(best)
		if at == last:
			break
		if not links.has(at):
			links[at] = _links_from(at)
		for link in links[at]:
			# A crumbling slab is gone before a tank refills, so a run of them is
			# crossed on whatever gas he had when he stepped onto the first.
			if link.gas > tank[at] + 1e-6:
				continue
			var cost := maxf(worst[at], link.gas)
			var to: int = link.to
			# between routes as easy as each other, the one with fewer hops; and
			# a can of beans counts as several, so it is only used where it helps
			var count: int = hops[at] + (4 if link.kind == "beans" else 1)
			if not worst.has(to) or cost < worst[to] - 1e-6 or (is_equal_approx(cost, worst[to]) and count < hops[to]):
				worst[to] = cost
				tank[to] = tank[at] - link.gas if _nodes[to].kind == "crumble" else 1.0
				hops[to] = count
				came[to] = link
				if not open.has(to):
					open.append(to)

	var ok := worst.has(last)
	var route := []
	if ok:
		var at := last
		while at != first:
			route.push_front(came[at])
			at = came[at].from
	_report(index, name_, ok, route, worst)
	if _maps:
		_draw_map(index, name_, route)
	if ok and write_plan:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.shots"))
		var f := FileAccess.open("res://.shots/plan_%d.json" % (index + 1), FileAccess.WRITE)
		f.store_string(JSON.stringify(route, "  "))
	return ok


func _node_under(at: Vector2) -> int:
	for i in _nodes.size():
		for p in _nodes[i].poses:
			if at.x >= p[0] and at.x <= p[1] and absf(at.y - p[2]) < 0.1:
				return i
	return -1


func _report(index: int, name_: String, ok: bool, route: Array, worst: Dictionary) -> void:
	var x0 := 1e9
	var x1 := -1e9
	var y0 := 1e9
	var y1 := -1e9
	var covered := 0.0
	for g in _level.ground:
		x0 = minf(x0, g[0])
		x1 = maxf(x1, g[1])
		y0 = minf(y0, g[2])
		y1 = maxf(y1, g[2])
		covered += g[1] - g[0]
	var length := x1 - x0
	var kinds := {}
	for e in _level.enemies:
		kinds[e[0]] = kinds.get(e[0], 0) + 1
	var stops := [_level.start.x]
	for c in _level.checkpoints:
		stops.append(c.x)
	stops.append(_level.goal.x)
	var longest := 0.0
	for i in range(1, stops.size()):
		longest = maxf(longest, stops[i] - stops[i - 1])
	var farts := 0
	var narrow := 1e9
	var hard := []
	for link in route:
		if link.gas > 0.0:
			farts += 1
		if link.has("width"):
			narrow = minf(narrow, link.width)
		if link.gas >= 0.7:
			hard.append("x=%d (%d%%)" % [int(link.x), int(link.gas * 100)])
	print("")
	print("%d %s: %s" % [index + 1, name_, "OK" if ok else "NO WAY TO THE SUMMIT"])
	print("   length %d, climb %d, ground under %d%% of it" % [int(length), int(y1 - y0), int(covered / length * 100.0)])
	print("   critters %d (%.1f per 100): %s" % [_level.enemies.size(), _level.enemies.size() / length * 100.0, kinds])
	print("   rockfalls %d, movers %d, crumbling %d, wind boxes %d, bolter stretches %d" % [_level.rockfalls.size(),
			_level.movers.size(), _level.crumbles.size(), _level.wind.size(), _level.bolter.size()])
	print("   checkpoints %d, longest stretch between saves %d" % [_level.checkpoints.size(), int(longest)])
	print("   beans %d, pies %d, peppers %d, berries %d" % [_level.beans.size(), _level.pies.size(),
			_level.peppers.size(), _level.berries().size()])
	if ok:
		print("   easiest route: %d hops, %d need a fart, tightest uses %d%% of a tank, narrowest landing %.1f" % [
				route.size(), farts, int(worst[_node_under(_level.goal)] * 100.0), narrow])
		if not hard.is_empty():
			print("   hops over 70%%: %s" % ", ".join(hard))
	else:
		var far := -1e9
		for n in worst:
			for p in _nodes[n].poses:
				far = maxf(far, p[1])
		print("   got as far as x=%d" % int(far))
	for c in _level.checkpoints:
		if is_inf(_level.ground_at(c.x)) or absf(_level.ground_at(c.x) - c.y) > 0.01:
			print("   ! checkpoint at x=%s is not standing on the ground" % c.x)
	for e in _level.enemies:
		if e[0] in ["beaver", "ram", "porcupine"]:
			for x in [e[3], e[4], e[1]]:
				if absf(_level.ground_at(x) - e[2]) > 0.01 and not _on_ledge(x, e[2]):
					print("   ! %s at x=%s walks off its ground at x=%s" % [e[0], e[1], x])
					break


func _on_ledge(x: float, y: float) -> bool:
	for l in _level.ledges:
		if absf(x - l[0]) <= l[2] * 0.5 and absf(y - l[1]) < 0.01:
			return true
	return false


# ------------------------------------------------------------------ hops
func _links_from(from: int) -> Array:
	var out := []
	var node: Dictionary = _nodes[from]
	for to in _nodes.size():
		if to == from:
			continue
		var best := {}
		for target in _targets(_nodes[to]):
			for launch in _launches(node, target):
				launch.crumble = node.kind == "crumble"
				if absf(target.x - launch.x) > REACH_X + target.half or absf(target.y - launch.y) > REACH_Y:
					continue
				var found := _fly(launch, target, best.get("gas", 2.0))
				if not found.is_empty():
					best = found
					best.from = from
					best.to = to
					best.kind = _nodes[to].kind
			if best.get("gas", 2.0) <= 0.0:
				break
		if not best.is_empty():
			out.append(best)
	return out


func _targets(node: Dictionary) -> Array:
	## Where a hop to this node may end: {x, y, half, left, right, pose}.
	var out := []
	if node.kind == "beans":
		out.append({"x": node.at.x, "y": node.at.y, "half": 0.0, "beans": true})
	for p in node.poses:
		out.append({"x": (p[0] + p[1]) * 0.5, "y": p[2], "half": (p[1] - p[0]) * 0.5, "left": p[0], "right": p[1],
				"pose": p[3] if p.size() > 3 else -1.0, "mover": node.get("mover", -1)})
	return out




func _launches(node: Dictionary, target: Dictionary) -> Array:
	## Where on this node a hop to the target might start: {x, y, dir, jump, pose}.
	var out := []
	if node.kind == "beans":
		for dir in [1.0, -1.0]:
			# he may have caught the can by its edge, a little short and low
			out.append({"x": node.at.x - dir * 0.7, "y": node.at.y - 1.3, "dir": dir, "jump": false, "pose": -1.0,
					"mover": -1, "left": node.at.x, "right": node.at.x, "gas": 1.0})
		return out
	for p in node.poses:
		var xs := []
		var inset := minf(0.15, (p[1] - p[0]) * 0.5)
		if target.x > p[1]:
			# from the lip, or from further back if there is a step in the way
			for back in ([inset, 0.9, 2.2, 4.0] if _step_beside(p[1], p[2], 1.0) else [inset]):
				xs.append([maxf(p[1] - back, p[0] + inset), 1.0])
		elif target.x < p[0]:
			for back in ([inset, 0.9, 2.2, 4.0] if _step_beside(p[0], p[2], -1.0) else [inset]):
				xs.append([minf(p[0] + back, p[1] - inset), -1.0])
		else:
			# it is overhead: a run-up from either side, or straight up
			xs.append([clampf(target.x - target.half - 2.5, p[0] + inset, p[1] - inset), 1.0])
			xs.append([clampf(target.x + target.half + 2.5, p[0] + inset, p[1] - inset), -1.0])
			xs.append([clampf(target.x, p[0] + inset, p[1] - inset), 1.0])
		# and from beside any thermal that comes down this far
		for w in _level.wind:
			if w[5] > 0.0 and w[1] > p[0] and w[0] < p[1] and w[2] < p[2] + 2.5 and w[3] > p[2]:
				xs.append([clampf(w[0] - 0.6, p[0] + inset, p[1] - inset), 1.0])
				xs.append([clampf(w[1] + 0.6, p[0] + inset, p[1] - inset), -1.0])
		for x in xs:
			out.append({"x": x[0], "y": p[2], "dir": x[1], "jump": true, "pose": p[3] if p.size() > 3 else -1.0,
					"mover": node.get("mover", -1), "left": p[0], "right": p[1],
					"gas": 1.0})
	return out


func _step_beside(x: float, y: float, dir: float) -> bool:
	## Is there higher ground within a few units of x, on the side dir points to?
	for g in _level.ground:
		if g[2] > y + 0.01 and (g[0] - x) * dir < 6.0 and (g[1] - x) * dir > -0.5:
			return true
	return false


func _fly(launch: Dictionary, target: Dictionary, beat: float) -> Dictionary:
	## The cheapest way to play this hop that gets there, if it is cheaper than `beat`.
	var windy := false
	for w in _level.wind:
		if launch.x > w[0] - REACH_X and launch.x < w[1] + REACH_X:
			windy = true
	var flights: Array
	var origin := Vector2(launch.x, launch.y)
	var flip: float = launch.dir
	if windy:
		var key := "%.2f %.2f %d %s %s" % [launch.x, launch.y, int(launch.dir), launch.jump, launch.crumble]
		if not _windy.has(key):
			_windy[key] = _flights(origin, launch.dir, launch.jump, true, not launch.crumble)
		flights = _windy[key]
		origin = Vector2.ZERO
		flip = 1.0
	else:
		var key := [launch.jump, launch.crumble]
		if not _calm.has(key):
			_calm[key] = _flights(Vector2.ZERO, 1.0, launch.jump, false, not launch.crumble)
		flights = _calm[key]
	# the ledges and slabs that might be in the way: only those near the line of the hop
	var catchers := []
	var lo := minf(launch.x, target.x - target.half) - 3.0
	var hi := maxf(launch.x, target.x + target.half) + 3.0
	for row in _level.ledges + _level.crumbles:
		if row[0] > lo and row[0] < hi and absf(row[1] - launch.y) < REACH_Y:
			if target.has("beans") or absf(row[0] - target.x) > 0.01 or absf(row[1] - target.y) > 0.01:
				catchers.append(row)
	var rocks := []
	for g in _level.ground:
		if g[1] > lo - 2.0 and g[0] < hi + 2.0:
			rocks.append(g)
	# what a flight must at least be able to do, measured from where it starts
	var need_up: float = target.y - launch.y - (1.5 if target.has("beans") else 0.0)
	var need_along: float = (target.x - launch.x) * launch.dir - target.half - 1.0
	for flight in flights:           # cheapest first
		if flight.gas >= beat - 1e-6 or flight.gas > launch.gas + 1e-6:
			break
		if flight.up < need_up or flight.far < need_along:
			continue
		var path: PackedVector2Array = flight.path
		var before := Vector2(launch.x, launch.y)

		for i in path.size():
			var p := Vector2(origin.x + path[i].x * flip, origin.y + path[i].y)
			if _in_rock(p, rocks) or (p.y < before.y and _caught(before, p, catchers)):
				break
			before = p
			var there := false
			if target.has("beans"):
				there = Vector2(p.x, p.y + 0.6).distance_to(Vector2(target.x, target.y)) < 0.85
			else:
				var inset := minf(0.3, target.half * 0.5)
				# anywhere over it will do: from there he can let himself drop
				there = p.x > target.left + inset and p.x < target.right - inset and p.y > target.y + 0.3
			if there:
				var out := {"gas": flight.gas, "along": flight.along, "start": flight.start, "x": launch.x, "y": launch.y,
						"dir": launch.dir, "jump": launch.jump, "from_pose": launch.pose, "from_mover": launch.mover,
						"from_left": launch.left, "from_right": launch.right, "from_crumble": launch.crumble,
						"to_x": target.x, "to_y": target.y}
				if not target.has("beans"):
					out.width = target.half * 2.0
					out.to_pose = target.pose
					out.to_mover = target.mover
				return out
	return {}


func _caught(from: Vector2, to: Vector2, catchers: Array) -> bool:
	## Coming down, he lands on any ledge or slab in the way: he can go up
	## through them but not back down.
	for row in catchers:
		if from.y >= row[1] and to.y < row[1] and absf(to.x - row[0]) < row[2] * 0.5 + 0.6:
			return true
	return false


func _in_rock(p: Vector2, rocks: Array) -> bool:
	for g in rocks:
		if p.x > g[0] - HALF_WIDTH and p.x < g[1] + HALF_WIDTH and p.y < g[2] - 0.02:
			return true
	return false


func _flights(origin: Vector2, dir: float, jump: bool, windy: bool, run_up: bool) -> Array:
	## Every way of playing one hop from `origin`, cheapest first: each is
	## {gas, along, start, path}, the path a point every other tick.
	var out := []
	for step in GAS_STEPS + 1:
		var gas := float(step) / GAS_STEPS
		for start in STARTS:
			if step == 0 and start > 0.0:
				continue
			for along in ALONG + ([RIDE] if windy else []):
				var path := _flight(origin, dir, jump, windy, gas, start, along, run_up)
				# how high and how far along it ever gets, for throwing out hopeless ones early
				var up := 0.0
				var far := 0.0
				for p in path:
					up = maxf(up, p.y - origin.y)
					far = maxf(far, (p.x - origin.x) * dir)
				out.append({"gas": gas, "along": along, "start": start, "path": path, "up": up, "far": far})
	return out


func _flight(origin: Vector2, dir: float, jump: bool, windy: bool, budget: float, start: float, along: float,
		run_up: bool) -> PackedVector2Array:
	## run_up: he leaves the ground at full speed. Without one (off a crumbling
	## slab, where there is no time, or when he means to go slower) he starts
	## from a standstill. Either way his speed along only changes as fast as it
	## does in the air.
	var path := PackedVector2Array()
	var p := origin
	var vx := dir * SPEED if (run_up and (along > 0.99 or along == RIDE)) else 0.0
	var vy := JUMP_VELOCITY if jump else -3.0      # from a can of beans: already falling a little
	var used := 0.0
	var t := 0.0
	var free := 0.0             ## seconds since he was last waiting in a thermal: `start` counts from then
	var tick := 0
	while t < 9.0 and p.y > origin.y - REACH_Y:
		var wind := Vector2.ZERO
		var push := along
		if along == RIDE:
			push = 1.0
		if windy:
			for w in _level.wind:
				if p.x > w[0] and p.x < w[1] and p.y + 0.6 > w[2] and p.y + 0.6 < w[3]:
					wind += Vector2(w[4], w[5])
					if along == RIDE and w[5] > 0.0 and p.y + 0.6 < w[3] - 1.5 and p.x > w[0] + 0.8:
						push = 0.0
						free = 0.0
		var farting := free >= start and used < budget - 1e-6
		if farting:
			if vy > FART_RISE:
				vy = maxf(vy - GRAVITY * DT, FART_RISE)
			else:
				used += DT / FART_TIME
				vy = move_toward(vy, FART_RISE, FART_ACCEL * DT)
		elif wind.y > 0.0:
			if vy < wind.y:
				vy = move_toward(vy, wind.y, 46.0 * DT)
			else:
				vy = maxf(vy - GRAVITY * DT, wind.y)
		else:
			vy = maxf(vy - GRAVITY * DT, -MAX_FALL)
		vx = move_toward(vx, dir * push * SPEED * (1.1 if farting else 1.0) + wind.x, AIR_ACCEL * DT)
		p.x += vx * DT
		p.y += vy * DT
		t += DT
		free += DT
		tick += 1
		if tick % 2 == 0:
			path.append(p)
	return path


# ------------------------------------------------------------------ maps
const PX := 8.0                 ## pixels to a unit
const MARGIN := 5.0             ## units of sky above, and of rock below

var _svg: PackedStringArray
var _map_top := 0.0
var _map_left := 0.0


func _draw_map(index: int, name_: String, route: Array) -> void:
	var x0 := 1e9
	var x1 := -1e9
	var y0 := 1e9
	var y1 := -1e9
	for g in _level.ground:
		x0 = minf(x0, g[0])
		x1 = maxf(x1, g[1])
		y0 = minf(y0, g[2])
		y1 = maxf(y1, g[2])
	for n in _nodes:
		for p in n.poses:
			y1 = maxf(y1, p[2])
	for b in _level.beans + _level.pies + _level.peppers:
		y1 = maxf(y1, b.y)
	for r in _level.rockfalls:
		y1 = maxf(y1, r[1])
	for wd in _level.wind:
		y1 = maxf(y1, wd[3])
	for e in _level.enemies:
		y1 = maxf(y1, e[2] + (e[3] if e[0] == "trout" else 0.0))
	_map_left = x0
	_map_top = y1 + MARGIN + 3.0
	var bottom := y0 - MARGIN - 3.0
	var w := (x1 - x0) * PX
	var h := (_map_top - bottom) * PX
	var snowy := _level.snow_line < 1e8
	_svg = PackedStringArray()
	_svg.append('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="sans-serif">' % [w, h, w, h])
	_svg.append('<rect width="%d" height="%d" fill="#bfe0f5"/>' % [w, h])
	for wd in _level.wind:
		_box(wd[0], wd[1], wd[2], wd[3], "#ffffff", 0.55)
		var arrow := "↑" if wd[5] > 0.0 else ("→" if wd[4] > 0.0 else "←")
		_text((wd[0] + wd[1]) * 0.5, (wd[2] + wd[3]) * 0.5, arrow, 30, "#6d93b3")
	for wt in _level.water:
		_box(wt[0], wt[1], bottom, wt[2], "#3a7fc4", 1.0)
	for g in _level.ground:
		_box(g[0], g[1], bottom, g[2], "#8a6a4a", 1.0)
		var top := "#f4f8fc" if snowy and g[2] >= _level.snow_line else "#5ea845"
		for ice in _level.ice:
			if ice[0] < g[1] and ice[1] > g[0]:
				_box(maxf(ice[0], g[0]), minf(ice[1], g[1]), g[2] - 0.6, g[2], "#9fdcf5", 1.0)
				top = ""
		if top != "":
			_box(g[0], g[1], g[2] - 0.6, g[2], top, 1.0)
		for ice in _level.ice:
			if top == "" and (ice[0] > g[0] or ice[1] < g[1]):
				# only part of it is ice: grass on the rest
				if ice[0] > g[0]:
					_box(g[0], minf(ice[0], g[1]), g[2] - 0.6, g[2], "#f4f8fc" if snowy and g[2] >= _level.snow_line else "#5ea845", 1.0)
				if ice[1] < g[1]:
					_box(maxf(ice[1], g[0]), g[1], g[2] - 0.6, g[2], "#f4f8fc" if snowy and g[2] >= _level.snow_line else "#5ea845", 1.0)
	for b in _level.bolter:
		_svg.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#e8413c" stroke-width="5" stroke-dasharray="14 8"/>' % [
				_x(b[1]), _y(_level.surface(b[1]) + 0.3), _x(b[0]), _y(_level.surface(b[0]) + 0.3)])
		_text((b[0] + b[1]) * 0.5, _level.surface((b[0] + b[1]) * 0.5) - 2.2, "BOLTER every %ss" % b[2], 15, "#ffd9d0")
	for l in _level.ledges:
		_box(l[0] - l[2] * 0.5, l[0] + l[2] * 0.5, l[1] - 0.5, l[1], "#4f8f3a", 1.0)
	for c in _level.crumbles:
		_box(c[0] - c[2] * 0.5, c[0] + c[2] * 0.5, c[1] - 0.5, c[1], "#c9c2b2", 1.0, "#6b6558", "5 3")
	for m in _level.movers:
		var colour := "#7a5232" if m[0] == "log" else "#4f8f3a"
		_box(m[1] + m[4] - m[3] * 0.5, m[1] + m[4] + m[3] * 0.5, m[2] + m[5] - 0.5, m[2] + m[5], colour, 0.35)
		_box(m[1] - m[3] * 0.5, m[1] + m[3] * 0.5, m[2] - 0.5, m[2], colour, 1.0)
		_svg.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#222" stroke-width="1.5" stroke-dasharray="3 3"/>' % [
				_x(m[1]), _y(m[2] - 0.25), _x(m[1] + m[4]), _y(m[2] + m[5] - 0.25)])
	for r in _level.rockfalls:
		_svg.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#5f6876" stroke-width="2" stroke-dasharray="2 5"/>' % [
				_x(r[0]), _y(r[1]), _x(r[0]), _y(r[2])])
		_dot(r[0], r[1], 0.6, "#5f6876")
	if not route.is_empty():
		var pts := PackedStringArray()
		pts.append("%.1f,%.1f" % [_x(_level.start.x), _y(_level.start.y + 0.6)])
		for link in route:
			pts.append("%.1f,%.1f" % [_x(link.x), _y(link.y + 0.6)])
			pts.append("%.1f,%.1f" % [_x(link.to_x), _y(link.to_y + 0.6)])
		_svg.append('<polyline points="%s" fill="none" stroke="#000" stroke-opacity="0.35" stroke-width="2"/>' % " ".join(pts))
	for b in _level.berries():
		_dot(b.x, b.y, 0.22, "#5b3bc0")
	for b in _level.beans:
		_dot(b.x, b.y, 0.55, "#c8d64c", "#3d4a12")
	for b in _level.pies:
		_dot(b.x, b.y, 0.6, "#e9a23b", "#5b3bc0")
		_text(b.x, b.y - 0.3, "♥", 11, "#b3122a")
	for b in _level.peppers:
		_dot(b.x, b.y, 0.55, "#e8413c", "#7a0d0a")
	var looks := {"beaver": ["#7a4a25", "b"], "ram": ["#d8d0c0", "R"], "porcupine": ["#2d2a26", "P"], "eagle": ["#ffffff", "e"],
			"diver": ["#c9962f", "D"], "trout": ["#e88a7a", "t"], "squirrel": ["#c0502a", "s"]}
	for e in _level.enemies:
		var look: Array = looks[e[0]]
		if e[0] in ["beaver", "ram", "porcupine", "eagle", "diver"]:
			_svg.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="2" stroke-opacity="0.8"/>' % [
					_x(e[3]), _y(e[2] + 0.5), _x(e[4]), _y(e[2] + 0.5), look[0]])
		elif e[0] == "trout":
			_svg.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="2" stroke-dasharray="2 3"/>' % [
					_x(e[1]), _y(e[2]), _x(e[1]), _y(e[2] + e[3]), look[0]])
		_dot(e[1], e[2] + 0.5, 0.62, look[0], "#111")
		_text(e[1], e[2] + 0.2, look[1], 10, "#fff" if e[0] in ["beaver", "porcupine", "squirrel"] else "#111")
	for c in _level.checkpoints:
		_box(c.x - 0.12, c.x + 0.12, c.y, c.y + 2.0, "#5b4030", 1.0)
		_box(c.x - 0.7, c.x + 0.7, c.y + 1.3, c.y + 2.0, "#ffd23f", 1.0, "#5b4030")
	_box(_level.goal.x - 0.1, _level.goal.x + 0.1, _level.goal.y, _level.goal.y + 3.0, "#333", 1.0)
	_svg.append('<polygon points="%.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="#e8413c"/>' % [_x(_level.goal.x), _y(_level.goal.y + 3.0),
			_x(_level.goal.x + 1.8), _y(_level.goal.y + 2.5), _x(_level.goal.x), _y(_level.goal.y + 2.0)])
	_dot(_level.start.x, _level.start.y + 0.6, 0.6, "#111", "#fff")
	_svg.append('<text x="12" y="26" font-size="20" font-weight="bold" fill="#123">%d · %s</text>' % [index + 1,
			name_.capitalize()])
	_svg.append("</svg>")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/maps"))
	var f := FileAccess.open("res://docs/maps/%d_%s.svg" % [index + 1, name_], FileAccess.WRITE)
	f.store_string("\n".join(_svg))


func _x(x: float) -> float:
	return (x - _map_left) * PX


func _y(y: float) -> float:
	return (_map_top - y) * PX


func _box(x0: float, x1: float, y0: float, y1: float, fill: String, opacity: float, stroke := "", dash := "") -> void:
	var extra := ""
	if stroke != "":
		extra = ' stroke="%s" stroke-width="1.2"' % stroke
	if dash != "":
		extra += ' stroke-dasharray="%s"' % dash
	_svg.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" fill-opacity="%.2f"%s/>' % [_x(x0), _y(y1),
			(x1 - x0) * PX, (y1 - y0) * PX, fill, opacity, extra])


func _dot(x: float, y: float, r: float, fill: String, stroke := "") -> void:
	var extra := "" if stroke == "" else ' stroke="%s" stroke-width="1.2"' % stroke
	_svg.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s"%s/>' % [_x(x), _y(y), r * PX, fill, extra])


func _text(x: float, y: float, text: String, size: int, fill: String) -> void:
	_svg.append('<text x="%.1f" y="%.1f" font-size="%d" font-weight="bold" text-anchor="middle" fill="%s">%s</text>' % [_x(x),
			_y(y), size, fill, text])
