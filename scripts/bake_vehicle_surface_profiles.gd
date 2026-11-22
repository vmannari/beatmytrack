extends SceneTree
## Offline mould profiles in wheel UV space and a tileable rear-lamp optic.
const DIRECTORY := "res://vehicle/surface_profiles/"

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	for slick: bool in [false, true]:
		var image := Image.create_empty(512, 128, false, Image.FORMAT_RG8)
		for y: int in image.get_height():
			var v := (y + 0.5) / image.get_height()
			for x: int in image.get_width():
				var u := (x + 0.5) / image.get_width()
				image.set_pixel(x, y, rubber(u, v, slick))
		if not save_texture(image, "kart_slick" if slick else "road_tyre"):
			quit(1)
			return
	var lens := Image.create_empty(64, 64, false, Image.FORMAT_L8)
	for y: int in lens.get_height():
		for x: int in lens.get_width():
			# Staggered rows with a rounded, bright crown and a darker return.
			var v := (y + 0.5) / 32.0
			var u := (x + 0.5) / 64.0 + 0.5 * floorf(v)
			var dx := 2.0 * (fposmod(u, 1.0) - 0.5)
			var dy := 2.0 * (fposmod(v, 1.0) - 0.5)
			var edge := maxf(absf(dx), absf(dy))
			var facet := 0.72 + 0.22 * (1.0 - edge) - 0.10 * dy
			var value := lerpf(facet, 0.48, smoothstep(0.75, 1.0, edge))
			lens.set_pixel(x, y, Color(value, value, value))
	quit(0 if save_texture(lens, "tail_prism") else 1)

func rubber(u: float, v: float, slick: bool) -> Color:
	# Both lathes map the first and last profile stations to the rim bead.
	var side := minf(v, 1.0 - v)
	var crown := smoothstep(0.13, 0.40, side)
	var bead := 1.0 - smoothstep(0.009, 0.025, absf(side - 0.083))
	var shoulder_ring := 1.0 - smoothstep(0.003, 0.015, absf(side - 0.184))
	var shade := 0.62 + 0.30 * crown + 0.20 * bead + 0.12 * shoulder_ring
	var roughness := 0.76 + 0.09 * crown - 0.06 * bead
	if slick:
		var mould := 1.0 - smoothstep(0.002, 0.012, absf(v - 0.5))
		# Circumferential scrub changes the finish without cutting a tread.
		var scrub := sin(TAU * (v * 34.0 + 0.08 * sin(TAU * u * 3.0)))
		shade += crown * (0.028 * scrub - 0.08 * mould)
		roughness -= crown * (0.11 + 0.025 * scrub)
	else:
		var channel := 1.0 - smoothstep(0.007, 0.016, absf(side - 0.41))
		var lug_phase := u * 36.0 + side * 4.0 + (0.5 if v > 0.5 else 0.0)
		var slot := 1.0 - smoothstep(0.04, 0.13, absf(fposmod(lug_phase, 1.0) - 0.5))
		slot *= smoothstep(0.20, 0.28, side) * (1.0 - smoothstep(0.39, 0.44, side))
		var recess := maxf(channel, slot)
		shade -= 0.30 * recess
		roughness += 0.08 * recess
	return Color(shade, roughness, 0.0)

func save_texture(image: Image, stem: String) -> bool:
	image.generate_mipmaps()
	return ResourceSaver.save(ImageTexture.create_from_image(image),
		DIRECTORY + stem + ".res", ResourceSaver.FLAG_COMPRESS) == OK
