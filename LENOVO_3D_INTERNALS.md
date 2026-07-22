# Lenovo 3D Studio 내부 구조 — 아이트래킹/위빙 조절값 리버싱 노트

조사일: **2026-07-21** / 대상 기기: Lenovo Legion 3D 디스플레이 + BOE 아이트래킹 카메라
소프트웨어: Lenovo 3D Studio (Game Engine v1.1.0.10, BOE3DService 0.1.64, ETSP SDK 0.0.1.68)

이 문서는 **고스팅(크로스토크) 제거**를 목표로 조사한 결과를 정리한 것이다. 새 대화에서 이 문서를
기준선으로 삼을 수 있도록, 추론과 실측을 명확히 구분해 적었다.

- 모든 주소는 파일의 `ImageBase` 기준 VA다 (`ETSP/ETDX/ETDI` = `0x180000000`, `Runtime_Service.exe` = `0x140000000`).
- **Lenovo 파일은 하나도 수정하지 않았다.** 전부 읽기 전용 분석(디스어셈블)이다.

---

## 0. 현재 상태 (2026-07-21 22:09 기준)

| 항목 | 값 |
|---|---|
| `pupillaryvalue` | **78** (기본 65, 트레이 UI 상한 75, 하드 실링 80) |
| `STEAMVR_COMPOSITOR` 프로파일의 `Delay` | `95,1,0,0` (Lenovo 기본은 65) |
| 위빙 시작 | **자동 ON** (모든 is3D 방식). 특정 게임이 크래시하면 `weaveOffAtStart`로 항목별 예외 |
| 이 저장소에 추가된 기능 | `Menu.ps1` / `Menu.en.ps1`의 **`P)` (동공거리 50~80) 하나** |
| 커밋 상태 | **미커밋** |

**범위 결정 (2026-07-22)**: EyePreDelay 기능(`E)` 메뉴, `Test-EyeDelay.ps1`,
`Set-EyeDelayLive.ps1`)은 **만들었다가 전부 되돌렸습니다.** 조사 내용 자체는 아래에 그대로
남겨두었지만, 사용자 기능으로는 제공하지 않습니다 — 이유는 9절 참조.
현재 이 저장소의 기능 변경은 **동공거리 언락 하나**입니다.

### 고스팅 조절값 3분류 (원인이 서로 다르다)

| 값 | 잡는 증상 | 어디서 | 범위 |
|---|---|---|---|
| `pupillaryvalue` | **정지 상태**의 크로스토크 | 시스템 전역 (서비스) | 50~80 (하드) |
| `EyePreDelay` `Delay` | **움직일 때**의 밀림 | 프로파일별 텍스트 파일 | 제한 없음 (Lenovo는 45~85 사용) |
| (Media Converter 한정) 스무딩/데드존 | **떨림/지터** | Frida 훅 | `MediaConverterUnlock`에 구현됨 |

---

## 1. 동공거리(교정 매개변수)는 어디에 있고 누가 막고 있는가

### 값 전달 경로 (전부 실측 확인)

```
트레이 UI  BOE3DServiceTray.exe   (Nuitka로 컴파일된 Python + PySide6 + pynput)
   │                                    ↑ 55~75 제한은 여기에만 존재
   ├─ BOE_ET_setPupillaryDistance(float)      [Runtime_BOE_18NBSDK_ETSP.dll]
   │      maxss 50.0f / minss 80.0f  →  "setPupillary:%f" 문자열 생성
   ↓
네임드 파이프  \\.\pipe\boe3dservicepipe
   ↓
Runtime_Service.exe   (Windows 서비스 "BOE3DService", NT AUTHORITY\LocalService)
   │      comiss 후 50.0f / 80.0f 로 강제
   ↓
C:\ProgramData\RuntimeService\config.txt      "pupillaryvalue=80.000000"
   ↓
게임 내  Runtime_BOE_18NBSDK_ETDX.dll  →  BOE_ETDX_doInterlaceDx11/Dx12 (위빙)
```

### 핵심 결론

> **`55.0f` / `75.0f` 상수는 관련 네이티브 바이너리 어디에도 존재하지 않는다.**
> SDK와 서비스는 처음부터 **50~80**을 받도록 만들어져 있고, 트레이 UI만 그보다 좁게 잡아둔 것이다.

### 증거 (디스어셈블)

**`Runtime_BOE_18NBSDK_ETSP.dll`**

| 주소 | 내용 |
|---|---|
| `0x180011b20` | `BOE_ET_setPupillaryDistance` — 전역 `0x180040fc0`이 non-null인지 확인 후 `0x18000c160`으로 tail-call |
| `0x18000c198` / `0x18000c1a4` | `maxss xmm0, [50.0f]` / `minss xmm6, [80.0f]` ← **클램프 실체** |
| `0x180011630` | `BOE_ET_initET` — 파이프 클라이언트(0x960바이트)를 만들어 **전역 `0x180040fc0`에 저장** |

