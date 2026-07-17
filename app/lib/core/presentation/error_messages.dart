import '../../features/documents/domain/document_failure.dart';

String documentFailureMessage(Object error) {
  return switch (error) {
    UnsupportedDocumentFailure() => 'Markdown 파일(.md, .markdown)만 가져올 수 있어요.',
    DocumentTooLargeFailure(:final maximumBytes, :final actualBytes) =>
      '파일이 너무 커요. 최대 ${formatFileSize(maximumBytes)}까지 지원하며, '
          '선택한 파일은 ${formatFileSize(actualBytes)}예요.',
    InvalidDocumentEncodingFailure() =>
      'UTF-8로 저장된 Markdown 파일만 지원해요. 파일 인코딩을 바꾼 뒤 다시 시도해 주세요.',
    InvalidDocumentContentFailure() => '이 파일에는 읽을 수 없는 바이너리 데이터가 포함되어 있어요.',
    DocumentNotFoundFailure() => '문서를 찾을 수 없어요. 목록을 새로고침해 주세요.',
    CorruptDocumentCopyFailure() =>
      '앱에 저장된 문서가 손상됐어요. 목록에서 삭제한 뒤 원본 파일을 다시 가져와 주세요.',
    DocumentPickerFailure() => '파일 선택기를 열지 못했어요. 잠시 후 다시 시도해 주세요.',
    DocumentStorageFailure() => '기기 저장소 작업에 실패했어요. 여유 공간을 확인해 주세요.',
    _ => '문서를 처리하지 못했어요. 다시 시도해 주세요.',
  };
}

String readerFailureMessage(Object error) {
  if (error is DocumentFailure) {
    return documentFailureMessage(error);
  }
  return '문서를 여는 중 문제가 생겼어요. 목록으로 돌아가 다시 시도해 주세요.';
}

String speechFailureMessage(String? code) {
  return switch (code) {
    'voice_unavailable' ||
    'voices_unavailable' => '선택한 음성을 사용할 수 없어요. 기기 음성 설정을 확인해 주세요.',
    'voice_data_missing' =>
      '선택한 언어의 음성 데이터가 없어요. 기기 TTS 설정에서 오프라인 음성을 다운로드해 주세요.',
    'configuration_failed' => '음성 설정을 적용하지 못했어요. 다른 음성을 선택해 주세요.',
    'speech_network_unavailable' =>
      '이 음성은 오프라인에서 재생되지 않았어요. 다운로드된 음성을 선택해 주세요.',
    'speech_output_failed' => '음성을 출력하지 못했어요. 기기 오디오 상태를 확인해 주세요.',
    'speech_service_unavailable' =>
      '기기 음성 서비스가 발화를 처리하지 못했어요. TTS 설정을 확인한 뒤 다시 시도해 주세요.',
    'speech_synthesis_failed' => '현재 구간을 음성으로 만들지 못했어요. 다른 음성으로 다시 시도해 주세요.',
    'speech_request_invalid' => '현재 구간을 음성 서비스에 요청하지 못했어요. 다시 시도해 주세요.',
    'progress_save_failed' => '재생 위치를 저장하지 못해 멈췄어요. 저장 공간을 확인한 뒤 다시 시도해 주세요.',
    'settings_save_failed' => '설정은 적용했지만 다음 실행을 위해 저장하지 못했어요.',
    'document_compile_failed' => '읽을 문장을 다시 만드는 데 실패했어요.',
    'stop_failed' => '음성 재생을 중지하지 못했어요. 잠시 후 읽기 설정을 다시 적용해 주세요.',
    null => '음성 재생에 문제가 생겼어요. 다시 시도해 주세요.',
    _ => '음성 엔진이 응답하지 않아요. 기기 TTS 설정을 확인한 뒤 다시 시도해 주세요.',
  };
}

String formatFileSize(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  final kibibytes = bytes / 1024;
  if (kibibytes < 1024) {
    return '${kibibytes.toStringAsFixed(kibibytes >= 10 ? 0 : 1)} KiB';
  }
  final mebibytes = kibibytes / 1024;
  return '${mebibytes.toStringAsFixed(mebibytes >= 10 ? 0 : 1)} MiB';
}
