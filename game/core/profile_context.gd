extends RefCounted
## Captured ownership of local storage. In-flight work retains this context.

var _origin: String
var _player_id: String
var _scope: String
var _generation: int
var _records: LocalRecords
var _library: TrackLibrary
var origin: String:
	get: return _origin
var player_id: String:
	get: return _player_id
var scope: String:
	get: return _scope
var generation: int:
	get: return _generation
var records: LocalRecords:
	get: return _records
var library: TrackLibrary:
	get: return _library

func _init(server: String, player: String, epoch: int, preferences: LocalRecords, tracks: TrackLibrary) -> void:
	_origin = server
	_player_id = player
	_scope = (server+"/"+player).sha256_text() if not player.is_empty() else ""
	_generation = epoch
	_records = preferences
	_library = tracks

func matches(server: String, player: String) -> bool:
	return origin == server and player_id == player
