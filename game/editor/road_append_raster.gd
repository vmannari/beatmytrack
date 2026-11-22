extends RefCounted
## Exact append-only updates to the editor compiler's pre-object road raster.
## Replays unchanged authored layers in the same order inside the dirty region.

static func plan(key: Array, previous: Array, old_sections: Array, sections: Array, changed: PackedInt32Array) -> Dictionary:
	if previous.size() != key.size() or key[0] != "":
		return {}
	for field: int in [0,1,4,5,7,8,9]:
		if previous[field] != key[field]: return {}
	var grid: Vector2i = key[2]
	var old_grid: Vector2i = previous[2]
	var extent: Vector2 = key[3]
	var old_extent: Vector2 = previous[3]
	var cell_size: float = key[4]
	# Both rasters sample the same world-space cell centres. Keep the full
	# path when the grid shrinks or cannot be copied at a whole-cell offset.
	var shift: Vector2 = (extent-old_extent)/cell_size
	var offset := Vector2i(shift)
	if shift != Vector2(offset) or offset.x < 0 or offset.y < 0 or old_grid+offset*2 != grid:
		return {}
	# Painted curves can have been clipped by the old edge. Recompute when
	# their sampling domain grows so any newly exposed cells are populated.
	if offset != Vector2i.ZERO and not key[8].is_empty(): return {}
	var dirty := Rect2i()
	for index: int in changed:
		if index < old_sections.size() and not old_sections[index].bridge:
			dirty = _merge(dirty,_bounds(old_sections[index],extent,cell_size,grid))
		if not sections[index].bridge:
			dirty = _merge(dirty,_bounds(sections[index],extent,cell_size,grid))
	if dirty.get_area()*4 > grid.x*grid.y*3: return {}
	var replay := PackedInt32Array()
	for index: int in range(sections.size()):
		if sections[index].bridge: continue
		if dirty.intersects(_bounds(sections[index],extent,cell_size,grid)): replay.append(index)
	return {"dirty":dirty,"offset":offset,"sections":replay}

static func _merge(a: Rect2i, b: Rect2i) -> Rect2i:
	if not a.has_area(): return b
	return a.merge(b) if b.has_area() else a

static func _bounds(section: Dictionary, extent: Vector2, cell_size: float, grid: Vector2i) -> Rect2i:
	var bounds: Rect2 = section.bounds
	var upper := Vector2(bounds.position.x+extent.x,extent.y-bounds.end.y)
	var lower := Vector2(bounds.end.x+extent.x,extent.y-bounds.position.y)
	var lo := Vector2i((upper/cell_size).floor())
	var hi := Vector2i((lower/cell_size).ceil())+Vector2i.ONE
	return Rect2i(lo,hi-lo).intersection(Rect2i(Vector2i.ZERO,grid))

static func apply(previous: Variant, old_grid: Vector2i, grid: Vector2i, plan_data: Dictionary, patch: Variant, blank_value: int) -> Variant:
	var offset: Vector2i = plan_data.offset
	var cells: Variant
	if offset == Vector2i.ZERO:
		cells = previous.duplicate()
	else:
		# Resize by copying rows in native packed-array operations. Vacated
		# space is natural ground because this raster precedes perimeter stamps.
		var edge: Variant = previous.slice(0,0)
		edge.resize(offset.x)
		edge.fill(blank_value)
		var band: Variant = previous.slice(0,0)
		band.resize(offset.y*grid.x)
		band.fill(blank_value)
		cells = band.duplicate()
		for y: int in range(old_grid.y):
			cells.append_array(edge)
			cells.append_array(previous.slice(y*old_grid.x,(y+1)*old_grid.x))
			cells.append_array(edge)
		cells.append_array(band)
	var dirty: Rect2i = plan_data.dirty
	for y: int in range(dirty.size.y):
		var start: int = (dirty.position.y+y)*grid.x+dirty.position.x
		var row: int = y*dirty.size.x
		for x: int in range(dirty.size.x): cells[start+x] = patch[row+x]
	return cells
