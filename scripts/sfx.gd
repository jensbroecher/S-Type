class_name Sfx
extends RefCounted

const SAMPLE_RATE := 22050

static var _initialized: bool = false
static var _laser_wav: AudioStreamWAV
static var _enemy_laser_wav: AudioStreamWAV
static var _charged_wav: AudioStreamWAV
static var _hit_wav: AudioStreamWAV
static var _explosion_wav: AudioStreamWAV
static var _engine_hum_wav: AudioStreamWAV
static var _engine_wash_wav: AudioStreamWAV
static var _charge_loop_wav: AudioStreamWAV
static var _missile_detach_wav: AudioStreamWAV
static var _missile_ignite_wav: AudioStreamWAV
static var _railgun_wav: AudioStreamWAV


static func play_missile_detach(host: Node) -> void:
	_ensure_sounds()
	_play(host, _missile_detach_wav, -8.0, randf_range(0.95, 1.06))


static func play_missile_ignite(host: Node) -> void:
	_ensure_sounds()
	_play(host, _missile_ignite_wav, -7.5, randf_range(0.92, 1.08))


static func get_engine_hum_stream() -> AudioStreamWAV:
	_ensure_sounds()
	return _engine_hum_wav


static func get_engine_wash_stream() -> AudioStreamWAV:
	_ensure_sounds()
	return _engine_wash_wav


static func get_charge_loop_stream() -> AudioStreamWAV:
	_ensure_sounds()
	return _charge_loop_wav


static func play_laser(host: Node) -> void:
	_ensure_sounds()
	_play(host, _laser_wav, -10.0, randf_range(0.94, 1.08))


static func play_enemy_laser(host: Node) -> void:
	_ensure_sounds()
	_play(host, _enemy_laser_wav, -13.0, randf_range(0.90, 1.10))


static func play_charged_shot(host: Node) -> void:
	_ensure_sounds()
	_play(host, _charged_wav, -6.0, randf_range(0.95, 1.04))


static func play_railgun(host: Node) -> void:
	_ensure_sounds()
	_play(host, _railgun_wav, -3.0, randf_range(0.92, 1.05))


static func play_hit(host: Node) -> void:
	_ensure_sounds()
	_play(host, _hit_wav, -11.0, randf_range(0.9, 1.15))


static func play_explosion(host: Node, big: bool = false) -> void:
	_ensure_sounds()
	var db: float = -4.0 if big else -7.0
	var pitch: float = randf_range(0.76, 0.88) if big else randf_range(0.9, 1.12)
	_play(host, _explosion_wav, db, pitch)


static func _play(host: Node, stream: AudioStreamWAV, volume_db: float, pitch_scale: float) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	host.get_tree().root.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


static func _ensure_sounds() -> void:
	if _initialized:
		return
	_initialized = true
	_laser_wav = _synth_laser()
	_enemy_laser_wav = _synth_enemy_laser()
	_charged_wav = _synth_charged()
	_hit_wav = _synth_hit()
	_explosion_wav = _synth_explosion()
	_engine_hum_wav = _synth_engine_hum()
	_engine_wash_wav = _synth_engine_wash()
	_charge_loop_wav = _synth_charge_loop()
	_missile_detach_wav = _synth_missile_detach()
	_missile_ignite_wav = _synth_missile_ignite()
	_railgun_wav = _synth_railgun()


static func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


static func _synth_laser() -> AudioStreamWAV:
	var duration := 0.14
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / duration
		var freq: float = lerpf(1350.0, 260.0, pow(u, 0.55))
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = (1.0 - u) * (1.0 - u) * minf(t / 0.005, 1.0)
		var tone: float = sin(phase) * 0.65 + sin(phase * 2.0) * 0.25 + (1.0 if sin(phase) >= 0.0 else -1.0) * 0.1
		samples[i] = tone * env * 0.7
	return _make_wav(samples)


static func _synth_enemy_laser() -> AudioStreamWAV:
	# Lower, grittier alien plasma pulse so enemy shots are distinct from player lasers.
	var duration := 0.16
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var mod_phase := 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / duration
		var freq: float = lerpf(720.0, 145.0, pow(u, 0.6))
		phase += TAU * freq / float(SAMPLE_RATE)
		mod_phase += TAU * 62.0 / float(SAMPLE_RATE)
		var env: float = pow(1.0 - u, 1.7) * minf(t / 0.006, 1.0)
		var sq: float = 1.0 if sin(phase) >= 0.0 else -1.0
		var sig: float = (sin(phase) * 0.55 + sq * 0.35) * (0.8 + 0.2 * sin(mod_phase))
		samples[i] = sig * env * 0.65
	return _make_wav(samples)


