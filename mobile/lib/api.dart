import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => message;
}

class Api {
  Api() {
    _client.connectionTimeout = const Duration(seconds: 10);
  }

  static Api instance = Api();

  static const _override = String.fromEnvironment('API_BASE_URL');
  // The Android emulator reaches the host machine on 10.0.2.2; the iOS simulator on localhost.
  static final String baseUrl = _override.isNotEmpty
      ? _override
      : (Platform.isAndroid ? 'http://10.0.2.2:5133/api' : 'http://localhost:5133/api');

  /// The server itself, for pages it serves outside the API, like invoices.
  static final String origin = baseUrl.replaceFirst(RegExp(r'/api/?$'), '');

  final HttpClient _client = HttpClient();
  String? token;

  /// Goes up after every successful change, so screens showing that data can reload themselves.
  final changes = ValueNotifier<int>(0);

  /// Called when the server no longer accepts this device's session.
  VoidCallback? onSignedOut;

  Future<void> loadToken() async {
    token = (await SharedPreferences.getInstance()).getString('token');
  }

  Future<void> saveToken(String? value) async {
    token = value;
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove('token');
    } else {
      await prefs.setString('token', value);
    }
  }

  Future<dynamic> get(String path) => _send('GET', path);

  /// [quiet] changes do not make other screens reload.
  Future<dynamic> post(String path, [Object? body, bool quiet = false]) => _send('POST', path, body, quiet);
  Future<dynamic> put(String path, Object? body) => _send('PUT', path, body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<String> upload(File file) async {
    const boundary = '----goschool';
    final name = file.uri.pathSegments.last;
    final request = await _client.postUrl(Uri.parse('$baseUrl/uploads'));
    _authorize(request);
    request.headers.set(HttpHeaders.contentTypeHeader, 'multipart/form-data; boundary=$boundary');
    request.add(utf8.encode('--$boundary\r\nContent-Disposition: form-data; name="file"; filename="$name"\r\n'
        'Content-Type: application/octet-stream\r\n\r\n'));
    request.add(await file.readAsBytes());
    request.add(utf8.encode('\r\n--$boundary--\r\n'));
    final json = await request.close().then(_read).timeout(const Duration(seconds: 60));
    return json['url'] as String;
  }

  Future<dynamic> _send(String method, String path, [Object? body, bool quiet = false]) async {
    Future<dynamic> exchange() async {
      final request = await _client.openUrl(method, Uri.parse('$baseUrl$path'));
      _authorize(request);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      return _read(await request.close());
    }

    final json = await exchange().timeout(const Duration(seconds: 20));
    if (method != 'GET' && !quiet) changes.value++;
    return json;
  }

  void _authorize(HttpClientRequest request) {
    if (token != null) request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
  }

  Future<dynamic> _read(HttpClientResponse response) async {
    final text = await utf8.decodeStream(response);
    final json = _decode(text);
    if (response.statusCode >= 200 && response.statusCode < 300) return json;
    if (response.statusCode == 401 && token != null) {
      await saveToken(null);
      onSignedOut?.call();
      throw ApiException(401, 'Session expired. Please log in again.');
    }
    throw ApiException(response.statusCode, _message(json));
  }

  static dynamic _decode(String text) {
    if (text.isEmpty) return <String, dynamic>{};
    try {
      return jsonDecode(text);
    } on FormatException {
      return <String, dynamic>{}; // an HTML error page from a proxy, for example
    }
  }

  static String _message(dynamic json) {
    if (json is Map) {
      if (json['message'] != null) return json['message'].toString();
      final errors = json['errors'];
      if (errors is Map && errors.isNotEmpty) return errors.values.expand((v) => v is List ? v : [v]).join('\n');
    }
    return 'Request failed';
  }
}
