# MarkSpeak 앱 아이콘

`app-icon-1024.png`은 store와 iOS용 불투명 RGB 원본이다. 앱 아이콘은 문서의 읽기 선이 음성 파동으로 이어지는 MarkSpeak의 핵심 흐름을 글자 없이 표현한다.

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

생성기는 iOS AppIcon 전체 크기, Android legacy/round raster와 store 원본을 함께 갱신한다. Android adaptive와 Android 13 monochrome layer는 같은 108dp 좌표를 사용하는 `ic_launcher_foreground.xml`, `ic_launcher_monochrome.xml`이 기준이다. 주요 도형은 Android 66dp 안전 영역 안에 둔다.
