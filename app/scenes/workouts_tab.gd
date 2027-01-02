class_name WorkoutsTab
extends ReflowGrid
## The Workouts tab (R58): a constant power or a heart rate to hold (R56), or a structured
## workout from the library (R21) with its steps shown, ridden on its own (the HUD only) or on
## a course in its 3D world → Start. A course's world is built once Start is pressed, as on the
## course page. Workout files are imported into the library here. With an account on a
## platform that holds the rider's plan, today's planned workouts are listed to choose (R81).

## Start was pressed for `workout` (`WorkoutOptions.workout()` with its `name`), on the course
## at `course_path` or on its own if empty.
signal start_requested(workout: Dictionary, course_path: String)
## The course data asked for with `prepare()` is ready; its scene must be prepared next.
signal ready_to_start
## The rider asked, from the line above Start, to change the bike, the surface or the position.
signal profile_change_requested
## The plan shown changed: its steps, its length, or the effort the rider set on its chart
## (R345). The settings window's Workouts sheet lists the steps, so it asks for this.
signal plan_changed

var _orqwa: OrqwaApp
var _options: WorkoutOptions = WorkoutOptions.new(true, 250.0, 100.0)
## The structured workout chosen: what it is about and its steps.
var _about: Label = Label.new()
var _plan_chart: WorkoutEffortChart = WorkoutEffortChart.new()
## The effort the rider dragged the plan's FTP line to: 1.0 asks what the plan says (R345).
var _effort: float = 1.0
## The step chosen on the plan chart, -1 while none is.
var _selected_step: int = -1
## The FTP test's plan, kept as shown so a power typed on its chart reaches the ride.
var _ftp_plan: Dictionary = {}
var _ftp_plan_test: String = ""
## The numeric handles of the plan chart: the effort as a percentage and the chosen step's power.
var _edit_row: HBoxContainer = HBoxContainer.new()
var _effort_field: SpinBox = SpinBox.new()
var _step_caption: Label = Label.new()
var _step_field: SpinBox = SpinBox.new()
## The left card: the workout, its chart and the plan's buttons.
var _left: VBoxContainer = VBoxContainer.new()
## The rows whose control width follows the window: 320 on a wide page; at the smallest one the
## left card keeps 300 for the plan's name and the right one gives way to 220.
var _left_rows: Array[Control] = []
var _right_rows: Array[Control] = []
var _import_dialog: FileDialog = FileDialog.new()
var _editor: WorkoutEditor = WorkoutEditor.new()
var _plan_buttons: HBoxContainer = HBoxContainer.new()
var _edit_button: Button = Button.new()
var _where: OptionButton = OptionButton.new()
## How a video course is ridden: in 3D, or along its video (02.01). Shown only for such a course.
var _view_row: Control = null
var _video_choice: OptionButton = OptionButton.new()
## The course of each entry of `_where` after the first ("on its own").
var _course_paths: PackedStringArray = PackedStringArray()
## Whether each course of `_course_paths` has a video.
var _course_videos: Dictionary[String, bool] = {}
var _overlay: CheckBox = CheckBox.new()
var _start_button: Button = Button.new()
## The bike, surface and position the workout will use, above Start (R343).
var _bike_line: BikeLine = BikeLine.new()
var _loading_bar: ProgressBar = ProgressBar.new()
var _log: PreparationLog = PreparationLog.new()
var _status: Label = Label.new()
## Waiting for the chosen course's route, or for its world.
var _loading_route: bool = false
var _building: bool = false
var _preparing_scene: bool = false
## Today's workouts from the platform holding the rider's plan (R81): a row per workout with
## a button that chooses it; shown only with such an account connected.
var _planned_panel: PanelContainer = PanelContainer.new()
## The card of "Where" and Start on the right (or under the form on a narrow window).
var _panel: PanelContainer = PanelContainer.new()
var _planned_rows: VBoxContainer = VBoxContainer.new()
var _planned_note: Label = Label.new()
## The top words of the page, inked by `set_on_page`.
var _page_heading: Label = null
var _page_intro: Label = null


