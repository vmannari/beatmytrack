class_name TerrainUniformRegions
extends RefCounted
## Exact five-by-five homogeneous regions of the final presentation masks.

static func build(kinds: PackedByteArray, width: int, height: int, slots: Vector4i = Vector4i(-1,-1,-1,-1)) -> Dictionary:
	assert(width > 0 and height > 0 and kinds.size() == width*height)
	var horizontal := PackedByteArray()
	horizontal.resize(kinds.size())
	# A run needs two equal neighbours on either side. Clamp-to-edge runs
	# extend beyond the map, matching the original bilinear texture sampler.
	for y: int in range(height):
		var x: int = 0
		while x < width:
			var end: int = x+1
			while end < width and kinds[y*width+end] == kinds[y*width+x]: end += 1
			for column: int in range(x+2 if x > 0 else 0,end-2 if end < width else width): horizontal[y*width+column] = 1
			x = end
	var codes := PackedByteArray()
	codes.resize(kinds.size())
	var packed: bool = slots.x >= 0
	var eligible: int = 0
	for x: int in range(width):
		var y: int = 0
		while y < height:
			if horizontal[y*width+x] == 0:
				y += 1
				continue
			var end: int = y+1
			var kind: int = kinds[y*width+x]
			while end < height and horizontal[end*width+x] != 0 and kinds[end*width+x] == kind: end += 1
			var code: int = kind+1
			if packed:
				for channel: int in range(4):
					if slots[channel] == kind: code = channel+1; break
			for row: int in range(y+2 if y > 0 else 0,end-2 if end < height else height):
				codes[row*width+x] = code
				eligible += 1
			y = end
	return {"image":Image.create_from_data(width,height,false,Image.FORMAT_R8,codes),"eligible":eligible,"cells":kinds.size()}

static func bind(material: ShaderMaterial, high: Image, regions: Dictionary, _high_present: bool, low: Image = null, occupied_channels: int = -1) -> void:
	# Reuse an entirely absent weight channel. Every active weight byte and
	# its sampler coordinates/filtering remain untouched, including boundaries.
	var upload_both: bool = low != null
	var chosen: Image
	var channel: int = -1
	var in_low: bool = false
	for bank: int in [1,0]:
		var candidate: Image = high if bank == 1 else low
		if candidate == null: candidate = (material.get_shader_parameter("surface_low") as Texture2D).get_image()
		var used: int = (occupied_channels >> (4*bank)) & 15
		if occupied_channels < 0:
			used = 0
			var bytes: PackedByteArray = candidate.get_data()
			for index: int in range(0,bytes.size(),4):
				for component: int in range(4):
					if bytes[index+component] != 0: used |= 1 << component
				if used == 15: break
		for component: int in range(3,-1,-1):
			if not (used & (1 << component)): channel = component; break
		if channel >= 0:
			chosen = candidate
			break
		in_low = true
	if chosen != null:
		var bytes: PackedByteArray = chosen.get_data()
		var codes: PackedByteArray = regions.image.get_data()
		for index: int in range(codes.size()): bytes[index*4+channel] = 255 if codes[index] != 0 else 0
		var image := Image.create_from_data(chosen.get_width(),chosen.get_height(),false,Image.FORMAT_RGBA8,bytes)
		if in_low: low = image
		else: high = image
	if upload_both or (channel >= 0 and in_low):
		material.set_shader_parameter("surface_low",ImageTexture.create_from_image(low))
	if upload_both or (channel >= 0 and not in_low):
		material.set_shader_parameter("surface_high",ImageTexture.create_from_image(high))
	material.set_shader_parameter("terrain_uniform_enabled",channel >= 0)
	material.set_shader_parameter("terrain_region_channel",channel)
	material.set_shader_parameter("terrain_region_low",in_low)
	material.set_meta("terrain_uniform_cells",regions.eligible if channel >= 0 else 0)
	material.set_meta("terrain_total_cells",regions.cells)