`initET`가 채우는 전역과 `setPupillaryDistance`가 검사하는 전역이 **같다**. 따라서
`initET` 한 번이면 `set`이 통하고, **`openET`/`subscribeET`/카메라 기동은 불필요**하다.

**시그니처** (로그 문자열 `"BOE_ET_initET logFilePath:" + <rcx> + " posPredicatDelay:" + <edx> + " loglevel:" + <r8d>`에서 확정):

```c
bool BOE_ET_initET(const char* logFilePath, int posPredicatDelay, int logLevel);  // ANSI
void BOE_ET_setPupillaryDistance(float mm);                                        // 클램프 [50,80]
```

**`Runtime_Service.exe`** — `0x140007515` ~ `0x140007559`

```asm
movss  xmm0, [50.0f]
movss  xmm1, [g_pupil]
comiss xmm0, xmm1
jbe    .checkHigh
mov    dword [g_pupil], 0x42480000    ; = 50.0f
.checkHigh:
movss  xmm1, [g_pupil]
comiss xmm1, [80.0f]
jbe    .done
mov    dword [g_pupil], 0x42A00000    ; = 80.0f
```

**`Runtime_BOE_18NBSDK_ETDX.dll`** (게임 폴더로 복사되는 그 파일) — `0x18000c438` / `0x18000c444`에
동일한 `maxss 50.0f` / `minss 80.0f`.

### 실측 결과

| 시도 | 결과 |
|---|---|
| `BOE_ET_initET(logPath, 0, 0)` → `setPupillaryDistance(80)` | `config.txt`가 `75.000000` → **`80.000000`**. 성공 |
| `setPupillaryDistance(90)` | **`80.000000`으로 잘림.** 하드 실링 확인 |
| `setPupillaryDistance(72.5)` | `72.500000`. 소수점 값도 정상 |
| 관리자 권한 | **불필요** |

`C:\ProgramData\RuntimeService\config.txt`의 ACL은 `BUILTIN\Users = ReadAndExecute`뿐이다.
파일을 직접 쓸 수는 없고, **반드시 SDK/파이프를 통해야 서비스가 대신 기록**한다.

### ⚠️ Alt + Numpad(+/-)를 누르면 75로 되돌아간다 (실측 확인)

80으로 설정한 뒤 이 핫키를 누르자 `config.txt`가 **즉시 `75.000000`으로** 덮어써졌다.
80에서 한 스텝 내려간 게 아니라 **정확히 75** — 트레이가 자기 상한으로 클램프한 값을 그대로 다시 쓴다.

- 이 핫키는 트레이가 **pynput `GlobalHotKeys`로 등록한 전역 핫키**라 게임 안에서도 발동한다.
- `GameBridge.addon` 쪽에는 numpad/separation 관련 코드가 **전혀 없다** (아래 3절 참조).
  즉 이 핫키는 100% 트레이 소관이다.
- 트레이의 "교정 매개변수" 창에 **`보정 매개변수 조정 단축키(Alt + / Alt -)` 체크박스**가 있다.
  이걸 끄면 막힐 것으로 보이나 **미실측**. 창을 열고 확인을 누르는 행위 자체가 75로 되돌릴 수 있으니,
  껐다면 `P)`로 다시 설정해야 한다.

### 80 초과는?

`Runtime_Service.exe` + `ETSP.dll` + `ETDX.dll` 세 곳의 `0x42A00000`(80.0f) 상수를 전부 패치해야 한다.
실행 중인 서비스 중지 + 코드 서명(`Runtime.cat`) 불일치 + Lenovo 업데이트 시 원복이 따라오므로
**하지 않기로 결정**했다.

---

## 2. 고스팅 진단 (사용자 실측 기반)

| 관찰 | 내용 |
|---|---|
| 55 → 75로 올리면 | **고스팅이 확실히 줄어든다** |
| 75 → 80 | 효과가 미미하다 |
| 언제 보이나 | **머리를 움직일 때만** 심해진다 (정지 시엔 괜찮음) |
| 어느 경로에서 | **VRto3D/UEVR(방식 3)에서만** 심하다. SuperDepth3D(방식 1)는 괜찮음 |

### 해석

1. **동공거리는 고스팅 조절값이 맞다.** Lenovo 캘리브레이션 화면 문구도 *"좌우 객체가 선명하고
   또렷하게 보일 때"* — 선명도(크로스토크) 기준이지 깊이 기준이 아니다.
