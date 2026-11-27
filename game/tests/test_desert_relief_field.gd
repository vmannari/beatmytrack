extends SceneTree
## Hash the exact float32 field and bounds for fixed road and bridge-deck layouts.
const RELIEF = preload("res://track/desert_road_relief.gd")
const EXPECTED := {
	0: "b7d844ccf81d018ccfb5d4cc2ec0c73b596073657b5bbf24b3ee1d87af410ffe",
	1: "8d4760d33fdbefe46a7ce5c60b781d69f4f051a12405c7c2303a89fd08e203cd",
	3: "3f8d04e1b4b98addcb37be0acce0ba9d85a9366a21e5e653506f1d1f87f011cb",
	19: "4367a2c699ed459cb109faecba51cfca7305a384b323e275b5ae618f51ffbdaa",
	57: "11e3bf91a239beceb1d00c482708fc8fd663e4d077428a21edca7d9fff5a8d65",
}

func _initialize() -> void:
	var failures := 0
	var cases := 0
	for width: int in EXPECTED:
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		for height: int in [0, 1, 7, 28]:
			for spacing: float in [0.11, 0.35, 0.5, 0.71, 1.0, 1.33333, 1.999999, 2.0, 2.01, 5.0]:
				var track := NativeTrack.new()
				track.metadata.theme = "desert"
				track.grid_width = width
				track.grid_height = height
				track.cell_size = spacing
				track.half_extent = Vector2(width * spacing / 2.0, height * spacing / 2.0)
				track.cells.resize(width * height)
				track.cells.fill(2)
				track.deck_cells.resize(width * height)
				track.deck_cells.fill(-1)
				append_field(hash, track)
				for index in range(width * height):
					if (index * 17 + 3) % 11 == 0:
						track.cells[index] = 0
					if (index * 7 + 5) % 29 == 0:
						track.deck_cells[index] = 1
				append_field(hash, track)
				track.cells.fill(0)
				append_field(hash, track)
				cases += 3
		var actual := hash.finish().hex_encode()
		if actual != EXPECTED[width]:
			printerr("Relief signature for width ", width, " was ", actual)
			failures += 1
	print("DESERT_RELIEF_FIELD: ", cases, " grids, ", failures, " signature failures")
	quit(1 if failures else 0)

func append_field(hash: HashingContext, track: NativeTrack) -> void:
	var relief := RELIEF.new(track)
	if not relief.field.is_empty():
		hash.update(relief.field.to_byte_array())
	hash.update(var_to_bytes(relief.bounds))
