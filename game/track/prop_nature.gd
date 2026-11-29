class_name PropNature
extends RefCounted
## Authored deterministic silhouettes and broad leaf/stone planes, no alpha cards.
const LEAVES = preload("res://track/leaf_geometry.gd")
const OUTCROP = preload("res://track/outcrop_geometry.gd")
const STONES: Array[String] = ["rock","boulder","pebbles","slate","cliff"]

static func append(tool: SurfaceTool, kit: Node, kind: String, center: Vector3, scale: float, turn: float, optimize: bool = true) -> bool:
	if kind not in STONES and kind not in ["broadleaf","bush","grass_clump","flowers","log"]: return false
	var local: SurfaceTool = PropGeometry.model(0.045 if optimize else -1.0)
	var leaf: Color = TrackTheme.foliage(kit.theme_id)
	match kind:
		"broadleaf": LEAVES.broadleaf(local,leaf)
		"bush": LEAVES.shrub(local,leaf)
		"grass_clump","flowers": LEAVES.meadow(local,leaf,kind == "flowers")
		"log": preload("res://track/fallen_birch.gd").build(local)
		_: OUTCROP.build(local,kind,kit.theme_id)
	PropGeometry.append_transformed(tool,local,center,scale,turn)
	return true
