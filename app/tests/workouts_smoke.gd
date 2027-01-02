extends SceneTree
## Headless checks of the Workouts tab's planned workouts (R81): the day's workouts from the
## platform holding the rider's plan are listed with a button that chooses each, are edited
## only as copies, the section is hidden without such an account, and says so when nothing is
## planned. Choosing another course clears the build log of the one before (R93).
## Run: godot --headless --path app -s res://tests/workouts_smoke.gd

var _failed: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_planned()
	_course_choice()
	await _layout()
	await _chart_editing()
	if not _failed:
		print("WORKOUTS SMOKE TEST PASSED")
	quit(1 if _failed else 0)


func _planned() -> void:
	var tab: WorkoutsTab = WorkoutsTab.new()
	root.add_child(tab)
	var panel: PanelContainer = tab._planned_panel
	_check(not panel.visible, "no plan section without an account")
	var plans: Array = [
		_plan("planned:intervals:1", "Sweet spot", "intervals.icu"),
		_plan("builtin:recovery-30", "Recovery 30", ""),
	]
	tab._options.set_plans(plans)
	tab._show_planned(plans)
	_check(panel.visible, "the section shows with a plan")
	var rows: VBoxContainer = tab._planned_rows
	var buttons: Array[Node] = rows.find_children("*", "Button", true, false)
	_check(
		buttons.size() == 1,
		"a button per planned workout, not per library one: %d" % buttons.size()
	)
	var labels: Array[Node] = rows.find_children("*", "Label", true, false)
	var text: String = (labels[0] as Label).text if not labels.is_empty() else ""
	_check(text.begins_with("Sweet spot") and text.ends_with("intervals.icu"), "named: %s" % text)
	_check(not tab._planned_note.visible, "no note while something is planned")
	(buttons[0] as Button).pressed.emit()
	var chosen: Dictionary = tab.workout()
	var chosen_plan: Dictionary = chosen["plan"]
	var chosen_id: String = chosen_plan.get("id", "")
	_check(chosen_id == "planned:intervals:1", "chosen on a click: %s" % chosen)
	# The plan stays the platform's: edited as a copy in the library, never deleted.
	var edit: Button = tab._edit_button
	_check(edit.text == "Edit a copy…", "a planned workout is edited as a copy: %s" % edit.text)
	tab._show_planned([plans[1]])
	_check(rows.find_children("*", "Button", true, false).is_empty(), "nothing listed")
	_check(
		tab._planned_note.visible and tab._planned_note.text == "Nothing planned for today.",
		"an empty day says so: %s" % tab._planned_note.text
	)
	tab.free()


## A `OrqwaApp.workouts()` entry, planned on `platform` or from the library when empty.
static func _plan(id: String, workout_name: String, platform: String) -> Dictionary:
	return {
		"id": id,
		"name": workout_name,
		"description": "",
		"duration_s": 3600.0,
		"builtin": id.begins_with("builtin:"),
		"planned": platform,
		"steps": [],
	}


## The log of the world built for one course goes once another is chosen; the log of a world
## still being built stays.
func _course_choice() -> void:
	var tab: WorkoutsTab = WorkoutsTab.new()
	root.add_child(tab)
	var where: OptionButton = tab._where
	where.add_item("Alps")
	where.add_item("Coast")
	var log: PreparationLog = tab._log
	log.start()
	log.step("Building 3D world", "chunks", 40, 40)
	tab._building = true
	where.item_selected.emit(2)
	_check(log.visible and not log.steps().is_empty(), "a build under way keeps its log")
	tab._building = false
	log.finish()
	where.item_selected.emit(2)
	_check(not log.visible and log.steps().is_empty(), "another course clears the built one's log")
	tab.free()


