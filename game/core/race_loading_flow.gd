extends Node
## Loading presentation is available before the race resource graph.
const RaceLoading = preload("res://ui/race_loading.gd")
const NavigationState = preload("res://core/navigation_state.gd")
const RaceState = preload("res://core/race_state.gd")
const DEADLINE_SECONDS: float = 45.0
const DRAW_WAIT_MSEC: int = 2000
var navigation: NavigationState
var race_state: RaceState
var client: Node
var cloud: Node
var tutorial: Node
var lifecycle: TrackLifecycle
var product_telemetry: Node
var discovery_provider: TrackDiscoveryProvider
var track_title: Callable
var stop_menu_motion: Callable
var notice: Callable
var show_screen: Callable
var discard_game: Callable
var menu_visible: Callable
const DailyPreparation = preload("res://race/daily_start_preparation.gd")

func can_start(track: NativeTrack, from_editor: bool, prepared_loading: RaceLoading) -> bool:
	if self.race_state.starting or (is_instance_valid(self.race_state.loading) and self.race_state.loading != prepared_loading): return false
	if track == null:
		notice.call("Choose a track before starting a race.")
		return false
	if cloud != null and is_instance_valid(client.get("safety")) and not client.safety.allows(track.metadata.get("cloud_entry",track.metadata)):
		notice.call("This player is blocked. Manage blocked players in Settings > Privacy > Community safety.")
		return false
	var tutorial_lesson: bool = tutorial != null and tutorial.authorizes(track)
	if not track.metadata.get("metadata_only",false) and not from_editor and not track.metadata.has("cloud_version") and cloud != null and not tutorial_lesson:
		notice.call("Choose a published backend track from Race.")
		return false
	return true

func run_open_race_loading(track: NativeTrack = null, practice: bool = false, elimination: bool = false) -> RaceLoading:
	if product_telemetry != null: product_telemetry.set_transport_allowed(false)
	if discovery_provider != null: discovery_provider.comparisons.cancel_speculation()
	stop_menu_motion.call()
	self.race_state.loading = RaceLoading.new()
	add_child(self.race_state.loading)
	var deadline = Timer.new()
	deadline.name = "RaceLoadingDeadline"
	deadline.process_mode = Node.PROCESS_MODE_ALWAYS
	deadline.one_shot = true
	self.race_state.loading.add_child(deadline)
	deadline.timeout.connect(run_race_loading_timed_out.bind(self.race_state.loading.get_instance_id()))
	deadline.start(DEADLINE_SECONDS)
	if track != null:
		self.race_state.loading.configure(track_title.call(track), str(track.metadata.get("theme", "pine")), track.route, practice, elimination)
	return self.race_state.loading

func run_present_race_loading(batch_submitted: bool = false) -> bool:
	# Layout and actually draw the overlay before synchronous scene construction.
	var tree: SceneTree = get_tree()
	if not batch_submitted: await tree.process_frame
	if not is_instance_valid(self) or not is_inside_tree() or is_queued_for_deletion(): return false
	if DisplayServer.get_name() == "headless": return false
	# Minimized/suspended windows may stop emitting frame_post_draw entirely.
	# Wait for an actual draw normally, but never make it an unbounded race gate.
	var drawn: Dictionary = {"done": false}
	var observe: Callable = func() -> void: drawn.done = true
	RenderingServer.frame_post_draw.connect(observe, CONNECT_ONE_SHOT)
	var began: int = Time.get_ticks_msec()
	var deadline: int = began+DRAW_WAIT_MSEC
	while not drawn.done and Time.get_ticks_msec() < deadline and is_instance_valid(self) and is_inside_tree() and not is_queued_for_deletion():
		await tree.process_frame
	if RenderingServer.frame_post_draw.is_connected(observe):
		RenderingServer.frame_post_draw.disconnect(observe)
	return drawn.done

func run_race_loading_matches(expected_id: int) -> bool:
	return is_instance_valid(self.race_state.loading) and self.race_state.loading.get_instance_id() == expected_id

func run_race_preparation_changed(expected_id: int, scope: String, navigation: int, starting_screen: String, vehicle: String, selection: NativeTrack) -> bool:
	if not run_race_loading_matches(expected_id): return true
	# Navigation cancels intentionally. Changes on the same page need feedback.
	if navigation != self.navigation.generation or starting_screen != self.navigation.screen:
		run_close_race_loading(expected_id)
		return true
	var reason: String = ""
	if scope != lifecycle.scope(): reason = "Account changed while preparing the race. Try again."
	elif vehicle != VehicleCatalog.selected: reason = "Car changed while preparing the race. Try again."
	elif selection != self.navigation.selected_track: reason = "Track changed while preparing the race. Try again."
	elif DailyPreparation.find(self.race_state.loading) != null and not DailyPreparation.find(self.race_state.loading).valid(): reason = "Lap limits are unavailable for this car. Try again shortly."
	if reason.is_empty(): return false
	self.race_state.ticket = {}
	run_close_race_loading(expected_id)
	notice.call(reason)
	return true

func run_race_loading_timed_out(expected_id: int) -> void:
	if not run_race_loading_matches(expected_id): return
	push_warning("Race preparation timed out at stage: " + self.race_state.loading.status_label.text)
	# A partially constructed world is still disabled and has no race result.
	if is_instance_valid(self.race_state.game) and self.race_state.game.process_mode == Node.PROCESS_MODE_DISABLED:
		discard_game.call(self.race_state.game)
	self.race_state.ticket = {}
	self.race_state.starting = false
	run_close_race_loading(expected_id)
	menu_visible.call(true)
	show_screen.call(self.navigation.screen)
	notice.call("Race loading timed out. Try again.")

func run_close_race_loading(expected_id: int = 0) -> void:
	if not is_instance_valid(self.race_state.loading): return
	if expected_id != 0 and self.race_state.loading.get_instance_id() != expected_id: return
	self.race_state.starting = false
	remove_child(self.race_state.loading)
	self.race_state.loading.queue_free()
	self.race_state.loading = null
