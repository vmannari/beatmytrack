extends RefCounted
## Seat the visual span on the common road cut within the existing ramp.

static func for_bridges(pieces: Array, topology: Dictionary) -> Array[Dictionary]:
	var spans: Array[Dictionary] = []
	for index: int in range(pieces.size()):
		var span: Dictionary = pieces[index]
		if span.kind != "bridge": continue
		var mouths: Dictionary = {}
		spans.append(mouths)
		var half: float = float(span.width)*0.5
		var forward: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(float(span.heading)))
		var across := Vector2(-forward.y,forward.x)
		for cut: Dictionary in RoadEdges._join_cuts(pieces,index,topology):
			var other: Array = RoadPieces._matches(topology,index,cut.endpoint)[0]
			if pieces[int(other[0])].kind == "bridge": continue
			var normal: Vector2 = cut.normal
			var projection: float = forward.dot(normal)
			if absf(projection) < 0.5: continue
			var center: Vector2 = RoadPieces._pose(span,cut.endpoint).position
			var middle: float = (Vector2(cut.point)-center).dot(normal)/projection
			var edge: float = -across.dot(normal)/projection
			var greatest: float = absf(middle)+absf(edge)*(half+CreatorBridges.RAIL)
			# Keep the warped ramp monotone at every point of the rail band.
			if greatest > 0.00001 and greatest < CreatorBridges.RAMP*0.5:
				mouths[cut.endpoint] = Vector2(middle-edge*half,middle+edge*half)
	return spans


static func shift(mouths: Dictionary, along: float, across: float, length: float, half: float) -> float:
	var distance: float = minf(along,length-along)
	if mouths.is_empty() or distance >= CreatorBridges.RAMP: return 0.0
	var ends: Vector2 = mouths.get(0 if along < length*0.5 else 1,Vector2.ZERO)
	return lerpf(ends.x,ends.y,0.5+across/(2.0*half))*(1.0-smoothstep(0.0,CreatorBridges.RAMP,distance))
