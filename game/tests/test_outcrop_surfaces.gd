extends SceneTree
## Inspect the actual triangle streams used by winter instances and editor props.
const OVERVIEW = preload("res://editor/overview_prop_models.gd")
var failed: int = 0
var checks: int = 0

func check(condition: bool, detail: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		push_error(detail)

func _initialize() -> void:
	run.call_deferred()

func stone(kind: String, theme: String) -> ArrayMesh:
	if theme == "winter" and kind in WinterScenery.TYPES:
		return WinterScenery.mesh_for(kind)
	var kit := NativeTrackVisual.new()
	kit.theme_id = theme
	var tool: SurfaceTool = PropGeometry.model()
	CreatorPropVisual.append(tool,kit,kind,Vector3.ZERO,1.0,0.0)
	kit.free()
	return PropGeometry.finish(tool)

func inspect(mesh: ArrayMesh, label: String) -> void:
	var points: PackedVector3Array = mesh.get_faces()
	var ids: Dictionary = {}
	var edges: Dictionary = {}
	var volume: float = 0.0
	var degenerate: bool = false
	for i: int in range(0,points.size(),3):
		var a: Vector3 = points[i]
		var b: Vector3 = points[i+1]
		var c: Vector3 = points[i+2]
		degenerate = degenerate or (b-a).cross(c-a).length_squared() < 1e-21
		volume += a.dot(c.cross(b))/6.0
		var tri := PackedInt32Array()
		for p: Vector3 in [a,b,c]:
			if not ids.has(p): ids[p] = ids.size()
			tri.append(ids[p])
		for j: int in range(3):
			var edge := Vector2i(tri[j],tri[(j+1)%3])
			edges[edge] = int(edges.get(edge,0))+1
	var closed: bool = true
	for edge: Vector2i in edges:
		if edges[edge] != 1 or not edges.has(Vector2i(edge.y,edge.x)):
			closed = false
			break
	check(closed,label+" pairs every edge with one opposite face")
	check(not degenerate and volume > 0.00001,label+" has finite outward-facing triangles")

func run() -> void:
	shoulder_checks()
	for kind: String in PropNature.STONES:
		var reference: ArrayMesh = stone(kind,"pine")
		var expected: PackedVector3Array = reference.get_faces()
		for theme: String in TrackTheme.IDS:
			var mesh: ArrayMesh = stone(kind,theme)
			var label: String = theme+"/"+kind
			inspect(mesh,label)
			var actual: PackedVector3Array = mesh.get_faces()
			check(actual == expected,label+" preserves the exact sculpt across biomes")
			check(mesh.get_aabb().position.y < 0.0,label+" seats below grade")
			if theme == "winter":
				var color_at: Dictionary = {}
				var continuous: bool = true
				var snowy: bool = false
				var exposed: bool = false
				var arrays: Array = mesh.surface_get_arrays(0)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
				for i: int in range(vertices.size()):
					var p: Vector3 = vertices[i]
					var shade: Color = colors[i]
					continuous = continuous and shade == color_at.get(p,shade)
					color_at[p] = shade
					snowy = snowy or shade.r > 0.78
					exposed = exposed or shade.r < 0.53
				check(continuous and snowy and exposed,label+" has coherent snow and exposed stone")
		inspect(OVERVIEW.mesh(kind,Color.GRAY),"overview/"+kind)
	print("OUTCROP_SURFACES ",checks," checks, ",failed," failures")
	quit(1 if failed else 0)

func shoulder_checks() -> void:
	var track := NativeTrack.new()
	track.grid_width = 17
	track.grid_height = 17
	track.cell_size = 0.5
	track.half_extent = Vector2(4.25,4.25)
	track.cells.resize(17*17)
	track.cells.fill(1)
	var center: int = 8*17+8
	track.cells[center] = 4
	track.kerbs.blocked.resize(track.cells.size())
	track.kerbs.blocked[center] = 1
	var boulder := {"kind":"boulder","position":[0.0,0.0],"rotation":45.0}
	var document := {"objects":[boulder],"pieces":[],"paint":[]}
	track.metadata = {"creator_document":document}
	var cache := {}
	CreatorPreviewMasks.prepare(track,[],cache)
	check(track.editor_overlay_mask.get_pixel(8,8).r8 == 64,"the road shoulder continues underneath the stone")
	check(track.cells[center] == 4 and track.kerbs.blocked[center] == 1,"the stone still blocks the car and the kerb")
	var paint: Array = [{"mode":"stamp","surface":2,"width":2.0,"shape":"round","points":[[0.0,0.0]],"protect_road":false}]
	var painted: Image = CreatorPreviewMasks.overlay(track,paint)
	check(painted.get_pixel(8,8).r8 == 0 and painted.get_pixel(8,8).b8 == 255,"authored surface paint keeps its coverage")
	document.objects = [{"kind":"barrier","position":[0.0,0.0],"rotation":45.0}]
	CreatorPreviewMasks.prepare(track,[],cache)
	check(track.editor_overlay_mask.get_pixel(8,8).r8 == 0,"a different solid at the same cell refreshes the mask")
	document.objects = []
	track.metadata.scenery_objects = [boulder]
	CreatorPreviewMasks.prepare(track,[],cache)
	check(track.editor_overlay_mask.get_pixel(8,8).r8 == 64,"populated boulders share the same verge treatment")
