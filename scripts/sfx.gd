extends Node
# 効果音とBGMをすべてコードで合成する (外部素材なし)

const RATE := 22050
const BGM_RATE := 11025
const BGM_DB := -13.0     # BGM の音量 100% のときの大きさ
const SE_DB := -4.0       # 効果音の音量 100% のときの大きさ

var game
var streams: Dictionary = {}
var players: Array = []
var idx := 0
var bgm: AudioStreamPlayer
var bgm_data: Dictionary = {}
var bgm_streams: Dictionary = {}
var bgm_want := ""
var bgm_now := ""
var muted := false
var bgm_vol_now := -1
var _thread: Thread


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	bgm = AudioStreamPlayer.new()
	bgm.volume_db = BGM_DB
	add_child(bgm)
	_build()
	if OS.has_feature("web") and not OS.has_feature("threads"):
		_gen_bgm_main()
	else:
		_thread = Thread.new()
		_thread.start(_gen_bgm)


# スレッドの無いブラウザ版: 画面が出てから 1 曲ずつ作る
func _gen_bgm_main() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_store_bgm({"dungeon": _compose(2.4, BGM_DUNGEON, false)})
	await get_tree().process_frame
	_store_bgm({"boss": _compose(1.6, BGM_BOSS, true)})


func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


# オプションの音量 (%)。100 がふつう
func volume(key: String) -> int:
	return int(game.opt(key)) if game != null and game.has_method("opt") else 100


static func db_of(percent: int) -> float:
	return -80.0 if percent <= 0 else linear_to_db(percent / 100.0)


func _process(_delta: float) -> void:
	var bv := volume("bgm_vol")
	if bv != bgm_vol_now:
		bgm_vol_now = bv
		bgm.volume_db = BGM_DB + db_of(bv)
	if _thread != null and _thread.is_started() and not _thread.is_alive():
		var res: Dictionary = _thread.wait_to_finish()
		_thread = null
		_store_bgm(res)
	if bgm_want != bgm_now and bgm_streams.has(bgm_want):
		bgm_now = bgm_want
		bgm.stream = bgm_streams[bgm_want]
		bgm.play()


func _store_bgm(res: Dictionary) -> void:
	for k in res:
		var d: PackedByteArray = res[k]
		var s := AudioStreamWAV.new()
		s.format = AudioStreamWAV.FORMAT_16_BITS
		s.mix_rate = BGM_RATE
		s.stereo = false
		s.data = d
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = d.size() / 2
		bgm_streams[k] = s


func play_bgm(bgm_name: String) -> void:
	bgm_want = bgm_name


func toggle_mute() -> void:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)


