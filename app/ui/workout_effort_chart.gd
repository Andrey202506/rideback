class_name WorkoutEffortChart
extends WorkoutChart
## A structured workout's steps with an effort the rider sets by hand (R345): the same blocks as
## `WorkoutChart`, drawn at the chosen effort, a tip of watts and time wherever the pointer
## rests on a step, and an orange line at the rider's FTP that drags up and down. The line is the
## effort of the whole workout, as the market's leading app draws it: at 100 % the steps ask what
## the plan says; higher asks more of every step, and the watts the steps ask are shown as they
## will be held. The effort can also be typed as a percentage, and a step clicked on the chart
## can be dragged up or down, or given its power as a number (decision of 02.01).
##
## The FTP of the profile is not touched here: it is the rider's own figure, on the Rider sheet.
## A ride that finds a better one offers it when it ends (R345).

## The effort changed by a drag; the steps' targets follow it.
signal effort_changed(effort: float)
## A step was clicked on the chart, or −1 when the selection is cleared.
signal step_selected(index: int)
## A step's power was changed on the chart; the plan's step carries the new figure.
signal step_changed(index: int)

enum Drag { NONE, EFFORT, STEP }

## The effort the whole workout is ridden at: 1.0 as the plan says.
const MIN_EFFORT: float = 0.4
const MAX_EFFORT: float = 1.6
## The share of FTP the line stands at, and the handle's room to be grabbed.
const HANDLE_RADIUS: float = 7.0
const GRAB_ROOM: float = 12.0
## The largest power a step can be given from the chart, in watts.
const STEP_MAX_W: float = 2000.0

var _effort: float = 1.0
var _drag: int = Drag.NONE
var _selected: int = -1
var _tip: Label = Label.new()
## The base scale the steps were laid out with, before the effort and edits stretched them.
var _base_top: float = 1.0
## The scale held while a drag is under way, so the pointer and the bar share one mapping.
var _held_top: float = -1.0
var _press_y: float = 0.0
var _press_from: float = 0.0
var _press_to: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_VSIZE
	mouse_exited.connect(_on_mouse_exited)
	_tip.add_theme_font_override("font", UiTheme.font_semibold())
	_tip.add_theme_font_size_override("font_size", UiTheme.HINT)
	_tip.add_theme_color_override("font_color", UiTheme.TEXT)
	_tip.add_theme_stylebox_override(
		"normal",
		_stylebox(Color(UiTheme.CARD, 0.98), UiTheme.RADIUS_CARD, UiTheme.NEAR, UiTheme.NEAR)
	)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.visible = false
	add_child(_tip)


## Draws the steps at this effort. The base scale is kept so the top covers the effort's full
## range: the line can be dragged to 160 % and every bar stays inside the chart.
func set_steps(steps: Array, ftp_w: float) -> void:
	_selected = -1
	_drag = Drag.NONE
	_held_top = -1.0
	_tip.visible = false
	super.set_steps(steps, ftp_w)
	_base_top = super.top_w()


## The power at the top of the chart: the plan's scale with room for the full effort range, or
## more when an edited step needs it.
func top_w() -> float:
	if _held_top > 0.0:
		return _held_top
	return maxf(_base_top * MAX_EFFORT, super.top_w() * _effort)


## The effort as a share of the plan: 1.0 asks exactly what the plan says.
func effort() -> float:
	return _effort


## The steps are drawn at this effort, as their watts are shown.
func watts_scale() -> float:
	return _effort


## Sets the effort without a drag, e.g. when the sheet opens or the percentage is typed.
func set_effort(effort: float) -> void:
	var chosen: float = clampf(effort, MIN_EFFORT, MAX_EFFORT)
	if absf(chosen - _effort) < 0.005:
		return
	_effort = chosen
	queue_redraw()


## Chooses a step without a click, e.g. from a test or the keyboard; -1 clears it.
func select_step(index: int) -> void:
	_selected = index if index >= 0 and index < _steps.size() else -1
	step_selected.emit(_selected)
	queue_redraw()


## Forgets the chosen step.
func clear_selection() -> void:
	_tip.visible = false
	if _selected != -1:
		_selected = -1
		step_selected.emit(-1)
	queue_redraw()