## Inks the page's own words for the field they stand on: the start page's field is the calm
## blue-grey and wants white names, the settings' sheet is light and wants dark ones (24.12,
## запись Claude 19:30, п. 2). The host calls this once, before adding the page.
func set_on_page(on: bool) -> void:
	if _page_heading == null:
		return
	_page_heading.add_theme_color_override("font_color", UiTheme.PAGE_TEXT if on else UiTheme.TEXT)
	_page_intro.add_theme_color_override("font_color", UiTheme.PAGE_MUTED if on else UiTheme.MUTED)


func bind(orqwa: OrqwaApp) -> void:
	_orqwa = orqwa
	_bike_line.show_profile(orqwa.profile())
	_orqwa.route_loaded.connect(_on_route_loaded)
	_orqwa.loading_progress.connect(_on_loading_progress)
	_orqwa.world_ready.connect(_on_world_ready)
	_orqwa.failed.connect(_on_failed)
	_orqwa.planned_workouts.connect(_on_planned_workouts)
	_orqwa.planned_workouts_failed.connect(_on_planned_workouts_failed)
	_editor.bind(orqwa)
	refresh()


## Brings the rider's zones and the course list up to date, e.g. after another rider was chosen.
func refresh() -> void:
	if _orqwa != null:
		_bike_line.show_profile(_orqwa.profile())
	_ftp_plan = {}
	_ftp_plan_test = ""
	# First: asking lets go of what is no longer the rider's plan for today.
	_fetch_planned()
	var ftp: float = _orqwa.profile().get("ftp_w", 200.0)
	_options.configure(_orqwa.heart_rate_zones(), ftp)
	_options.set_plans(_orqwa.workouts())
	_show_plan()
	var chosen: String = course_path()
	_where.clear()
	_course_paths.clear()
	_course_videos.clear()
	_where.add_item(tr("On its own (HUD only)"))
	for course: Dictionary in _orqwa.courses():
		var located: bool = course.get("located", true)
		if not located:
			continue
		var course_name: String = course["name"]
		_where.add_item(course_name)
		var path: String = course["path"]
		_course_paths.append(path)
		_course_videos[path] = not str(course.get("video", "")).is_empty()
	var index: int = _course_paths.find(chosen)
	_where.select(index + 1 if index >= 0 else 0)
	_sync_view_row()


## The chosen course's file, or "" to ride on its own.
func course_path() -> String:
	return _course_paths[_where.selected - 1] if _where.selected > 0 else ""


## Whether the workout starts as the overlay (R57), only the HUD over other windows.
func start_as_overlay() -> bool:
	return _overlay.button_pressed


## The workout chosen here, as `start_requested` hands it out: `WorkoutOptions.workout()` with
## its `name` (for the history and on screen) and, for a structured workout, its `plan`
## (`OrqwaApp.workouts()` entry).
func workout() -> Dictionary:
	var chosen: Dictionary = _options.workout()
	chosen["name"] = _options.title()
	chosen["plan"] = _scaled(_plan())
	return chosen


## The plan as it stands, before the effort the rider set (the chart draws this).
func _plan() -> Dictionary:
	if _options.workout()["kind"] != "ftp_test":
		return _options.plan()
	var test: String = _options.workout()["test"]
	if _ftp_plan.is_empty() or _ftp_plan_test != test:
		_ftp_plan = _ftp_test_plan()
		_ftp_plan_test = test
	return _ftp_plan


## The plan's steps at the effort the rider set on its chart (R345): the shares of FTP are what
## the core rides, so they carry the effort, and the watts shown beside them follow.
func _scaled(plan: Dictionary) -> Dictionary:
	# The plan's own steps stay as the chart shows them; a copy carries the effort into the ride.
	var scaled: Dictionary = plan.duplicate(true)
	if absf(_effort - 1.0) < 0.005:
		return scaled
	for step: Dictionary in scaled.get("steps", []):
		for key: String in ["from_pct", "to_pct", "from_w", "to_w"]:
			if step.get(key) != null:
				# The step's figures are Variants: read one as a typed value, as casting a Variant
				# is unsafe for this project's typed-strict build (R345).
				var value: float = step[key]
				step[key] = value * _effort
	return scaled


