# puppy-dalgona

Puppy Dalgona(댕댕이 달고나). 맥 화면 위 투명 오버레이에 눈·트리·눈사람·강아지를 그리는 메뉴바 앱. Swift + SpriteKit, Xcode 프로젝트 없이 `swiftc`로 빌드한다.

## 구조

| 경로 | 용도 |
|------|------|
| `Sources/PuppyDalgona/` | 앱 코드. `main.swift`(패널·메뉴), `SnowScene.swift`(눈·창·마우스), `Dog.swift`, `Toys.swift`, `Art.swift` |
| `art/source/` | 받은 원본 스프라이트 시트. 공개하지 않아서 `.gitignore`에 있다. 로컬에만 있으니 따로 백업한다 |
| `scripts/slice_art.py` | 시트를 잘라 크기·색·기준점을 맞춰 `Resources/`에 저장 |
| `docs/` | README용 GIF(앱 녹화에서 자른 것)와 다운로드 버튼 |
| `Resources/` | 앱에 들어가는 PNG와 기준점 JSON (스크립트 산출물) |

## 실행

```sh
uv run scripts/slice_art.py export   # 그림을 바꿨을 때
scripts/build.sh                     # build/Puppy Dalgona.app, build/puppy-dalgona.zip
pkill -x PuppyDalgona; open "build/Puppy Dalgona.app"
```

## 규칙

- 그림 크기·위치는 `Resources/`를 손으로 고치지 않고 `slice_art.py`의 표를 고쳐 다시 내보낸다.
- 권한(손쉬운 사용·화면 기록)이 필요한 API는 쓰지 않는다. 네트워크도 쓰지 않는다.
- CPU가 기준이다. 아무것도 안 움직이면 4fps, 창 목록은 1~2초에 한 번만 읽는다.
- 커밋 작성자는 저장소 로컬 설정(noreply 이메일)을 쓴다.
