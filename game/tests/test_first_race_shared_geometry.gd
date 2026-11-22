extends SceneTree
## A modified creator document must never inherit another layout's joins or slopes.
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func _initialize() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/over_and_under.json"))
	var track := TrackCompiler.compile(doc)
	var pieces: Array = track.metadata.creator_document.pieces
	var prepared := RoadPieces.topology_for(track,pieces)
	var independent := RoadPieces.prepare_endpoints(pieces)
	check(prepared.has("compiled_sections"),"compiled sections available on first entry")
	check(prepared.poses == independent.poses and prepared.partners == independent.partners,"exact endpoint connectivity")
	for i: int in range(pieces.size()):
		var current := RoadPieces.section_geometry(pieces,i,prepared)
		var reference := RoadPieces.section_geometry(pieces,i,independent)
		check(var_to_bytes(current) == var_to_bytes(reference),"section samples and widths")
		current.points[0] += Vector2.ONE
		check(var_to_bytes(RoadPieces.section_geometry(pieces,i,prepared)) == var_to_bytes(reference),"reader owns returned arrays")
	var modified: Array = pieces.duplicate(true)
	modified[0].width = float(modified[0].width)+1.0
	var fresh := RoadPieces.topology_for(track,modified)
	check(not fresh.has("compiled_sections") and fresh == RoadPieces.prepare_endpoints(modified),"same-count width edits invalidate snapshot")
	var desert: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/dust_cloud.json"))
	var desert_track := TrackCompiler.compile(desert)
	var relief := preload("res://track/desert_road_relief.gd").new(desert_track)
	var worker: RefCounted = relief.fork_field()
	check(worker.field == relief.field and worker.bounds == relief.bounds,"shared terrain field matches original")
	worker.sample(desert_track.finish_center)
	check(worker._samples.size() == 1 and relief._samples.is_empty(),"worker owns its scratch samples")
	print("FIRST_RACE_GEOMETRY ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