static func _synth_charged() -> AudioStreamWAV:
	var duration := 0.42
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase1 := 0.0
	var phase2 := 0.0
	var lp := 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / duration
		var f1: float = lerpf(620.0, 85.0, pow(u, 0.65))
		var f2: float = lerpf(1240.0, 190.0, pow(u, 0.5))
		phase1 += TAU * f1 / float(SAMPLE_RATE)
		phase2 += TAU * f2 / float(SAMPLE_RATE)
		var noise: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.18)
		var env: float = pow(1.0 - u, 1.5) * minf(t / 0.008, 1.0)
		var sig: float = sin(phase1) * 0.55 + sin(phase2) * 0.3 + lp * 0.35
		samples[i] = clampf(sig * env * 0.95, -1.0, 1.0)
	return _make_wav(samples)


static func _synth_hit() -> AudioStreamWAV:
	var duration := 0.08
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / duration
		var freq: float = lerpf(880.0, 220.0, u)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = pow(1.0 - u, 2.0)
		var sig: float = sin(phase) * 0.5 + randf_range(-1.0, 1.0) * 0.45
		samples[i] = sig * env * 0.65
	return _make_wav(samples)


static func _synth_explosion() -> AudioStreamWAV:
	var duration := 0.72
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var sub_phase := 0.0
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / duration

		# Deep sub-bass punch
		var sub_f: float = lerpf(135.0, 32.0, pow(u, 0.45))
		sub_phase += TAU * sub_f / float(SAMPLE_RATE)
		var sub_env: float = pow(1.0 - u, 2.2) * minf(t / 0.006, 1.0)
		var sub_sig: float = sin(sub_phase) * sub_env * 0.75

		# Low-pass filtered explosion rumble + crackle
		var white: float = randf_range(-1.0, 1.0)
		var cutoff: float = lerpf(0.28, 0.035, pow(u, 0.6))
		lp1 = lerpf(lp1, white, cutoff)
		lp2 = lerpf(lp2, lp1, cutoff * 1.4)
		var rumble_env: float = pow(1.0 - u, 1.45) * minf(t / 0.01, 1.0)

		var crackle: float = white * 0.35 * pow(maxf(0.0, 1.0 - u * 4.5), 2.0)
		var out: float = sub_sig + lp2 * rumble_env * 1.45 + crackle
		samples[i] = clampf(tanh(out * 1.25), -1.0, 1.0)
	return _make_wav(samples)


static func _synth_engine_hum() -> AudioStreamWAV:
	# Seamless 2.0s jet loop: a soft band-limited saw/stack at 55 Hz (integer
	# cycles, so no click) with gentle harmonics, dark filtered air, and only
	# a whisper of turbine whine. Kept smooth and low-drive so pitch-shifting
	# it during thrust changes reads as an engine spooling, not distortion.
	var duration := 2.0
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)

	# Wrapped, well-darkened noise: two gentle one-pole stages + seam crossfade.
	var xfade := int(SAMPLE_RATE * 0.15)
	var raw_noise := PackedFloat32Array()
	raw_noise.resize(count + xfade)
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(count + xfade):
		var w: float = randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, w, 0.055)
		lp2 = lerpf(lp2, lp1, 0.085)
		raw_noise[i] = lp2 * 1.9

	for i in range(count):
		var u: float = float(i) / float(count)
		# 55 Hz fundamental stack (110 cycles over 2.0s): sub sine, warm saw-ish
		# harmonics rolling off like 1/n, faint 3rd-octave turbine tone.
		var p: float = TAU * 110.0 * u
		var lfo: float = 0.92 + 0.08 * sin(TAU * 2.0 * u)
		var tone: float = (
			sin(p * 0.5) * 0.30
			+ sin(p) * 0.26
			+ sin(p * 2.0) * 0.13
			+ sin(p * 3.0) * 0.07
			+ sin(p * 4.0) * 0.035
			+ sin(p * 11.0) * 0.016 * lfo
		)

		var n: float = raw_noise[i]
		if i < xfade:
			var blend: float = float(i) / float(xfade)
			n = lerpf(raw_noise[count + i], raw_noise[i], blend)

		var sig: float = tone * 0.60 + n * 0.42
		# Very gentle soft saturation instead of hard tanh grit.
		samples[i] = clampf(sig / (1.0 + 0.35 * absf(sig)), -1.0, 1.0) * 0.85
	return _make_wav(samples, true)


