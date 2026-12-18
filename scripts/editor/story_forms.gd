class_name StoryForms
extends RefCounted
## 시나리오 에디터의 입력 칸 가운데 그림·만화 단계와 합류·보상·시작 장수. ed = scenario_editor.gd.
## 값은 모두 ed.set_key / set_gift 를 거쳐 되돌리기(Ctrl+Z)에 잡힌다.


# ------------------------------------------------------------------ 만화·삽화 단계

static func comic(ed: Control, box: VBoxContainer, g: GridContainer, st: Dictionary) -> void:
	var cur := String(st["comic"])
	var all: Array = EdAssets.comics()
	var ps: Array = EdAssets.pages(cur)
	EdCommon.row(g, "만화", EdStyle.option(all, all.map(func(c): return String(c).trim_prefix(EdAssets.STORY)), cur, func(c: String):
		ed.set_step({"comic": c})))
	var pg: Array = st.get("pages", [])
	var part := pg.size() == 2
	var cb := CheckBox.new()
	cb.text = "일부 쪽만 (해설 사이에 나누어 보일 때)"
	cb.button_pressed = part
	cb.toggled.connect(func(on: bool): ed.set_key(["pages"], [1, maxi(ps.size(), 1)] if on else null, true))
	EdCommon.row(g, "쪽", cb)
	if part:
		var h := HBoxContainer.new()
		for k in 2:
			h.add_child(ed._fspin(float(pg[k]), 1, maxi(ps.size(), 1), 1, func(v: float):
				var q := pg.duplicate()
				q[k] = int(v)
				ed.set_key(["pages"], q, true)))
		EdCommon.row(g, "첫 쪽 – 끝 쪽", h)
	if ps.is_empty():
		box.add_child(ed._label("이 폴더에는 아직 쪽이 없습니다. 게임에서는 \"준비중\"으로 나옵니다. '그림·만화·소리' 편집기에서 쪽을 넣으세요."))
		return
	var row := HFlowContainer.new()
	box.add_child(row)
	for i in range(int(pg[0]) - 1 if part else 0, mini(int(pg[1]) if part else ps.size(), ps.size())):
		_thumb(row, String(ps[i]), Vector2(96, 136), "%d쪽" % (i + 1))


static func scene(ed: Control, box: VBoxContainer, g: GridContainer, st: Dictionary) -> void:
	var all: Array = [""]
	all.append_array(EdAssets.scenes())
	EdCommon.row(g, "그림", EdStyle.option(all, all.map(func(c): return "(그림 없이 글만)" if c == "" else String(c).trim_prefix(EdAssets.STORY)),
		String(st["scene"]), func(c: String): ed.set_key(["scene"], c, true)))
	if String(st["scene"]) != "":
		_thumb(box, String(st["scene"]), Vector2(240, 136), "")
	var lines: Array = st.get("lines", [])
	if lines.is_empty() and st.has("lines_from"):
		var v: Variant = EdCommon.read_json(String(st["lines_from"]))
		lines = v if v is Array else []
	box.add_child(ed._label("나레이션 (한 줄에 하나씩 차례로 나온다)"))
	box.add_child(EdStyle.text_area("\n".join(lines), func(x: String):
		var out: Array = Array(x.split("\n")).map(func(s): return String(s).strip_edges()).filter(func(s): return s != "")
		ed.set_step({"lines": out, "lines_from": null}), 90))


static func _thumb(box: Control, path: String, sz: Vector2, tip: String) -> void:
	var t := TextureRect.new()
	t.custom_minimum_size = sz
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	t.texture = EdAssets.texture(path)
	t.tooltip_text = tip
	box.add_child(t)


# ------------------------------------------------------------------ 장수·보물·금 (합류 단계와 장 보상)

## gift = {join:[장수 id], items:[{id, to}], gold}. put(새 gift) 로 돌려준다.
static func gift(ed: Control, box: VBoxContainer, gift_in: Dictionary, put: Callable, with_gold := true) -> void:
	var d := gift_in.duplicate(true)
	generals(ed, box, "합류하는 장수", d.get("join", []), func(a: Array):
		d["join"] = a
		put.call(d))
	box.add_child(ed._label("보물·장비", false))
	var items: Array = d.get("items", [])
	var ids: Array = TroopRules.items.keys()
	ids.sort_custom(func(a, b): return _item(a) < _item(b))
	var all := _all_generals()
	for i in items.size():
		var h := HBoxContainer.new()
		var io := EdStyle.option(ids, ids.map(_item), String(items[i].get("id", "")), func(x: String):
			items[i]["id"] = x
			d["items"] = items
			put.call(d))
		io.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(io)
		var to: Array = [""]
		to.append_array(all)
		var t := EdStyle.option(to, to.map(func(x): return "→ 창고" if x == "" else "→ " + general_name(x)), String(items[i].get("to", "")), func(x: String):
			if x == "":
				(items[i] as Dictionary).erase("to")
			else:
				items[i]["to"] = x
			d["items"] = items
			put.call(d))
		t.custom_minimum_size = Vector2(120, 0)
		h.add_child(t)
		h.add_child(EdStyle.button("✕", func():
			items.remove_at(i)
			d["items"] = items
			put.call(d), "빼기"))
		box.add_child(h)
	box.add_child(EdStyle.button("+ 보물·장비", func():
		items.append({"id": ids[0]})
		d["items"] = items
		put.call(d)))
	if with_gold:
		var g := GridContainer.new()
		g.columns = 2
		box.add_child(g)
		EdCommon.row(g, "금", ed._fspin(float(d.get("gold", 0)), 0, 100000, 50, func(v: float):
			d["gold"] = int(v)
			put.call(d)))


## 장수 id 목록: 누르면 빠지고, 이름을 적어 더한다.
static func generals(ed: Control, box: VBoxContainer, title: String, cur: Array, put: Callable) -> void:
	box.add_child(ed._label(title, false))
	var row := HFlowContainer.new()
	box.add_child(row)
	for id in cur:
		row.add_child(EdStyle.button("%s ✕" % general_name(String(id)), func(): put.call(cur.filter(func(x): return x != id)), "빼기"))
	var line := LineEdit.new()
	line.placeholder_text = "+ 장수 이름"
	line.custom_minimum_size = Vector2(130, 0)
	line.text_submitted.connect(func(t: String):
		var id := general_id(t.strip_edges())
		if id == "":
			EdCommon.flash(ed._status, "명부에 없는 이름: " + t, true)
		elif not id in cur:
			put.call(cur + [id]))
	row.add_child(line)


static func general_name(id: String) -> String:
	TroopRules.load_data()
	return String(TroopRules.gens.get(id, {}).get("name", id))


static func general_id(name: String) -> String:
	TroopRules.load_data()
	if TroopRules.gens.has(name):
		return name
	for id in TroopRules.gens:
		if String(TroopRules.gens[id].get("name", "")) == name:
			return id
	return ""


static func _item(id: String) -> String:
	return String(TroopRules.items[id].get("name", id))


static func _all_generals() -> Array:
	TroopRules.load_data()
	var ids: Array = TroopRules.gens.keys().filter(func(x): return not TroopRules.gens[x].get("fictional", false))
	ids.sort_custom(func(a, b): return general_name(a) < general_name(b))
	return ids
