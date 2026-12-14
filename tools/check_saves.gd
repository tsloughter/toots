extends SceneTree
## Run with --headless --path . -s tools/check_saves.gd.
## Use fresh Game instances and a separate file so the real save stays put.

const GameScript := preload("res://scripts/game.gd")
const Level := preload("res://scripts/level.gd")

var _path := "user://check-saves-%d.json" % OS.get_process_id()
var _failed := false


func _start() -> GameScript:
	var game := GameScript.new()
	game._save_path = _path
	game._load_progress()
	return game


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _init() -> void:
	var game := _start()
	_check(game.level == 0 and game.cleared.is_empty(), "Expected a fresh trail")
	_check(game.record_win(4, 10, 80) == OK, "First save failed")
	game.free()

	game = _start()
	_check(game.level == 1 and not game.fresh_win and game.resume.is_empty(), "Wrong restart state")
	_check(game.cleared == {0: {"berries": 4, "total": 10, "secs": 80}}, "Lost the first record")
	game.level = 0
	game.record_win(4, 10, 60)
	game.record_win(3, 10, 30)
	for i in range(1, Level.count()):
		game.level = i
		_check(game.record_win(0, 10, 90) == OK, "Save failed on level %d" % (i + 1))
	game.free()

	game = _start()
	_check(game.level == Level.count() - 1 and game.cleared.size() == Level.count(), "Lost final summit")
	_check(game.cleared.get(0) == {"berries": 4, "total": 10, "secs": 60}, "Wrong best run")
	game.free()

	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		Level.FILES[0]: {"berries": 1, "total": 10, "secs": 9},
		Level.FILES[1]: {"berries": 11, "total": 10, "secs": 9},
		Level.FILES[2]: {"berries": "oops"},
		"unknown": {"berries": 1, "total": 10, "secs": 9},
	}))
	file.close()
	game = _start()
	_check(game.level == 1 and game.cleared.keys() == [0], "Invalid records affected the trail")
	game._save_path = _path + "/unwritable"
	_check(game.record_win(1, 10, 9) != OK and game.is_cleared(1), "Failed save lost session progress")
	game.free()
	DirAccess.remove_absolute(_path)
	if not _failed:
		print("Trail save checks passed")
	quit(1 if _failed else 0)
