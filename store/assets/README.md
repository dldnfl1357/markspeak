# MarkSpeak 스토어 그래픽

앱 아이콘은 문서의 읽기 선이 음성 파동으로 이어지는 MarkSpeak의 핵심 흐름을 글자 없이 표현한다.

- `app-icon-1024.png`: App Store와 iOS catalog용 1024×1024 불투명 sRGB RGB 원본
- `google-play-icon-512.png`: Google Play listing용 512×512 sRGB RGBA 원본. alpha 채널은 유지하되 모든 픽셀을 불투명하게 채우고, Play가 적용할 corner mask와 shadow를 미리 그리지 않는다.
- `google-play-feature-graphic-1024x500.png`: Google Play listing용 1024×500 불투명 sRGB RGB feature graphic 후보. 글자 없이 문서 구조가 음성으로 전환되는 흐름을 보여 준다.

색상:

- 배경: `#4056A1`
- 문서: `#FCFCFF`
- 읽기 선: `#26336E`
- 음성 강조: `#FFC857`

플랫폼 자산은 외부 패키지 없이 macOS CoreGraphics로 생성한다.

```bash
swift scripts/generate-app-icons.swift
ruby scripts/test-app-icon-assets.rb
swift scripts/generate-store-graphics.swift
ruby scripts/test-store-graphics.rb
```

생성기는 iOS AppIcon 전체 크기, Android legacy/round raster와 두 store 원본을 함께 갱신한다. Android adaptive와 Android 13 monochrome layer는 같은 108dp 좌표를 사용하는 `ic_launcher_foreground.xml`, `ic_launcher_monochrome.xml`이 기준이다. 주요 도형은 Android 66dp 안전 영역 안에 둔다.

Google Play 자산은 [공식 preview asset 요구사항](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en)의 32-bit PNG, 512×512, 1024KB 이하 계약과 [icon design specification](https://developer.android.com/distribute/google-play/resources/icon-design-specifications)의 full-square·dynamic mask·no drop shadow 지침을 따른다.

Feature graphic 생성기는 외부 이미지나 font 없이 1024×500 full-bleed 배경과 중앙 도형을 그린다. 계약 검사는 24-bit PNG, alpha 없음, sRGB, 중앙 `128...896 × 64...436` safe area와 1MiB 저장소 예산을 확인한다. 파일은 자동 계약과 원본 육안 검토를 통과한 후보이며 실제 Play Console preview 확인 전에는 제출 승인 자산으로 보지 않는다.