func play(sname: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	var se := volume("se_vol")
	if se <= 0 or not streams.has(sname):
		return
	var p: AudioStreamPlayer = players[idx]
	idx = (idx + 1) % players.size()
	p.stream = streams[sname]
	p.volume_db = vol_db + SE_DB + db_of(se)
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.play()


# 距離で減衰させて鳴らす
func play_at(sname: String, pos: Vector3, vol_db: float = 0.0) -> void:
	if game == null or game.player == null:
		return
	var lp: Vector3 = game.player.global_position
	var d := lp.distance_to(pos)
	if d > 32.0:
		return
	play(sname, vol_db - d * 0.7)


func _make(dur: float, fn: Callable) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var v: float = clampf(fn.call(t, float(i) / n), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s


# 周波数 f0→f1 へ線形スイープするサイン波
static func _sweep(t: float, dur: float, f0: float, f1: float) -> float:
	return sin(TAU * (f0 * t + (f1 - f0) * t * t / (2.0 * dur)))


func _build() -> void:
	streams["pop"] = _make(0.14, func(t: float, u: float) -> float:
		return _sweep(t, 0.14, 950.0, 180.0) * exp(-t * 38.0) * 0.8 + randf_range(-1.0, 1.0) * exp(-t * 90.0) * 0.6)
	streams["bigpop"] = _make(0.3, func(t: float, u: float) -> float:
		return _sweep(t, 0.3, 500.0, 70.0) * exp(-t * 16.0) * 0.9 + randf_range(-1.0, 1.0) * exp(-t * 45.0) * 0.7)
	streams["blub"] = _make(0.16, func(t: float, u: float) -> float:
		return _sweep(t, 0.16, 280.0, 950.0) * sin(u * PI) * 0.7)
	streams["geyser"] = _make(0.6, func(t: float, u: float) -> float:
		return (_sweep(t, 0.6, 200.0, 700.0) * 0.4 + sin(TAU * (500.0 + 300.0 * sin(t * 40.0)) * t) * 0.3) * sin(u * PI))
	streams["capture"] = _make(0.55, func(t: float, u: float) -> float:
		return sin(TAU * (170.0 - 60.0 * u) * t + sin(t * 46.0) * 2.5) * sin(u * PI) * 0.9 + _sweep(t, 0.55, 700.0, 300.0) * exp(-t * 10.0) * 0.3)
	streams["squeak"] = _make(0.09, func(t: float, u: float) -> float:
		return _sweep(t, 0.09, 650.0, 1150.0) * sin(u * PI) * 0.5)
	streams["needle"] = _make(0.09, func(t: float, u: float) -> float:
		return (randf_range(-1.0, 1.0) * 0.5 + _sweep(t, 0.09, 2400.0, 1200.0) * 0.4) * exp(-t * 45.0))
	streams["hit"] = _make(0.16, func(t: float, u: float) -> float:
		return signf(sin(TAU * (240.0 - 120.0 * u) * t)) * exp(-t * 22.0) * 0.5)
	streams["pickup"] = _make(0.4, func(t: float, u: float) -> float:
		var f := 880.0 if t < 0.1 else 1320.0
		var tt := t if t < 0.1 else t - 0.1
		return sin(TAU * f * t) * exp(-tt * 9.0) * 0.6)
	streams["heal"] = _make(0.5, func(t: float, u: float) -> float:
		return (_sweep(t, 0.5, 440.0, 1100.0) * 0.5 + _sweep(t, 0.5, 660.0, 1650.0) * 0.3) * sin(u * PI))
	streams["debuff"] = _make(0.3, func(t: float, u: float) -> float:
		return _sweep(t, 0.3, 620.0, 260.0) * (0.6 + 0.4 * sin(t * 80.0)) * sin(u * PI) * 0.7)
	streams["door"] = _make(0.6, func(t: float, u: float) -> float:
		return (_sweep(t, 0.6, 300.0, 900.0) * 0.4 + sin(TAU * 1320.0 * t) * 0.25 * exp(-t * 6.0)) * sin(u * PI))
	streams["click"] = _make(0.05, func(t: float, u: float) -> float:
		return signf(sin(TAU * 320.0 * t)) * exp(-t * 80.0) * 0.6)
	streams["jump"] = _make(0.12, func(t: float, u: float) -> float:
		return _sweep(t, 0.12, 300.0, 520.0) * sin(u * PI) * 0.35)
	streams["dash"] = _make(0.14, func(t: float, u: float) -> float:
		return randf_range(-1.0, 1.0) * sin(u * PI) * 0.3)
	streams["drop"] = _make(0.35, func(t: float, u: float) -> float:
		return _sweep(t, 0.35, 900.0, 250.0) * sin(u * PI) * 0.5)
	streams["warp"] = _make(0.3, func(t: float, u: float) -> float:
		return sin(TAU * (500.0 + 400.0 * sin(t * 30.0)) * t) * sin(u * PI) * 0.45)
	streams["roll"] = _make(0.9, func(t: float, u: float) -> float:
		return (sin(TAU * (70.0 + 20.0 * sin(t * 9.0)) * t) * 0.6 + randf_range(-1.0, 1.0) * 0.25) * sin(u * PI) * (0.6 + 0.4 * sin(t * 26.0)))
	streams["boing"] = _make(0.35, func(t: float, u: float) -> float:
		return sin(TAU * (180.0 + 260.0 * absf(sin(t * 22.0)) * (1.0 - u)) * t) * exp(-t * 6.0) * 0.8)
	streams["hic"] = _make(0.13, func(t: float, u: float) -> float:
		return _sweep(t, 0.13, 900.0, 1500.0) * sin(u * PI) * 0.55 + randf_range(-1.0, 1.0) * exp(-t * 60.0) * 0.3)
	streams["crack"] = _make(0.22, func(t: float, u: float) -> float:
		return randf_range(-1.0, 1.0) * (exp(-t * 30.0) + 0.6 * exp(-absf(t - 0.09) * 60.0)) * 0.7)
	streams["crumble"] = _make(0.6, func(t: float, u: float) -> float:
		return (randf_range(-1.0, 1.0) * 0.6 + sin(TAU * 60.0 * t) * 0.4) * (1.0 - u) * (0.7 + 0.3 * sin(t * 50.0)))
	streams["clink"] = _make(0.25, func(t: float, u: float) -> float:
		return (sin(TAU * 2200.0 * t) * 0.5 + sin(TAU * 3300.0 * t) * 0.3) * exp(-t * 18.0))
	streams["snip"] = _make(0.12, func(t: float, u: float) -> float:
		return (signf(sin(TAU * 1100.0 * t)) * 0.3 + randf_range(-1.0, 1.0) * 0.4) * exp(-t * 35.0))
	streams["foam"] = _make(0.45, func(t: float, u: float) -> float:
		var k := fposmod(t, 0.06) / 0.06
		return sin(TAU * (600.0 + 700.0 * k) * t) * sin(k * PI) * sin(u * PI) * 0.4)
	streams["charge"] = _make(0.5, func(t: float, u: float) -> float:
		return (_sweep(t, 0.5, 120.0, 60.0) * 0.6 + randf_range(-1.0, 1.0) * 0.35) * sin(u * PI))
	streams["scrape"] = _make(0.5, func(t: float, u: float) -> float:
		return randf_range(-1.0, 1.0) * (0.5 + 0.5 * sin(t * 70.0)) * sin(u * PI) * 0.5)
	streams["wind"] = _make(0.9, func(t: float, u: float) -> float:
		return randf_range(-1.0, 1.0) * u * (0.5 + 0.5 * sin(t * 30.0 * (1.0 + u))) * 0.45)
	streams["flap"] = _make(0.4, func(t: float, u: float) -> float:
		return randf_range(-1.0, 1.0) * absf(sin(t * 50.0)) * (1.0 - u) * 0.5)
	streams["roar"] = _make(0.8, func(t: float, u: float) -> float:
		var f := 110.0 + 60.0 * sin(u * PI) + 15.0 * sin(t * 37.0)
		return (signf(sin(TAU * f * t)) * 0.35 + sin(TAU * f * 2.0 * t) * 0.25 + randf_range(-1.0, 1.0) * 0.3) * sin(u * PI) * (0.7 + 0.3 * sin(t * 60.0)))
	streams["stomp"] = _make(0.6, func(t: float, u: float) -> float:
		return (sin(TAU * (60.0 - 30.0 * u) * t) * 0.9 + randf_range(-1.0, 1.0) * 0.4 * exp(-t * 12.0)) * exp(-t * 4.0))
	streams["gameover"] = _make(1.1, func(t: float, u: float) -> float:
		return (_sweep(t, 1.1, 440.0, 110.0) * 0.5 + _sweep(t, 1.1, 330.0, 82.0) * 0.3) * (1.0 - u))
	streams["clear"] = _make(1.2, func(t: float, u: float) -> float:
		var notes: Array = [523.0, 659.0, 784.0, 1047.0, 1319.0, 1568.0]
		var k := mini(int(t / 0.14), 5)
		var tt := t - k * 0.14
		var f: float = notes[k]
		return (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * exp(-tt * 4.0) * 0.5)


static func _mf(m: int) -> float:
	return 440.0 * pow(2.0, (m - 69) / 12.0)


const BGM_DUNGEON := [[57, 60, 64, 67, 71], [53, 57, 60, 64, 69], [48, 55, 60, 64, 67], [55, 59, 62, 64, 67]]
const BGM_BOSS := [[57, 60, 64, 69, 72], [53, 57, 60, 65, 69], [50, 53, 57, 62, 65], [52, 56, 59, 64, 68]]


func _gen_bgm() -> Dictionary:
	var out := {}
	out["dungeon"] = _compose(2.4, BGM_DUNGEON, false)
	out["boss"] = _compose(1.6, BGM_BOSS, true)
	return out


func _compose(bar: float, chords: Array, driving: bool) -> PackedByteArray:
	var bars: int = chords.size() * 2
	var n := int(bar * bars * BGM_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240607
	var pat: Array = [0, 2, 1, 3, 2, 4, 3, 1]
	for b in bars:
		var ch: Array = chords[b % chords.size()]
		var t0 := b * bar
		var root: int = ch[0]
		_add_note(buf, t0, bar * 1.1, _mf(root - 12), 0.11, 1)
		_add_note(buf, t0, bar * 1.1, _mf(root - 5), 0.05, 1)
		for k in 8:
			var pi: int = pat[(k + b * 3) % 8]
			var m: int = ch[pi] + 12
			if b >= chords.size() and k % 4 == 3:
				m += 12
			_add_note(buf, t0 + k * bar / 8.0, 0.9, _mf(m), 0.10, 0)
			if driving and k % 2 == 0:
				_add_note(buf, t0 + k * bar / 8.0, 0.22, _mf(root - 24), 0.2, 0)
		# ぽこぽこ泡の音
		var bt := t0 + rng.randf() * bar
		_add_blip(buf, bt, rng.randf_range(900.0, 1500.0))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 30000.0))
	return data


func _add_note(buf: PackedFloat32Array, t0: float, dur: float, freq: float, amp: float, mode: int) -> void:
	var n := buf.size()
	var start := int(t0 * BGM_RATE)
	var cnt := int(dur * BGM_RATE)
	var w := TAU * freq / BGM_RATE
	for i in cnt:
		var u := float(i) / cnt
		var env: float
		if mode == 0:
			env = minf(1.0, i / 50.0) * exp(-u * 5.0)
		else:
			env = sin(u * PI)
		var j := (start + i) % n
		buf[j] += (sin(w * i) + 0.3 * sin(2.0 * w * i)) * env * amp


func _add_blip(buf: PackedFloat32Array, t0: float, freq: float) -> void:
	var n := buf.size()
	var start := int(t0 * BGM_RATE)
	var cnt := int(0.12 * BGM_RATE)
	for i in cnt:
		var u := float(i) / cnt
		var t := float(i) / BGM_RATE
		var j := (start + i) % n
		buf[j] += sin(TAU * (freq * t + freq * 0.8 * t * t / 0.24)) * sin(u * PI) * 0.05