## Gets the chosen course's route and world ready; `ready_to_start` follows, at once without
## a course or with its world built already.
func prepare() -> void:
	var path: String = course_path()
	if path.is_empty():
		ready_to_start.emit()
		return
	_start_button.disabled = true
	_log.clear()
	_status.text = tr("Loading the course") + " …"
	_loading_route = true
	if _orqwa.loaded_course() != path:
		_orqwa.open_course(path)
	elif _orqwa.has_route():
		_build()


## Shows why the workout cannot start (e.g. no trainer); empty clears it.
func show_status(message: String) -> void:
	_status.text = message


## A course workout waits for the visible world as well as its generated data (R220).
func show_scene_progress(done: int, total: int) -> void:
	_preparing_scene = true
	_start_button.disabled = true
	PreparationLog.fill(_loading_bar, done, total)
	_status.text = tr("Preparing the 3D scene") + " …"
	_log.step("Preparing the 3D scene", "chunks", done, total)


## The scene is ready, or its pending start was abandoned.
func finish_preparation() -> void:
	_preparing_scene = false
	_loading_bar.hide()
	if _log.visible:
		_log.finish()
	_status.text = ""
	_start_button.disabled = false


## Opening another course must release this workout's loading controls as well.
func cancel_preparation() -> void:
	if _loading_route or _building or _preparing_scene:
		_loading_route = false
		_building = false
		finish_preparation()


