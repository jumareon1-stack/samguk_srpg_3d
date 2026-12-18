<div align="center">

# 삼국지 수묵전 三國志·水墨傳

**수묵화풍 3D 삼국지 턴제 전략 RPG**

![버전](https://img.shields.io/badge/버전-0.2.6-b3261e)
![Godot](https://img.shields.io/badge/Godot-4.7.2-478cbf?logo=godotengine&logoColor=white)
![플랫폼](https://img.shields.io/badge/Windows-10%2F11_64bit-0078d4)
![코드 라이선스](https://img.shields.io/badge/라이선스-비영리_전용-3c7a4b)

<img src="docs/images/title.jpg" alt="삼국지 수묵전 타이틀 화면" width="100%">

[**내려받기**](../../releases) · [특징](#특징) · [조작](#전투-조작) · [소스로 실행](#소스로-실행) · [문서](#문서) · [라이선스](#라이선스)

</div>

먹과 한지 느낌의 3D 지도에서 삼국지의 싸움을 치르는 개인 연구 프로젝트입니다.
장마다 **이야기 → 정비 → 전투**로 이어지고, 게임 안의 편집기로 이야기와 맵을 직접 만들 수 있습니다.

| 시나리오 | 분량 | 내용 |
|---|---|---|
| **유비전: 한실 부흥** | 13장 | 도원결의에서 천하통일까지 (가상 전개) |
| **연의: 난세의 영웅들** | 12장 | 영천에서 번성까지, 연의의 이름난 싸움 |

> [!NOTE]
> 상업 제품이 아니라 개인이 AI 와 함께 게임을 어디까지 만들 수 있는지 알아보는 **비영리 연구 프로젝트**입니다.
> 유비전 13장의 이야기와 만화, 전투를 모두 할 수 있고, 난이도와 완성도는 계속 다듬는 중입니다.

## 화면

<img src="docs/images/chibi_fire.jpg" alt="동남풍을 타고 연환선에 불길이 번지는 적벽대전" width="100%">
<p align="center"><b>적벽대전</b>: 동남풍이 불면 불길이 묶인 배를 타고 번집니다</p>

| | |
|:---:|:---:|
| <img src="docs/images/hulao_pass.jpg" alt="호뢰관 전투"><br>호뢰관 | <img src="docs/images/xuchang_siege.jpg" alt="허창 공성전"><br>허창 공성 |
| <img src="docs/images/world_map.jpg" alt="세계 지도와 이야기"><br>세계 지도와 이야기 | <img src="docs/images/comic.jpg" alt="펼친 만화책으로 보는 이야기"><br>만화 |
| <img src="docs/images/prep.jpg" alt="장수 정비 화면"><br>정비 | <img src="docs/images/forecast.jpg" alt="이동 범위와 전투 예측"><br>이동 범위와 전투 예측 |

## 특징

- **지형을 쓰는 전투**: 성벽 위를 걷고 계단으로 오르내리며, 성문을 부수고 들어가는 공성전
- **불·물·바람**: 숲과 배에는 큰불이 번지고 풀밭의 불은 금방 꺼집니다. 바람이 불길을 밀고, 밤낮과 날씨가 싸움을 바꿉니다
- **흐름에 따라 바뀌는 목표**: 적벽에서는 동남풍을 기다리고, 선단을 태우고, 화용도로 달아나는 조조를 쫓습니다
- **목표를 세우는 적 AI**: 군단·부대·개인이 저마다 판단해 지키고, 반격하고, 물러납니다
- **장수 1,001명**: 특성 190가지, 스킬 83가지, 장비 95가지, 계책 8가지
- **보물도감**: 얻은 명품을 두루마리 연출로 보여 주고 도감에 모읍니다 (44종)
- **전역도와 계책**: 큰 싸움 앞에서 군대의 움직임을 보고 작전을 고르면 전투의 시작이 달라집니다
- **게임 안의 편집기와 모드**: 이야기·맵·장수·만화를 고쳐 zip 하나로 나눕니다 ([모드 안내](docs/모드.md))

## 내려받기

1. [Releases](../../releases)에서 `samguk_srpg_3d_v0.2.6_win64.zip` 을 받습니다.
2. 압축을 풀고 `samguk_srpg_3d.exe` 를 실행합니다. `samguk_srpg_3d.pck` 는 같은 폴더에 있어야 합니다.

서명하지 않은 프로그램이라 윈도우가 경고 창을 띄울 수 있습니다.

### 파일이 원본인지 확인하기

릴리즈 설명에 zip 의 SHA-256 값이 있습니다. PowerShell 에서 아래 명령을 실행해 나온 값이 같으면 올린 파일 그대로입니다.

```powershell
Get-FileHash .\samguk_srpg_3d_v0.2.6_win64.zip -Algorithm SHA256
```

### 실행 환경 (추정)

| | 최소 | 권장 |
|---|---|---|
| 운영체제 | 윈도우 10/11 64비트 | 윈도우 10/11 64비트 |
| CPU | i5-6500 | i5-8400 |
| 그래픽카드 (Vulkan 지원) | GTX 1050 | GTX 1660 |
| 메모리 | 8GB | 16GB |
| 저장 공간 | 약 500MB | 약 500MB |

이 사양의 PC 에서 직접 재어 본 값은 아닙니다.

## 전투 조작

| 입력 | 동작 |
|---|---|
| 왼쪽 단추 | 장수 고르기 → 파란 칸 이동 → 붉은 적 공격 |
| 오른쪽 단추 · <kbd>Esc</kbd> | 취소. 고른 것이 없을 때 <kbd>Esc</kbd> 는 메뉴 |
| <kbd>1</kbd>~<kbd>8</kbd> · <kbd>Shift</kbd>+숫자 | 계책 · 장착한 스킬 |
| <kbd>Z</kbd> | 이동 무르기 |
| <kbd>I</kbd> · <kbd>T</kbd> | 적 의도 보기 · 가리는 건물 투시 |
| <kbd>Q</kbd>/<kbd>E</kbd> · 휠 · <kbd>W</kbd><kbd>A</kbd><kbd>S</kbd><kbd>D</kbd> | 카메라 회전 · 확대 · 이동 |

월드맵에서는 <kbd>Space</kbd>·클릭으로 대사를 넘기고, <kbd>S</kbd> 로 이야기를 건너뛰고, <kbd>Tab</kbd> 으로 2D/3D 지도를 바꿉니다. 이야기와 만화에서 <kbd>P</kbd> 는 그림을 원본·선명 도트·클래식 도트로 바꿉니다.

## 소스로 실행

[Godot 4.7.2](https://godotengine.org/download)가 필요합니다. `godot` 명령으로 실행되지 않으면 실행 파일 경로를 환경 변수 `GODOT` 에 적습니다.
처음에는 `Open-Editor.cmd` 로 한 번 열어 그림과 모형을 임포트합니다(몇 분 걸립니다). 소스는 git 기록과 임포트 파일까지 약 2GB 를 씁니다.

| 파일 | 하는 일 |
|---|---|
| `Run-Battle.cmd` | 게임 시작 (타이틀) |
| `Run-Battle.cmd -- --map=chibi` | 맵 하나만 바로 전투 |
| `Run-Editor.cmd` | 게임 편집기 (맵·부대·스킬·규칙·이야기·세계 지도) |
| `Open-Editor.cmd` | Godot 편집기 |

```powershell
# 윈도우 빌드 (build 폴더를 먼저 만듭니다)
godot --headless --path . --export-release "Windows" build/samguk_srpg_3d.exe

# 자동 검사: 끝줄의 fails=0 이 통과
godot --headless --path . --script tests/growth_test.gd
```

<details>
<summary><b>폴더 구조</b></summary>

```
scenes/    title → world → battle, editor/
scripts/   title · campaign(진행·저장) · world_map(+ world_view_2d/3d)
           battle(차례·입력·승패)  battle_land(불·물·돌)  battle_tactics(계책)  battle_auto(자동 전투)
           battle_hud · unit_card · battle_xray · battle_preview(화면 확인 인자)
           enemy_ai · troop_rules · growth · morale · capture · nature · wind · skill_fx · sfx
data/      maps · campaign · rules · world · 장수·병종·특성·스킬·장비·계책 JSON
tests/     자동 검사 (manual/ 은 화면 확인·정주행·녹화)
tools/     맵 생성기 · 그림·모델·소리 만들기 · 전투 시뮬레이션
```

</details>

## 문서

| 문서 | 내용 |
|---|---|
| [모드](docs/모드.md) | 모드 만들기와 쓰기 |
| [전투맵](docs/전투맵.md) | 맵 파일, 승패·날씨·재해·계책, 실행 인자 |
| [병종_특성](docs/병종_특성.md) | 병종 상성·능력·피해 공식 |
| [성장_특성_스킬_장비](docs/성장_특성_스킬_장비.md) | 레벨·특성·스킬·장비 |
| [적AI](docs/적AI.md) | 적군과 자동 전투의 판단 |
| [월드맵_구조](docs/월드맵_구조.md) | 세계 지도와 캠페인 파일 |
| [유비전_시나리오](docs/유비전_시나리오.md) · [줄거리](docs/유비전_줄거리.md) | 장 구성과 이야기 |
| [스토리북_가이드](docs/스토리북_가이드.md) | 삽화·만화 만들기 |
| [UI_구조](docs/UI_구조.md) · [소리](docs/소리.md) | 화면 · 음악과 효과음 |
| [시뮬레이션_로그](docs/시뮬레이션_로그.md) | 밸런스 시뮬레이션 |
| [장수_열전](docs/장수_열전.md) | 장수 1,001명 (자동 생성) |

## AI 사용

초상·만화·지도·건물 그림은 생성형 AI(NovelAI, Google 이미지 모델)로 만들었고, 코드와 글도 AI의 도움을 받았습니다.
장수 1,001명 가운데 476명은 이 게임의 창작 인물이며, 역사 설명에는 틀린 곳이 있을 수 있습니다.

## 라이선스

> [!IMPORTANT]
> **마음대로 고치고 나눠도 되지만, 영리 목적의 사용은 금지합니다.**
> 판매, 유료 배포, 광고나 후원으로 수익을 내는 배포, 상업 제품에 넣는 것이 모두 해당합니다.
> 고친 것을 나눌 때는 `LICENSE` 와 맨 위의 `Required Notice` 줄을 함께 넣어 주세요. 정확한 조건은 LICENSE 원문을 따릅니다.

| 대상 | 조건 |
|---|---|
| 코드·데이터·문서·소리·직접 만든 3D 모형 | [PolyForm Noncommercial 1.0.0](LICENSE) (비영리 전용) |
| 글꼴 Noto Serif KR | SIL OFL 1.1 |
| AI 이미지와 그것을 입힌 모형 | [NOTICE](NOTICE.md) 의 「AI 이미지」 |

역사와 『삼국지연의』를 소재로 한 독립 창작 게임입니다. 코에이 테크모를 비롯한 다른 삼국지 게임의 제작사와 아무 관계가 없습니다.
