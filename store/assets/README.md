# MarkSpeak 앱 아이콘

앱 아이콘은 문서의 읽기 선이 음성 파동으로 이어지는 MarkSpeak의 핵심 흐름을 글자 없이 표현한다.

- `app-icon-1024.png`: App Store와 iOS catalog용 1024×1024 불투명 sRGB RGB 원본
- `google-play-icon-512.png`: Google Play listing용 512×512 sRGB RGBA 원본. alpha 채널은 유지하되 모든 픽셀을 불투명하게 채우고, Play가 적용할 corner mask와 shadow를 미리 그리지 않는다.

색상:

- 배경: `#4056A1`
- 문서: `#FCFCFF`
- 읽기 선: `#26336E`
- 음성 강조: `#FFC857`

플랫폼 자산은 외부 패키지 없이 macOS CoreGraphics로 생성한다.

```bash
swift scripts/generate-app-icons.swift
ruby scripts/test-app-icon-assets.rb
```

생성기는 iOS AppIcon 전체 크기, Android legacy/round raster와 두 store 원본을 함께 갱신한다. Android adaptive와 Android 13 monochrome layer는 같은 108dp 좌표를 사용하는 `ic_launcher_foreground.xml`, `ic_launcher_monochrome.xml`이 기준이다. 주요 도형은 Android 66dp 안전 영역 안에 둔다.

Google Play 자산은 [공식 preview asset 요구사항](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en)의 32-bit PNG, 512×512, 1024KB 이하 계약과 [icon design specification](https://developer.android.com/distribute/google-play/resources/icon-design-specifications)의 full-square·dynamic mask·no drop shadow 지침을 따른다.
