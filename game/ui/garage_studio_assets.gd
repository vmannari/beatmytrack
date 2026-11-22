extends RefCounted
## Decode the same prepared geometry that CarVisual will actually restore.
const BASE_DIRECTORY: String = "res://assets/vehicles/modular_car_bases_v1"
const KIT_DIRECTORY: String = "res://assets/vehicles/modular_kits_v1"
const WORKSHOP: String = "res://assets/garage/workshop_v1.scn"

static func paths(id: String, _simple: bool, parts: Dictionary) -> Array[String]:
	var model: String = VehicleCatalog.model_id(id)
	var quality: String = "simple"
	var fitted: bool = VehicleCustomisation.valid(parts,id) and parts != VehicleCustomisation.defaults()
	var result: Array[String] = []
	var editable: String = "editable" if VehicleCustomisation.supported(id) else "fixed"
	result.append(BASE_DIRECTORY.path_join("%s_%s_%s.scn" % [model,quality,editable]))
	if fitted:
		for category: String in VehicleCustomisation.CATEGORIES:
			if parts[category] != "stock":
				result.append(KIT_DIRECTORY.path_join(model).path_join(quality).path_join(category).path_join(parts[category]+".scn"))
	result.append(WORKSHOP)
	return result
