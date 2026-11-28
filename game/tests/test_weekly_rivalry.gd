extends SceneTree
## Isolated menu evidence. Sample rivalry is never a shipping fallback.
var checks: int = 0
var failures: int = 0
var app: Node
var folder: String
var evidence: String
const Adapter = preload("res://backend/weekly_rivalry_client.gd")

func forming_snapshot(count: int = 20) -> Dictionary:
	var fixture := WeeklyRivalry.new(true)
	var drivers: Array = []
	for index: int in range(count):
		drivers.append({"id":"entrant_"+str(index),"name":"A driver with a long username" if index else "You","rank":null,"points":0,"completed":0})
	var value: Dictionary = {"state":"active","group_id":"group","self_id":"entrant_0","week":40,"ends_at":604800,"server_now":0,"placement":true,"group_forming":count < 10,"tracks":[],"standings":drivers}
	for index: int in range(5):
		var entries: Array = []
		for driver: Dictionary in drivers:
			var row: Dictionary = driver.duplicate()
			row.ms = null
			entries.append(row)
		value.tracks.append({"board_id":"board_"+str(index),"entries":entries,"entry":{"name":fixture.tracks[index].name,"creator":"Beat my track","track_id":"track_"+str(index),"version_id":"version_"+str(index),"content_hash":"a".repeat(64),"theme":fixture.tracks[index].theme,"points":fixture.tracks[index].document.points}})
	return value

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, text: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: "+text)

func settle() -> void:
	for _frame: int in range(5): await process_frame
	# Bounds/focus assertions inspect the destination after its menu transition.
	while app != null and app.menu_page_motion != null: await process_frame
	var page := app.content.find_child("WeeklyRivalryPage",true,false) as WeeklyRivalryPage
	while is_instance_valid(page) and page._section_slot.motion != null: await process_frame

func capture(id: String, dimensions: Vector2i) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(evidence.path_join(id+"-%dx%d.png" % [dimensions.x,dimensions.y])) == OK,"save "+id+" screenshot")

func press_at(point: Vector2, touch: bool) -> void:
	for pressed: bool in [true,false]:
		var event: InputEvent
		if touch:
			var finger := InputEventScreenTouch.new()
			finger.index = 0
			event = finger
		else:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			event = mouse
		event.position = point
		event.pressed = pressed
		root.push_input(event,true)

func check_track_slide(page: WeeklyRivalryPage, button: Button, opening: bool, dimensions: Vector2i) -> void:
	var rail: Control = page.find_child("RaceModes",true,false)
	var rail_rect: Rect2 = rail.get_global_rect()
	var header_rect: Rect2 = page._section_header.get_global_rect()
	var slot := page._section_slot
	var previous: Control = slot.body
	press_at(button.get_global_rect().get_center(),dimensions.x == 960)
	var motion: Tween = slot.motion
	check(motion != null and slot.departing == previous,"track navigation starts a slide with the previous view still present")
	if motion == null: return
	motion.pause()
	await process_frame
	motion.custom_step(slot.SLIDE_SECONDS*0.5)
	var upper: Control = slot.body if opening else slot.departing
	var lower: Control = slot.departing if opening else slot.body
	check(upper.position.y < 0.0 and lower.position.y > 0.0 and upper.position.x == 0.0 and lower.position.x == 0.0,"track detail enters from above and leaves the same way")
	check(absf(upper.position.y+upper.size.y-lower.position.y) <= 1.0 and slot.clip_contents,"sliding views meet at the same edge inside the clip")
	check(page.find_child("RaceModes",true,false) == rail and rail.get_global_rect() == rail_rect and page._section_header.get_global_rect() == header_rect,"Rivalry header and race-mode rail stay fixed during the slide")
	var index: int = app.rivalry_track
	press_at(slot.get_global_rect().get_center(),true)
	check(slot.motion == motion and app.rivalry_track == index and app.screen == "rivalry","taps on moving content leave navigation and selection alone")
	await capture("track-opening-mid" if opening else "track-closing-mid",dimensions)
	if opening:
		app.rivalry_race_details = {"fixture_refresh":true}
		app._rivalry_changed()
		check(slot.motion == motion and slot.departing == previous and slot.body.position.y < 0.0,"background rebuild keeps the active slide and selected detail")
		app.rivalry_race_details = {}
		app._rivalry_changed()
	motion.play()
	await settle()
	check(slot.motion == null and slot.departing == null and slot.body.position == Vector2.ZERO,"slide releases the departing view and settles the destination")

