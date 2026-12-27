extends RefCounted
## Zero-roll pinhole composition at a fixed camera position.
## FOV is vertical; UV uses a top-left origin and normalized frame coordinates.
const DEFAULT_ASPECT := 16.0 / 9.0
const MAX_VERTICAL_DOT := 0.98 # Matches the editor's camera validation.

static func solve(camera: Vector3, subject: Vector3, fov: float, uv: Vector2 = Vector2(0.5, 0.5), aspect: float = DEFAULT_ASPECT) -> Dictionary:
	if not camera.is_finite() or not subject.is_finite() or not uv.is_finite() or not is_finite(fov) or not is_finite(aspect):
		return failure("座標・画角が不正です")
	if fov < 15.0 or fov > 100.0 or aspect <= 0.0 or uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return failure("画角・構図が範囲外です")
	var displacement := subject - camera
	var horizontal := Vector3(displacement.x, 0.0, displacement.z)
	if displacement.length() < 0.001 or horizontal.length() < 0.001:
		return failure("水平の視線方向を決定できません")
	var tangent := tan(deg_to_rad(fov * 0.5))
	var x := (2.0 * uv.x - 1.0) * aspect * tangent
	var y := (1.0 - 2.0 * uv.y) * tangent
	var altitude := atan2(displacement.y, horizontal.length())
	var sine := sin(altitude) * sqrt(1.0 + x*x + y*y) / sqrt(1.0 + y*y)
	if absf(sine) > 1.0:
		return failure("固定位置から指定構図を作れません")
	var pitch := asin(sine) - atan(y)
	if absf(pitch) >= asin(MAX_VERTICAL_DOT):
		return failure("俯仰角が範囲外です")
	var delta := atan2(x, cos(pitch) - y*sin(pitch))
	var heading := horizontal.normalized().rotated(Vector3.UP, delta)
	var forward := (heading * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
	return {"ok": true, "reason": "", "look_at": camera + forward * displacement.length()}

## Manual fine adjustment relative to the solved camera axis. Positive yaw
## rotates right in the frame, positive pitch tilts up. Position is unchanged.
static func adjust(camera: Vector3, look_at: Vector3, yaw_degrees: float, pitch_degrees: float) -> Dictionary:
	if not camera.is_finite() or not look_at.is_finite() or not is_finite(yaw_degrees) or not is_finite(pitch_degrees):
		return failure("微調整値が不正です")
	var displacement := look_at - camera
	var horizontal := Vector3(displacement.x, 0.0, displacement.z)
	if displacement.length() < 0.001 or horizontal.length() < 0.001:
		return failure("水平の視線方向を決定できません")
	var pitch := atan2(displacement.y, horizontal.length()) + deg_to_rad(pitch_degrees)
	if absf(pitch) >= asin(MAX_VERTICAL_DOT):
		return failure("俯仰角が範囲外です")
	var heading := horizontal.normalized().rotated(Vector3.UP, -deg_to_rad(yaw_degrees))
	var forward := (heading * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
	return {"ok": true, "reason": "", "look_at": camera + forward * displacement.length()}

static func failure(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