## The page of the workouts (02.01): both cards stand side by side with no scroll at the
## smallest window; the whole chart and all its steps fit inside the page.
func _layout() -> void:
	var tab: WorkoutsTab = WorkoutsTab.new()
	tab.theme = UiTheme.build()
	root.add_child(tab)
	tab._options.set_plans([_workout_plan()])
	tab._options.set_workout({"kind": "plan", "id": "builtin:vo2max-5x3"})
	tab._show_plan()
	tab.size = Vector2(1440.0, 703.0)
	for i: int in range(8):
		await process_frame
	var panel: PanelContainer = tab.get("_panel")
	var left: VBoxContainer = tab.get("_left")
	var chart: WorkoutEffortChart = tab.get("_plan_chart")
	_check(
		absf(panel.size.y - panel.get_combined_minimum_size().y) <= 1.0,
		(
			"the right card is as tall as its content: %s of %s"
			% [panel.size.y, panel.get_combined_minimum_size().y]
		)
	)
	_check(
		panel.position.x > left.position.x and tab.columns == 2,
		"on a wide window the cards stand side by side: %s, %s" % [panel.position, left.position]
	)
	var kind: OptionButton = tab._options.get("_kind")
	var power: SpinBox = tab._options.get("_power")
	var where: OptionButton = tab._where
	_check(
		(
			is_equal_approx(kind.size.x, where.size.x)
			and is_equal_approx(kind.size.y, where.size.y)
			and is_equal_approx(power.size.x, where.size.x)
		),
		(
			"the fields on the left and on the right share width and height: %s, %s, %s"
			% [kind.size, power.size, where.size]
		)
	)
	_check(is_equal_approx(where.size.x, 320.0), "the width of the settings' rows: %s" % where.size)
	_check(
		(
			chart.get_global_rect().end.y <= left.get_global_rect().end.y + 1.0
			and left.get_global_rect().end.y <= tab.get_global_rect().end.y + 1.0
		),
		(
			"the chart and the left card fit the page: %s, %s, %s"
			% [chart.get_global_rect(), left.get_global_rect(), tab.get_global_rect()]
		)
	)
	for child: Node in tab.get_children():
		_check(not child is ScrollContainer, "the workout page has no scroll of its own")
	# The smallest window: both cards stay side by side and everything fits without a scroll.
	tab.size = Vector2(944.0, 522.0)
	for i: int in range(8):
		await process_frame
	_check(tab.columns == 2, "the smallest window keeps the cards side by side: %d" % tab.columns)
	_check(
		panel.position.x > left.position.x,
		"the second card stands to the right: %s" % panel.position
	)
	_check(
		absf(where.size.x - 220.0) <= 1.0 and absf(kind.size.x - 304.0) <= 1.0,
		(
			"the smallest window gives the left rows 304 and the right 220: %s, %s"
			% [kind.size.x, where.size.x]
		)
	)
	_check(
		(
			left.get_global_rect().end.y <= tab.get_global_rect().end.y + 1.0
			and panel.get_global_rect().end.y <= tab.get_global_rect().end.y + 1.0
		),
		(
			"both cards fit the smallest page: %s, %s, %s"
			% [left.get_global_rect(), panel.get_global_rect(), tab.get_global_rect()]
		)
	)
	_check(
		chart.get_global_rect().end.y <= left.get_global_rect().end.y + 1.0,
		(
			"the chart is inside the left card: %s, %s"
			% [chart.get_global_rect(), left.get_global_rect()]
		)
	)
	var chart_steps: Array = chart.get("_steps")
	_check(chart_steps.size() == 12, "the built-in plan has its 12 steps: %d" % chart_steps.size())
	for index: int in range(chart_steps.size()):
		var bounds: Vector2 = chart._step_bounds(index)
		_check(
			bounds.x >= 0.0 and bounds.y <= chart.size.x + 0.5 and bounds.y > bounds.x,
			"step %d has its own room on the chart: %s in %s" % [index, bounds, chart.size]
		)
		_check(
			chart._step_at((bounds.x + bounds.y) / 2.0) == index,
			(
				"step %d is found under the pointer: %d"
				% [index, chart._step_at((bounds.x + bounds.y) / 2.0)]
			)
		)
	# A planned workout adds a row to the right card and still keeps the page inside the window.
	tab._show_planned([_plan("planned:today", "Sweet spot", "intervals.icu")])
	for i: int in range(6):
		await process_frame
	_check(
		panel.get_global_rect().end.y <= tab.get_global_rect().end.y + 1.0,
		(
			"a planned row fits the right card and the page: %s, %s"
			% [panel.get_global_rect(), tab.get_global_rect()]
		)
	)
	# A video course adds the view choice; the page still fits the smallest window.
	tab._where.add_item("Video course")
	tab._course_paths.append("video-course")
	tab._course_videos["video-course"] = true
	tab._where.select(tab._where.item_count - 1)
	tab._where.item_selected.emit(tab._where.selected)
	for i: int in range(6):
		await process_frame
	var view_row: Control = tab.get("_view_row")
	_check(view_row.visible and tab.rides_along_video(), "a video course offers video")
	_check(
		panel.get_global_rect().end.y <= tab.get_global_rect().end.y + 1.0,
		(
			"the view row fits the right card and the page: %s, %s"
			% [panel.get_global_rect(), tab.get_global_rect()]
		)
	)
	tab.free()


