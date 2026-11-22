extends RefCounted
## Cross-mode attempt and return state shared by competition controllers.
var challenge_practice: bool = false
var challenge_queued_invitation: String = ""
var challenge_racing: bool = false
var challenge_recording: Dictionary = {}
var challenge_result_view: bool = false
var rivalry_ghost_choice: int = 0
var rivalry_racing: bool = false
var rivalry_recording: Dictionary = {}
var rivalry_result_pending: bool = false
var rivalry_section: String = "overview"
var rivalry_track: int = 0
