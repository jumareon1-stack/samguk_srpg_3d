# UI 구조

종이·먹·인장 세 가지 재료로 통일한다. 색과 글꼴은 `scripts/ink_ui.gd` 한 곳에서 정한다.

| 파일 | 역할 |
|---|---|
| `scripts/ink_ui.gd` | 공통 재료: `paper()` 종이 판, `seal()` 붉은 인장 버튼(화면마다 주 행동 하나), `rule()` 줄, `serif()` 제목 글꼴, `face()` 둥근 얼굴 |
| `scripts/ink_band.gd` | 붓자국 띠. `InkBand.behind(글자, 여백, 색)` |
| `scripts/ink_wipe.gd` | 먹이 번지는 장면 전환 + 로딩 화면(그림·병법·붓 획 진행). `InkWipe.go(tree, 장면, 제목)`. 맵마다 까는 그림과 병법 글은 `data/loading.json`, 그림은 `assets/ui/loading/` |
| `scripts/load_jobs.gd` | 로딩 화면 뒤에서 미리 하는 일: 그림·모형 읽기, 전투 땅 셈하기(`InkTerrain.ground_data`, 여러 코어). 확인은 `tests/manual/flow_shot.gd` |
| `scripts/game_menu.gd` | Esc 메뉴 (멈춤, 조작법, 전체 화면). 되돌릴 수 없는 항목은 두 번 눌러야 한다 |
| `scripts/battle_hud.gd` | 전투 화면: 차례·승패 조건·부대 명부, 장수 명령 판, 턴 종료, 개막·차례 띠, 승리/패배 화면 |
| `scripts/world_map.gd` | 장 제목패, 해설 띠, 대화 상자, 성장·전리품·새 장수, 엔딩 |
| `scripts/formation_panel.gd` | 정비 화면 |
| `scripts/unit_card.gd` | 마우스를 올린 부대의 정보 카드 |
| `scripts/title.gd` | 타이틀 |

단추·창·글 소리는 [소리](소리.md).

## 규칙

- 목표 문장은 `승리 조건 / 패배 조건 시 패배 — 귀띔` 꼴로 쓴다. `BattleHud.goals()` 가 셋으로 나눠 개막 화면에 따로 보인다.
- 병졸 부대는 머리 위에 병력만 보인다. 이름은 명부와 정보 카드에 있다. 장수·두목은 이름도 보인다.
- 명부는 아군이 10부대 이상이면 줄이 낮아진다.
- 개막 때 아군 절반 넘게 화면 밖이면 시점을 아군 쪽으로 옮긴다.
- 만화가 없는 장은 지도 제목패에 "이야기 준비중"이 붙는다. `assets/story/liubei/chNN_intro` 에 그림을 넣으면 저절로 사라진다.
- 개막·결과 화면은 `BattleHud.fancy()` 일 때만 나온다. 헤드리스와 자동 전투(`--autoplay` 등)는 건너뛴다.

## 확인

`tests/manual/tour.gd` 가 타이틀부터 엔딩까지 진행하며 화면을 찍는다. 저장은 `user://tour_saves/` 를 쓴다.
헤드리스와 자동 진행(`--go`, `--autowin` 등)은 `user://test_saves/` 에 저장하므로 실제 저장을 건드리지 않는다.
승패는 강제로 정하므로 화면 확인용이고, 난이도 확인은 `tools/sim/batch.py` 로 한다.

    godot --path . --resolution 1600x900 --script tests/manual/tour.gd -- --out=<폴더> --from=1 --to=13 --full=5
