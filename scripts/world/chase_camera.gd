class_name ChaseCamera
extends Camera3D
## Smoothed chase camera with three views: chase, bumper, and a slow showroom orbit.

enum Mode { CHASE, BUMPER, ORBIT }

var target: Node3D
var mode := Mode.CHASE
var _orbit_angle := 0.0


func _ready() -> void:
	fov = 62.0
	far = 600.0


func cycle_mode() -> void:
	mode = ((int(mode) + 1) % 3) as Mode


func _physics_process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var t := target.global_transform
	var fwd := t.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var speed := 0.0
	if target is RigidBody3D:
		speed = (target as RigidBody3D).linear_velocity.length()
	match mode:
		Mode.CHASE:
			var desired := t.origin - fwd * (5.6 + speed * 0.03) + Vector3.UP * 1.9
			global_position = global_position.lerp(desired, clampf(delta * 6.0, 0.0, 1.0))
			look_at(t.origin + fwd * 2.5 + Vector3.UP * 0.8, Vector3.UP)
			fov = lerpf(fov, 62.0 + clampf(speed * 0.35, 0.0, 18.0), delta * 2.0)
		Mode.BUMPER:
			global_transform = Transform3D(t.basis, t.origin + t.basis * Vector3(0, 0.75, 1.9))
			rotate_object_local(Vector3.UP, PI)
			fov = 72.0
		Mode.ORBIT:
			_orbit_angle += delta * 0.35
			var off := Vector3(sin(_orbit_angle), 0, cos(_orbit_angle)) * 5.5 + Vector3.UP * 1.6
			global_position = t.origin + off
			look_at(t.origin + Vector3.UP * 0.5, Vector3.UP)
			fov = 50.0
