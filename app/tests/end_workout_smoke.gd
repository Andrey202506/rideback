extends SceneTree
## Headless check of the paused ride's "End workout" way (02.01): a running workout can be
## stopped from the menu, the ride goes on as an ordinary ride, and the way is gone afterwards.
## Run: godot --headless --path app -s res://tests/end_workout_smoke.gd

const MAIN_SCENE: String = "res://scenes/main.tscn"

var _failed: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	TranslationServer.set_locale("en")
	root.size = Vector2i(1600, 900)
	var main: Control = (load(MAIN_SCENE) as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var start: StartPage = main.get_node("StartPage")
	var orqwa: OrqwaApp = main.get_node("Orqwa")
	var ride: RideScreen = main.get_node("RideScreen")
	# The local development library can be older than this script; the CI core has the method.
	if not orqwa.has_method("end_workout"):
		print("END WORKOUT SMOKE TEST SKIPPED: the core has no end_workout")
		main.free()
		quit(0)
		return
	var workout: Dictionary = {"kind": "power", "power_w": 180.0}
	_check(orqwa.connect_fake_trainer(180.0, 90.0), "the trainer is asked for")
	_check(orqwa.start_workout(workout, false, false), "a workout starts")
	start.ride_started.emit({"workout": workout})
	await create_timer(4.0).timeout
	var state: Dictionary = orqwa.ride_state()
	_check(not state.is_empty(), "the ride runs")
	_check(state.get("workout") != null, "with its workout")
	var menu: RidePauseMenu = ride.get("_menu")
	ride.call("_pause_menu")
	await create_timer(0.4).timeout
	_check(orqwa.is_paused() and menu.visible, "the menu opens over the paused ride")
	var end_button: Button = menu.get("_end_workout")
	_check(
		end_button.visible and end_button.text == tr("End workout"),
		"the menu offers ending the workout: %s" % end_button.text
	)
	_check(end_button.size.y >= 56.0, "the way is a full button: %s" % end_button.size)
	var before: float = state.get("elapsed_s", 0.0)
	end_button.pressed.emit()
	await create_timer(0.8).timeout
	state = orqwa.ride_state()
	_check(not state.is_empty(), "the ride goes on after ending the workout")
	_check(state.get("workout") == null, "the workout is gone: %s" % state.get("workout"))
	_check(not orqwa.is_paused(), "the ride resumes at once")
	_check(not menu.visible, "the menu is closed")
	var current: Dictionary = ride.get("_workout")
	_check(current.is_empty(), "the screen forgets the workout: %s" % current)
	var panel: WorkoutPanel = ride.get("_workout_panel")
	_check(not panel.visible, "the workout panel is hidden")
	await create_timer(1.2).timeout
	var after: float = orqwa.ride_state().get("elapsed_s", 0.0)
	_check(after > before, "the clock runs again: %s -> %s" % [before, after])
	var dock: RideDock = ride.get("_dock")
	var steps: RideEffortSteps = dock.get("_steps")
	var caption: Label = steps.get("_caption")
	_check(
		caption.text == tr("Trainer grade"),
		"the corner's steps move the road again: %s" % caption.text
	)
	# A plain ride has no such way in its menu.
	ride.call("_pause_menu")
	await create_timer(0.4).timeout
	_check(menu.visible and orqwa.is_paused(), "the menu opens over the ordinary ride")
	_check(not end_button.visible, "an ordinary ride does not offer ending a workout")
	var resume: Button = menu.get("_resume")
	resume.pressed.emit()
	await create_timer(0.3).timeout
	_check(not orqwa.is_paused(), "Resume goes on with the ordinary ride")
	orqwa.finish_ride()
	await create_timer(0.5).timeout
	main.free()
	if not _failed:
		print("END WORKOUT SMOKE TEST PASSED")
	quit(1 if _failed else 0)


func _check(condition: bool, what: String) -> void:
	if not condition:
		_failed = true
		push_error("FAILED: " + what)
