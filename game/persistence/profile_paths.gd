extends RefCounted
## Installation-local Guest records and the account vault beside them.
const RECORDS := "user://local_records.json"

static func session_file(directory: String) -> String:
	if OS.is_debug_build() and OS.get_environment("BMT_PURCHASE_LAB") == "true":
		return directory.path_join("purchase_lab_session.cfg")
	return directory.path_join("account_session.cfg")

static func has_session(path: String) -> bool:
	return not path.is_empty() and not FileAccess.file_exists(path+".signed_out") and FileAccess.file_exists(path)