func _init() -> void:
	# The two cards stand side by side on a wide window and one under the other on a narrow one.
	add_theme_constant_override("h_separation", 24)
	add_theme_constant_override("v_separation", 24)
	_left.add_theme_constant_override("separation", 8)
	var heading: Label = Label.new()
	heading.text = tr("Workout")
	heading.add_theme_font_size_override("font_size", UiTheme.TITLE)
	_left.add_child(heading)
	var intro: Label = Label.new()
	intro.text = tr("Hold a power or a heart rate, or ride a structured workout step by step.")
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_color_override("font_color", UiTheme.MUTED)
	_left.add_child(intro)
	# The words of the page's top, kept so `set_on_page` can ink them for the field the page
	# stands on (24.12, запись Claude 19:30, п. 2: on the dark field white, in the light sheet
	# of the settings dark).
	_page_heading = heading
	_page_intro = intro
	var options_panel: PanelContainer = PanelContainer.new()
	var options_rows: VBoxContainer = VBoxContainer.new()
	options_rows.add_theme_constant_override("separation", 8)
	options_rows.add_child(_options)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Long author descriptions are cut to three lines here; the whole text stays in the tooltip.
	_about.max_lines_visible = 3
	_about.add_theme_color_override("font_color", UiTheme.MUTED)
	# Descriptions are the authors' own.
	_about.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	options_rows.add_child(_about)
	_plan_chart.custom_minimum_size = Vector2(0, 110)
	options_rows.add_child(_plan_chart)
	_plan_chart.effort_changed.connect(_on_effort)
	_plan_chart.step_selected.connect(_on_step_selected)
	_plan_chart.step_changed.connect(_on_step_changed)
	_build_edit_row()
	options_rows.add_child(_edit_row)
	_plan_buttons.add_theme_constant_override("separation", 8)
	_edit_button.pressed.connect(func() -> void: _editor.edit(_options.plan(), _ftp()))
	_plan_buttons.add_child(_edit_button)
	var new_button: Button = Button.new()
	new_button.text = tr("New workout…")
	new_button.pressed.connect(func() -> void: _editor.edit({}, _ftp()))
	_plan_buttons.add_child(new_button)
	options_rows.add_child(_plan_buttons)
	_editor.saved.connect(_on_saved)
	_editor.deleted.connect(func() -> void: refresh())
	add_child(_editor)
	options_panel.add_child(options_rows)
	_left.add_child(options_panel)
	var planned_rows: VBoxContainer = VBoxContainer.new()
	planned_rows.add_theme_constant_override("separation", 10)
	planned_rows.add_child(UiTheme.caption(tr("Planned for today")))
	_planned_rows.add_theme_constant_override("separation", 8)
	planned_rows.add_child(_planned_rows)
	_planned_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_planned_note.add_theme_color_override("font_color", UiTheme.MUTED)
	planned_rows.add_child(_planned_note)
	_planned_panel.add_child(planned_rows)
	_planned_panel.hide()
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_left)
	_options.changed.connect(_show_plan)
	_options.import_requested.connect(func() -> void: _import_dialog.popup_centered_ratio(0.7))
	_import_dialog.title = tr("Choose a workout file")
	_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	var patterns: PackedStringArray = PackedStringArray()
	for extension: String in OrqwaApp.workout_extensions():
		patterns.append("*." + extension)
	_import_dialog.filters = PickedFile.open_filters(
		PackedStringArray([", ".join(patterns) + " ; " + tr("Workouts")])
	)
	_import_dialog.use_native_dialog = true
	_import_dialog.file_selected.connect(_import)
	add_child(_import_dialog)

	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The card is as tall as its content, not the whole page (MENYU.md, этап 5, п. 4).
	_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var right: VBoxContainer = VBoxContainer.new()
	right.add_theme_constant_override("separation", 14)
	# Course names are never translated.
	_where.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	UiTheme.narrowable(_where)
	# The choice exists before a refresh fills it, so the field has its height from the start.
	_where.add_item(tr("On its own (HUD only)"))
	_update_where_tooltip()
	_where.item_selected.connect(_on_where_selected)
	# Both cards' fields are the settings' rows: 320 wide, as tall as each other (MENYU.md,
	# этап 5, п. 4).
	var where_row: Control = UiTheme.row(tr("Where"), _where, "", 250.0, 100.0)
	right.add_child(where_row)
	_right_rows.append(where_row)
	_video_choice.add_item(tr("In 3D"))
	_video_choice.add_item(tr("Along the video"))
	_video_choice.select(1)
	UiTheme.narrowable(_video_choice)
	_video_choice.item_selected.connect(func(_index: int) -> void: _on_video_view_changed())
	_view_row = UiTheme.row(tr("View"), _video_choice, "", 250.0, 100.0)
	_view_row.visible = false
	right.add_child(_view_row)
	_right_rows.append(_view_row)
	_overlay.text = ""
	_overlay.tooltip_text = tr("Only the HUD, on top of other windows, e.g. over a video")
	var overlay_row: Control = UiTheme.row(tr("Start as overlay"), _overlay, "", 250.0, 100.0)
	right.add_child(overlay_row)
	_right_rows.append(overlay_row)
	right.add_child(_planned_panel)
	_loading_bar.max_value = 1.0
	_loading_bar.show_percentage = false
	_loading_bar.custom_minimum_size = Vector2(0, 8)
	_loading_bar.hide()
	right.add_child(_log)
	right.add_child(_loading_bar)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", UiTheme.MUTED)
	right.add_child(_status)
	_start_button.text = tr("Start")
	_start_button.add_to_group(RemoteNavigation.FIRST)
	_start_button.custom_minimum_size = Vector2(0, 56)
	_start_button.add_theme_font_size_override("font_size", UiTheme.SECTION)
	_start_button.add_theme_color_override("font_color", UiTheme.PAGE_TEXT)
	_start_button.add_theme_stylebox_override("normal", UiTheme.accent_button())
	# The word of the screen's one action is white SemiBold on the orange (24.12, запись Claude
	# 17:35, п. 9).
	UiTheme.accent_words(_start_button)
	_start_button.pressed.connect(_on_start_pressed)
	# The bike the workout runs on, above Start as on the course page (R343): the same choice,
	# the same place to change it.
	_bike_line.profile_requested.connect(profile_change_requested.emit)
	right.add_child(_bike_line)
	right.add_child(_start_button)
	_panel.add_child(right)
	add_child(_panel)
	for row: Node in _options.get_children():
		if row is PanelContainer:
			_left_rows.append(row as Control)
	resized.connect(_on_resized)


