import 'dart:convert';
import 'package:http/http.dart' as http;

class CameraApiConfig {
  static const String apiBase = "https://camera.pridecons.com/api/v1";
  static const String playBase = "https://camera.pridecons.com";
}

class ApiCamera {
  final String id;
  final String name;
  final String playUrl;
  final String startUrl;
  final String stopUrl;

  ApiCamera({
    required this.id,
    required this.name,
    required this.playUrl,
    required this.startUrl,
    required this.stopUrl,
  });

  factory ApiCamera.fromJson(Map<String, dynamic> j) {
    return ApiCamera(
      id: (j["id"] ?? "").toString(),
      name: (j["name"] ?? "").toString(),
      playUrl: (j["play_url"] ?? "").toString(),
      startUrl: (j["start_url"] ?? "").toString(),
      stopUrl: (j["stop_url"] ?? "").toString(),
    );
  }

  String get playFullUrl => "${CameraApiConfig.playBase}$playUrl";
  String get startFullUrl => "${CameraApiConfig.apiBase}$startUrl";
  String get stopFullUrl => "${CameraApiConfig.apiBase}$stopUrl";
}

class CameraApi {
  static void _logHttp(String tag, Uri uri, http.Response res) {
    // ignore: avoid_print
    print("[$tag] ${res.request?.method ?? ''} $uri -> ${res.statusCode}");
    // ignore: avoid_print
    print("[$tag] BODY:\n${res.body}");
  }

  static Future<List<ApiCamera>> getCamerasSafe() async {
    final uri = Uri.parse("${CameraApiConfig.apiBase}/stream/cameras");
    try {
      final res = await http.get(
        uri,
        headers: {
          "accept": "application/json",
          "user-agent": "d_eye/1.0 (flutter)",
        },
      );

      if (res.statusCode != 200) {
        _logHttp("GET_CAMERAS_FAIL", uri, res);
        return [];
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! List) {
        print("[GET_CAMERAS_FAIL] Invalid JSON: ${decoded.runtimeType}");
        return [];
      }

      return decoded
          .map((e) => ApiCamera.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      print("[GET_CAMERAS_EXCEPTION] $e");
      return [];
    }
  }

  static Future<String?> startAndGetPlayUrl(ApiCamera cam) async {
    final uri = Uri.parse(cam.startFullUrl);
    try {
      final res = await http.post(
        uri,
        headers: {
          "accept": "application/json",
          "user-agent": "d_eye/1.0 (flutter)",
        },
      );

      if (res.statusCode != 200) {
        _logHttp("START_FAIL_${cam.id}", uri, res);
        return null;
      }

      final decoded = jsonDecode(res.body);
      final play = (decoded is Map && decoded["play"] != null)
          ? decoded["play"].toString()
          : null;

      if (play == null || play.isEmpty) {
        print("[START_${cam.id}] play missing: ${res.body}");
        return null;
      }

      final full = play.startsWith("http")
          ? play
          : "${CameraApiConfig.playBase}$play";

      print("[PLAY_URL] ${cam.id} -> $full");
      return full;
    } catch (e) {
      print("[START_EXCEPTION_${cam.id}] $e");
      return null;
    }
  }

  /// ✅ Stop by ApiCamera
  static Future<void> stopSafe(ApiCamera cam) async {
    final uri = Uri.parse(cam.stopFullUrl);
    try {
      final res = await http.post(
        uri,
        headers: {
          "accept": "application/json",
          "user-agent": "d_eye/1.0 (flutter)",
        },
      );

      print("[STOP_CALL] ${cam.id} -> ${cam.stopFullUrl} -> ${res.statusCode}");
      if (res.statusCode != 200) {
        _logHttp("STOP_FAIL_${cam.id}", uri, res);
      }
    } catch (e) {
      print("[STOP_EXCEPTION_${cam.id}] $e");
    }
  }
}
