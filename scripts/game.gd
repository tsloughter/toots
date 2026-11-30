extends Node
## Autoload: what outlives a scene. The key bindings, which circle on the map
## Toots is standing on, what he has cleared so far, and the way between the
## map and a level.

const MAP := "res://scenes/map.tscn"
## The biggest window that still gets 4x MSAA: a little over 1920 x 1080.
const MSAA_MAX_PIXELS := 2_400_000

var level := 0                  ## the circle Toots stands on, and the level being played
var cleared := {}               ## level -> {berries, total, secs}: the best run of each
var fresh_win := false          ## set by a win, for the map to cheer about once
var map_terrain: RefCounted     ## built on the first visit to the map and kept; see map_terrain.gd
## Set when Toots runs out of hearts and tries again: the level starts over
## from the last signpost he reached, with the clock still running.
var resume := {}                ## {level, checkpoint, secs}, or empty

var _leaving := false


func _ready() -> void:
	_bind("move_left", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], JOY_AXIS_LEFT_X, -1.0)
	_bind("move_right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], JOY_AXIS_LEFT_X, 1.0)
	_bind("jump", [KEY_SPACE, KEY_W, KEY_UP, KEY_Z], [JOY_BUTTON_A])
	_bind("fart", [KEY_SHIFT, KEY_X, KEY_F], [JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER])
	_bind("restart", [KEY_R], [JOY_BUTTON_BACK])
	_bind("music", [KEY_M], [])
	# the map: left and right are shared with the levels
	_bind("map_up", [KEY_W, KEY_UP], [JOY_BUTTON_DPAD_UP], JOY_AXIS_LEFT_Y, -1.0)
	_bind("map_down", [KEY_S, KEY_DOWN], [JOY_BUTTON_DPAD_DOWN], JOY_AXIS_LEFT_Y, 1.0)
	_bind("confirm", [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE], [JOY_BUTTON_A, JOY_BUTTON_START])
	get_window().size_changed.connect(_fit_antialiasing)
	_fit_antialiasing()


func _bind(action: String, keys: Array, buttons: Array, axis := -1, axis_value := 0.0) -> void:
	InputMap.add_action(action, 0.4)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		InputMap.action_add_event(action, e)
	if axis >= 0:
		var e := InputEventJoypadMotion.new()
		e.axis = axis
		e.axis_value = axis_value
		InputMap.action_add_event(action, e)


## 4x MSAA suits all the thin needles and feathers best, but what it costs grows
## with the window: full screen at 2880 x 1800 on an integrated GPU it took
## longer than the rest of the frame put together (27 ms a frame, against 13 ms
## with FXAA), and with pixels that small the two are hard to tell apart. So a
## big window gets FXAA instead. (The MSAA setting in project.godot only applies
## until this first runs.)
func _fit_antialiasing() -> void:
	var window := get_window()
	var big := window.size.x * window.size.y > MSAA_MAX_PIXELS
	window.msaa_3d = Viewport.MSAA_DISABLED if big else Viewport.MSAA_4X
	window.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if big else Viewport.SCREEN_SPACE_AA_DISABLED


func is_cleared(index: int) -> bool:
	return cleared.has(index)


func record_win(berries: int, total: int, secs: int) -> void:
	fresh_win = true
	var best: Dictionary = cleared.get(level, {})
	if best.is_empty() or berries > best.berries or (berries == best.berries and secs < best.secs):
		cleared[level] = {"berries": berries, "total": total, "secs": secs}


func go(scene: String) -> void:
	## Deferred: changing on the spot pulls the scene out of the tree while
	## the rest of this frame's _process still wants to read positions from it.
	if _leaving:
		return
	_leaving = true
	_change.call_deferred(scene)


func _change(scene: String) -> void:
	get_tree().change_scene_to_file(scene)
	_leaving = false


func label(parent: Node, size: int, color: Color, outline: int) -> Label:
	## The chunky outlined text used for titles, prompts and hints.
	var l := Label.new()
	var s := LabelSettings.new()
	s.font_size = size
	s.font_color = color
	s.outline_size = outline
	s.outline_color = Color(0.05, 0.07, 0.1)
	s.shadow_size = 6
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_offset = Vector2(0, 4)
	l.label_settings = s
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