2. 75→80에서 수렴한 것은 **이미 사용자의 실제 동공거리 근처에 도달**했기 때문으로 보인다.
   즉 상한 80은 더 이상 병목이 아니다.
3. **남은 고스팅은 다른 원인이다.** "움직일 때만 + VRto3D에서만"이라는 조합이 결정적이다:
   - 정지 시 괜찮음 → 기하학적 정합(동공거리·창 해상도·좌우 반전)은 맞다는 뜻
   - 움직일 때만 → **아이트래킹 예측 지연** 문제
   - 방식 1은 괜찮은데 방식 3만 → UEVR → SteamVR → VRto3D → `vrcompositor.exe` 경로는
     **컴포지터 단계가 통째로 하나 더 끼어** 모션-투-포톤 지연이 더 크다

---

## 3. `EyePreDelay.ini` — 아직 아무도 안 건드린 예측 지연값

### 사실

- `GameBridge.addon`이 시작 시 `EyePreDelay.ini`를 읽는다
  (문자열: `Gamebridge dllmain get_delay_value EyePreDelay.ini file not find`, 파싱 코드 `0x18000fc40~`).
- 내용은 모든 프로파일에서 동일하게 `Delay=65,1,0,0`.
- 포맷은 `HotKey.ini`의 `KeyThreeD=79,1,0,0`과 **같은 4-튜플 파서를 재사용**한 것.
  의미 있는 값은 첫 번째 필드(65)로 보인다.
- 이 값은 `BOE_ETDX_setPredictDelay`로 넘어간다 (ETDX.dll 문자열: `BOE_ETDX_setPredictDelay called,set:`).
  예측 자체는 `boe_ET_Predict.dll`이 담당한다.

### `GameBridge.addon`이 `HotKey.ini`에서 읽는 키는 `KeyThreeD=` 하나뿐이다

나머지(`KeyOverlay`, `KeyDepthDecre/Incre`, `KeyPopoutDecre/Incre`)는 `GameEngine.exe`가 처리한다.
그리고 **지연값을 런타임에 바꾸는 핫키는 존재하지 않는다.** 애드온은 시작할 때 한 번 읽는 게 전부다.

### 왜 이 값이 유력한가

`Delay=65`는 Lenovo가 **게임에 직접 주입하는 경로**에 맞춰 튜닝한 값이다. 방식 3은 지연 특성이
근본적으로 다르므로, 65가 **과소 예측**일 가능성이 높다. 증상(움직일 때만/방식 3만)과 정확히 맞는다.

### 우리에게 유리한 점

- `%LocalAppData%\CustomGameBridgeLauncher\Profiles\<key>\EyePreDelay.ini` — **프로파일별 파일**이다.
- [ProfileStore.cs:98](ProfileStore.cs) 이 `if (!File.Exists(eyePreDelay))` 조건으로만 쓰므로,
  **한번 고쳐두면 덮어쓰지 않는다.**
- `GameInjector.SyncBack`은 `ReShade.ini`/`ReShadePreset.ini`만 되돌린다 → 수정값이 유지된다.
- **클램프도, Lenovo 바이너리도, 트레이도 개입하지 않는 순수 텍스트 파일이다.**

### 값이 어디로 들어가는가 (정정)

`GameBridge.addon`은 **`BOE_ETDX_setPredictDelay`를 호출하지 않는다** (애드온 안에 그 문자열이 없다).
애드온이 쓰는 ETDX 함수는 `initSDK / initDx11 / initDx12 / openET / set3DMode / setCallback /
doInterlaceDx11 / doInterlaceDx12 / closeET` 뿐이다.

→ `EyePreDelay.ini`의 값은 **`BOE_ETDX_initSDK(logFilePath, posPredicatDelay)`의 두 번째 인자**로
들어간다. `BOE_ET_initET(logFilePath, posPredicatDelay, logLevel)`과 같은 구조다
(`0x180014e20`, ETDX 0.0.1.66). 그래서 시작 시 한 번만 읽히는 것이다.

> **참고**: 우리 `P)` 구현도 `BOE_ET_initET`의 두 번째 인자를 넘긴다. 이 값은 `gs:[0x58]` TLS
> 매직스태틱으로 보호되는 **프로세스 로컬 초기화**(`0x18000a940`)이고 파이프로 나가지 않으므로
> 전역 영향이 없다. 그래도 오해 방지를 위해 `0` 대신 Lenovo 기본값 `65`를 넘기도록 바꿔두었다.

### ★ Lenovo 자신이 타이틀마다 다르게 튜닝한다 (실측, 방향 근거)

`C:\Program Files\Lenovo\Lenovo 3D Studio\Game Engine\Config\<타이틀>\EyePreDelay.ini` 전수 조사:

| Delay | 타이틀 |
|---|---|
| **45** | MonsterHunterRise |
| 50 | oriwotw, SOTTR |
| 55 | metro |
| 60 | Ghostrunner, Ghostrunner2, BrightMemoryInfinite, Chorus, Tunic, Charrua_Soccer |
| **65** | **Default**, **SteamVR**, NIER_AUTOMATA, DarkSoulsIII/Remastered, ForzaHorizon5, Dishonored2, AlphaPrime, APlagueTale, Asphalt9, AtomicHeart, SniperElite4, ACOdyssey |
| 70 | Cyberpunk2077, DyingLight, GoWR, Palworld, Talos2, SGWContracts2 |
| 75 | ds |
| 80 | Fallout4, sekiro, wukong |
| **85** | FATAL_FRAME_MOBW |

**해석**: 무겁고 프레임이 낮은(= 모션-투-포톤 지연이 큰) 타이틀일수록 값이 높다
(wukong/sekiro/Fallout4 = 80, MonsterHunterRise = 45). 즉 **지연이 크면 Delay를 올린다**는 방향이
Lenovo의 실제 튜닝으로 뒷받침된다. VRto3D/UEVR은 컴포지터 단계가 하나 더 끼므로 **65보다 위**가
맞을 가능성이 크고, Lenovo가 쓰는 최대치인 85조차 부족할 수 있다.

- `ACOdyssey`만 `Delay=65,0,0`으로 **필드가 3개**다. 꼬리 필드 개수는 고정이 아니므로
  이 파일을 고치는 코드를 다시 만든다면 원본 꼬리를 그대로 보존해야 한다.
- Lenovo의 `SteamVR` 템플릿도 65다. 다만 이 템플릿은 Lenovo 자신이 실사용하지 않는 사문화된
  프로파일이라(README의 is3D 관련 서술 참조) 튜닝된 값으로 보기 어렵다.

### ★ 단위 확정: 밀리초 (2026-07-21)

`BOE_ETDX_setPredictDelay` (`Runtime_BOE_18NBSDK_ETDX.dll` RVA `0x15C00`) 디스어셈블:

```asm
BOE_ETDX_setPredictDelay(int ms)      ; ecx = ms, 인자 하나뿐
  ... 로그 "BOE_ETDX_setPredictDelay called,set:" + ms ...
  rax = [0x18005c068]                 ; SDK 컨텍스트 전역
  test rax, rax / je  -> return       ; 초기화 전이면 아무 일도 안 함
  movd     xmm0, ebx                  ; int -> float
  cvtdq2ps xmm0, xmm0
  divss    xmm0, [0x18003b8a0]        ; ← 이 상수가 1000.0f
  movss    [rax + 0x43c], xmm0        ; 살아있는 컨텍스트에 직접 기입
  ret
```

**나눗셈 상수가 `1000.0f`** 이므로 값은 `ms / 1000.0` = 초로 변환된다. 즉 **첫 번째 필드의 단위는
밀리초가 확정**이다. Lenovo의 45~85 분포는 곧 45~85ms이고, 노트북 디스플레이 파이프라인의
모션-투-포톤 지연으로 타당한 범위다.

### ★ 실행 중 변경이 가능하다 (재시작 불필요)

위 함수는 **파이프로 나가지도, 어디 캐시되지도 않고 살아있는 위버 컨텍스트(`[ctx+0x43c]`)에
직접 쓴다.** 그리고 `GameBridge.addon`은 이 export를 **호출하지 않는다** — 아무도 쓰지 않는
실시간 조절 경로가 열려 있는 셈이다.

인자가 **정수 하나(ECX)** 라서 `CreateRemoteThread`의 스레드 파라미터(RCX)와 그대로 맞아떨어진다.
셸코드도 DLL 주입도 필요 없다:

```
OpenProcess(대상)
  → 모듈 목록에서 Runtime_BOE_18NBSDK_ETDX.dll 베이스 확보
  → 같은 파일을 우리 쪽에서 LoadLibraryEx(DONT_RESOLVE_DLL_REFERENCES)로 열어
     GetProcAddress로 RVA 획득 (0x15C00, 실측 일치 - 하드코딩 아님)
  → CreateRemoteThread(베이스 + RVA, 파라미터 = ms)
```

적용 여부는 대상 폴더의 `ReShade.log`에 남는
`BOE_ETDX_setPredictDelay called,set:<n>` 줄로 **객관적으로 확인**할 수 있다.

