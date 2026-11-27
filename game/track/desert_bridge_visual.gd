class_name DesertBridgeVisual
extends RefCounted
## Sandstone soffit profile shared with the dust visibility envelope.

static func underside(span: Dictionary, u: float) -> float:
	var length: float = span.length
	var height: float = CreatorBridges.height(span,Vector2(span.position[0],span.position[1])+Vector2(u,0).rotated(deg_to_rad(float(span.heading))))
	return soffit_offset(length,u,height)

static func soffit_offset(length: float, u: float, height: float) -> float:
	if height < CreatorBridges.UNDERPASS_CLEARANCE:
		return minf(-0.06,-height+lerpf(-0.05,CreatorBridges.UNDERPASS_CLEARANCE,smoothstep(1.0,CreatorBridges.UNDERPASS_CLEARANCE,height)))
	var t: float = clampf((u-CreatorBridges.RAMP)/(length-2.0*CreatorBridges.RAMP),0.0,1.0)
	return maxf(CreatorBridges.UNDERPASS_CLEARANCE-height,-0.42-0.65*(1.0-sin(t*PI)))
