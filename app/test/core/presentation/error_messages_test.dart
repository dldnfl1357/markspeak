import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_voice/core/presentation/error_messages.dart';
import 'package:markdown_voice/features/documents/domain/document_failure.dart';

void main() {
  test('normalized TTS failures provide actionable Korean guidance', () {
    expect(
      speechFailureMessage('voice_data_missing'),
      '선택한 언어의 음성 데이터가 없어요. 기기 TTS 설정에서 오프라인 음성을 다운로드해 주세요.',
    );
    expect(
      speechFailureMessage('speech_network_unavailable'),
      '이 음성은 오프라인에서 재생되지 않았어요. 다운로드된 음성을 선택해 주세요.',
    );
    expect(
      speechFailureMessage('speech_output_failed'),
      '음성을 출력하지 못했어요. 기기 오디오 상태를 확인해 주세요.',
    );
    expect(
      speechFailureMessage('speech_service_unavailable'),
      '기기 음성 서비스가 발화를 처리하지 못했어요. TTS 설정을 확인한 뒤 다시 시도해 주세요.',
    );
    expect(
      speechFailureMessage('speech_synthesis_failed'),
      '현재 구간을 음성으로 만들지 못했어요. 다른 음성으로 다시 시도해 주세요.',
    );
    expect(
      speechFailureMessage('speech_request_invalid'),
      '현재 구간을 음성 서비스에 요청하지 못했어요. 다시 시도해 주세요.',
    );
    expect(
      speechFailureMessage('stop_failed'),
      '음성 재생을 중지하지 못했어요. 잠시 후 읽기 설정을 다시 적용해 주세요.',
    );
    expect(
      speechFailureMessage('unknown_failure'),
      '음성 엔진이 응답하지 않아요. 기기 TTS 설정을 확인한 뒤 다시 시도해 주세요.',
    );
  });

  test('corrupt internal copies explain the recovery action', () {
    expect(
      documentFailureMessage(const CorruptDocumentCopyFailure()),
      '앱에 저장된 문서가 손상됐어요. 목록에서 삭제한 뒤 원본 파일을 다시 가져와 주세요.',
    );
  });
}
