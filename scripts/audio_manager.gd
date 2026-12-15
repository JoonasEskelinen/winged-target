class_name AudioManager
extends Node
## Arcade SFX & ambient wind bed with Inspector AudioStream overrides and 16-bit PCM fallbacks.

static var instance: AudioManager
static var _fallback_cache: Dictionary = {}

const _MIX_RATE := 22050
const _POOL_SIZE := 8
const _COMBO_PITCHES: Array[float] = [1.0, 1.12246, 1.25992, 1.49831]

@export_group("SFX")
@export var explosion_sound: AudioStream
@export var duck_hit_sound: AudioStream
@export var combo_up_sound: AudioStream
@export var countdown_beep: AudioStream
@export var countdown_go: AudioStream
@export var timer_tick: AudioStream
@export var stage_cleared_sound: AudioStream
@export var target_missed_sound: AudioStream
@export var lens_glint_sound: AudioStream
@export var dive_whoosh_sound: AudioStream

@export_group("Ambience")
@export var wind_ambience: AudioStream
@export var wind_volume_db: float = -24.0

var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _wind_player: AudioStreamPlayer
var _last_tick_second: int = 11
var _next_combo_msec: int = 0


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_fallbacks()
	_build_players()

	GameManager.countdown_beat.connect(_on_countdown_beat)
	GameManager.combo_changed.connect(_on_combo_changed)
	GameManager.time_changed.connect(_on_time_changed)
	GameManager.round_state_changed.connect(_on_round_state_changed)
	GameManager.round_restarted.connect(_on_round_restarted)
	GameManager.pause_changed.connect(_on_pause_changed)

	if GameManager.state != GameManager.RoundState.ROUND_OVER:
		_start_wind()
		_wind_player.stream_paused = GameManager.paused
	if GameManager.state == GameManager.RoundState.COUNTDOWN:
		_on_countdown_beat(str(maxi(ceili(GameManager.countdown_left), 1)), false)


static func get_explosion_stream() -> AudioStream:
	if instance == null:
		return null
	return instance.explosion_sound


static func play_duck_hit(from_blast: bool = false) -> void:
	if instance == null or instance.duck_hit_sound == null:
		return
	var vol := -11.0 if from_blast else -6.5
	instance._play_sfx(instance.duck_hit_sound, vol, randf_range(0.93, 1.08))


static func play_lens_glint(is_closeup: bool = false) -> void:
	if instance == null or instance.lens_glint_sound == null:
		return
	var vol := -6.5 if is_closeup else -8.5
	var pitch := randf_range(1.08, 1.16) if is_closeup else randf_range(0.95, 1.03)
	instance._play_sfx(instance.lens_glint_sound, vol, pitch)


static func play_dive_whoosh() -> void:
	if instance == null or instance.dive_whoosh_sound == null:
		return
	instance._play_sfx(instance.dive_whoosh_sound, -7.0, randf_range(0.93, 1.07))


func _build_players() -> void:
	for i in _POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.name = "Sfx%d" % i
		add_child(player)
		_sfx_pool.append(player)

	_wind_player = AudioStreamPlayer.new()
	_wind_player.name = "WindAmbience"
	_wind_player.stream = wind_ambience
	_wind_player.volume_db = wind_volume_db
	_wind_player.finished.connect(_on_wind_finished)
	add_child(_wind_player)