func inspect(node: Node, bounds: Rect2) -> void:
	if node is Button and node.is_visible_in_tree():
		var rectangle: Rect2 = node.get_global_rect()
		check(bounds.grow(1).encloses(rectangle),str(node.name)+" stays inside the viewport")
		check(rectangle.size.y >= 48,str(node.name)+" retains a touch target")
	for child: Node in node.get_children(): inspect(child,bounds)

func run() -> void:
	OS.set_environment("BMT_API_URL","")
	folder = "user://weekly_rivalry_test_"+TrackLibrary.unique_id()
	DirAccess.make_dir_recursive_absolute(folder)
	var evidence_root: String = OS.get_environment("BMT_RIVALRY_EVIDENCE_DIR")
	if evidence_root.is_empty(): evidence_root = "res://../docs/evidence/rivalry-two-column-2026-10-09/hub"
	evidence = ProjectSettings.globalize_path(evidence_root)
	if DisplayServer.get_name() != "headless": DirAccess.make_dir_recursive_absolute(evidence)
	check(WeeklyRivalry.new().tracks.is_empty(),"shipping rivalry never seeds sample players")
	var fixture := WeeklyRivalry.new(true)
	check(fixture.board(2).size() == 14 and fixture.gaps(2).own.rank == 4,"concept has a bounded 14-driver field")
	check(fixture.gaps(1).own.rank == 1,"leading track uses a leading state")
	check(WeeklyRivalry.self_row(fixture.standing()).points == 113,"overall points equal the sum of track points")
	var result: Dictionary = fixture.submit(2,84.100)
	check(result.before.rank == 4 and result.after.rank == 3 and result.points_delta == 3,"PB improvement updates rank and points together")
	check(Adapter.valid_outcome(result) and not Adapter.valid_outcome({"improved":true}),"incomplete server results cannot enter result feedback")
	var unranked: Dictionary = forming_snapshot()
	check(Adapter.valid_snapshot(unranked),"a real field may have no times yet")
	var malformed: Dictionary = unranked.duplicate(true)
	malformed.tracks[0].erase("board_id")
	check(not Adapter.valid_snapshot(malformed),"missing pinned board rejects the whole snapshot")
	check(fixture.submit(2,90.0).points_delta == 0,"slower retry earns no rivalry points")
	fixture.completed = true
	check(fixture.submit(2,80.0).is_empty(),"complete week rejects further concept results")
	fixture.next_week()
	check(fixture.week == 28 and not fixture.completed,"continue resets only the concept fixture")
	app = load("res://core/app.tscn").instantiate()
	app.library = TrackLibrary.new(folder.path_join("tracks"))
	app.records = LocalRecords.new(folder.path_join("records.json"))
	app.cloud_root_override = folder.path_join("cloud")
	root.add_child(app)
	while not app.startup_complete: await process_frame
	for dimensions: Vector2i in [Vector2i(1280,720),Vector2i(960,540),Vector2i(1600,720)]:
		root.size = dimensions
		app._show_screen("tracks")
		await settle()
		var trophy: Button = app.root_ui.find_child("Mode_trophy",true,false)
		check(trophy != null and not trophy.disabled,"Free Race exposes enabled Weekly Rivalry trophy")
		trophy.pressed.emit()
		await settle()
		check(app.screen == "rivalry","trophy opens rivalry inside Race")
		check(app.root_ui.find_child("Tab_tracks",true,false) != null and app.root_ui.find_child("Tab_rivalry",true,false) == null,"rivalry adds no top-level tab")
		await capture("sign-in",dimensions)
		app.rivalry.model = WeeklyRivalry.new(true)
		app.rivalry.model.status = "active"
		app.rivalry.error = ""
		app.rivalry_section = "overview"
		app._rivalry()
		await settle()
		inspect(app.root_ui,Rect2(Vector2.ZERO,root.get_visible_rect().size))
		var winner: Control = app.root_ui.find_child("RivalryPodium_1",true,false)
		var runner: Control = app.root_ui.find_child("RivalryPodium_2",true,false)
		check(is_equal_approx(winner.size.y-runner.size.y,1.0) and is_equal_approx(runner.global_position.y-winner.global_position.y,1.0),"podium gives first place a subtle one-unit height advantage")
		check(winner.size.y <= 194,"the car podium remains compact enough to prioritize standings")
		check(app.root_ui.find_child("RivalryPodiumCar_1",true,false) != null,"podium shows the winner's native car")
		var left_panel: Control = app.root_ui.find_child("RivalryDriversPanel",true,false)
		var right_panel: Control = app.root_ui.find_child("RivalryTracksPanel",true,false)
		var body: Control = app.root_ui.find_child("RivalryBody",true,false)
		check(absf(right_panel.size.y-body.size.y) < 1.0 and absf(right_panel.global_position.y-body.global_position.y) < 1.0,"weekly tracks fill the body height")
		check(app.root_ui.find_child("RivalryBrandFlourish",true,false) == null,"slogan is removed")
		var week_clock: Control = app.root_ui.find_child("RivalryWeekAndClock",true,false)
		var navigation: Control = app.root_ui.find_child("RivalrySectionNavigation",true,false)
		check(week_clock.get_parent() == navigation and absf(week_clock.get_global_rect().end.x-navigation.get_global_rect().end.x) < 1.0,"week and countdown occupy the header right edge")
		check(absf(left_panel.get_global_rect().end.y-right_panel.get_global_rect().end.y) < 1.0,"main panel bottom edges align")
		var player_points: Label = app.root_ui.find_child("RivalryPlayerPoints_you",true,false)
		check(player_points.text == str(int(WeeklyRivalry.self_row(app.rivalry.model.standing()).points)),"highlighted player row shows the model points")
		var player_row: Control = app.root_ui.find_child("Driver_you",true,false)
		var table_scroll: Control = app.root_ui.find_child("RivalryStandingsScroll",true,false)
		check(table_scroll.size.y >= winner.size.y,"standings retain more vertical room than the car podium")
		print("RIVALRY_HUB_LAYOUT: ",dimensions," podium=",winner.size.y," standings=",table_scroll.size.y)
		check(table_scroll.get_global_rect().grow(1).encloses(player_row.get_global_rect()),"the highlighted player row is visible within the standings viewport")
		var gap_header: Control = app.root_ui.find_child("RivalryColumn_GAP",true,false)
		var player_gap: Control = app.root_ui.find_child("RivalryPlayerGap_you",true,false)
		var bar: VScrollBar = (table_scroll as ScrollContainer).get_v_scroll_bar()
		check(player_gap.get_global_rect().end.x <= bar.get_global_rect().position.x-12.0,"gap values leave clear space before the scrollbar")
		check(gap_header.get_global_rect().end.x <= bar.get_global_rect().position.x-12.0,"gap heading stays clear of the scrollbar")
		check(absf(gap_header.get_global_rect().end.x-player_gap.get_global_rect().end.x) <= 1.0,"gap heading and values share their right edge")
		check(app.root_ui.find_child("RivalryDataNotice",true,false) == null,"no debug footer remains")
		check(app.root_ui.find_child("RivalryFloatingNavigation",true,false) == null,"overview needs no redundant section tabs")
		check(app.root_ui.find_child("RivalryStartRace",true,false) == null and app.root_ui.find_child("RivalryRaceSelected",true,false) == null,"race starts only from track details")
		await capture("overview",dimensions)
		for slot: int in range(5):
			var choose: Button = app.root_ui.find_child("SelectRivalryTrack_"+str(slot),true,false)
			check(choose != null and app.root_ui.find_child("OpenRivalryTrack_"+str(slot),true,false) == null,"each track has one clickable row and no separate arrow")
			check(absf(choose.get_global_rect().size.x-(choose.get_parent() as Control).get_global_rect().size.x) < 1.0,"the track row fills the available width")
			check(app.menu_body_slot.get_global_rect().encloses(choose.get_global_rect()),"all five circuits are visible immediately")
			var overview: WeeklyRivalryPage = app.root_ui.find_child("WeeklyRivalryPage",true,false)
			var early_launch: Array[int] = []
			overview.race_requested.connect(func(index: int, _ghost: int) -> void: early_launch.append(index))
			choose.grab_focus()
			await settle()
			check(app.rivalry_section == "overview" and app.rivalry_track == slot,"keyboard focus remembers the track without opening it")
			if slot == 2: await check_track_slide(overview,choose,true,dimensions)
			else: choose.pressed.emit()
			await settle()
			check(app.rivalry_section == "detail" and app.rivalry_track == slot and early_launch.is_empty(),"selecting a track opens its details without starting a race")
			var page: WeeklyRivalryPage = app.root_ui.find_child("WeeklyRivalryPage",true,false)
			check(page.selected == slot and app.root_ui.find_child("RivalryFloatingNavigation",true,false) == null,"track detail keeps the chosen circuit without redundant tabs")
			check(app.root_ui.find_child("RivalryGhostSelector",true,false) == null,"track detail has no third-column ghost selector")
			var expected_ghost: int = page.ghost_choice
			var launch: Array[int] = []
			page.race_requested.connect(func(index: int, ghost: int) -> void: launch.append_array([index,ghost]))
			(app.root_ui.find_child("RivalryStartRace",true,false) as Button).pressed.emit()
			check(launch == [slot,expected_ghost],"detail starts the chosen track with its retained ghost target")
			inspect(app.root_ui,Rect2(Vector2.ZERO,root.get_visible_rect().size))
			if slot == 2: await capture("track-detail",dimensions)
			var back := page.find_child("RivalryBackToOverview",true,false) as Button
			if slot == 2: await check_track_slide(page,back,false,dimensions)
			else: back.pressed.emit()
			await settle()
			check(app.rivalry_section == "overview" and app.rivalry_track == slot,"Back to Rivalry returns to the overview and remembers the track")
		(app.root_ui.find_child("SelectRivalryTrack_0",true,false) as Button).pressed.emit()
		await settle()
		app._rivalry_changed()
		await settle()
		check(app.rivalry_section == "detail","background refresh preserves an open track detail")
		app._open_rivalry()
		await settle()
		check(app.rivalry_section == "overview" and app.root_ui.find_child("RivalryTracksPanel",true,false) != null,"opening Rivalry again always returns to its overview")
		(app.root_ui.find_child("SelectRivalryTrack_1",true,false) as Button).pressed.emit()
		await settle()
		app._navigate_menu_page("garage")
		await settle()
		app._navigate_menu_page("rivalry")
		await settle()
		check(app.rivalry_section == "overview" and app.root_ui.find_child("RivalryDriversPanel",true,false) != null,"returning from a primary menu opens tracks and standings")
		var suspended_race := Node.new()
		app.add_child(suspended_race)
		app.game = suspended_race
		app.rivalry_racing = true
		app.rivalry_section = "result"
		app._open_rivalry()
		await settle()
		check(app.rivalry_section == "overview" and app.game == null and not is_instance_valid(suspended_race),"explicit Rivalry entry releases a suspended result race and opens the hub")
		app.rivalry.model.tracks[2].available = false
		app._rivalry()
		await settle()
		var unavailable: Button = app.root_ui.find_child("SelectRivalryTrack_2",true,false)
		check(not unavailable.disabled,"an unavailable track remains open for inspection")
		unavailable.pressed.emit()
		await settle()
		check((app.root_ui.find_child("RivalryStartRace",true,false) as Button).disabled,"track details retain the unavailable-race gate")
		app.rivalry.model.tracks[2].available = true
		app.rivalry.busy = true
		app._rivalry()
		await settle()
		check((app.root_ui.find_child("RivalryStartRace",true,false) as Button).disabled,"busy track details cannot issue another race")
		app.rivalry.busy = false
		app.rivalry.model.submit(2,84.100)
		app.rivalry_section = "result"
		app._rivalry()
		await settle()
		inspect(app.root_ui,Rect2(Vector2.ZERO,root.get_visible_rect().size))
		await capture("race-result",dimensions)
		app.rivalry_result_pending = true
		app._rivalry()
		await settle()
		await capture("verification-pending",dimensions)
		app.rivalry_result_pending = false
		app.rivalry.model.completed = true
		app.rivalry_section = "overview"
		app._rivalry()
		await settle()
		var weekly_summary: Node = app.root_ui.get_node_or_null("RivalrySummaryDialog")
		if weekly_summary != null:
			weekly_summary.confirm_button.pressed.emit()
			await settle()
		inspect(app.root_ui,Rect2(Vector2.ZERO,root.get_visible_rect().size))
		await capture("weekly-finale",dimensions)
		check(app.rivalry_section == "overview" and app.root_ui.find_child("RivalryPodium",true,false) != null and app.root_ui.find_child("WeeklyRivalryFinale",true,false) == null,"completed overview retains the weekly podium and component positions")
		(app.root_ui.find_child("SelectRivalryTrack_2",true,false) as Button).pressed.emit()
		await settle()
		check(app.rivalry_section == "detail" and (app.root_ui.find_child("RivalryStartRace",true,false) as Button).disabled,"completed-week rows open details but cannot start another race")
		(app.root_ui.find_child("RivalryBackToOverview",true,false) as Button).pressed.emit()
		await settle()
		(app.root_ui.find_child("Mode_flag",true,false) as Button).pressed.emit()
		await settle()
		check(app.screen == "tracks" and app.race_area_mode == "free","mode rail returns to Free Race")
		app.rivalry.model = WeeklyRivalry.new()
		app.rivalry.model.apply_snapshot(forming_snapshot(3))
		app.rivalry_section = "overview"
		app._show_screen("rivalry")
		await settle()
		check(app.rivalry.model.gaps(0).own.rank == null and app.rivalry.model.overall_gaps().behind.is_empty(),"uncompleted drivers do not produce invented position gaps")
		inspect(app.root_ui,Rect2(Vector2.ZERO,root.get_visible_rect().size))
		await capture("forming-group",dimensions)
		app.rivalry_section = "detail"
		app._rivalry()
		await settle()
		inspect(app.root_ui,Rect2(Vector2.ZERO,root.get_visible_rect().size))
		var empty_page: WeeklyRivalryPage = app.root_ui.find_child("WeeklyRivalryPage",true,false)
		check(empty_page.ghost_choice == 0 and app.rivalry.model.ghost_target(0,0).is_empty(),"missing recordings retain automatic targeting without inventing a ghost")
		app.rivalry.model.apply_snapshot(unranked)
		app.rivalry_section = "overview"
		app._rivalry()
		await settle()
		check(app.root_ui.find_child("RivalryStandingsScroll",true,false) != null,"20 real entrants remain accessible in scrolling standings")
		inspect(app.root_ui,Rect2(Vector2.ZERO,root.get_visible_rect().size))
	app.queue_free()
	await process_frame
	print("WEEKLY_RIVALRY_TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
