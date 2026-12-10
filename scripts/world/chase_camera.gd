class_name ChaseCamera
extends Camera3D
## Low, wide chase camera like the reference shots, plus far chase, bumper and showroom orbit.

enum Mode { CHASE, FAR, BUMPER, ORBIT }

var target: Node3D
var mode := Mode.CHASE
var orbit_yaw := 0.6
## Screen-space framing for orbit mode (keeps the car beside UI panels); scaled by orbit distance
## so close-ups stay framed the same way.
var frame_h := 0.0
var frame_v := 0.0
var orbit_pitch := 0.18
var orbit_dist := 5.6
var auto_orbit := true
var _shake := 0.0


func _ready() -> void:
	fov = 72.0
	far = 1800.0
	near = 0.08


func cycle_mode() -> void:
	mode = ((int(mode) + 1) % 3) as Mode


func _physics_process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var t := target.global_transform
	var fwd := t.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.BACK
	fwd = fwd.normalized()
	var speed := 0.0
	if target is RigidBody3D:
		speed = (target as RigidBody3D).linear_velocity.length()
	match mode:
		Mode.CHASE, Mode.FAR:
			var far_k := 1.0 if mode == Mode.CHASE else 1.6
			var desired := t.origin - fwd * (4.7 * far_k + speed * 0.02) + Vector3.UP * (1.3 * far_k)
			# Move with the car first, then smooth: no steady-state lag at speed.
			if target is RigidBody3D:
				global_position += (target as RigidBody3D).linear_velocity * delta
			global_position = global_position.lerp(desired, clampf(delta * 6.0, 0.0, 1.0))
			_shake = lerpf(_shake, clampf((speed - 25.0) / 40.0, 0.0, 1.0), delta * 2.0)
			var jitter := Vector3(randf() - 0.5, randf() - 0.5, 0) * 0.025 * _shake
			look_at(t.origin + fwd * 4.0 + Vector3.UP * 0.75 + jitter, Vector3.UP)
			# Portrait keeps the horizontal field of view instead, so the road stays wide.
			keep_aspect = Camera3D.KEEP_WIDTH if UIManager.is_portrait else Camera3D.KEEP_HEIGHT
			var base := 82.0 if UIManager.is_portrait else 70.0
			fov = lerpf(fov, base + clampf(speed * 0.4, 0.0, 22.0), delta * 2.0)
		Mode.BUMPER:
			global_transform = Transform3D(t.basis, t.origin + t.basis * Vector3(0, 0.62, 2.0))
			rotate_object_local(Vector3.UP, PI)
			fov = 78.0
		Mode.ORBIT:
			if auto_orbit:
				orbit_yaw += delta * 0.18
			var off := Vector3(sin(orbit_yaw) * cos(orbit_pitch), sin(orbit_pitch), cos(orbit_yaw) * cos(orbit_pitch)) * orbit_dist
			global_position = t.origin + off + Vector3.UP * 0.5
			look_at(t.origin + Vector3.UP * 0.55, Vector3.UP)
			fov = 48.0
			h_offset = frame_h * orbit_dist / 6.2
			v_offset = frame_v * orbit_dist / 6.2
