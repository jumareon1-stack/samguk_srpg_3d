class_name Sfx
extends Node
## 소리: 효과음·배경음악·계속 도는 소리(비·바람·불). 어디서나 정적 함수로 부른다.
##   Sfx.play("hit")          assets/audio/sfx/hit.wav, 없으면 hit_1.wav·hit_2.wav … 를 번갈아
##   Sfx.music("battle")      부드럽게 갈아탄다. 같은 곡이면 그대로 이어진다. "" 이면 멎는다
##   Sfx.sting("victory")     한 번 나오는 곡. 그동안 배경음악은 멎는다
##   Sfx.ambience("rain", true)
## headless 에서는 아무 일도 하지 않는다. 크기는 user://settings.cfg 에 남는다. 소리를 만드는 법은 docs/소리.md.

const DIR := "res://assets/audio/"
const CFG := "user://settings.cfg"
const VOICES := 20
const LOOP_PAD := 1024                                 # 반복 파일 끝에 덧붙인 시작 부분 (tools/audio/build.py)
const GAP := 45                                        # 같은 소리가 이 사이(ms)에 또 오면 하나로 친다
## 소리마다 크기 손질 (dB)
const TRIM := {"step": -9.0, "hoof": -8.0, "ui_click": -9.0, "ui_seal": -5.0, "ui_open": -8.0, "page": -5.0, "brush": -9.0,
	"select": -8.0, "swing": -8.0, "miss": -4.0, "cast": -5.0, "buff": -5.0, "debuff": -5.0, "heal": -5.0, "march": -8.0, "coin": -7.0,
	"year": -8.0, "levelup": -6.0, "reward": -5.0, "stamp": -7.0, "ignite": -6.0, "steam": -8.0, "turn_player": -6.0, "turn_enemy": -6.0,
	"opening": -5.0, "fall": -4.0, "hit": -3.0, "arrow": -4.0, "bow": -6.0, "cutin": -4.0, "equip": -5.0}
const AMB := {"rain": -17.0, "wind": -19.0, "fire": -15.0}

static var _me: Sfx = null
static var volume := {"Music": 0.7, "Sfx": 0.8}       # 0~1
static var heard := {}                                 # 이번 실행에서 낸 소리 → 횟수 (시험용)

var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _count := {}
var _cache := {}
var _song: AudioStreamPlayer
var _song_id := ""
var _after := ""                                       # sting 이 끝나면 이어질 곡
var _amb := {}


static func on() -> bool:
	return DisplayServer.get_name() != "headless"


static func boot() -> void:
	_node()


## 맵에 어울리는 전투 음악. 맵의 rules.music 이 먼저다.
static func song_of(map: String) -> String:
	if map in ["hulao_liubei", "hulao_pass", "chibi", "guandu", "ye_final", "jianye_final", "xuchang_siege"]:
		return "decisive"
	if map in ["changban", "bowang_fire", "xiapi_defense", "fancheng_flood", "luocheng", "wancheng_night", "forest_ambush"]:
		return "crisis"
	return "battle"


static func _node() -> Sfx:
	if not on():
		return null
	if is_instance_valid(_me):
		return _me
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	_me = Sfx.new()
	_me.name = "Sfx"
	_me.process_mode = Node.PROCESS_MODE_ALWAYS
	_me._setup(tree)
	tree.root.add_child.call_deferred(_me)
	return _me


func _setup(tree: SceneTree) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	for b in volume:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
		volume[b] = clampf(float(cfg.get_value("audio", b, volume[b])), 0.0, 1.0)
		_apply(b)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Sfx"
		add_child(p)
		_pool.append(p)
	tree.node_added.connect(_on_node)


static func _apply(bus: String) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(pow(float(volume[bus]), 1.6), 0.0001)))
		AudioServer.set_bus_mute(i, float(volume[bus]) <= 0.001)


static func set_volume(bus: String, v: float, store := true) -> void:
	volume[bus] = clampf(v, 0.0, 1.0)
	_apply(bus)
	if store and on():
		var cfg := ConfigFile.new()
		cfg.load(CFG)
		for b in volume:
			cfg.set_value("audio", b, volume[b])
		cfg.save(CFG)


## 단추마다 딸깍 소리. 주홍 단추(InkUI.seal)는 도장 소리, set_meta("snd", "") 이면 소리 없음.
func _on_node(n: Node) -> void:
	if n is BaseButton:
		(n as BaseButton).pressed.connect(func():
			var sc := get_tree().current_scene
			if sc == null or not "/editor/" in sc.scene_file_path:
				var id := String(n.get_meta("snd", "ui_click"))
				if id != "":
					play(id))


func _streams(id: String) -> Array:
	if not _cache.has(id):
		var a := []
		for nm in [id, id + "_1", id + "_2", id + "_3"]:
			var f: String = DIR + "sfx/%s.wav" % nm
			if ResourceLoader.exists(f):
				a.append(load(f))
		if a.is_empty():
			push_warning("소리 없음: " + id)
		_cache[id] = a
	return _cache[id]


