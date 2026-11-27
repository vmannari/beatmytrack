extends SceneTree

const MOUTHS = preload("res://track/bridge_mouths.gd")
const ROAD_HEIGHT = preload("res://track/road_surface_height.gd")

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for theme: String in ["pine","storm","night_city","winter","desert"]:
		check_bridge(theme,0.0)
		check_bridge(theme,37.0)
	print("Bridge approaches: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)


func check_bridge(theme: String, heading: float) -> void:
	var document: Dictionary = TrackDocument.create_blank()
	document.theme = theme
	var start := Vector2(-20,2)
	var course: Vector2 = direction(heading)
	var finish: Vector2 = start+course*36.5
	# The skewed case includes centring tolerance and a reversed exit piece.
	var skew: float = 14.0 if heading != 0.0 else 0.0
	var misalignment: Vector2 = Vector2(0.06,-0.04) if skew != 0.0 else Vector2.ZERO
	var approach: Vector2 = start+misalignment-direction(heading+skew)*20.0
	var departure: Vector2 = finish-misalignment+direction(heading-skew)*20.0
	var pieces: Array = [piece("straight",approach,heading+skew,20.0),piece("bridge",start,heading,36.5),
		piece("straight",departure,heading-skew+180.0,20.0)]
	document.pieces = pieces
	var track: NativeTrack = TrackCompiler.compile(document)
	var label: String = "%s at %s degrees" % [theme,heading]
	check(track != null,"Compiled bridge " + label)
	if track == null: return
	var cells: PackedInt32Array = track.cells.duplicate()
	var deck_cells: PackedInt32Array = track.deck_cells.duplicate()
	var content_hash: String = track.content_hash
	var visual := Node3D.new()
	root.add_child(visual)
	BridgePresentation.new(track).build(visual)
	var deck: MeshInstance3D = visual.get_node_or_null("BridgeAsphalt")
	check(deck != null,"Built deck " + label)
	if deck == null:
		visual.free()
		return
	var arrays: Array = deck.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var texcoords: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var topology: Dictionary = RoadPieces.topology_for(track,pieces)
	var cuts: Array[Dictionary] = RoadEdges._join_cuts(pieces,1,topology)
	var fitted: Dictionary = MOUTHS.for_bridges(pieces,topology)[0]
	check(cuts.size() == 2 and fitted.size() == (2 if skew != 0.0 else 0),"Resolved both road cuts " + label)
	var height: float = ROAD_HEIGHT.ROAD+(ROAD_HEIGHT.RISE if ROAD_HEIGHT.is_asphalt(track) else 0.0)
	for cut: Dictionary in cuts:
		var flat_samples: int = 0
		var maximum_error: float = 0.0
		for i: int in range(vertices.size()):
			if absf(normals[i].y-1.0) > 0.00001 or absf(vertices[i].y-height) > 0.00001: continue
			var p := Vector2(vertices[i].x,-vertices[i].z)
			if p.distance_to(cut.point) > 6.0: continue
			flat_samples += 1
			maximum_error = maxf(maximum_error,absf((p-Vector2(cut.point)).dot(cut.normal)))
		check(flat_samples >= 2 and maximum_error < 0.00005,"Flat deck joins the ground cut " + label)
	check(texcoords.size() == vertices.size() and track.cells == cells and track.deck_cells == deck_cells and track.content_hash == content_hash,
		"Bridge retains UVs and canonical surfaces " + label)
	visual.free()


func direction(heading: float) -> Vector2:
	return Vector2.RIGHT.rotated(deg_to_rad(heading))


func piece(kind: String, p: Vector2, heading: float, length: float) -> Dictionary:
	var result: Dictionary = RoadPieces.create(kind,p,fposmod(heading,360.0),10.0)
	result.length = length
	return result


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
