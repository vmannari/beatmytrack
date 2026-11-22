class_name BridgePresentation
extends BridgeElevation
## Mesh construction over the shared pure elevation sampler.
var visual_relief: RefCounted

func _init(data: NativeTrack) -> void:
	super(data)
	if data.metadata.get("theme","pine") == "desert": visual_relief = preload("res://track/desert_road_relief.gd").new(data)

func visual_offset(point: Vector2) -> float:
	return visual_relief.height(point) if visual_relief != null else 0.0

func visual_height_at(point: Vector2, route_index: int, actual_layer: int = -1) -> float:
	return height_at(point,route_index,actual_layer)+visual_offset(point)


func build(parent: Node3D) -> void:
	if track.creator_bridges.is_empty() and not roles.has(0) and not roles.has(4): return
	load("res://track/bridge_mesh_builder.gd").build(parent,self)