## The numeric handles under the plan chart: the FTP line as a percentage, and the power of the
## step chosen on the chart. Both work for every structured workout and FTP test.
func _build_edit_row() -> void:
	_edit_row.add_theme_constant_override("separation", 8)
	_edit_row.add_child(UiTheme.field_caption(tr("FTP")))
	_effort_field.min_value = 40.0
	_effort_field.max_value = 160.0
	_effort_field.step = 1.0
	_effort_field.value = 100.0
	_effort_field.suffix = " %"
	_effort_field.custom_minimum_size.x = 96.0
	_effort_field.value_changed.connect(_on_effort_typed)
	_edit_row.add_child(_effort_field)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit_row.add_child(spacer)
	_step_caption = UiTheme.field_caption(tr("Step"))
	_step_caption.custom_minimum_size.x = 74.0
	_step_caption.visible = false
	_edit_row.add_child(_step_caption)
	_step_field.min_value = 0.0
	_step_field.max_value = 2000.0
	_step_field.step = 1.0
	_step_field.suffix = " " + Units.word("W")
	_step_field.custom_minimum_size.x = 108.0
	_step_field.editable = false
	_step_field.visible = false
	_step_field.value_changed.connect(_on_step_power_typed)
	_edit_row.add_child(_step_field)
	_edit_row.visible = false


func _on_resized() -> void:
	_fit_row_widths.call_deferred()


## The fields keep the settings' 320 on a wide page; at the smallest window the left card keeps
## 300 for the plan's name and the right gives way to 220, so both cards and the whole plan
## chart fit without any scrolling (decision of 02.01).
func _fit_row_widths() -> void:
	var wide: bool = size.x >= 1080.0
	_set_row_widths(_left_rows, 320.0 if wide else 304.0)
	_set_row_widths(_right_rows, 320.0 if wide else 220.0)


func _set_row_widths(rows: Array[Control], width: float) -> void:
	for plate: Control in rows:
		if not is_instance_valid(plate) or plate.get_child_count() == 0:
			continue
		var line: HBoxContainer = plate.get_child(0) as HBoxContainer
		if line == null or line.get_child_count() < 2:
			continue
		var control: Control = line.get_child(1) as Control
		if control != null and not is_equal_approx(control.custom_minimum_size.x, width):
			control.custom_minimum_size.x = width


## The chosen FTP test's steps, to show it before and behind it while riding; for the ramp
## test as far as most riders get, as it goes on until the rider gives way.
func _ftp_test_plan() -> Dictionary:
	var test: String = _options.workout()["test"]
	var steps: Array = _orqwa.ftp_test_steps(test)
	var duration: float = 0.0
	for step: Dictionary in steps:
		var seconds: float = step["duration_s"]
		duration += seconds
	var description: String = tr(
		"Power rises each minute until you give way. FTP: 75 % of your best minute."
	)
	if test == "twenty_minutes":
		description = tr(
			"Warm-up and activation, then 20 minutes all out. FTP: 95 % of their average."
		)
	elif test == "two_by_eight":
		description = tr("Twice 8 minutes all out, 10 easy between. FTP: 90 % of their average.")
	return {
		"name": _options.title(),
		"description": description,
		"steps": steps,
		"duration_s": duration,
	}


## The chosen structured workout's (or FTP test's) description and steps; nothing for the
## other kinds.
func _show_plan() -> void:
	var plan: Dictionary = _plan()
	_effort = 1.0
	_selected_step = -1
	_plan_chart.set_effort(1.0)
	_plan_chart.clear_selection()
	_effort_field.set_value_no_signal(100.0)
	_clear_step_choice()
	_about.visible = not plan.is_empty()
	_plan_chart.visible = not plan.is_empty()
	_edit_row.visible = not plan.is_empty()
	var kind: String = _options.workout()["kind"]
	_plan_buttons.visible = kind == "plan"
	var copy: bool = WorkoutEditor.edited_as_copy(plan)
	_edit_button.text = tr("Edit a copy…") if copy else tr("Edit…")
	_edit_button.visible = not plan.is_empty()
	if plan.is_empty():
		return
	var description: String = plan["description"]
	_about.text = description
	_about.tooltip_text = description
	var steps: Array = plan["steps"]
	_plan_chart.set_steps(steps, _ftp())
	plan_changed.emit()