func _play_sfx(stream: AudioStream, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if stream == null or _sfx_pool.is_empty():
		return
	var chosen: AudioStreamPlayer = null
	for i in _POOL_SIZE:
		var candidate := _sfx_pool[(_pool_cursor + i) % _POOL_SIZE]
		if not candidate.playing:
			chosen = candidate
			_pool_cursor = (_pool_cursor + i + 1) % _POOL_SIZE
			break
	if chosen == null:
		chosen = _sfx_pool[_pool_cursor]
		_pool_cursor = (_pool_cursor + 1) % _POOL_SIZE
	chosen.stream = stream
	chosen.volume_db = volume_db
	chosen.pitch_scale = pitch_scale
	chosen.play()


func _start_wind() -> void:
	if _wind_player == null or wind_ambience == null:
		return
	_wind_player.stream = wind_ambience
	_wind_player.volume_db = wind_volume_db
	if not _wind_player.playing:
		_wind_player.play()


func _on_wind_finished() -> void:
	if GameManager.state != GameManager.RoundState.ROUND_OVER and not GameManager.paused:
		_start_wind()


func _on_pause_changed(is_paused: bool) -> void:
	if _wind_player:
		_wind_player.stream_paused = is_paused


func _on_countdown_beat(text: String, is_go: bool) -> void:
	if is_go:
		_play_sfx(countdown_go, -5.0, 1.0)
		return
	var pitch := 1.0
	if text == "3":
		pitch = 0.96
	elif text == "1":
		pitch = 1.05
	_play_sfx(countdown_beep, -7.0, pitch)


func _on_combo_changed(new_combo: int, increased: bool) -> void:
	if not increased or new_combo < 2 or combo_up_sound == null:
		return
	var pitch_idx := clampi(new_combo - 2, 0, _COMBO_PITCHES.size() - 1)
	var pitch: float = _COMBO_PITCHES[pitch_idx]
	var now := Time.get_ticks_msec()
	if now >= _next_combo_msec:
		_next_combo_msec = now + 65
		_play_sfx(combo_up_sound, -8.0, pitch)
	else:
		var delay := float(_next_combo_msec - now) / 1000.0
		_next_combo_msec += 65
		get_tree().create_timer(delay, false).timeout.connect(func() -> void:
			if is_instance_valid(self) and GameManager.state == GameManager.RoundState.PLAYING:
				_play_sfx(combo_up_sound, -8.0, pitch)
		)


func _on_time_changed(seconds_left: float) -> void:
	if GameManager.state != GameManager.RoundState.PLAYING:
		return
	if seconds_left > 10.0:
		_last_tick_second = 11
		return
	var whole := ceili(seconds_left)
	if whole > 0 and whole < _last_tick_second:
		_last_tick_second = whole
		var pitch := 1.0
		if whole == 3:
			pitch = 1.08
		elif whole == 2:
			pitch = 1.14
		elif whole == 1:
			pitch = 1.22
		_play_sfx(timer_tick, -8.5, pitch)


func _on_round_state_changed(new_state: GameManager.RoundState) -> void:
	if new_state == GameManager.RoundState.ROUND_OVER:
		if _wind_player:
			_wind_player.stop()
		if GameManager.is_target_cleared():
			_play_sfx(stage_cleared_sound, -6.0, 1.0)
		else:
			_play_sfx(target_missed_sound, -6.5, 1.0)
	else:
		_start_wind()
		if _wind_player:
			_wind_player.stream_paused = GameManager.paused


func _on_round_restarted() -> void:
	_last_tick_second = 11
	_next_combo_msec = 0
	if _wind_player:
		_wind_player.stream_paused = false
	_start_wind()


func _get_or_synth(key: String, builder: Callable) -> AudioStream:
	if _fallback_cache.has(key):
		return _fallback_cache[key] as AudioStream
	var stream := builder.call() as AudioStream
	_fallback_cache[key] = stream
	return stream


func _ensure_fallbacks() -> void:
	if explosion_sound == null:
		explosion_sound = _get_or_synth("explosion", _synth_explosion)
	if duck_hit_sound == null:
		duck_hit_sound = _get_or_synth("duck_hit", _synth_duck_hit)
	if combo_up_sound == null:
		combo_up_sound = _get_or_synth("combo_up", _synth_combo_up)
	if countdown_beep == null:
		countdown_beep = _get_or_synth("countdown_beep", func() -> AudioStream:
			return _synth_tone(523.25, 0.14, 15.0, 0.18)
		)
	if countdown_go == null:
		countdown_go = _get_or_synth("countdown_go", _synth_countdown_go)
	if timer_tick == null:
		timer_tick = _get_or_synth("timer_tick", _synth_timer_tick)
	if stage_cleared_sound == null:
		stage_cleared_sound = _get_or_synth("stage_cleared", _synth_stage_cleared)
	if target_missed_sound == null:
		target_missed_sound = _get_or_synth("target_missed", _synth_target_missed)
	if wind_ambience == null:
		wind_ambience = _get_or_synth("wind_ambience", _synth_wind_loop)
	if lens_glint_sound == null:
		lens_glint_sound = _get_or_synth("lens_glint", _synth_lens_glint)
	if dive_whoosh_sound == null:
		dive_whoosh_sound = _get_or_synth("dive_whoosh", _synth_dive_whoosh)


func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var clamped := clampf(samples[i], -1.0, 1.0)
		bytes.encode_s16(i * 2, clampi(roundi(clamped * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = _MIX_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


func _synth_explosion() -> AudioStreamWAV:
	var dur := 0.78
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var phase := 0.0
	var lp := 0.0
	for i in count:
		var t := float(i) / _MIX_RATE
		var freq := lerpf(34.0, 125.0, exp(-t * 14.0))
		phase += TAU * freq / _MIX_RATE
		var boom := tanh(sin(phase) * 2.2) * exp(-t * 5.2) * 0.72
		var cutoff := lerpf(220.0, 1800.0, exp(-t * 9.0))
		var alpha := clampf(TAU * cutoff / _MIX_RATE, 0.02, 0.85)
		var noise := rng.randf_range(-1.0, 1.0)
		lp += alpha * (noise - lp)
		var crack := noise * exp(-t * 42.0) * 0.45
		var roar := lp * exp(-t * 4.0) * 0.85
		var env := minf(t / 0.004, 1.0) * clampf((dur - t) / 0.08, 0.0, 1.0)
		samples[i] = (boom + crack + roar) * env * 0.85
	return _make_wav(samples)


func _synth_duck_hit() -> AudioStreamWAV:
	var dur := 0.16
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	var phase := 0.0
	var lp := 0.0
	for i in count:
		var t := float(i) / _MIX_RATE
		var freq := lerpf(95.0, 240.0, exp(-t * 28.0))
		phase += TAU * freq / _MIX_RATE
		var thump := sin(phase) * exp(-t * 28.0) * 0.65
		var noise := rng.randf_range(-1.0, 1.0)
		lp += 0.27 * (noise - lp)
		var flutter := (0.55 + 0.45 * sin(TAU * 45.0 * t)) * exp(-t * 19.0) * 0.55
		var env := minf(t / 0.002, 1.0) * clampf((dur - t) / 0.025, 0.0, 1.0)
		samples[i] = (thump + lp * flutter) * env * 0.9
	return _make_wav(samples)


func _synth_combo_up() -> AudioStreamWAV:
	var dur := 0.26
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / _MIX_RATE
		var base := 587.33
		var body := sin(TAU * base * t) + 0.26 * sin(TAU * base * 2.0 * t) + 0.10 * sin(TAU * base * 3.0 * t)
		var sparkle := 0.0
		if t > 0.045:
			var ts := t - 0.045
			sparkle = 0.42 * sin(TAU * 880.0 * ts) * minf(ts / 0.004, 1.0) * exp(-ts * 12.0)
		var env := minf(t / 0.004, 1.0) * exp(-t * 11.5) * clampf((dur - t) / 0.03, 0.0, 1.0)
		samples[i] = (body * env * 0.45 + sparkle) * 0.88
	return _make_wav(samples)


func _synth_tone(freq: float, dur: float, decay: float, second_harmonic: float) -> AudioStreamWAV:
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / _MIX_RATE
		var wave := sin(TAU * freq * t) + second_harmonic * sin(TAU * freq * 2.0 * t)
		var env := minf(t / 0.005, 1.0) * exp(-t * decay) * clampf((dur - t) / 0.025, 0.0, 1.0)
		samples[i] = wave * env * 0.55
	return _make_wav(samples)


func _synth_countdown_go() -> AudioStreamWAV:
	var dur := 0.34
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / _MIX_RATE
		var chord := 0.55 * sin(TAU * 783.99 * t) + 0.65 * sin(TAU * 1046.50 * t) + 0.18 * sin(TAU * 1567.98 * t)
		var env := minf(t / 0.005, 1.0) * exp(-t * 7.5) * clampf((dur - t) / 0.04, 0.0, 1.0)
		samples[i] = chord * env * 0.55
	return _make_wav(samples)


func _synth_timer_tick() -> AudioStreamWAV:
	var dur := 0.065
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	for i in count:
		var t := float(i) / _MIX_RATE
		var ping := sin(TAU * 1650.0 * t) * exp(-t * 75.0) * 0.55
		var click := sin(TAU * 3400.0 * t) * exp(-t * 210.0) * 0.35
		var snap := rng.randf_range(-1.0, 1.0) * exp(-t * 240.0) * 0.15
		var env := minf(t / 0.001, 1.0) * clampf((dur - t) / 0.01, 0.0, 1.0)
		samples[i] = (ping + click + snap) * env * 0.85
	return _make_wav(samples)


func _synth_stage_cleared() -> AudioStreamWAV:
	var dur := 0.82
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var freqs := PackedFloat32Array([523.25, 659.25, 783.99, 1046.50])
	var starts := PackedFloat32Array([0.00, 0.11, 0.22, 0.34])
	var lens := PackedFloat32Array([0.16, 0.16, 0.18, 0.48])
	for i in count:
		var t := float(i) / _MIX_RATE
		var mix := 0.0
		for n in freqs.size():
			var lt := t - starts[n]
			if lt >= 0.0 and lt <= lens[n]:
				var decay := 4.5 if n == 3 else 11.0
				var env := minf(lt / 0.005, 1.0) * exp(-lt * decay) * clampf((lens[n] - lt) / 0.03, 0.0, 1.0)
				mix += (sin(TAU * freqs[n] * lt) + 0.22 * sin(TAU * freqs[n] * 2.0 * lt)) * env * 0.36
		samples[i] = clampf(mix, -1.0, 1.0)
	return _make_wav(samples)


func _synth_target_missed() -> AudioStreamWAV:
	var dur := 0.68
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		var t := float(i) / _MIX_RATE
		var mix := 0.0
		if t <= 0.26:
			var env1 := minf(t / 0.008, 1.0) * exp(-t * 7.0) * clampf((0.26 - t) / 0.04, 0.0, 1.0)
			mix += (sin(TAU * 220.0 * t) + 0.15 * sin(TAU * 440.0 * t)) * env1 * 0.45
		if t >= 0.22:
			var t2 := t - 0.22
			var env2 := minf(t2 / 0.008, 1.0) * exp(-t2 * 4.5) * clampf((dur - t) / 0.06, 0.0, 1.0)
			mix += (sin(TAU * 164.81 * t2) + 0.15 * sin(TAU * 329.62 * t2)) * env2 * 0.50
		samples[i] = clampf(mix, -1.0, 1.0)
	return _make_wav(samples)


func _synth_wind_loop() -> AudioStreamWAV:
	var dur := 2.4
	var count := int(dur * _MIX_RATE)
	var xfade := int(0.35 * _MIX_RATE)
	var warmup := int(0.30 * _MIX_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var lp1 := 0.0
	var lp2 := 0.0
	var raw := PackedFloat32Array()
	raw.resize(count + xfade)
	for _w in warmup:
		var w := rng.randf_range(-1.0, 1.0)
		lp1 += 0.11 * (w - lp1)
		lp2 += 0.05 * (lp1 - lp2)
	for i in raw.size():
		var w := rng.randf_range(-1.0, 1.0)
		lp1 += 0.11 * (w - lp1)
		lp2 += 0.05 * (lp1 - lp2)
		var mod := 0.78 + 0.22 * sin(TAU * float(i % count) / float(count))
		raw[i] = clampf(lp2 * 4.2 * mod, -0.9, 0.9)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in count:
		if i < xfade:
			var blend := 0.5 - 0.5 * cos(PI * float(i) / float(xfade))
			samples[i] = lerpf(raw[count + i], raw[i], blend)
		else:
			samples[i] = raw[i]
	return _make_wav(samples, true)


func _synth_lens_glint() -> AudioStreamWAV:
	var dur := 0.34
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var freqs := PackedFloat32Array([2637.0, 3520.0, 4186.0, 5274.0])
	var weights := PackedFloat32Array([0.36, 0.30, 0.24, 0.16])
	for i in count:
		var t := float(i) / _MIX_RATE
		var shimmer := 0.84 + 0.16 * sin(TAU * 26.0 * t)
		var ping := sin(TAU * 6272.0 * t) * exp(-t * 140.0) * 0.24
		var tone := 0.0
		for n in freqs.size():
			var f: float = freqs[n]
			var w: float = weights[n]
			tone += sin(TAU * f * t) * w * exp(-t * (10.5 + float(n) * 2.4))
		var env := minf(t / 0.004, 1.0) * clampf((dur - t) / 0.05, 0.0, 1.0)
		samples[i] = clampf((tone * shimmer + ping) * env * 0.85, -1.0, 1.0)
	return _make_wav(samples)


func _synth_dive_whoosh() -> AudioStreamWAV:
	var dur := 0.42
	var count := int(dur * _MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	var lp := 0.0
	var thump_phase := 0.0
	for i in count:
		var t := float(i) / _MIX_RATE
		var u := t / dur
		var doppler := sin(PI * u)
		var cutoff := lerpf(180.0, 960.0, doppler * doppler)
		var alpha := clampf(TAU * cutoff / _MIX_RATE, 0.02, 0.72)
		var white := rng.randf_range(-1.0, 1.0)
		lp += alpha * (white - lp)
		var thump_freq := lerpf(115.0, 72.0, u)
		thump_phase += TAU * thump_freq / _MIX_RATE
		var thump := sin(thump_phase) * 0.28 * pow(doppler, 1.2)
		var env := pow(doppler, 1.5) * clampf((dur - t) / 0.03, 0.0, 1.0)
		samples[i] = clampf((lp * 1.9 + thump) * env * 0.78, -1.0, 1.0)
	return _make_wav(samples)
