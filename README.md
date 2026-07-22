# CustomGameBridgeLauncher

*(English version: [README.en.md](README.en.md), launcher: `Launcher-en.bat` / `Menu.en.ps1`)*

Lenovo 3D Studio(Legion 3D 디스플레이 + 아이트래킹 카메라)의 **Game Engine / Game Bridge**는
약 30개의 하드코딩된 게임 목록에만 위빙(SBS 인터레이스)과 아이트래킹을 지원합니다. 이 프로젝트는
Lenovo가 이미 설치한 GameBridge 페이로드(ReShade64.dll + GameBridge.addon + 셰이더 +
아이트래킹 DLL)를 그대로 재사용해서, **목록에 없는 임의의(내가 소유한) 게임에도 동일한 위빙 +
아이트래킹**이 걸리도록 만드는 독립 실행형 런처입니다.

Lenovo 소프트웨어를 패치/크랙하지 않습니다 — 이미 설치되어 있는 파일들을 대상 게임 폴더에
복사하고, 세션이 끝나면 원래대로 정리(cleanup)하는 방식입니다 (Lenovo `GameEngine.exe`
자체의 `CopyGameFiles`/`RemoveGameFiles` 로직을 그대로 포팅).

## 지원 시나리오

| 방식 | 대상 | 설명 |
|---|---|---|
| **SuperDepth3D** | 일반 2D 게임 | Lenovo의 깊이버퍼 기반 자동 2D→3D 변환 (`SuperDepth3D.fx`) |
| **Geo-11 / 3DMigoto** | 이미 SBS를 만드는 게임 | 3DMigoto(Geo-11)로 만든 진짜 스테레오 화면에 위빙만 적용 (`GB.fx` 트리거) |
| **UEVR + SteamVR + VRto3D** | UEVR로 VR화한 언리얼 게임 | UEVR이 만든 SBS를 VRto3D 가상 HMD("Headset Window")로 출력 → `vrcompositor.exe`에 위빙 적용 |

**방식 3은 게임별로 등록하지 않습니다 — 딱 한 번만 등록하면 됩니다.** 위빙이 걸리는 대상이 게임이
아니라 SteamVR의 합성 프로세스(`vrcompositor.exe`)라서, UEVR로 돌리는 게임이 몇 개든 등록된 그
항목 하나를 계속 재사용합니다. 매번 게임할 때는 **메뉴에서 그 항목을 고른 다음 게임을
UEVR EasyInjector로 주입**하면 되고, **SteamVR은 따로 켜지 않아도 자동으로 뜹니다.**
(UEVR 본체를 직접 다루는 것보다 UEVR EasyInjector 사용을 권장합니다.)

GameBridge는 DXGI 스왑체인만 후킹하므로, 스테레오 픽셀이 어떤 경로로 만들어졌든(깊이변환/진짜
스테레오 렌더링/VR 컴포지터) 동일하게 위빙+아이트래킹을 걸 수 있다는 점이 핵심입니다.

세 번째 시나리오는 UEVR이 아닌 다른 OpenXR 앱(예: desktop2stereo)이 VRto3D를 구동해도 동일하게
적용됩니다 - `vrcompositor.exe`는 그 OpenXR 세션을 누가 열었는지 신경 쓰지 않기 때문입니다.
실측 확인: 이 경로(`is3D`/`GB.fx`)에서도 Lenovo `Hotkey.ini`의 `Ctrl+O`(3D 온/오프)와
`Ctrl+L`(오버레이)이 정상 동작합니다 - 예전에는 `SuperDepth3D.fx` 전용일 것으로(그 파라미터가
`GB.fx`엔 없으니 조정할 대상 자체가 없을 거라고) 추정했지만, 이 두 개는 `GameEngine.exe` 레벨의
범용 토글로 보입니다. `KeyDepthIncre`/`KeyPopoutIncre` 등 나머지 depth/popout 조정 단축키는
`SuperDepth3D` 파라미터 전용이라 `GB.fx`에서 동작 여부가 미확인 상태로 남아있습니다.

