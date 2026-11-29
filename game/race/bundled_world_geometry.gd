extends RefCounted
## Qualify the live visual inputs separately from an online leaderboard hash.
static func digest(track: NativeTrack) -> String:
	var inputs: Array = [track.cell_size,track.grid_width,track.grid_height,track.half_extent,
		track.cells,track.deck_cells,track.rectangles,track.deck_rectangles,track.islands,
		track.route,track.route_widths,track.checkpoints,track.spawn,track.spawn_heading,
		track.finish_center,track.finish_forward,track.finish_half_width,track.tyre_origins,
		track.bridge_axis,track.bridge_height,track.creator_bridges,track.hazard_objects,
		track.kerbs.triangles,track.snow_banks.triangles]
	if not track.puddle_substrate.is_empty(): inputs.append(track.puddle_substrate)
	for key: String in ["theme","creator_document","scenery_objects","representative_width_m","bridges"]:
		inputs.append(track.metadata.get(key))
	for mask: Image in [track.editor_overlay_mask,track.editor_road_mask]:
		inputs.append([mask.get_size(),mask.get_format(),mask.get_data()] if mask != null else [])
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes(inputs))
	return hash.finish().hex_encode()
