extends RefCounted
## Restore a renderer's scene using only its materials and the common meshes.
static func install(scene: PackedScene, originals: Array, shared_slots: PackedInt32Array) -> PackedScene:
	if scene == null or shared_slots.size() % 2 != 0: return null
	var data: Dictionary = scene.get("_bundled")
	if not data.get("variants") is Array: return null
	var values: Array = data.variants.duplicate()
	for offset: int in range(0,shared_slots.size(),2):
		var target: int = shared_slots[offset]
		var source: int = shared_slots[offset+1]
		if target < 0 or target >= values.size() or source < 0 or source >= originals.size(): return null
		if values[target] != null or not (originals[source] is Mesh or originals[source] is MultiMesh): return null
		values[target] = originals[source]
	data.variants = values
	var result := PackedScene.new()
	result.set("_bundled",data)
	return result