**(v1.0.1에서 수정됨) 같은 프로파일 키를 `is3d` 값만 바꿔서 재주입하면 위빙이 조용히 안 걸리던 버그**:
`ProfileStore.EnsureProfile`이 예전엔 `ReShade.ini`/`ReShadePreset.ini`가 이미 있으면 그냥 건너뛰었기
때문에, 어떤 프로파일을 한 번 `--is3d`(`GB@GB.fx`)로 만들었다가 나중에 `--is3d` 없이(SuperDepth3D) 다시
주입하면 — `GameInjector`는 이번 실행의 `is3d` 값대로 셰이더 파일(`SuperDepth3D.fx`)을 올바르게 복사하지만,
프리셋은 예전 값(`GB@GB.fx`) 그대로 캐시되어 남아 있어서 **존재하지 않는 기술을 가리키는 프리셋**이
됐습니다. 이 경우 주입 자체는 성공(exit code 0)하지만 실제로는 위빙이 전혀 트리거되지 않고, `ReShade.log`에도
에러가 전혀 남지 않아 원인을 알아채기 어려웠습니다(A Juggler's Tale에서 실측 확인, 2026-07-18). 지금은
프로파일 폴더에 `.is3d` 마커를 남겨서 마지막에 어떤 모드로 채워졌는지 기록하고, 현재 실행의 `is3d` 값과
다르면 `ReShade.ini`/`ReShadePreset.ini`를 강제로 새로 씁니다.

## 요구사항

- **64비트 게임만 완전 지원** (SuperDepth3D + Geo-11 + VRto3D, 위빙 + 아이트래킹 전부).
  Lenovo 페이로드 자체가 64비트 전용이기 때문입니다.
- **32비트 게임은 위빙만** 가능 (`Ctrl+2` 등으로 SBS 토글), **아이트래킹은 미지원**.
  사용자가 별도로 구한 32비트용 `srReshade` addon + `ReShade32.dll`이 필요합니다
  (Lenovo/BOE의 32비트 아이트래킹 SDK가 어디에도 없어서 이 부분은 리버싱하지 않기로 결정함).
- Lenovo 3D Studio (Game Engine 포함)가 설치되어 있어야 하고, `GameEngine.exe`가 실행
  중이어야 합니다 (꺼져 있으면 실행 시 자동으로 기동시킴 — 아이트래킹 카메라가 이 프로세스에
  의존하는 것으로 실측 확인됨).
- .NET 8 Runtime.
- Geo-11 방식은 3DMigoto가 대상 게임에 미리 설정되어 SBS가 나오고 있어야 하고, VRto3D
  방식은 SteamVR + VRto3D 드라이버 + UEVR EasyInjector가 미리 설치되어 있어야 합니다
  (UEVR 본체를 직접 다루는 것보다 EasyInjector 사용을 권장합니다).

## 사용법

`Launcher.bat`을 더블클릭 → `Menu.ps1` 대화형 메뉴가 뜹니다.

- 저장된 항목은 번호만 누르면 바로 실행됩니다.
- **위빙은 방식과 무관하게 자동으로 켜집니다.** 안 켜지면 `Ctrl + O`로 직접 토글할 수 있습니다.
  - **특정 게임이 시작하자마자 크래시**하면(`DXGI_ERROR_INVALID_CALL` — GameBridge와 geo-11의
    `d3d11.dll`이 같은 순간에 스왑체인을 후킹하는 경우), `profiles.json`의 해당 항목에
    `"weaveOffAtStart": true`를 추가하세요. 그러면 그 항목만 위빙이 꺼진 채로 시작하고
    화면이 뜬 뒤 `Ctrl + O`로 켜면 됩니다.
  - 게임 하나에서 관찰된 증상이라 전체 기본값이 아니라 **항목별 예외**로 두었습니다.
- **UEVR 게임(방식 3)을 할 때**: 등록된 SteamVR 항목을 고르면 주입 후 대기 상태가 됩니다. 그 뒤
  **게임을 실행하고 UEVR EasyInjector로 주입**하면 SteamVR이 자동으로 뜨고, 게임을 끝내면 자동
  정리됩니다. 게임을 새로 추가 등록할 필요는 없습니다.
- **A) 새 항목 추가**: 변환 방식(1/2/3) 선택 → 게임 실행 파일 선택(파일 탐색기) → 실제로
  화면에서 위빙/아이트래킹이 됐는지 **직접 보고 y/n으로 확인**해야 저장됩니다(exit code만으로는
  실제 3D 동작 여부를 알 수 없기 때문). Steam 라이브러리 안의 게임이면 `steamapps\appmanifest_*.acf`를
  로컬에서 스캔해서 AppID를 자동으로 찾아 등록하므로, 이후에는 메뉴 번호 선택만으로 Steam AppID를
  통해 바로 실행됩니다. 못 찾으면 "주입 후 게임을 직접 실행 → 종료 감지 → 자동 정리"(watch 모드)로
  등록됩니다.