이 기법으로 동작하는 스크립트를 한 번 만들어 검증했으나(RVA `0x15C00` 실측 일치) 이후 제거했다 —
9절 ② 참조. 이 방식의 변경은 **프로세스가 살아있는 동안만** 유지되며, 파일로는 두 자리까지만
저장되므로 100 이상을 영구 적용할 방법은 현재 없다.

### ★★ 파일은 두 자리까지만 파싱된다 (2026-07-22, 실측)

`EyePreDelay.ini`에 `Delay=115,1,0,0`을 써놓고 세션을 돌린 결과:

```
파일 (hex 31 31 35) : Delay=115,1,0,0
ReShade.log         : gamebridge HotKeyManager Delay 11 key:79
```

**앞 두 글자만 읽습니다.** `115 % 100 = 15`가 아니라 `11`이므로 나머지 연산이 아니라 자릿수
절단입니다. 경고도 오류도 없이 조용히 잘립니다.

이걸로 설명되는 것:

- **Lenovo 자체 값이 전부 45~85 두 자리**인 이유 — 포맷이 그 이상을 지원하지 않습니다.
- 파일 경로로 시험한 100 이상의 값은 **전부 무효**입니다. 실제로는 앞 두 자리로 돌아갔습니다.
- 반대로 `BOE_ETDX_setPredictDelay`를 직접 호출하는 경로는 파일 파싱을 안 거치므로 영향 없습니다.
  즉 **100 이상은 런타임 호출로만 도달 가능**하고, 프로파일에 저장할 방법이 없습니다.

### ⚠️ 아직 미검증인 것

- 2~4번째 필드(`,1,0,0`)의 의미는 미확인.
- `initSDK` 경로로 넣은 값과 `setPredictDelay`로 넣은 값이 같은 필드(`[ctx+0x43c]`)에 들어가는지는
  전자를 디스어셈블로 끝까지 따라가지 않아 미확인. 로그상 동작은 일치한다.
- **어떤 값이 이 사용자의 VRto3D 환경에서 최적인지** — 실측 대기 중.

### 구현됨 (2026-07-21)

`Menu.ps1` / `Menu.en.ps1`에 **`E)` 항목별 EyePreDelay 설정** 메뉴를 추가했다.
프로파일 목록에서 항목을 고르고 값을 입력하거나 `R`로 Lenovo 기본값(65) 복원.
0~500 범위만 막고(오타 방지) 그 이상은 제한하지 않는다 — 단위를 모르기 때문.

현재 `STEAMVR_COMPOSITOR` 프로파일은 **첫 테스트 값 85**로 설정해 두었다.

---

## 4. 미디어 앱에도 동일하게 적용된다 (추가 작업 불필요)

네 개 앱이 **같은 BOE SDK의 클라이언트**이고, `pupillaryvalue`는 **`BOE3DService`가 들고 있는
시스템 전역 값 하나**다. 모두 같은 파이프로 그 하나의 값을 읽어간다.

| 앱 | SDK DLL | `55/75` 상수 | `50/65/80` 상수 |
|---|---|---|---|
| 게임 (GameBridge) | `Runtime_BOE_18NBSDK_ETDX.dll` | 없음 | 있음 |
| 트레이 / 서비스 | `Runtime_BOE_18NBSDK_ETSP.dll` | 없음 | 있음 |
| **3D Media Player** | `Runtime_BOE_18NBSDK_ETSP.dll` ← 트레이와 **동일 파일** | 없음 | 있음 |
| **Media Converter** | `Runtime_BOE_18NBSDK_ETDI.dll` (`BOE_ETDI_get/setPupillaryDistance`) | 없음 | 있음 |

→ `P)`로 80을 한 번 걸어두면 **게임·3D Media Player·Media Converter 전부에 동시 적용**된다.
55–75 제한은 트레이 UI에만 있으므로 미디어 앱들은 애초에 그 제한의 영향을 받지 않는다.

### 미조사 영역 (미디어 쪽에서 더 파볼 만한 것)

- `Media Converter` 폴더의 **TensorRT 엔진 파일** (`1128fh5182160da2s_80.engine`,
  `1128fh5182160da2s_90.engine`, `1128sh5182160.engine`, `1128th5182160.engine`).
  2D→3D 변환 품질/해상도 프리셋이 이 엔진들에 묶여 있을 가능성이 크다.
- `3D Media Player`의 재생 포맷 제한 (FFmpeg 6.x 계열 DLL 동봉: `avcodec-61` 등).
- Lenovo의 일관된 패턴: **제한을 UI 계층에만 두는 경향**이 뚜렷하다 (게임 30개 화이트리스트,
  동공거리 55–75 모두 UI 전용). 미디어 쪽도 같은 구조일 가능성이 높다.

---

## 5. 참고: 입체감(깊이) 조절은 별개 계층이다

