import 'package:flutter/material.dart';

final class PrivacyAndSupportPage extends StatelessWidget {
  const PrivacyAndSupportPage({super.key});

  static const supportUrl = 'https://github.com/dldnfl1357/markspeak/issues';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('개인정보 및 지원')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MarkSpeak 개인정보처리 안내',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'MarkSpeak는 계정, 광고, 분석 SDK, 자체 서버를 사용하지 '
                    '않습니다. 개발자는 앱에서 사용자 데이터를 수집하거나 '
                    '전송하지 않습니다.',
                  ),
                  const SizedBox(height: 28),
                  const _PolicySection(
                    title: '선택한 문서',
                    body:
                        '사용자가 시스템 파일 선택기에서 명시적으로 고른 '
                        'Markdown 파일만 앱 전용 저장소로 복사합니다. 파일 내용, '
                        '표시 이름, 가져온 시각, 재생 위치와 읽기 설정은 기기에 '
                        '보관됩니다. 앱에서 문서를 삭제하면 앱 내부 복사본과 '
                        '재생 위치만 삭제하며 외부 원본은 수정하거나 삭제하지 '
                        '않습니다.',
                  ),
                  const _PolicySection(
                    title: '음성 재생',
                    body:
                        '읽을 문장은 기기에 설정된 운영체제 TTS 엔진으로 '
                        '전달됩니다. MarkSpeak는 클라우드 TTS 서비스에 연결하지 '
                        '않습니다. 음성 데이터 다운로드와 설치된 TTS 엔진의 '
                        '동작에는 운영체제 및 해당 엔진 제공자의 정책이 적용될 '
                        '수 있습니다.',
                  ),
                  const _PolicySection(
                    title: '네트워크와 백업',
                    body:
                        '앱은 문서나 재생 기록을 개발자 서버, 광고 또는 분석 '
                        '서비스로 보내지 않습니다. 사용자가 선택한 파일 제공자와 '
                        '운영체제의 기기 백업 기능은 사용자의 플랫폼 설정에 따라 '
                        '앱 밖에서 별도로 동작할 수 있습니다.',
                  ),
                  const _PolicySection(
                    title: '보관과 삭제',
                    body:
                        '가져온 문서와 재생 정보는 사용자가 앱에서 삭제하거나 '
                        '앱을 제거할 때까지 기기에 남습니다. 운영체제가 만든 '
                        '백업 사본의 보관과 삭제에는 플랫폼 계정의 백업 정책이 '
                        '적용됩니다.',
                  ),
                  const _PolicySection(
                    title: '지원 및 개인정보 문의',
                    body:
                        '아래 공개 이슈 페이지에서 문의할 수 있습니다. 공개 '
                        '문의에 문서 본문, 파일명, 전체 경로, 서명 키 또는 계정 '
                        '자격 증명을 첨부하지 마세요.',
                  ),
                  Semantics(
                    label: 'MarkSpeak 공개 지원 주소',
                    child: const SelectableText(supportUrl),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    '시행일: 2026년 7월 17일',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _PolicySection extends StatelessWidget {
  const _PolicySection({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          const SizedBox(height: 8),
          Text(body),
        ],
      ),
    );
  }
}
