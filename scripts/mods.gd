extends Node
## Autoload "Mods" — 맨 앞에 둔다. 다른 스크립트가 res:// 를 읽기 전에 모드를 얹는다.

func _init() -> void:
	ModStore.boot()