static func _synth_engine_wash() -> AudioStreamWAV:
	# Seamless 1.5s thruster/afterburner rush loop (band-shaped aerodynamic noise
	# + subtle rhythmic pulse) that swells in during forward boost or reverse braking.
	var duration := 1.5
	var count := int(SAMPLE_RATE * duration)
	var xfade := int(SAMPLE_RATE * 0.14)
	var raw := PackedFloat32Array()
	raw.resize(count + xfade)
	var lp := 0.0
	var hp_prev := 0.0
	for i in range(count + xfade):
		var w: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, w, 0.24)
		var bp: float = lp - hp_prev * 0.86
		hp_prev = lerpf(hp_prev, lp, 0.08)
		raw[i] = bp

	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var u: float = float(i) / float(count)
		var n: float = raw[i]
		if i < xfade:
			var blend: float = float(i) / float(xfade)
			n = lerpf(raw[count + i], raw[i], blend)
		# Slow lazy swell instead of a fast beaty flutter, and soft saturation.
		var flutter: float = 0.90 + 0.10 * sin(TAU * 3.0 * u)
		var sig: float = n * 1.15 * flutter
		samples[i] = clampf(sig / (1.0 + 0.45 * absf(sig)), -1.0, 1.0) * 0.8
	return _make_wav(samples, true)


static func _synth_charge_loop() -> AudioStreamWAV:
	# Seamless 0.8s sci-fi energy capacitor charge hum with shimmering harmonics.
	var duration := 0.8
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var u: float = float(i) / float(count)
		# Integer cycle counts over 0.8s -> 220 Hz, 330 Hz (fifth), 440 Hz, 660 Hz
		var shimmer: float = 0.84 + 0.16 * sin(TAU * 10.0 * u)
		var f1: float = sin(TAU * 176.0 * u) * 0.42
		var f2: float = sin(TAU * 264.0 * u) * 0.24 * shimmer
		var f3: float = sin(TAU * 352.0 * u) * 0.18
		var f4: float = sin(TAU * 528.0 * u) * 0.10 * (0.75 + 0.25 * sin(TAU * 16.0 * u))
		var sig: float = f1 + f2 + f3 + f4
		samples[i] = clampf(tanh(sig * 1.15), -1.0, 1.0)
	return _make_wav(samples, true)


static func _synth_missile_detach() -> AudioStreamWAV:
	# Crisp mechanical rack-release thump + pneumatic hiss.
	var duration := 0.14
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var lp := 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / duration
		var freq: float = lerpf(320.0, 95.0, pow(u, 0.5))
		phase += TAU * freq / float(SAMPLE_RATE)
		var thump: float = sin(phase) * pow(1.0 - u, 2.5) * 0.6
		var hiss: float = randf_range(-1.0, 1.0)
		lp = lerpf(lp, hiss, 0.32)
		var env: float = pow(1.0 - u, 1.4) * minf(t / 0.004, 1.0)
		samples[i] = clampf((thump + lp * 0.42 * env) * 0.85, -1.0, 1.0)
	return _make_wav(samples)


static func _synth_missile_ignite() -> AudioStreamWAV:
	# Punchy rocket-motor ignition pop + rising whoosh.
	var duration := 0.36
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / duration
		var freq: float = lerpf(160.0, 520.0, pow(u, 0.7))
		phase += TAU * freq / float(SAMPLE_RATE)
		var white: float = randf_range(-1.0, 1.0)
		var cutoff: float = lerpf(0.14, 0.42, u)
		lp1 = lerpf(lp1, white, cutoff)
		lp2 = lerpf(lp2, lp1, cutoff)
		var pop: float = sin(phase) * pow(maxf(0.0, 1.0 - u * 3.5), 2.0) * 0.45
		var env: float = minf(t / 0.015, 1.0) * pow(1.0 - u, 1.15)
		var sig: float = pop + (lp2 * 1.35 + sin(phase) * 0.18) * env
		samples[i] = clampf(tanh(sig * 1.2), -1.0, 1.0)
	return _make_wav(samples)


static func _synth_railgun() -> AudioStreamWAV:
	# Heavy magnetic rail discharge: supersonic crack, deep thump, a metallic
	# ring, and a ragged tail so it reads as far bigger than the player laser.
	var duration := 0.55
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase_lo := 0.0
	var phase_ring := 0.0
	var lp := 0.0
	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var u: float = t / duration
		var white: float = randf_range(-1.0, 1.0)
		var crack_env: float = pow(maxf(0.0, 1.0 - u * 9.0), 2.4)
		var hp: float = white - lp
		lp = lerpf(lp, white, 0.22)
		var lo_f: float = lerpf(210.0, 38.0, pow(u, 0.42))
		phase_lo += TAU * lo_f / float(SAMPLE_RATE)
		var thump: float = sin(phase_lo) * pow(1.0 - u, 1.6) * 0.9
		var ring_f: float = lerpf(1900.0, 520.0, pow(u, 0.35))
		phase_ring += TAU * ring_f / float(SAMPLE_RATE)
		var ring: float = sin(phase_ring) * pow(1.0 - u, 4.0) * 0.32
		var rumble: float = lp * pow(1.0 - u, 1.2) * 0.9
		var sig: float = thump + hp * crack_env * 0.85 + ring + rumble
		samples[i] = clampf(tanh(sig * 1.35), -1.0, 1.0)
	return _make_wav(samples)
