extends RefCounted
## Bind the existing single CPU worker to one visible, exact Daily/Rivalry event.
const SETTLE_MS: int = 250

static func identity(entry: Dictionary) -> Array:
	var manifest: Variant=entry.get("manifest",{})
	return [entry.get("id",""),entry.get("version_id",""),entry.get("content_hash",""),entry.get("canonical_track_hash",""),entry.get("redacted_track_hash",""),manifest.get("track_content_hash","") if manifest is Dictionary else ""]

static func matches(track: NativeTrack, entry: Dictionary) -> bool:
	return track != null and identity(track.metadata.get("cloud_entry",{})) == identity(entry)

static func track_for(app: Node, entry: Dictionary) -> NativeTrack:
	return app.selected_track if matches(app.selected_track,entry) else app.cloud.presentation_track(entry)

static func pin(app: Node, kind: String, page: Control) -> Array:
	if kind == "daily": return [page._server_now/86400,page._ends_at,identity(page.entry)]
	return rivalry_pin(app,app.rivalry_track) if kind == "rivalry" else []

static func rivalry_pin(app: Node, index: int) -> Array:
	if index < 0 or index >= app.rivalry.model.tracks.size(): return []
	var model: RefCounted = app.rivalry.model
	return [app.lifecycle.scope(),VehicleCatalog.selected,app.rivalry.scope(),app.rivalry.snapshot_scope,app.rivalry.cached_snapshot,model.group_id,model.week,index,model.vehicle_id,model.world_circuit,identity(app.cloud.entry_from_metadata(model.tracks[index].entry)),model.status,model.completed,bool(model.tracks[index].get("available",true))]

static func current(app: Node, event: Dictionary) -> bool:
	var page: Object = event.page.get_ref()
	if not is_instance_valid(page) or not page.is_inside_tree() or not page.is_visible_in_tree() or app.screen != event.kind: return false
	if event.kind == "daily":
		if page.page_preview or Time.get_ticks_msec() >= int(event.expires): return false
		# A race tap revalidates the same event. Keep its worker during that
		# request, but never past expiry or a different returned day/version.
		if page._busy: return identity(page.entry) == event.pin[2]
		return pin(app,"daily",page) == event.pin
	var model: RefCounted = app.rivalry.model
	return not model.sample and not model.completed and model.status == "active" and not app.rivalry.cached_snapshot and app.rivalry.snapshot_scope == app.rivalry.scope() and app.rivalry_section == "detail" and page.section == "detail" and page.selected == app.rivalry_track and pin(app,"rivalry",page) == event.pin and bool(model.tracks[app.rivalry_track].get("available",true))
