extends SceneTree
## Check the artwork from the opposite approach. Lettering must read the same
## from either side, while a directional arrow must point to one world-space turn.
const GRAPHICS = preload("res://track/circuit_graphics.gd")

func _initialize() -> void:
	var kit := CreatorPropVisual.PreparationKit.new()
	kit.theme_id = "pine"
	var failed := 0
	for kind: String in ["braking_board","chevron","banner"]:
		var tool := PropGeometry.model()
		CreatorPropVisual.append(tool,kit,kind,Vector3.ZERO,1,0)
		var arrays := tool.commit_to_arrays()
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var sides: Array[Dictionary] = [{},{}]
		var ink := GRAPHICS.PAPER if kind == "banner" else GRAPHICS.INK
		for vertex: int in range(vertices.size()):
			if colors[vertex].to_html(false) != ink.to_html(false): continue
			var p := vertices[vertex]
			var x := p.x if kind == "chevron" else p.x*signf(p.z)
			var point := Vector2i(roundi(x*1000),roundi(p.y*1000))
			sides[int(p.z > 0)][point] = true
		if sides[0].size() < 8 or sides[0] != sides[1]:
			failed += 1
			printerr("Opposite approach marking mismatch on ",kind)
	kit.free()
	print("CIRCUIT_MARKINGS 3 signs, ",failed," failures")
	quit(1 if failed else 0)