고스팅과 무관하지만 조사 과정에서 확인된 내용:

- **SuperDepth3D(방식 1)**: `SuperDepth3D.fx`의 `Divergence`가 깊이 세기.
  `ui_max = Depth_Max`이고 **`SuperDepth3D.fx` 29행의 `#define Depth_Max 50`** — 평범한 텍스트 상수다.
  우리 인젝터가 복사하는 파일이므로 사본에서 상한을 올릴 수 있다.
  (실제로 `oriwotw_custom` 프로파일이 `Divergence=62.9`로 50을 넘긴 채 정상 동작 중이다.)
  조절 핫키: `Ctrl+I`/`Ctrl+K`(깊이), `Ctrl+U`/`Ctrl+J`(팝아웃), `Ctrl+L`(오버레이), `Ctrl+O`(3D 토글).
- **Geo-11/3DMigoto(방식 2)**: 3DMigoto의 separation/convergence.
- **VRto3D/UEVR(방식 3)**: UEVR의 World Scale / IPD, VRto3D V5의 인드라이버 메뉴
  (`Depth` / `Convergence` / `FoV`, Auto-Depth 기능 포함, 메뉴 핫키 `Ctrl+Home`).
  `GB.fx` 경로에서는 SuperDepth3D가 아예 로드되지 않으므로 `Divergence`는 무관하다.

---

## 6. 이 저장소에 반영된 변경 (미커밋)

| 파일 | 내용 |
|---|---|
| `Menu.ps1` (340행~) | `Get-PupillaryValue` / `Find-EtspDll` / `Invoke-SetPupillary` / `Set-PupillaryDistance` |
| `Menu.ps1` (메뉴/분기/도움말) | `P) 교정 매개변수(동공거리) 설정 [50-80]` 항목 |
| `Menu.en.ps1` | 동일 기능 영어판 |
| `README.md` / `README.en.md` | 값 전달 경로, 80 하드 실링 근거, Alt 핫키 되돌림 경고 |

구현 방식: `Add-Type` 인라인 C#으로 `SetDllDirectoryW` → `BOE_ET_initET` → `BOE_ET_setPupillaryDistance`
P/Invoke. **`dotnet build` 재빌드 불필요** (전부 PowerShell 내부 처리).

SDK가 GBK 인코딩 진행 메시지를 콘솔 핸들에 직접 찍어서 메뉴에 깨진 글자가 섞이므로,
**출력을 리다이렉트한 자식 powershell에서 P/Invoke를 실행**한다.
(`Start-Process -Wait`는 자식이 끝나도 반환되지 않아 행이 걸린다 — 호출 연산자 `&`를 써야 한다.)

`ProfileStore.cs`의 미커밋 변경(geo-11 위빙 시작 OFF)은 **이번 조사와 무관**하며, 세션 시작 전부터
워킹트리에 있던 것이다.

---

## 6.5. Media Converter 경로 — `E:\Claude Code\MediaConverterUnlock` 프로젝트에 적용 가능한가

### 확정된 호출 체인 (import table 실측)

```
MediaConverter.exe
  └─ Runtime_BOE_18NBSDK_ETDI.dll        ← 정적 import (항상 로드됨)
       │   import하는 것은 5개뿐:
       │   BOE_ETDI_initETDI / setCallback / BOE_doInterlaceD2D / stopDI / get3DMonitorInfo
       │   ※ get/setPupillaryDistance는 import하지 않음 → exe는 PD를 직접 만지지 않는다
       │
       ├─ 네임드 파이프 \\.\pipe\boe3dservicepipe → BOE3DService  (pupillaryvalue, 50~80 클램프)
       ├─ boe_ET_Predict.dll        → Init_ET_Predict / ET_Predict   ← 예측 (게임 경로와 동일 라이브러리)
       └─ view2interlace.dll        → View2Interlace::doInit / doInit2 / doInterlace* /
                                       convertEyeFromCameraToPanel
```

`view2interlace.dll`에는 **동공거리 관련 상수도, 파라미터명도 없다.** 즉 PD는 ETDI가 서비스에서
받아와 `doInit`/`doInit2`의 `double` 인자로 흘려넣는 구조다.

```
?doInit @View2Interlace@@QEAAH PEBD PEAN H H H N N N N N   @Z   → double 5개
?doInit2@View2Interlace@@QEAAH PEBD PEAN H H H N N N N N N N @Z → double 7개
```

### (A) 동공거리 — 이미 적용되고 있고, **80 초과도 가능성이 있다**

1. **지금 당장은 추가 작업이 불필요하다.** `pupillaryvalue`는 `BOE3DService`가 들고 있는 전역값이고
   ETDI는 그 파이프 클라이언트다. `CustomGameBridgeLauncher`의 `P)` 메뉴로 80을 걸면
   **Media Converter에도 그대로 적용된다.**
