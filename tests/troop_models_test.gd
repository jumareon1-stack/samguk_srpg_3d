extends SceneTree
## 병과 모델: every TROOPS kind has a loadable soldier mesh (and its kneel/escort meshes), a non-empty
## squad (led) and block layout, and base_kind maps it onto one of the original eight kinds.
const BASES := ["spear", "heavy", "halberd", "bow", "cavalry", "horse_bow", "strategist", "peasant"]


func _init() -> void:
	var checks := []
	for kind in TroopBlock.TROOPS:
		var T: Dictionary = TroopBlock.TROOPS[kind]
		var meshes := [kind]
		for f in ["kneel", "escort", "escort2"]:
			if T.has(f):
				meshes.append(String(T[f]))
		var ok_mesh := true
		for m in meshes:
			if TroopBlock.soldier_mesh(m) == null:
				ok_mesh = false
				print("     missing mesh " + m)
		checks.append(["%s mesh(es) %s" % [kind, ",".join(meshes)], ok_mesh])
		var b := TroopBlock.new()
		b.troop = kind
		var led: Array = b._layout(T, true)
		var block: Array = b._layout(T, false)
		var poses_ok := true
		for s in led + block:
			var mk := TroopBlock.pose_mesh(kind, int(s[3]))
			if TroopBlock.soldier_mesh(mk) == null and int(s[3]) != 3:
				poses_ok = false
		b.free()
		checks.append(["%s layouts led=%d block=%d" % [kind, led.size(), block.size()], led.size() > 0 and block.size() > 0 and poses_ok])
		checks.append(["%s base_kind=%s" % [kind, TroopBlock.base_kind(kind)], TroopBlock.base_kind(kind) in BASES])
		checks.append(["%s troop_for" % kind, TroopBlock.troop_for({"troop": kind}) == kind])
	checks.append(["base_kind of unknown -> spear", TroopBlock.base_kind("nope") == "spear"])
	checks.append(["crossbow front rank kneels", TroopBlock.pose_mesh("crossbow", 1) == "crossbow_kneel"])
	checks.append(["bow front rank kneels", TroopBlock.pose_mesh("bow", 1) == "bow_kneel"])
	checks.append(["mounted kinds", TroopBlock.is_mounted("tiger_cav") and TroopBlock.is_mounted("baima") and not TroopBlock.is_mounted("rattan")])
	var fails := 0
	for c in checks:
		print(("OK   " if c[1] else "FAIL ") + c[0])
		if not c[1]: fails += 1
	print("fails=%d" % fails)
	quit()
