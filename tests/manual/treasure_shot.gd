extends SceneTree
## 수동 확인: 획득 두루마리 → 정비 장비 탭 → 보물도감. 실제 창으로 띄워 찍는다.
## godot --path . --script tests/manual/treasure_shot.gd -- --out=<폴더>
var out := "user://"


func _shot(n: String) -> void:
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	_run.call_deferred()


func _run() -> void:
	var C: Node = load("res://scripts/campaign.gd").new()
	root.add_child(C)
	C.start("liubei")
	for i in 5:
		C.chapter = i
		C.apply_rewards(C.current())
	C.chapter = 5
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	TreasureReveal.play(host, ["qinglong_yanyue", "zhangba_shemao", "shuanggu_jian"], C.roster)
	await create_timer(0.25).timeout
	await _shot("reveal_0_opening")
	await create_timer(2.5).timeout
	await _shot("reveal_1_three")
	host.get_child(0)._go = true
	await create_timer(0.6).timeout
	TreasureReveal.play(host, ["qinggang_jian"], C.roster)
	await create_timer(2.0).timeout
	await _shot("reveal_2_one")
	host.get_child(0)._go = true
	await create_timer(0.6).timeout
	var p := FormationPanel.new()
	p.setup(C, true)
	host.add_child(p)
	p.show_gen("guanyu")
	p.show_tab("equip")
	p._show_item("qinglong_yanyue")
	await create_timer(0.4).timeout
	await _shot("equip_tab")
	var cx := p.open_codex()
	cx.select("qinglong_yanyue")
	await _shot("codex_0_found")
	cx.select("yitian_jian")
	await _shot("codex_1_hidden")
	cx.show_kind("book")
	cx.select("taiping_yaoshu")
	await _shot("codex_2_lore")
	quit()