2. **게임 경로와 달리, 여기서는 80 상한을 넘길 여지가 있다.**
   게임 경로는 `ETDX.dll` → 서비스 → 위빙이 전부 클램프 뒤에 있어서 막혔지만, Media Converter는
   **`MediaConverter.exe`가 PD를 전혀 만지지 않고 ETDI가 `View2Interlace::doInit`에 넘긴다.**
   → `doInit`/`doInit2`를 **인프로세스에서 후킹해 해당 `double` 인자를 덮어쓰면 서비스 클램프를
   우회할 수 있다.** 서명된 파일을 고치지 않는 순수 런타임 후킹이라
   `MediaConverterUnlock`이 이미 쓰는 방식(Frida `Interceptor.attach`)과 완전히 동일하다.
   - **미검증**: `doInit`의 `double` 5개(또는 `doInit2`의 7개) 중 어느 것이 PD인지 아직 모른다.
   - **판별 실험**: `P)`로 PD를 65로 두고 `doInit` 인자를 덤프 → 80으로 바꾸고 다시 덤프 →
     **65 → 80으로 바뀌는 `double`이 PD다.** 한 번이면 확정된다.
   - 주의: `doInit`은 초기화 시점에 한 번 호출될 가능성이 크다. 실시간 조절을 원하면
     재초기화를 유발하거나 다른 지점을 찾아야 한다.

### (B) `EyePreDelay.ini` — 파일은 없는 게 맞다. 그런데 예측 자체는 여기서도 돈다

사용자 추측대로 **`EyePreDelay.ini`는 Media Converter 경로에 존재하지 않는다.** 그 파일은
`GameBridge.addon`(ReShade 애드온) 전용이고, Media Converter는 ReShade를 아예 쓰지 않는다.
`ETDI.dll`에는 **`setPredictDelay` export 자체가 없다** (`ETSP`/`ETDX`에는 있음).

**그러나 예측은 동일하게 수행된다:**

> `Runtime_BOE_18NBSDK_ETDI.dll` 은 `boe_ET_Predict.dll` 의 `Init_ET_Predict` / `ET_Predict` 를
> import한다 — **게임 경로(`ETDX`)가 쓰는 것과 완전히 같은 예측 라이브러리다.**

즉 "예측 지연"이라는 개념은 Media Converter에도 존재하고, 단지 **설정으로 노출되어 있지 않을 뿐이다.**

- `Init_ET_Predict` — 인자 없이 0x580 크기 구조체를 0으로 밀고 초기화만 한다. 지연값은 여기가 아니다.
- `ET_Predict(...)` — float 인자를 여러 개 받는다 (`xmm1`, 그리고 스택의 `[rsp+0x80]`, `[rsp+0x88]`,
  출력 포인터 `r8`/`r9`). **지연값은 이 호출 인자 중 하나일 가능성이 높다.**
  게임 경로에서 `setPredictDelay(65)`가 저장하는 값이 매 프레임 `ET_Predict`로 넘어가는 구조와 대응된다.
- **판별 실험**: `MediaConverter.exe`에서 `ET_Predict`를 후킹해 float 인자를 전부 로깅 →
  **매 프레임 변하는 값(눈 좌표/속도) vs 상수로 고정된 값**을 구분한다. 상수인 것이 지연/튜닝 파라미터다.
- 이게 확인되면, `MediaConverterUnlock`에 **Media Converter에는 원래 없던 예측 지연 조절 기능**을
  붙일 수 있다 (기존 smoothing/deadzone 핫키·OSD·persistence 구조에 그대로 얹으면 된다).

### (C) 기존 `launcher.py`와의 접점

이미 `view2interlace.dll!View2Interlace::convertEyeFromCameraToPanel`을 후킹해
EMA 스무딩 + 축별 데드존을 적용하고 있다 (`launcher.py:529-566`). 위 (A)/(B)는 **같은 모듈·같은 기법**이라
새 인프라가 필요 없다. 관계를 정리하면:

| 조절 대상 | 성격 | 현재 상태 |
|---|---|---|
| 스무딩/데드존 (`convertEyeFromCameraToPanel` 훅) | **지터(떨림)** 억제 | 구현됨 |
| 예측 지연 (`ET_Predict` 인자) | **움직일 때의 지연/오버슛** 보정 | 미구현 — (B) |
| 동공거리 (`doInit`의 double) | **기하학적 크로스토크** 정합 | 전역값으로는 적용 중, 80 초과는 미구현 — (A) |

