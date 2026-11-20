import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../api.dart';
import 'assistant_models.dart';

/// The assistant API. Requests return drafts only; nothing is saved.
abstract interface class AssistantClient {
  Future<AssistantCapabilities> capabilities();

  /// Sends either a transcript or a WAV clip.
  Future<AssistantResult> interpret(String requestId, AssistantContext context,
      {String? transcript, Uint8List? wav, String? action});

  /// Answers a clinic-data question for the patient the doctor picked. The model is not called.
  Future<AssistantResult> answer(String requestId, Map<String, Object?> question, String patientId);
}

class ApiAssistantClient implements AssistantClient {
  ApiAssistantClient(this.api);

  final ClinicApi api;

  // The server waits up to 15 seconds for the model; allow for the upload too.
  static const _timeout = Duration(seconds: 35);

  @override
  Future<AssistantCapabilities> capabilities() async =>
      AssistantCapabilities.fromJson(await api.request('GET', '/api/assistant/capabilities') as Map);

  @override
  Future<AssistantResult> answer(String requestId, Map<String, Object?> question, String patientId) async =>
      AssistantResult.fromJson(await api.request('POST', '/api/assistant/answers',
          body: {'requestId': requestId, 'question': question, 'patientId': patientId}) as Map);

  @override
  Future<AssistantResult> interpret(String requestId, AssistantContext context,
      {String? transcript, Uint8List? wav, String? action}) async {
    final request = {
      'requestId': requestId,
      if (transcript != null) 'transcript': transcript,
      'context': context.toJson(),
      if (action != null) 'action': action,
    };
    if (wav == null) {
      return AssistantResult.fromJson(
          await api.request('POST', '/api/assistant/drafts', body: request, timeout: _timeout) as Map);
    }
    return AssistantResult.fromJson(await api.multipart('/api/assistant/drafts/audio', [
      http.MultipartFile.fromBytes('audio', wav, filename: 'request.wav', contentType: MediaType('audio', 'wav')),
      http.MultipartFile.fromString('request', jsonEncode(request),
          filename: 'request.json', contentType: MediaType('application', 'json')),
    ], timeout: _timeout) as Map);
  }
}