static func play(id: String, db := 0.0, pitch := 1.0, delay := 0.0) -> void:
	var s := _node()
	if s == null:
		return
	if delay > 0.0:
		(Engine.get_main_loop() as SceneTree).create_timer(delay).timeout.connect(func(): play(id, db, pitch))
		return
	var now := Time.get_ticks_msec()
	if now - int(s._last.get(id, -1000)) < GAP:
		return
	s._last[id] = now
	var a := s._streams(id)
	if a.is_empty():
		return
	var k := int(s._count.get(id, randi() % a.size()))
	s._count[id] = k + 1
	heard[id] = int(heard.get(id, 0)) + 1
	var p: AudioStreamPlayer = s._pool[s._next]
	for i in VOICES:                                    # 쉬는 목소리부터, 모두 바쁘면 가장 오래된 것
		var q := s._pool[(s._next + i) % VOICES]
		if not q.playing:
			p = q
			break
	s._next = (s._pool.find(p) + 1) % VOICES
	p.stream = a[k % a.size()]
	p.volume_db = float(TRIM.get(id, 0.0)) + db
	p.pitch_scale = pitch * (randf_range(0.94, 1.06) if a.size() > 1 else 1.0)
	if p.is_inside_tree():
		p.play()
	else:
		p.play.call_deferred()


func _player(file: String, loop: bool) -> AudioStreamPlayer:
	var st := load(file) as AudioStream                 # 모드의 곡은 ogg·mp3 일 수 있다
	if loop and not st is AudioStreamWAV:
		st.set("loop", true)
	elif loop:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = roundi(st.get_length() * st.mix_rate) - LOOP_PAD
	var p := AudioStreamPlayer.new()
	p.stream = st
	add_child(p)
	return p


func _fade(p: AudioStreamPlayer, to: float, sec: float, free_after := false) -> void:
	if not p.is_inside_tree():                          # 첫 소리: 이 노드가 아직 트리에 들어가기 전
		await ready                                     # tree_entered 때는 아직 p 가 트리 밖이다
	if not is_instance_valid(p):
		return
	if not p.playing and not free_after:
		p.play()
	if p.has_meta("tw"):                                # 앞선 페이드와 다투지 않게
		(p.get_meta("tw") as Tween).kill()
	var tw := create_tween().set_ignore_time_scale(true)
	p.set_meta("tw", tw)
	tw.tween_property(p, "volume_db", to, sec).set_trans(Tween.TRANS_SINE)
	if free_after:
		tw.tween_callback(p.queue_free)


static func music(id: String, fade := 1.2) -> void:
	var s := _node()
	if s == null:
		return
	s._after = ""
	if s._song_id == id:
		return
	s._song_id = id
	if is_instance_valid(s._song):
		s._fade(s._song, -50.0, fade, true)
	s._song = null
	var f := DIR + "music/%s.wav" % id
	if id == "" or not ResourceLoader.exists(f):
		return
	heard["music:" + id] = int(heard.get("music:" + id, 0)) + 1
	s._song = s._player(f, true)
	s._song.bus = "Music"
	s._song.volume_db = -30.0
	s._fade(s._song, 0.0, fade)


## 승리·패배처럼 한 번 나오는 곡. then 을 주면 끝난 뒤 그 곡으로 이어진다.
static func sting(id: String, then := "") -> void:
	var s := _node()
	if s == null:
		return
	music("", 0.35)
	var p := s._player(DIR + "music/%s.wav" % id, false)
	p.bus = "Music"
	heard["music:" + id] = int(heard.get("music:" + id, 0)) + 1
	s._song = p
	s._song_id = "sting:" + id
	s._after = then
	p.finished.connect(func():
		if s._song == p and s._after != "":
			music(s._after)
		elif s._song != p:
			p.queue_free())
	s._fade(p, 2.0, 0.01)


static func ambience(id: String, want: bool, db := 0.0) -> void:
	var s := _node()
	if s == null:
		return
	var p: AudioStreamPlayer = s._amb.get(id)
	if want:
		if not is_instance_valid(p):
			p = s._player(DIR + "sfx/amb_%s.wav" % id, true)
			p.bus = "Sfx"
			p.volume_db = -50.0
			s._amb[id] = p
			heard["amb:" + id] = int(heard.get("amb:" + id, 0)) + 1
		var to := float(AMB.get(id, -16.0)) + db
		if p.get_meta("to", 99.0) != to:                  # 같은 부름이 되풀이돼도 한 번만
			p.set_meta("to", to)
			s._fade(p, to, 1.5)
	elif is_instance_valid(p):
		s._amb.erase(id)
		s._fade(p, -50.0, 1.2, true)


static func quiet() -> void:
	for id in AMB:
		ambience(id, false)


## 음량 손잡이 두 줄 (메뉴에 넣는다).
static func volume_rows() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	for e in [["Music", "배경음악"], ["Sfx", "효과음"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var l := InkUI.label(e[1], 17)
		l.custom_minimum_size = Vector2(76, 0)
		h.add_child(l)
		var s := HSlider.new()
		s.name = e[0]
		s.max_value = 100
		s.step = 5
		s.value = float(volume[e[0]]) * 100.0
		s.custom_minimum_size = Vector2(160, 30)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.focus_mode = Control.FOCUS_NONE
		h.add_child(s)
		var n := InkUI.label(str(int(s.value)), 16, InkUI.INK_SOFT)
		n.custom_minimum_size = Vector2(34, 0)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(n)
		var bus: String = e[0]
		s.value_changed.connect(func(x: float):
			n.text = str(int(x))
			set_volume(bus, x / 100.0)
			if bus == "Sfx":
				play("ui_click"))
		v.add_child(h)
	return v
