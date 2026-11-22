extends SceneTree
## RQO01/RQO02: original searches, exact widths and emitted boundary arrays.
const ACCEL = preload("res://track/geometry_acceleration.gd")
const COVERAGE = preload("res://race/road_gate_coverage.gd")
const HEIGHT = preload("res://track/road_surface_height.gd")
var checks: int = 0
var failures: int = 0
var rows: Array = []
var original_coverage: Script
var original_visual: Script
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; printerr("ROAD_QUERY_FAIL ",label)
func run() -> void:
	var folder: String = OS.get_environment("BMT_QUERY_REFERENCE")
	if folder.is_empty(): folder = "res://../docs/evidence/road-query-optimization-2026-11-17/before/game"
	original_coverage = GDScript.new()
	original_coverage.source_code = FileAccess.get_file_as_string(folder+"/race/road_gate_coverage.gd").replace("class_name RoadGateCoverage","")
	check(original_coverage.reload() == OK,"independent original coverage compiles")
	var source: String = FileAccess.get_file_as_string(folder+"/track/native_track_visual.gd").replace("\r\n","\n")
	var start: int = source.find("func _asphalt_edge_faces(")
	var end: int = source.find("\n\nfunc _inner_bend_distance",start)
	check(start >= 0 and end > start,"independent original asphalt method found")
	original_visual = GDScript.new()
	original_visual.source_code = 'extends "res://track/native_track_visual.gd"\n'+source.substr(start,end-start)
	original_visual.source_code = original_visual.source_code.replace("\n\tvar native:","\n\tset_meta(\"query_original_executed\",true)\n\tvar native:")
	check(original_visual.reload() == OK,"typed original asphalt subclass compiles")
	var native: RefCounted = ACCEL.queries()
	check(native != null,"new native query feature available")
	if native == null or failures: quit(1); return
	await synthetic(native)
	for fixture: String in ["star_spline_lap","silmukka","dust_cloud","over_and_under","knot","underpass","knit_bridge_regression"]:
		await fixture_case(fixture)
	check(not native.road_coverage([],{},INF,Vector2.ZERO,Vector2.RIGHT,Vector2.ONE).is_finite(),"unsupported coverage returns scalar sentinel")
	check(native.road_edge_segments([],[],[],{},INF,Geometry2D,Callable()).is_empty(),"unsupported edge batch has no partial output")
	FileAccess.open(OS.get_environment("BMT_LOADING_OUTPUT"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"rows":rows},"  "))
	print("ROAD_QUERY_EQUIVALENCE ",checks," checks, ",failures," failures")
	load("res://soundtrack/audio_world.gd").instance().queue_free()
	for frame: int in range(14): await process_frame
	quit(1 if failures else 0)
func synthetic(native: RefCounted) -> void:
	var track := NativeTrack.new(); track.metadata = {}; track.half_extent = Vector2(64,64)
	var old: RefCounted = original_coverage.new(track)
	var current: RefCounted = COVERAGE.new(track)
	var triangles: Array[PackedVector2Array] = []
	var rng := RandomNumberGenerator.new(); rng.seed = 17112026
	for i: int in range(120):
		var a := Vector2(rng.randf_range(-40,40),rng.randf_range(-40,40))
		triangles.append(PackedVector2Array([a,a+Vector2(rng.randf_range(-10,10),rng.randf_range(-10,10)),a+Vector2(rng.randf_range(-10,10),rng.randf_range(-10,10))]))
	# Disconnected strips and gaps around the original interval-merge tolerance.
	for gap: float in [0.0,0.00009999,0.0001,0.00010001,0.001,8.0]:
		var x: float = 48.0
		triangles.append(PackedVector2Array([Vector2(x,-1.0),Vector2(x+1.0,-1.0),Vector2(x+1.0,1.0)]))
		triangles.append(PackedVector2Array([Vector2(x,1.0+gap),Vector2(x+1.0,1.0+gap),Vector2(x,3.0)]))
	old.ground = triangles; current.ground = triangles
	old._index(triangles,old.ground_bins); current._index(triangles,current.ground_bins)
	for i: int in range(480):
		var center := Vector2(rng.randf_range(-64,64),rng.randf_range(-64,64))
		if i%3 == 0: center = Vector2(i%17*8-64,i%13*8-48)+Vector2.ONE*0.000001
		var direction: Vector2 = Vector2.RIGHT.rotated(rng.randf_range(-PI,PI))*(1.5 if i%7 == 0 else 1.0)
		var raster := Vector2(rng.randf_range(0,12),rng.randf_range(0,12))
		var expected: Vector2 = old.spans(center,direction,raster,false)
		var actual: Vector2 = current.spans(center,direction,raster,false)
		check(var_to_bytes(expected) == var_to_bytes(actual),"exact synthetic coverage, cell edges, nonunit directions and disconnected arms "+str(i))
		check(current.spans(center,direction,raster,true) == old.spans(center,direction,raster,true),"empty elevated layer stays separate")
	# No retained decoded context may survive a caller's geometry mutation.
	triangles[0] = PackedVector2Array([Vector2(-2,-2),Vector2(2,-2),Vector2(0,2)])
	old.ground_bins = {}; current.ground_bins = {}
	old._index(triangles,old.ground_bins); current._index(triangles,current.ground_bins)
	check(current.spans(Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,false) == old.spans(Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,false),"updated input arrays are observed")
	ACCEL.queries_enabled = false
	check(current.spans(Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,false) == old.spans(Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,false),"query feature disabled retains original scalar coverage")
	ACCEL.queries_enabled = true
	check(native.road_edge_segments([],[],[],{},0.062,Geometry2D,Callable()).has("ends"),"empty valid boundary batch is distinct from rejection")
	for direction: Vector2 in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN]:
		for center: Vector2 in [Vector2.ZERO,Vector2(8,0),Vector2(0,-8),Vector2(48,1)]:
			for raster: Vector2 in [Vector2.ZERO,Vector2(0,1),Vector2(1,0)]:
				var actual: PackedByteArray = var_to_bytes(current.spans(center,direction,raster,false))
				var expected: PackedByteArray = var_to_bytes(old.spans(center,direction,raster,false))
				check(actual == expected,"axis-aligned boundaries and zero-width raster remain bit-exact")
				if actual != expected: print("AXIS_QUERY_DIFFERENCE ",JSON.stringify({"direction":direction,"center":center,"raster":raster,"expected":expected.hex_encode(),"actual":actual.hex_encode()}))
	await process_frame