## The rider moved the plan's effort: every step asks more or less of the same FTP.
func _on_effort(effort: float) -> void:
	_effort = effort
	_effort_field.set_value_no_signal(roundi(effort * 100.0))
	_refresh_step_field()
	plan_changed.emit()


## The rider typed the effort as a percentage instead of dragging the FTP line.
func _on_effort_typed(value: float) -> void:
	_effort = clampf(value / 100.0, WorkoutEffortChart.MIN_EFFORT, WorkoutEffortChart.MAX_EFFORT)
	_plan_chart.set_effort(_effort)
	_refresh_step_field()
	plan_changed.emit()


## A step was clicked on the chart: its power gets a numeric field of its own.
func _on_step_selected(index: int) -> void:
	_selected_step = index
	_refresh_step_field()


## The chart changed the chosen step's power by dragging it.
func _on_step_changed(_index: int) -> void:
	_refresh_step_field()
	plan_changed.emit()


## Shows the chosen step's current power in watts (the effort included), or empties the field.
func _refresh_step_field() -> void:
	var steps: Array = _plan().get("steps", [])
	if _selected_step < 0 or _selected_step >= steps.size():
		_clear_step_choice()
		return
	var step: Dictionary = steps[_selected_step]
	if step.get("from_w") == null:
		_step_caption.text = tr("Step %d") % (_selected_step + 1)
		_step_caption.visible = true
		_step_field.visible = true
		_step_field.editable = false
		_step_field.set_value_no_signal(0.0)
		return
	var from_w: float = step["from_w"]
	var to_w: float = step["to_w"]
	_step_caption.text = tr("Step %d") % (_selected_step + 1)
	_step_caption.visible = true
	_step_field.visible = true
	_step_field.editable = true
	_step_field.set_value_no_signal(roundf(maxf(from_w, to_w) * _effort))


## Forgets the step chosen on the chart.
func _clear_step_choice() -> void:
	_step_caption.text = tr("Step")
	_step_caption.visible = false
	_step_field.visible = false
	_step_field.editable = false
	_step_field.set_value_no_signal(0.0)


## The rider typed the chosen step's power: the chart and the plan take it at once.
func _on_step_power_typed(value: float) -> void:
	if _selected_step < 0 or not _step_field.editable:
		return
	_plan_chart.set_step_power(_selected_step, value / _effort)


func _ftp() -> float:
	if _orqwa == null:
		return 200.0
	var ftp: float = _orqwa.profile().get("ftp_w", 200.0)
	return ftp


## Asks the platforms holding the rider's plan for today's workouts (R81), by this computer's
## date, listing what is still known meanwhile; the section shows only with such an account.
func _fetch_planned() -> void:
	if not _orqwa.fetch_planned_workouts(Time.get_date_string_from_system()):
		_planned_panel.hide()
		return
	_show_planned(_orqwa.workouts())
	_planned_note.text = tr("Looking up today's plan…")
	_planned_note.add_theme_color_override("font_color", UiTheme.MUTED)
	_planned_note.show()


func _on_planned_workouts(_platform: String, _day: String) -> void:
	var plans: Array = _orqwa.workouts()
	_options.set_plans(plans)
	_show_planned(plans)


func _on_planned_workouts_failed(_platform: String, message: String) -> void:
	_planned_note.text = message
	_planned_note.add_theme_color_override("font_color", UiTheme.DANGER)
	_planned_note.show()


