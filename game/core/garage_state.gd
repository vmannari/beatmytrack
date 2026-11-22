extends RefCounted
## Garage page, preparation and retained resources share one lifecycle owner.
var page: Control
var parking: Control
var preloader: Node

func ensure_parking(layer: CanvasLayer, input_policy: Callable) -> void:
	if is_instance_valid(parking): return
	parking = VBoxContainer.new()
	parking.name = "RetainedGarage"
	parking.process_mode = Node.PROCESS_MODE_DISABLED
	layer.add_child(parking)
	layer.move_child(parking,0)
	MenuStyle.fill(parking)
	input_policy.call(parking,true)
	parking.hide()

func suspend(layer: CanvasLayer, input_policy: Callable) -> void:
	if not is_instance_valid(page): return
	if is_instance_valid(page.get("_preview_service")): page._preview_service.suspend_previews()
	ensure_parking(layer,input_policy)
	parking.hide()
	if page.get_parent() != parking: page.reparent(parking,false)
	page.showroom._reflection_visibility()

func dispose_hidden() -> void:
	if not is_instance_valid(page) or page.is_visible_in_tree(): return
	var retired: Control = page
	page = null
	retired.get_parent().remove_child(retired)
	retired.queue_free()

func residency() -> Dictionary:
	var result: Dictionary = {"image_gpu_bytes":0,"viewport_gpu_bytes":0,"scene_bytes":0,"preview_io_cpu_bytes":0}
	var seen: Dictionary = {}
	if is_instance_valid(preloader): result.merge(preloader.residency(seen))
	if not is_instance_valid(page): return result
	for card: Control in page.thumbnails.values():
		var image: TextureRect = card.get("_image")
		if image == null or image.texture == null or seen.has(image.texture.get_instance_id()): continue
		seen[image.texture.get_instance_id()] = true
		result.image_gpu_bytes += image.texture.get_width()*image.texture.get_height()*4
	for viewport: SubViewport in page.find_children("*","SubViewport",true,false):
		result.viewport_gpu_bytes += viewport.size.x*viewport.size.y*8
	result.scene_bytes = load("res://track/prepared_world_cache.gd")._resource_bytes(page,{})
	if is_instance_valid(page.get("_preview_service")) and (page._preview_service.worker != null or not page._preview_service.pending_writes.is_empty()): result.preview_io_cpu_bytes = 16*1024*1024
	return result
