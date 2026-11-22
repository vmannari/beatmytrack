extends RefCounted
## A launch's selection and owner are captured before its first asynchronous boundary.
var _scope: String
var _navigation: int
var _screen: String
var _vehicle: String
var _selection: NativeTrack
var _profile: RefCounted
var scope: String:
	get: return _scope
var navigation: int:
	get: return _navigation
var screen: String:
	get: return _screen
var vehicle: String:
	get: return _vehicle
var selection: NativeTrack:
	get: return _selection
var profile: RefCounted:
	get: return _profile

func _init(owner_scope: String, epoch: int, page: String, car: String, track: NativeTrack, owner: RefCounted = null) -> void:
	_scope = owner_scope
	_navigation = epoch
	_screen = page
	_vehicle = car
	_selection = track
	_profile = owner