세 가지가 서로 다른 원인을 잡는다는 점이 중요하다. 스무딩을 아무리 올려도 예측 지연이 틀리면
움직일 때 고스팅이 남고, 반대로 예측을 맞춰도 PD가 틀리면 정지 상태에서 새어나온다.

---

## 9. 미해결 / 되돌린 것

### ① 단색 주황 화면 — 원인 미확인 (자동 위빙은 원인이 아님)

VRto3D/UEVR 경로에서 **화면 전체가 단색 주황**이 되는 증상이 관찰되었습니다
(A Juggler's Tale + UEVR, 2026-07-22). 미세한 대각선 패턴이 보여 처음엔 위빙 문제로 의심했습니다.

**처음엔 자동 위빙 때문이라고 판단했으나, 그건 틀렸습니다:**

- `GB.fx`는 백버퍼를 그대로 반환하는 **순수 패스스루**라 색을 만들어낼 수 없습니다.
- 주황색이 난 세션의 `ReShade.log`에 **`init_weaver` 줄이 아예 없습니다** — 위버가 한 번도
  초기화되지 않았다는 뜻입니다(`Techniques=` 비어 있고 `Ctrl+O`도 안 누름).
  **위빙이 전혀 안 돈 세션에서도 주황색이 났습니다.**
- SteamVR 컴포지터 로그에도 오류가 없고, 씬 앱(게임)은 정상 연결되었습니다.

따라서 자동 위빙 여부와 무관합니다. **원인은 아직 미확인입니다.**

남은 단서 / 다음에 볼 것:
- 위빙이 안 돌아도 `dxgi.dll`(ReShade) + `GameBridge.addon`은 `vrcompositor.exe`에 **로드되어
  있습니다.** 기법이 비활성이어도 ReShade가 스왑체인을 후킹하고 있다는 점은 변하지 않습니다 —
  주입 자체를 하지 않은 상태와 비교해봐야 합니다.
- 주황색이 **시작 직후부터**인지, 특정 시점(로딩 완료/장면 전환)부터인지 구분이 필요합니다.
  참고로 위빙 꺼진 상태의 정상 화면은 좌우 SBS 분할로 보입니다(실측).
- 세션마다 `LastSession.ReShade.log`가 남으므로(`GameInjector.SyncBack`) 다음 재현 때
  `init_weaver` 유무와 스왑체인 포맷을 바로 확인할 수 있습니다.

> **교훈**: 증상 발생 시점이 어떤 변경과 겹친다는 것만으로 원인을 귀속시키지 말 것.
> 이번엔 로그에 그 코드가 실행된 흔적이 없다는 사실이 반증이었습니다.

### ② EyePreDelay 사용자 기능 — 조사 결과는 유효하나 실용성이 없다

`E)` 메뉴 / `Test-EyeDelay.ps1`(A/B 하네스) / `Set-EyeDelayLive.ps1`(런타임 변경)을 만들었다가
전부 제거했습니다. 사실관계는 위 3절 그대로 유효하지만:

- 파일로 저장 가능한 범위는 **1~99뿐**입니다(두 자리 절단).
- 라이브 테스트에서 유의미했던 값(115)은 **저장할 방법이 없어** 매 세션 수동 적용해야 합니다.
- 그 범위 안(1~99)에서는 Lenovo 기본값 65와의 차이를 확정할 만한 실측이 나오지 않았습니다.

되살릴 경우: `EyePreDelay.ini` 대신 **주입 후 `BOE_ETDX_setPredictDelay`를 런처가 자동 호출**하는
방식이라야 100 이상을 실용적으로 쓸 수 있습니다(기법은 3절에 검증되어 있음).

## 7. 새 대화에서 이어갈 때의 우선순위

1. **주황색 화면의 진짜 원인** — 자동 위빙을 되돌린 뒤에도 재현되는지 먼저 확인할 것.
   되돌린 상태에서도 나온다면 원인은 다른 곳이다. 진단 재료는 이제 세션마다
   `%LocalAppData%\CustomGameBridgeLauncher\Profiles\<key>\LastSession.ReShade.log`에 남는다
   (`GameInjector.SyncBack`이 정리 전에 복사) — `init_weaver` 줄의 유무로 위빙이 실제로
   돌았는지 바로 알 수 있다.
2. 트레이의 **`보정 매개변수 조정 단축키` 체크박스**를 꺼서 동공거리가 유지되는지 확인.
   (`Alt + Numpad(+/-)`를 누르면 75로 돌아간다.)
3. (별건) `MediaConverterUnlock` — 6.5절의 (A) `doInit` double 판별, (B) `ET_Predict` 인자 판별.
4. (별건) 미디어 앱 제한 조사 — 어떤 제한을 풀고 싶은지 먼저 특정할 것.