## The numeric FTP field, the selected step's power and its drag (02.01).
func _chart_editing() -> void:
	var tab: WorkoutsTab = WorkoutsTab.new()
	tab.theme = UiTheme.build()
	root.add_child(tab)
	tab._options.set_plans([_workout_plan()])
	tab._options.set_workout({"kind": "plan", "id": "builtin:vo2max-5x3"})
	tab.size = Vector2(944.0, 522.0)
	tab._show_plan()
	for i: int in range(8):
		await process_frame
	var chart: WorkoutEffortChart = tab.get("_plan_chart")
	var effort_field: SpinBox = tab.get("_effort_field")
	var step_field: SpinBox = tab.get("_step_field")
	var step_caption: Label = tab.get("_step_caption")
	_check(
		effort_field.visible and is_equal_approx(effort_field.value, 100.0),
		"the FTP field shows 100 %"
	)
	_check(not step_field.visible, "no step field stands before a step is chosen")
	effort_field.value = 150.0
	for i: int in range(4):
		await process_frame
	_check(is_equal_approx(chart.effort(), 1.5), "typing 150 sets the effort: %s" % chart.effort())
	_check(
		is_equal_approx(chart.watts_scale(), 1.5),
		"the bars are drawn at this effort: %s" % chart.watts_scale()
	)
	_check(
		chart._line_y() >= 0.0 and chart._line_y() <= chart.size.y,
		"the FTP line stays on the chart at 150 %%: %s of %s" % [chart._line_y(), chart.size.y]
	)
	var top: float = chart.top_w()
	var chart_steps: Array = chart.get("_steps")
	for step: Dictionary in chart_steps:
		if step["from_w"] != null:
			var from_w: float = step["from_w"]
			var to_w: float = step["to_w"]
			_check(
				maxf(from_w, to_w) * 1.5 <= top + 0.5,
				(
					"every bar stays inside the chart at 150 %%: %s of %s"
					% [maxf(from_w, to_w) * 1.5, top]
				)
			)
	chart.select_step(1)
	for i: int in range(4):
		await process_frame
	_check(step_field.visible and step_field.editable, "choosing a step opens its power field")
	_check(step_caption.text == "Step 2", "the field names the chosen step: %s" % step_caption.text)
	_check(
		is_equal_approx(step_field.value, 345.0),
		"the chosen step shows its power at this effort: %s" % step_field.value
	)
	step_field.value = 300.0
	for i: int in range(4):
		await process_frame
	var plan: Dictionary = tab.call("_plan")
	var plan_steps: Array = plan.get("steps", [])
	var edited: Dictionary = plan_steps[1]
	var edited_from: float = edited["from_w"]
	var edited_to: float = edited["to_w"]
	_check(
		is_equal_approx(edited_from, 200.0) and is_equal_approx(edited_to, 200.0),
		"typing 300 W keeps the base at 200 W for 150 %%: %s, %s" % [edited_from, edited_to]
	)
	_check(is_equal_approx(step_field.value, 300.0), "and the field keeps the typed figure")
	var first_ride: Dictionary = tab.workout()
	var second_ride: Dictionary = tab.workout()
	for ride_plan: Dictionary in [first_ride["plan"], second_ride["plan"]]:
		var ride_steps: Array = ride_plan["steps"]
		var ride_step: Dictionary = ride_steps[1]
		var ride_from: float = ride_step["from_w"]
		var ride_pct: float = ride_step["from_pct"]
		_check(
			is_equal_approx(ride_from, 300.0) and is_equal_approx(ride_pct, 150.0),
			"the ride gets the edited power once: %s W, %s %%" % [ride_from, ride_pct]
		)
	var kept_step: Dictionary = plan_steps[1]
	var kept_from: float = kept_step["from_w"]
	_check(is_equal_approx(kept_from, 200.0), "the plan itself is not scaled: %s" % kept_from)
	effort_field.value = 100.0
	for i: int in range(4):
		await process_frame
	# Clicking a bar chooses its step; dragging up changes that step's power.
	var bounds: Vector2 = chart._step_bounds(3)
	var press: Vector2 = Vector2((bounds.x + bounds.y) / 2.0, chart.size.y - 8.0)
	chart._press(press)
	for i: int in range(3):
		await process_frame
	var selected_index: int = chart.get("_selected")
	_check(selected_index == 3, "a bar takes the step under the pointer: %d" % selected_index)
	_check(
		step_caption.text == "Step 4", "the field follows the clicked step: %s" % step_caption.text
	)
	_check(
		is_equal_approx(step_field.value, 230.0),
		"the clicked step shows its power: %s" % step_field.value
	)
	chart._drag_step(press.y - 20.0)
	for i: int in range(3):
		await process_frame
	var dragged_plan: Dictionary = tab.call("_plan")
	var dragged_steps: Array = dragged_plan["steps"]
	var dragged: Dictionary = dragged_steps[3]
	var dragged_from: float = dragged["from_w"]
	_check(dragged_from > 260.0, "dragging up raises the chosen bar: %s W" % dragged_from)
	_check(step_field.value > 260.0, "and the numeric field follows the bar: %s" % step_field.value)
	chart._drag = WorkoutEffortChart.Drag.NONE
	chart._held_top = -1.0
	chart.queue_redraw()
	# Hovering each step names its power; the handle drags the effort line.
	for index: int in range(chart_steps.size()):
		var step_bounds: Vector2 = chart._step_bounds(index)
		chart._show_tip(Vector2((step_bounds.x + step_bounds.y) / 2.0, chart.size.y - 10.0))
		var tip: Label = chart.get("_tip")
		_check(
			tip.visible and not tip.text.is_empty(),
			"hovering step %d shows its tip: %s" % [index, tip.text]
		)
	chart._show_tip(
		Vector2((chart._step_bounds(5).x + chart._step_bounds(5).y) / 2.0, chart.size.y - 10.0)
	)
	var watts_tip: Label = chart.get("_tip")
	_check("230" in watts_tip.text, "the tip names the step's power: %s" % watts_tip.text)
	var handle: Vector2 = Vector2(chart.size.x - 9.0, chart._line_y())
	chart._press(handle)
	var drag_mode: int = chart.get("_drag")
	_check(
		drag_mode == WorkoutEffortChart.Drag.EFFORT,
		"the right handle takes the FTP line: %d" % drag_mode
	)
	chart._drag_effort(handle.y - 12.0)
	_check(chart.effort() > 1.0, "dragging the line up raises the effort: %s" % chart.effort())
	_check(
		is_equal_approx(effort_field.value, roundf(chart.effort() * 100.0)),
		"the typed field follows the dragged line: %s" % effort_field.value
	)
	check_line_on_chart(chart)
	tab.free()