- **P) 교정 매개변수(동공거리) 설정 [50-80]**: 입체감의 세기를 조절합니다. Lenovo 트레이 메뉴의
  "교정 매개변수"와 같은 값이지만, 트레이 UI가 막아둔 76~80 구간까지 쓸 수 있습니다 (아래 참조).
- **D) 항목 삭제**, **M) 설정 저장 위치 변경** (포터블 - 폴더째로 옮겨도 동작).
- 게임 내에서 오버레이(Ctrl+L)로 조정한 깊이/팝아웃 값은 세션 종료 시 자동으로 프로파일에
  저장되어 다음 실행에 이어집니다(SyncBack).

## 교정 매개변수(동공거리)가 55~75가 아니라 50~80인 이유

Lenovo 트레이(`BOE3DServiceTray.exe`)의 "교정 매개변수" 다이얼로그는 55~75만 고를 수 있지만,
**이 제한은 트레이 UI에만 존재합니다.** 실제 값 전달 경로는 이렇습니다:

```
트레이 UI (Nuitka로 컴파일된 Python + PySide6)          55~75  <- UI 전용 제한
  └ BOE_ET_setPupillaryDistance (Runtime_BOE_18NBSDK_ETSP.dll)   maxss 50.0f / minss 80.0f
      └ 네임드 파이프 \\.\pipe\boe3dservicepipe  ("setPupillary:%f")
          └ Runtime_Service.exe (BOE3DService, LocalService)      50.0f / 80.0f 로 강제
              └ C:\ProgramData\RuntimeService\config.txt          pupillaryvalue=...
                  └ 게임 내 Runtime_BOE_18NBSDK_ETDX.dll          동일한 50~80 클램프 후 인터레이싱
```

`55.0f`/`75.0f` 상수는 네 개의 네이티브 바이너리 어디에도 없습니다 — SDK와 서비스는 처음부터
50~80을 받도록 만들어져 있고, 트레이 UI만 그보다 좁게 잡아둔 것입니다. 그래서 `P)` 메뉴는
Lenovo 파일을 패치하지 않고 **트레이가 하는 것과 똑같이** 이미 설치된
`Runtime_BOE_18NBSDK_ETSP.dll`을 호출합니다 (`BOE_ET_initET(logPath, 0, 0)` →
`BOE_ET_setPupillaryDistance(값)`). 관리자 권한도 필요 없습니다.

- **80이 하드 실링입니다.** 90을 넣어도 서비스가 80으로 잘라버리는 것을 실측 확인했습니다
  (2026-07-21). 그 이상은 `Runtime_Service.exe` + `ETSP.dll` + `ETDX.dll` 세 곳의 `0x42A00000`
  (80.0f) 상수를 패치해야 하는데, 코드 서명이 깨지고 Lenovo 업데이트 시 원복되므로 하지 않습니다.
- 값은 서비스가 `config.txt`에 즉시 기록하므로 재부팅/게임 실행과 무관하게 유지됩니다.

**주의 — `Alt + Numpad(+/-)` 핫키를 누르면 75로 되돌아갑니다 (실측 확인, 2026-07-21).**
80으로 설정한 뒤 이 핫키를 누르자 `config.txt`가 즉시 `75.000000`으로 덮어써졌습니다. 80에서 한
스텝 내려간 것이 아니라 **정확히 75** — 트레이(`BOE3DServiceTray.exe`)의 Python 코드가 자기
상한으로 클램프한 값을 그대로 다시 쓰기 때문입니다. 이 핫키는 pynput `GlobalHotKeys`로 등록된
전역 핫키라 게임 안에서도 동일하게 동작합니다.

- 76~80을 유지하려면 **`Alt + Numpad(+/-)`를 쓰지 말고** 조절은 `P)` 메뉴로만 하세요.
  (고스팅 조정용으로 이 핫키를 안내하는 문구가 `GameInjector.Inject`와 `--help`에 남아 있는데,
  그건 55~75 범위 안에서 쓸 때의 이야기입니다.)
- Lenovo 트레이의 "교정 매개변수" 창에 **`보정 매개변수 조정 단축키(Alt + / Alt -)` 체크박스**가
  있습니다. 이걸 꺼두면 실수로 되돌아가는 것을 막을 수 있을 것으로 보이나, 아직 실측 확인은
  하지 않았습니다. 창을 열고 확인을 누르는 행위 자체가 75로 되돌릴 수 있으니, 껐다면 `P)`로
  80을 다시 설정하세요.