## Lists the planned workouts among `plans` (`OrqwaApp.workouts()` entries), each with a
## button that chooses it as the structured workout to ride.
func _show_planned(plans: Array) -> void:
	for child: Node in _planned_rows.get_children():
		_planned_rows.remove_child(child)
		child.queue_free()
	var listed: int = 0
	for plan: Dictionary in plans:
		var platform: String = plan.get("planned", "")
		if platform.is_empty():
			continue
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var choose: Button = Button.new()
		choose.text = tr("Choose")
		var id: String = plan["id"]
		choose.pressed.connect(func() -> void: _choose_planned(id))
		row.add_child(choose)
		var label: Label = Label.new()
		# Workout and platform names are never translated.
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var seconds: float = plan["duration_s"]
		label.text = "%s  ·  %s  ·  %s" % [plan["name"], UiTheme.duration(seconds), platform]
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(label)
		_planned_rows.add_child(row)
		listed += 1
	_planned_note.text = tr("Nothing planned for today.")
	_planned_note.add_theme_color_override("font_color", UiTheme.MUTED)
	_planned_note.visible = listed == 0
	_planned_panel.show()


## A planned workout becomes the structured workout to ride; Start rides it as any other.
func _choose_planned(id: String) -> void:
	_options.set_workout({"kind": "plan", "id": id})
	_show_plan()
	_status.text = ""


func _on_saved(id: String) -> void:
	_options.set_plans(_orqwa.workouts(), id)
	_show_plan()
	_status.text = tr("Saved to your workouts.")


func _import(picked: String) -> void:
	var refusal: String = PickedFile.refusal(picked, OrqwaApp.workout_extensions())
	if not refusal.is_empty():
		_status.text = refusal
		return
	var id: String = _orqwa.import_workout(PickedFile.local_path(picked))
	if id.is_empty():
		return
	_options.set_plans(_orqwa.workouts(), id)
	_show_plan()
	_status.text = tr("Added to your workouts.")


## The log of an earlier course's world is not this course's; one being built stays.
## The full choice in the tooltip: a course's name can be longer than the 320 px field.
func _update_where_tooltip() -> void:
	if _where.selected < 0:
		return
	var hint: String = tr(
		"On a course, the trainer holds the workout's power while you ride through its 3D world"
	)
	if rides_along_video():
		hint = tr(
			"On a course, the trainer holds the workout's power while you ride along its video"
		)
	_where.tooltip_text = "%s\n%s" % [_where.get_item_text(_where.selected), hint]


func _on_where_selected(_index: int) -> void:
	_sync_view_row()
	if not _loading_route and not _building and not _preparing_scene:
		_log.clear()


## A video course offers the choice of riding along its video or in 3D; any other rides in 3D.
func _sync_view_row() -> void:
	var has_video: bool = _course_videos.get(course_path(), false)
	_view_row.visible = has_video
	if has_video:
		_video_choice.select(1)
	_update_where_tooltip()


func _on_video_view_changed() -> void:
	_update_where_tooltip()


## Whether the chosen course is ridden along its video rather than in 3D.
func rides_along_video() -> bool:
	return _view_row != null and _view_row.visible and _video_choice.selected == 1


func _on_start_pressed() -> void:
	_status.text = ""
	start_requested.emit(workout(), course_path())


func _on_route_loaded(_route: Dictionary) -> void:
	if _loading_route and _orqwa.loaded_course() == course_path():
		_build()


## The course's route is there: its world next (R58), or its video when that was chosen (02.01).
func _build() -> void:
	_loading_route = false
	_orqwa.ride_along_video(rides_along_video())
	if rides_along_video():
		_done()
		return
	var radius: float = RideWorld.upload_radius(
		_orqwa.graphics_quality(), _orqwa.graphics_options()
	)
	if _orqwa.build_world(false, radius):
		_done()
		return
	_building = true
	PreparationLog.fill(_loading_bar, 0, 1)
	_log.start()
	_status.text = tr("Building 3D world") + " …"


func _on_loading_progress(step: String, unit: String, done: int, total: int) -> void:
	if not _building:
		return
	PreparationLog.fill(_loading_bar, done, total)
	_log.step(step, unit, done, total)
	_status.text = tr(step) + " …"


func _on_world_ready(_info: Dictionary) -> void:
	if _building:
		_done()


func _done() -> void:
	_building = false
	ready_to_start.emit()


func _on_failed(message: String) -> void:
	if _loading_route or _building or _preparing_scene:
		_loading_route = false
		_building = false
		_preparing_scene = false
		_loading_bar.hide()
		_start_button.disabled = false
		_status.text = message
