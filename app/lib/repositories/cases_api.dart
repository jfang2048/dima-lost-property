import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../models/records.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class CasesApi {
  CasesApi(this._client, this._base, {this._onUnauthorized});

  final http.Client _client;
  final Uri _base;
  final void Function(String)? _onUnauthorized;

  Uri _uri(String path, [Map<String, String>? query]) => _base.replace(
    path: '${_base.path.replaceFirst(RegExp(r'/$'), '')}$path',
    queryParameters: query,
  );

  Map<String, String> _headers(String? token) => {
    if (token != null) 'Authorization': 'Bearer $token',
    'Accept': 'application/json',
  };

  Future<http.Response> _checked(
    Future<http.Response> response, {
    String? token,
  }) async {
    try {
      final result = await response.timeout(const Duration(seconds: 25));
      if (result.statusCode >= 200 && result.statusCode < 300) return result;
      if (result.statusCode == 401 && token != null) {
        _onUnauthorized?.call(token);
      }
      String? detail;
      try {
        final body = jsonDecode(utf8.decode(result.bodyBytes));
        if (body is Json && body['detail'] is String) {
          detail = body['detail'] as String;
        }
      } on FormatException {
        // A proxy can return an HTML error page.
      }
      throw ApiException(
        detail ??
            (result.statusCode == 422
                ? 'Check the form inputs.'
                : 'The server could not complete the request.'),
        statusCode: result.statusCode,
      );
    } on TimeoutException {
      throw const ApiException(
        'The request timed out. Refresh to check whether changes were saved.',
      );
    } on http.ClientException {
      throw const ApiException(
        'Could not reach the server. Check your connection and try again.',
      );
    }
  }

  Future<dynamic> _get(
    String path,
    String token, [
    Map<String, String>? query,
  ]) async {
    final response = await _checked(
      _client.get(_uri(path, query), headers: _headers(token)),
      token: token,
    );
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<dynamic> _post(String path, {String? token, Json? body}) async {
    final response = await _checked(
      _client.post(
        _uri(path),
        headers: {..._headers(token), 'Content-Type': 'application/json'},
        body: body == null ? null : jsonEncode(body),
      ),
      token: token,
    );
    return response.bodyBytes.isEmpty
        ? null
        : jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<Session> login(String email, String password) async =>
      Session.fromJson(
        await _post('/auth/login', body: {'email': email, 'password': password})
            as Json,
      );

  Future<void> logout(String token) async {
    await _post('/auth/logout', token: token);
  }

  Future<List<Journey>> journeys(String token) async =>
      (await _get('/journeys', token) as List)
          .map((item) => Journey.fromJson(item as Json))
          .toList(growable: false);

  Future<TransitSource> transitSource(String token) async =>
      TransitSource.fromJson((await _get('/transit/source', token)) as Json);

  Future<List<String>> storageLocations(String token) async =>
      (await _get('/storage-locations', token) as List).cast<String>();

  Future<List<LostReport>> reports(
    String token, {
    String query = '',
    String status = '',
  }) async =>
      (await _get('/reports', token, {
            if (query.isNotEmpty) 'q': query,
            if (status.isNotEmpty) 'status': status,
          }) as List)
          .map((item) => LostReport.fromJson(item as Json))
          .toList(growable: false);

  Future<LostReport> report(String token, String id) async =>
      LostReport.fromJson(await _get('/reports/$id', token) as Json);

  Future<void> addReport(String token, LossDraft draft) async {
    await _post('/reports', token: token, body: draft.toJson());
  }

  Future<void> correctReport(String token, String id, Json correction) async {
    await _checked(
      _client.patch(
        _uri('/reports/$id'),
        headers: {..._headers(token), 'Content-Type': 'application/json'},
        body: jsonEncode(correction),
      ),
      token: token,
    );
  }

  Future<List<FoundItem>> items(
    String token, {
    String query = '',
    String category = '',
  }) async =>
      (await _get('/items', token, {
            if (query.isNotEmpty) 'q': query,
            if (category.isNotEmpty) 'category': category,
          }) as List)
          .map((item) => FoundItem.fromJson(item as Json))
          .toList(growable: false);

  Future<FoundItem> item(String token, String id) async =>
      FoundItem.fromJson(await _get('/items/$id', token) as Json);

  Future<Uint8List> photo(String token, String id) async => (await _checked(
    _client.get(_uri('/items/$id/photo'), headers: _headers(token)),
    token: token,
  )).bodyBytes;

  Future<void> addItem(String token, FindDraft draft, Uint8List photo) async {
    final request = http.MultipartRequest('POST', _uri('/items'))
      ..headers.addAll(_headers(token))
      ..fields.addAll(draft.toFields())
      ..files.add(
        http.MultipartFile.fromBytes(
          'photo',
          photo,
          filename: 'photo.jpg',
          contentType: MediaType('image', 'jpeg'),
        ),
      );
    await _checked(
      _client.send(request).then(http.Response.fromStream),
      token: token,
    );
  }

  Future<List<Candidate>> candidates(String token, String reportId) async =>
      (await _get('/reports/$reportId/matches', token) as List)
          .map((item) => Candidate.fromJson(item as Json))
          .toList(growable: false);

  Future<void> addCandidate(
    String token,
    String reportId,
    String itemId,
  ) async {
    await _post(
      '/reports/$reportId/matches',
      token: token,
      body: {'found_item_id': itemId},
    );
  }

  Future<void> candidateAction(String token, String id, Json body) async {
    await _post('/matches/$id/actions', token: token, body: body);
  }
}
