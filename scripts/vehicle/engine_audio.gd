class_name EngineAudio
extends AudioStreamPlayer
## Procedural engine sound. A 4-cylinder four-stroke fires twice per revolution, so the base
## pitch is rpm/60*2 Hz; harmonics and filtered noise grow with throttle (load). Turbo cars add a
## spool whistle that follows boost, and the limiter audibly cuts the ignition.

const RATE := 22050.0

var car: CarController
var _pb: AudioStreamGeneratorPlayback
var _phase := 0.0
var _turbo_phase := 0.0
var _noise := 0.0
var _rpm := 900.0
var _load := 0.0


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.1
	stream = gen
	volume_db = -8.0
	play()
	_pb = get_stream_playback() as AudioStreamGeneratorPlayback


func _process(delta: float) -> void:
	if _pb == null or car == null or not is_instance_valid(car):
		return
	_rpm = lerpf(_rpm, car.engine_rpm, clampf(delta * 20.0, 0.0, 1.0))
	_load = lerpf(_load, car.throttle, clampf(delta * 10.0, 0.0, 1.0))
	var cyl := float(car.spec.engine.cylinders)
	var f := maxf(_rpm, 300.0) / 60.0 * cyl * 0.5
	var amp := 0.0 if car.engine_dead else (0.16 + 0.3 * _load)
	if car.limiter_active:
		amp *= 0.35
	var boost := car.boost_bar
	var tf := 1800.0 + boost * 5000.0
	var frames := _pb.get_frames_available()
	for i in frames:
		_phase = fmod(_phase + f / RATE, 1.0)
		var p := _phase * TAU
		var s := sin(p) * 0.55 + sin(p * 0.5) * 0.25 + (_phase * 2.0 - 1.0) * 0.3 * _load + sin(p * 2.0) * 0.18 * _load
		_noise = lerpf(_noise, randf() * 2.0 - 1.0, 0.3)
		s += _noise * (0.08 + 0.25 * _load)
		var smp := s * amp
		if boost > 0.05:
			_turbo_phase = fmod(_turbo_phase + tf / RATE, 1.0)
			smp += sin(_turbo_phase * TAU) * boost * 0.035
		_pb.push_frame(Vector2(smp, smp))
