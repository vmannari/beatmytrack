extends SceneTree
## Compare the preview's square bands and end caps against actual painted cells.

func _initialize() -> void:
	var paths: Array = [
		[[0,0]], [[0,0],[0,0]], [[-6,1],[6,1]], [[2,-6],[2,6]],
		[[-6,-6],[5,5]], [[-6,5],[5,-6]], [[-6,-1],[6,4]],
		[[6,4],[-6,-1]], [[-2,6],[3,-6]], [[-6,5],[1,-4],[4,6],[-6,-4]]
	]
	var mismatches: int = 0
	var checked: int = 0
	var grid := Vector2i(88,88)
	var cell_size: float = 0.25
	var extent := Vector2(11.013,11.027)
	for mode: String in ["free","line"]:
		for points: Array in paths:
			var stroke := {"points":points,"mode":mode,"shape":"square","width":3.33,
					"surface":2,"protect_road":false}
			var path: PackedVector2Array = SurfacePaint.contour(points,mode)
			var polys: Array[PackedVector2Array] = []
			for i: int in path.size():
				polys.append(SurfacePaint.square_segment(path[maxi(0,i-1)],path[i],stroke.width*0.5))
			var cells := PackedInt32Array()
			cells.resize(grid.x*grid.y)
			var mask := PackedInt32Array()
			mask.resize(cells.size())
			TrackCompiler._paint([stroke],cells,grid,extent,cell_size,mask)
			for y: int in grid.y:
				for x: int in grid.x:
					var at := Vector2((x+0.5)*cell_size-extent.x,extent.y-(y+0.5)*cell_size)
					var covered: bool = false
					for polygon: PackedVector2Array in polys:
						if Geometry2D.is_point_in_polygon(at,polygon):
							covered = true
							break
					if covered != (cells[y*grid.x+x] == stroke.surface): mismatches += 1
					checked += 1
	print("BRUSH_FOOTPRINT cells=",checked," mismatches=",mismatches)
	quit(0 if mismatches == 0 else 1)