## Gives step `index` a new peak power in watts at 100 % effort, keeping a ramp's shape; the
## plan's step is the same dictionary and takes the figures at once.
func set_step_power(index: int, peak_w: float) -> void:
	if index < 0 or index >= _steps.size():
		return
	var step: Dictionary = _steps[index]
	if step.get("from_w") == null:
		return
	var from_w: float = step["from_w"]
	var to_w: float = step["to_w"]
	var old_peak: float = maxf(maxf(from_w, to_w), 0.001)
	var new_peak: float = clampf(peak_w, 0.0, STEP_MAX_W)
	if old_peak < 0.01:
		_write_step(step, new_peak, new_peak)
	else:
		_write_step(step, from_w * new_peak / old_peak, to_w * new_peak / old_peak)
	step_changed.emit(index)
	queue_redraw()


func _draw() -> void:
	super._draw()
	if _steps.is_empty():
		return
	if _selected >= 0 and _selected < _steps.size():
		var bounds: Vector2 = _step_bounds(_selected)
		draw_rect(
			Rect2(bounds.x, 0.0, bounds.y - bounds.x, size.y), Color(UiTheme.TEXT, 0.75), false, 2.0
		)
	var top: float = maxf(top_w(), 1.0)
	var y: float = size.y - _ftp_w * _effort / top * size.y
	var line: Color = UiTheme.INFO
	draw_dashed_line(Vector2(0.0, y), Vector2(size.x, y), Color(line, 0.9), 2.0, 8.0, true)
	draw_circle(Vector2(size.x - HANDLE_RADIUS - 2.0, y), HANDLE_RADIUS, Color(1, 1, 1))
	draw_circle(Vector2(size.x - HANDLE_RADIUS - 2.0, y), HANDLE_RADIUS - 2.0, Color(line, 0.95))
	var font: Font = UiTheme.font_semibold()
	var text: String = (
		"%s %d %s · %d%%" % [tr("FTP"), roundi(_ftp_w), Units.word("W"), roundi(_effort * 100.0)]
	)
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var label_x: float = maxf(size.x - width - 26.0, 4.0)
	draw_rect(
		Rect2(label_x - 4.0, maxf(y - 20.0, 0.0), width + 8.0, 17.0), Color(UiTheme.CARD, 0.88)
	)
	draw_string(font, Vector2(label_x, y - 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, line)


func _gui_input(event: InputEvent) -> void:
	if _steps.is_empty():
		return
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		if _drag == Drag.EFFORT:
			_drag_effort(motion.position.y)
			accept_event()
			return
		if _drag == Drag.STEP:
			_drag_step(motion.position.y)
			accept_event()
			return
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT != 0:
			return
		_show_tip(motion.position)
	elif event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.button_index != MOUSE_BUTTON_LEFT:
			return
		if click.pressed:
			_press(click.position)
			accept_event()
		elif _drag != Drag.NONE:
			_drag = Drag.NONE
			_held_top = -1.0
			queue_redraw()
			accept_event()


## A press takes the handle or the empty line for the effort, and a bar (or its column) for its
## step. A bar lying under the line belongs to the step; the handle always belongs to the line.
func _press(at: Vector2) -> void:
	var index: int = _step_at(at.x)
	var on_bar: bool = index >= 0 and _inside_bar(at, index)
	var on_handle: bool = _near_handle(at)
	var on_line: bool = _near_line(at)
	_tip.visible = false
	if on_handle or (on_line and not on_bar):
		_drag = Drag.EFFORT
		_held_top = top_w()
		_drag_effort(at.y)
		return
	if index < 0:
		return
	_selected = index
	_drag = Drag.STEP
	_held_top = top_w()
	_press_y = at.y
	var step: Dictionary = _steps[index]
	if step.get("from_w") != null:
		var from_w: float = step["from_w"]
		var to_w: float = step["to_w"]
		_press_from = from_w
		_press_to = to_w
	else:
		_press_from = 0.0
		_press_to = 0.0
	step_selected.emit(index)
	queue_redraw()


func _drag_effort(at_y: float) -> void:
	var top: float = maxf(top_w(), 1.0)
	var watts: float = (size.y - at_y) / size.y * top
	# Whole percents, so the line and the typed field say the same number.
	var chosen: float = roundf(watts / _ftp_w * 100.0) / 100.0
	set_effort(chosen)
	effort_changed.emit(_effort)
	queue_redraw()


func _drag_step(at_y: float) -> void:
	if _selected < 0 or _selected >= _steps.size():
		return
	var step: Dictionary = _steps[_selected]
	if step.get("from_w") == null:
		return
	var top: float = maxf(top_w(), 1.0)
	var delta_watts: float = (_press_y - at_y) / maxf(size.y, 1.0) * top
	var delta_base: float = delta_watts / _effort
	var max_base: float = top / _effort
	var from_w: float = clampf(_press_from + delta_base, 0.0, max_base)
	var to_w: float = clampf(_press_to + delta_base, 0.0, max_base)
	_write_step(step, from_w, to_w)
	step_changed.emit(_selected)
	queue_redraw()


## Writes the base watts (at 100 % effort) and the matching shares into the plan's step.
func _write_step(step: Dictionary, from_w: float, to_w: float) -> void:
	step["from_w"] = from_w
	step["to_w"] = to_w
	if step.has("from_pct"):
		var ftp: float = maxf(_ftp_w, 1.0)
		step["from_pct"] = from_w / ftp * 100.0
		step["to_pct"] = to_w / ftp * 100.0


## The line, and its handle at the right, can be taken by a pointer that comes near them.
func _near_line(at: Vector2) -> bool:
	return absf(at.y - _line_y()) <= GRAB_ROOM


func _near_handle(at: Vector2) -> bool:
	return (
		at.x > size.x - 2.0 * HANDLE_RADIUS - 18.0 and absf(at.y - _line_y()) <= HANDLE_RADIUS + 8.0
	)


## Whether `at` lies on the filled part of step `index` at its x.
func _inside_bar(at: Vector2, index: int) -> bool:
	var bounds: Vector2 = _step_bounds(index)
	if bounds.y <= bounds.x or at.x < bounds.x or at.x > bounds.y:
		return false
	var step: Dictionary = _steps[index]
	var top: float = maxf(top_w(), 1.0)
	var value: float
	if step.get("from_w") == null:
		value = top if step.get("all_out", false) else _ftp_w * FREE_SHARE * _effort
	else:
		var from_w: float = step["from_w"]
		var to_w: float = step["to_w"]
		var share: float = clampf((at.x - bounds.x) / (bounds.y - bounds.x), 0.0, 1.0)
		value = lerpf(from_w, to_w, share) * _effort
	var top_y: float = size.y - value / top * size.y
	return at.y >= top_y - 3.0 and at.y <= size.y + 3.0


func _line_y() -> float:
	return size.y - _ftp_w * _effort / maxf(top_w(), 1.0) * size.y


## The x span of step `index` in the chart.
func _step_bounds(index: int) -> Vector2:
	var start: float = 0.0
	for i: int in range(index):
		var seconds: float = _steps[i]["duration_s"]
		start += seconds
	var duration: float = _steps[index]["duration_s"]
	var total: float = maxf(_duration, 0.001)
	return Vector2(start / total * size.x, (start + duration) / total * size.x)


## A tip over the step the pointer rests on: what it asks, at this effort, and for how long.
func _show_tip(at: Vector2) -> void:
	var index: int = _step_at(at.x)
	if index < 0:
		_tip.visible = false
		return
	var step: Dictionary = _steps[index]
	var watts: Variant = step["from_w"]
	# The step's figures arrive as Variants from the core: read them as typed values, as a cast of
	# a Variant is unsafe for this project's typed-strict build.
	var all_out: bool = step.get("all_out", false)
	var asked: String = tr("All out")
	if not all_out:
		if watts == null:
			asked = tr("Free")
		else:
			var from_w: float = watts
			var to_w: float = step["to_w"]
			if absf(to_w - from_w) < 0.01:
				asked = tr("%d W") % roundi(from_w * _effort)
			else:
				asked = (
					"%d–%d %s" % [roundi(from_w * _effort), roundi(to_w * _effort), Units.word("W")]
				)
	var seconds: float = step["duration_s"]
	var name: String = step.get("message", "")
	if name.is_empty():
		name = tr("Step %d") % (index + 1)
	_tip.text = "%s · %s · %s" % [asked, UiTheme.duration(seconds), name]
	_tip.reset_size()
	var left: float = clampf(at.x - _tip.size.x / 2.0, 0.0, maxf(size.x - _tip.size.x, 0.0))
	_tip.position = Vector2(left, maxf(_tip.size.y * -1.0 - 4.0, 0.0))
	_tip.visible = true


## The index of the step drawn at `x`, or −1 outside the chart.
func _step_at(x: float) -> int:
	if _steps.is_empty() or x < 0.0 or x > size.x:
		return -1
	for index: int in range(_steps.size()):
		var bounds: Vector2 = _step_bounds(index)
		if x >= bounds.x and (x < bounds.y or index == _steps.size() - 1):
			return index
	return -1


func _on_mouse_exited() -> void:
	if _drag == Drag.NONE:
		_tip.visible = false


func _stylebox(color: Color, radius: int, horizontal: int, vertical: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.content_margin_left = horizontal
	box.content_margin_right = horizontal
	box.content_margin_top = vertical
	box.content_margin_bottom = vertical
	box.anti_aliasing = true
	return box
