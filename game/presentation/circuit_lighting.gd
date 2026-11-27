extends RefCounted
## Real-time lighting shared by racing, the editor and its surface previews.

static func apply(theme: String, environment: Environment, sun: DirectionalLight3D) -> void:
	TrackTheme.apply_lighting(theme, environment, sun)
	if theme == "pine":
		sun.rotation_degrees = Vector3(-33, 54, 0)
		sun.light_color = Color("fff0d9")
		sun.light_energy = 1.18
		sun.shadow_opacity = 0.84
		environment.ambient_light_color = Color("a8c4e2")
		environment.ambient_light_energy = 0.43
