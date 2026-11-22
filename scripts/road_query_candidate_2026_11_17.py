"""Apply candidates only to the private preparation project."""
import sys
import road_query_optimization_2026_11_17 as task

base=task.base
def edit(relative,transform):
    source=(base.OUT/'before/game'/relative).read_text(encoding='utf-8')
    base.replace_file(base.PROJECT/relative,transform(source))

def adapter(source):
    return source.replace('static var roads_enabled: bool = true','static var roads_enabled: bool = true\nstatic var queries_enabled: bool = true',1).replace('static func checkpoints()', '''static func queries() -> RefCounted:
	return _feature("road_queries_algorithm_version") if queries_enabled else null

static func checkpoints()''',1)

def coverage(source):
    anchor='func spans(center: Vector2, direction: Vector2, raster: Vector2, elevated: bool) -> Vector2:\n'
    assert source.count(anchor)==1
    return source.replace(anchor,anchor+'''\tvar native: RefCounted = preload("res://track/geometry_acceleration.gd").queries()
	if native != null:
		var prepared: Vector2 = native.road_coverage(decks if elevated else ground,deck_bins if elevated else ground_bins,reach,center,direction,raster)
		if prepared.is_finite() and prepared.x > 0.0 and prepared.y > 0.0: return prepared
''',1)

def edges(source):
    anchor='func _asphalt_edge_faces(tool: SurfaceTool, support: RefCounted) -> void:\n'
    assert source.count(anchor)==1
    prefix='''\tvar queries: RefCounted = preload("res://track/geometry_acceleration.gd").queries()
	if queries != null and support.get_script() == ROAD_HEIGHT:
		var selected: Array[PackedVector2Array] = []
		var miters: Array[PackedVector2Array] = []
		for polygon: PackedVector2Array in support.floors:
			if editor_road_update.has("tiles"):
				var bounds := Rect2(polygon[0],Vector2.ZERO)
				for point: Vector2 in polygon: bounds = bounds.expand(point)
				if not preload("res://editor/road_update.gd").intersects(bounds,editor_road_update.tiles): continue
			selected.append(polygon); miters.append(RoadEdges.edge_miters(polygon))
		var bridges: Array = support.track.creator_bridges
		var bridge_probe: Callable = func(point: Vector2) -> bool: return CreatorBridges.at_any(bridges,point)
		var prepared: Dictionary = queries.road_edge_segments(selected,miters,support.floors,support.floor_bins,ROAD_HEIGHT.ROAD+support.lift,Geometry2D,bridge_probe if not bridges.is_empty() else Callable())
		if not prepared.is_empty():
			var native: RefCounted = preload("res://track/geometry_acceleration.gd").roads()
			if native != null and native.has_method("road_asphalt_sides") and native.road_asphalt_sides(tool,prepared.ends,prepared.outwards,0.013): return
			for i: int in range(0,prepared.ends.size(),2):
				ASPHALT_EDGE.append(tool,prepared.ends[i],prepared.ends[i+1],prepared.outwards[i],prepared.outwards[i+1],0.013,0.013)
			return
'''
    return source.replace(anchor,anchor+prefix,1)

if sys.argv[1:] == ['native']:
    edit('track/geometry_acceleration.gd',adapter)
    edit('race/road_gate_coverage.gd',coverage)
    edit('track/native_track_visual.gd',edges)
else: raise SystemExit('Expected native')