func fixture_case(fixture: String) -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/"+fixture+".json"))
	doc.theme = "pine"
	var track: NativeTrack = TrackCompiler.compile(doc)
	check(track != null,fixture+" compiles")
	if track == null: return
	var old: RefCounted = original_coverage.new(track)
	var current: RefCounted = COVERAGE.new(track)
	check(var_to_bytes([old.ground,old.decks,old.ground_bins,old.deck_bins]) == var_to_bytes([current.ground,current.decks,current.ground_bins,current.deck_bins]),fixture+" exact source polygons and bins")
	var input: Array = []
	for i: int in range(0,track.route.size(),maxi(1,track.route.size()/32)):
		var direction: Vector2 = (track.route[(i+1)%track.route.size()]-track.route[i]).normalized()
		for side: float in [-0.5,0.0,0.5]:
			input.append([track.route[i]+direction.orthogonal()*side,direction,Vector2(3,5),false])
			input.append([track.route[i],direction,Vector2(5,3),true])
	var expected: Array[Vector2] = []
	var began: int = Time.get_ticks_usec()
	for args: Array in input: expected.append(old.spans(args[0],args[1],args[2],args[3]))
	var before_us: int = Time.get_ticks_usec()-began
	began = Time.get_ticks_usec()
	for i: int in range(input.size()):
		var args: Array = input[i]
		check(var_to_bytes(current.spans(args[0],args[1],args[2],args[3])) == var_to_bytes(expected[i]),fixture+" exact cross-section "+str(i))
	var after_us: int = Time.get_ticks_usec()-began
	rows.append({"fixture":fixture,"coverage_before_us":before_us,"coverage_after_us":after_us,"queries":input.size()})
	var support: RefCounted = HEIGHT.new(track)
	for mode: int in range(3):
		var baseline: NativeTrackVisual = original_visual.new()
		var applied := NativeTrackVisual.new()
		if mode > 0:
			var tiles: Dictionary = {Vector2i(0,0):true} if mode == 1 else {}
			baseline.editor_road_update = {"tiles":tiles}; applied.editor_road_update = {"tiles":tiles}
		var a := SurfaceTool.new(); a.begin(Mesh.PRIMITIVE_TRIANGLES)
		var b := SurfaceTool.new(); b.begin(Mesh.PRIMITIVE_TRIANGLES)
		began = Time.get_ticks_usec(); baseline._asphalt_edge_faces(a,support)
		var edge_before_us: int = Time.get_ticks_usec()-began
		began = Time.get_ticks_usec(); applied._asphalt_edge_faces(b,support)
		var edge_after_us: int = Time.get_ticks_usec()-began
		check(baseline.get_meta("query_original_executed",false),fixture+" reference actually executes original boundary method")
		var aa: Array = a.commit_to_arrays(); var bb: Array = b.commit_to_arrays()
		check(var_to_bytes(aa) == var_to_bytes(bb),fixture+" exact lip arrays, joins, bridge exclusions and editor tiles "+str(mode))
		if mode == 0: rows[-1].merge({"edge_before_us":edge_before_us,"edge_after_us":edge_after_us})
		baseline.free(); applied.free()
	print("ROAD_QUERY_ROW ",JSON.stringify(rows[-1]))
	if fixture == "star_spline_lap":
		var custom := GDScript.new()
		custom.source_code = 'extends "res://track/road_surface_height.gd"\nfunc on_floor(_point: Vector2) -> bool:\n\treturn true\n'
		check(custom.reload() == OK,"custom support override compiles")
		var overridden: RefCounted = custom.new(track)
		var baseline: NativeTrackVisual = original_visual.new()
		var applied := NativeTrackVisual.new()
		var a := SurfaceTool.new(); a.begin(Mesh.PRIMITIVE_TRIANGLES)
		var b := SurfaceTool.new(); b.begin(Mesh.PRIMITIVE_TRIANGLES)
		baseline._asphalt_edge_faces(a,overridden); applied._asphalt_edge_faces(b,overridden)
		check(var_to_bytes(a.commit_to_arrays()) == var_to_bytes(b.commit_to_arrays()),"custom support containment override retains original dispatch")
		baseline.free(); applied.free()
	await process_frame
