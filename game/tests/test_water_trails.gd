extends SceneTree
## Exercise the deposited draw ring with a muddy car braking across a shoreline.
var failures := 0
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(label)

func run() -> void:
	for biome: String in ["pine","winter","storm"]:
		for water: int in [3,6]:
			var track := NativeTrack.new()
			track.metadata = {"theme":biome}
			track.cell_size = 0.5
			track.grid_width = 64
			track.grid_height = 80
			track.half_extent = Vector2(16,20)
			track.cells.resize(64*80)
			track.deck_cells.resize(64*80)
			for y in range(28,52):
				for x in 64: track.cells[y*64+x] = water
			var marks := SkidTrails.new()
			root.add_child(marks)
			var car := VehicleState.new()
			car.velocity = Vector2(0,14)
			car.tire_dirt = 1.0
			var input := DriveFrame.new()
			input.brake = 255
			for layer: bool in [false,true]:
				marks.clear()
				car.track_elevated = layer
				for step in 57:
					car.position.y = -14.0+step*0.5
					marks.sample(car,input,null,track)
				var before := 0
				var inside := 0
				var after := 0
				for i in marks.cursor:
					var segment: Transform3D = marks.mark_transforms[i]
					var a := segment.origin-segment.basis.z*0.5
					var b := segment.origin+segment.basis.z*0.5
					if maxf(a.z,b.z) < -6.0: before += 1
					elif minf(a.z,b.z) > 6.0: after += 1
					else: inside += 1
				check(before > 0 and after > 0,"tyres mark both dry approaches")
				check(inside > 0 if layer else inside == 0,"%s surface %d deck %s deposited %d crossing segments"%[biome,water,layer,inside])
			marks.free()
	print("WATER_TRAILS ",checks," checks, ",failures," failures")
	quit(int(failures > 0))
