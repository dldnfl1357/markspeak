sealed class DocumentFailure implements Exception {
  const DocumentFailure({
    required this.code,
    required this.messageKey,
    required this.retryable,
  });

  final String code;
  final String messageKey;
  final bool retryable;

  @override
  String toString() => 'DocumentFailure($code)';
}

final class UnsupportedDocumentFailure extends DocumentFailure {
  const UnsupportedDocumentFailure()
    : super(
        code: 'unsupported_document',
        messageKey: 'document_error_unsupported',
        retryable: false,
      );
}

final class DocumentTooLargeFailure extends DocumentFailure {
  const DocumentTooLargeFailure({
    required this.maximumBytes,
    required this.actualBytes,
  }) : super(
         code: 'document_too_large',
         messageKey: 'document_error_too_large',
         retryable: false,
       );

  final int maximumBytes;
  final int actualBytes;
}

final class InvalidDocumentEncodingFailure extends DocumentFailure {
  const InvalidDocumentEncodingFailure()
    : super(
        code: 'invalid_document_encoding',
        messageKey: 'document_error_utf8_required',
        retryable: false,
      );
}

final class InvalidDocumentContentFailure extends DocumentFailure {
  const InvalidDocumentContentFailure()
    : super(
        code: 'invalid_document_content',
        messageKey: 'document_error_invalid_content',
        retryable: false,
      );
}

final class DocumentNotFoundFailure extends DocumentFailure {
  const DocumentNotFoundFailure()
    : super(
        code: 'document_not_found',
        messageKey: 'document_error_not_found',
        retryable: false,
      );
}

final class CorruptDocumentCopyFailure extends DocumentFailure {
  const CorruptDocumentCopyFailure()
    : super(
        code: 'corrupt_document_copy',
        messageKey: 'document_error_corrupt_copy',
        retryable: false,
      );
}

final class DocumentPickerFailure extends DocumentFailure {
  const DocumentPickerFailure()
    : super(
        code: 'document_picker_failed',
        messageKey: 'document_error_picker_failed',
        retryable: true,
      );
}

final class DocumentStorageFailure extends DocumentFailure {
  const DocumentStorageFailure(this.operationCode)
    : super(
        code: operationCode,
        messageKey: 'document_error_storage_failed',
        retryable: true,
      );

  final String operationCode;
}