static func authored_barrier_cells(track: NativeTrack, editor_preview: bool) -> PackedByteArray:
	var mask := PackedByteArray()
	# Low bridge undersides already have their ramp/fascia mesh. Never add
	# generic 65 cm barrier blocks that protrude through the ramp asphalt.
	if not track.creator_bridges.is_empty():
		mask.resize(track.cells.size())
		for y: int in range(track.grid_height):
			for x: int in range(track.grid_width):
				if track.cells[y*track.grid_width+x] != 4: continue
				var point := Vector2((x+0.5)*track.cell_size-track.half_extent.x,track.half_extent.y-(y+0.5)*track.cell_size)
				for span: Dictionary in track.creator_bridges:
					if CreatorBridges.blocks_ground(span,point): mask[y*track.grid_width+x] = 1
	if hide_creator_boundary(track,editor_preview):
		# The finite creator perimeter still blocks the car, but an empty map
		# is presented as open terrain rather than a walled enclosure.
		mask.resize(track.cells.size())
		for y: int in range(track.grid_height):
			var row: int = y*track.grid_width
			if y < 2 or y >= track.grid_height-2:
				for x: int in range(track.grid_width): mask[row+x] = 1
			else:
				for x: int in range(mini(2,track.grid_width)):
					mask[row+x] = 1
					mask[row+track.grid_width-1-x] = 1
	for object: Dictionary in track.metadata.get("creator_document",{}).get("objects",[])+track.metadata.get("scenery_objects",[]):
		if object.kind == "gravel_trap" or CreatorCatalog.family(object.kind).is_empty() or object.kind in CreatorCatalog.DECORATIVE or object.kind in CreatorCatalog.SOFT: continue
		if mask.is_empty(): mask.resize(track.cells.size())
		var center := Vector2(object.position[0],object.position[1])
		var reach: float = CreatorObjects.size_of(object).length()*0.5
		for y: int in range(maxi(0,floori((track.half_extent.y-center.y-reach)/track.cell_size)),mini(track.grid_height,ceili((track.half_extent.y-center.y+reach)/track.cell_size))):
			for x: int in range(maxi(0,floori((center.x-reach+track.half_extent.x)/track.cell_size)),mini(track.grid_width,ceili((center.x+reach+track.half_extent.x)/track.cell_size))):
				var point := Vector2((x+0.5)*track.cell_size-track.half_extent.x,track.half_extent.y-(y+0.5)*track.cell_size)
				if CreatorObjects.solid_contains(object,point): mask[y*track.grid_width+x] = 1
	return mask

static func terrain_cells(track: NativeTrack, editor_preview: bool) -> PackedInt32Array:
	# Only masked cells can differ from collision. Keep the driving grid intact.
	var mask: PackedByteArray = authored_barrier_cells(track,editor_preview)
	if mask.is_empty() and track.puddle_substrate.is_empty(): return track.cells
	var cells: PackedInt32Array = track.cells.duplicate()
	for slot: int in track.puddle_substrate:
		if cells[slot] == 6: cells[slot] = track.puddle_substrate[slot]
	var hide_boundary: bool = hide_creator_boundary(track,editor_preview)
	var index: int = mask.find(1)
	while index >= 0:
		if cells[index] == 4 or (hide_boundary and boundary_cell(track,index%track.grid_width,index/track.grid_width)):
			cells[index] = 1
		index = mask.find(1,index+1)
	return cells


static func hide_creator_boundary(track: NativeTrack, editor_preview: bool) -> bool:
	var document: Dictionary = track.metadata.get("creator_document",{})
	return editor_preview and not document.is_empty() and document.get("base_track","") == "" and document.get("layout",{}).is_empty()


static func boundary_cell(track: NativeTrack, x: int, y: int) -> bool:
	return x < 2 or y < 2 or x >= track.grid_width-2 or y >= track.grid_height-2