## 알려진 비호환 사례

모든 64비트 게임이 되는 건 아닙니다. 아래는 실측으로 확인된 예외:

- **Diablo IV**: 주입한 `dxgi.dll`이 물리적으로 폴더에 있어도 **전혀 로드되지 않음**
  (`ReShade.log`가 아예 생성 안 됨, 크래시도 없음 — 그냥 무시됨). DX12 + NVIDIA Streamline +
  자체 하드닝된 로더(`diablo_iv_loader.dll`)가 "exe 옆의 가짜 dxgi.dll을 먼저 로드하는"
  전통적 기법 자체를 막는 것으로 추정됨. 온라인 상시연결 + 자체 안티치트(Warden)가 있는
  라이브서비스 게임이라 더 침투적인 우회는 시도하지 않기로 함.
- **Steel Rats**: 통제된 A/B 테스트로 확인 — 주입 없이 Steam AppID로 실행하면 정상, 주입
  후 실행하면 **즉시 크래시**(`0xc0000005`, 게임 자신의 모듈 안, 극초반 오프셋에서 매번 동일).
  `dxgi.dll` 프록시 자체와 이 게임(UE 4.19.2)의 초기화 방식이 근본적으로 충돌하는 것으로 결론.

**일반 결론**: 64비트 게임이면서 Diablo IV처럼 안티치트/하드닝된 로더로 dxgi.dll 프록시
자체를 막는 특수 케이스가 아니라면 SuperDepth3D 방식으로 지원 가능한 것으로 본다. Geo-11
(3DMigoto)이나 VRto3D(UEVR+SteamVR)로 이미 SBS 출력이 되는 경우도 동일한 GameBridge
주입으로 위빙+아이트래킹 적용이 가능하다.

## 코드 구성

- `LenovoPaths.cs` — Lenovo 설치 경로 탐색 (Game Engine, GameDll, Config, 라이브 Hotkey.ini).
- `GameProfile.cs` / `ProfileStore.cs` — 프로파일 모델과 우리 자체 설정 저장소
  (`%LocalAppData%\CustomGameBridgeLauncher\Profiles\<key>`, Lenovo의 `%ProgramData%\Lenovo_3DDir`와
  완전히 분리 — Lenovo의 자체 백그라운드 스캔 스레드가 건드리지 못하게).
- `GameInjector.cs` — Lenovo `GameEngine.Common.UtilityTool.CopyGameFiles`/`RemoveGameFiles`를
  포팅한 핵심 주입/정리 로직. 32비트 전용 경로(`InjectFor32Bit`)와 세션 종료 시 깊이/팝아웃
  값을 되가져오는 `SyncBack`도 포함.
- `GameLauncher.cs` — 프로세스 실행/종료 대기 (WMI 기반, Steam으로 실행된 게임처럼 자식
  프로세스가 아닌 경우도 감지).
- `GameEngineService.cs` — `GameEngine.exe` 자동 기동 (Lenovo 자체의 최초 스캔 스레드와의
  경쟁 상태를 피하기 위한 안전 대기 포함).
- `PeArchitecture.cs` — PE 헤더로 32/64비트 판별.
- `ThirdPartyPayload32.cs` — 사용자 제공 32비트 `ReShade32.dll` + `srReshade` addon 경로.
- `Menu.ps1` / `Launcher.bat` — 셀프서비스 대화형 메뉴 (Claude 개입 없이 사용자 혼자 운용).
  `P)`(동공거리)는 `dotnet build` 없이 PowerShell에서 Lenovo SDK를 직접 P/Invoke합니다.
- `LENOVO_3D_INTERNALS.md` — 아이트래킹/위빙 조절값 리버싱 노트 (호출 체인, 주소, 클램프 위치,
  Lenovo 자체 튜닝값 전수 조사, 시도했다가 되돌린 것들).
- `SUPPORTED_GAMES_DEPTH3D.md` — [Depth3D](https://github.com/BlueSkyDefender/Depth3D)
  프로젝트(Lenovo `SuperDepth3D.fx`와 같은 계열 셰이더)가 자체 튜닝값을 가진 869개 게임 목록과,
  그중 확정적으로 Lenovo 파라미터에 매핑 가능한 값들 정리.

## 빌드

```
dotnet build
```

`Menu.ps1`은 `bin\Debug\net8.0\CustomGameBridgeLauncher.exe`를 실행합니다.