func check_line_on_chart(chart: WorkoutEffortChart) -> void:
	_check(
		chart._line_y() >= 0.0 and chart._line_y() <= chart.size.y,
		"the FTP line stays on the chart: %s of %s" % [chart._line_y(), chart.size.y]
	)


## The built-in VO2max 5 × 3: 12 steps, 5 peaks, for a rider with an FTP of 200 W.
static func _workout_plan() -> Dictionary:
	var steps: Array = [
		{
			"duration_s": 720.0,
			"from_w": 90.0,
			"to_w": 150.0,
			"from_pct": 45.0,
			"to_pct": 75.0,
			"cadence": null,
			"message": "",
			"all_out": false,
		},
	]
	for i: int in range(5):
		(
			steps
			. append(
				{
					"duration_s": 180.0,
					"from_w": 230.0,
					"to_w": 230.0,
					"from_pct": 115.0,
					"to_pct": 115.0,
					"cadence": 100.0,
					"message": "Five times three minutes: hard but even.",
					"all_out": false,
				}
			)
		)
		(
			steps
			. append(
				{
					"duration_s": 180.0,
					"from_w": 100.0,
					"to_w": 100.0,
					"from_pct": 50.0,
					"to_pct": 50.0,
					"cadence": null,
					"message": "",
					"all_out": false,
				}
			)
		)
	(
		steps
		. append(
			{
				"duration_s": 600.0,
				"from_w": 120.0,
				"to_w": 80.0,
				"from_pct": 60.0,
				"to_pct": 40.0,
				"cadence": null,
				"message": "",
				"all_out": false,
			}
		)
	)
	return {
		"id": "builtin:vo2max-5x3",
		"name": "VO2max 5 × 3",
		"description": "Five 3-minute efforts at 115 % of FTP with as long to recover after each.",
		"duration_s": 3120.0,
		"builtin": true,
		"planned": "",
		"steps": steps,
	}


func _check(condition: bool, what: String) -> void:
	if not condition:
		push_error("WORKOUTS SMOKE TEST FAILED: " + what)
		_failed = true
