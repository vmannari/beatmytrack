extends RefCounted
## Synchronous storage transition. UI and feature invalidation subscribe before rebinding.
const Context = preload("res://core/profile_context.gd")
signal changing
signal selected(context: Context, recovered_document: Dictionary, notice: String)

var current: Context
var recovery: Dictionary = {}
var root: String
var guest_records: LocalRecords
var guest_library: TrackLibrary
var _generation: int = 0

func _init(directory: String, preferences: LocalRecords, tracks: TrackLibrary) -> void:
	root = directory
	guest_records = preferences
	guest_library = tracks
	current = Context.new("", "", _generation, preferences, tracks)

func select(origin: String, player: String, owner_name: String, document: Dictionary, binding: Dictionary) -> void:
	var scope: String = (origin+"/"+player).sha256_text() if not player.is_empty() else ""
	if scope == current.scope:
		current.library.owner_name = owner_name
		return
	var notice: String = ""
	if not document.is_empty() and binding.get("source_fingerprint") != TrackLibrary.draft_fingerprint(document):
		if current.library.save_wip(document) != OK:
			recovery[current.scope] = document.duplicate(true)
			notice = "The previous draft could not be saved. It remains in memory for that account; check available storage."
		else:
			recovery.erase(current.scope)
	# Outgoing preview and queued editor writes finish against their original bindings.
	changing.emit()
	var preferences: LocalRecords = guest_records
	var tracks: TrackLibrary = guest_library
	if not scope.is_empty():
		var directory: String = root.path_join("players").path_join(scope)
		DirAccess.make_dir_recursive_absolute(directory)
		preferences = LocalRecords.new(directory.path_join("records.json"))
		tracks = TrackLibrary.new(directory.path_join("tracks"))
	preferences.load_records()
	tracks.owner_name = owner_name
	_generation += 1
	current = Context.new(origin, player, _generation, preferences, tracks)
	selected.emit(current, recovery.get(scope, {}).duplicate(true), notice)
