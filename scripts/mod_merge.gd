class_name ModMerge
extends RefCounted
## 모드 여럿이 같은 JSON 을 고쳤을 때: 게임 원본과 견주어 저마다 바꾼 항목만 합친다. 같은 값을 둘이 고치면 뒤의 모드가 이긴다.
## 사전은 열쇠마다, {"id": …} 사전의 목록은 id 마다 합친다. 그 밖의 목록(단계·칸·숫자)은 통째로 하나다.


## base = 게임 원본(없으면 null), acc = 앞 모드까지 합친 것, mod = 이 모드의 것.
static func merge(base: Variant, acc: Variant, mod: Variant) -> Variant:
	if same(mod, base):
		return acc
	if same(acc, base):
		return mod
	if mod is Dictionary and acc is Dictionary:
		var b: Dictionary = base if base is Dictionary else {}
		var out: Dictionary = {}
		for k in acc:
			if mod.has(k):
				out[k] = merge(b.get(k), acc[k], mod[k])
			elif not b.has(k):                             # 앞 모드가 더한 것 (원본에 있던 것이면 이 모드가 지운 것)
				out[k] = acc[k]
		for k in mod:
			if not acc.has(k) and not (b.has(k) and same(b[k], mod[k])):     # 앞 모드가 지웠고 이 모드는 안 고쳤으면 지운 채로
				out[k] = mod[k]
		return out
	if mod is Array and acc is Array and (base == null or base is Array):
		var bi := _by_id(base if base is Array else [])
		var ai := _by_id(acc)
		var mi := _by_id(mod)
		if ai.is_empty() or mi.is_empty() or (bi.is_empty() and base is Array and not (base as Array).is_empty()):
			return mod
		var got: Dictionary = merge(bi, ai, mi)
		var order: Array = mi.keys() if mi.keys().filter(func(k): return bi.has(k)) != bi.keys().filter(func(k): return mi.has(k)) else ai.keys()
		for k in ai.keys() + mi.keys():
			if not k in order:
				order.append(k)
		return order.filter(func(k): return got.has(k)).map(func(k): return got[k])
	return mod


static func same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and (a == b if not (a is Dictionary or a is Array) else JSON.stringify(a, "", true) == JSON.stringify(b, "", true))


## 모두 id 있는 사전이고 id 가 겹치지 않을 때만. 아니면 {}.
static func _by_id(a: Array) -> Dictionary:
	var out := {}
	for x in a:
		if not x is Dictionary or not x.has("id") or out.has(x["id"]):
			return {}
		out[x["id"]] = x
	return out
