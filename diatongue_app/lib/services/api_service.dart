import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';

class ApiService {
  static const String baseUrl = "http://10.0.2.2:8000";

  static Future<UserModel> signup({
    required String firstName,
    required String email,
    required String password,
  }) async {
    final url = Uri.parse("$baseUrl/auth/signup");

    final response = await http.post(
      url,
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "firstName": firstName,
        "email": email,
        "password": password,
      }),
    );

    return _handleUserResponse(response, fallbackMessage: "Signup failed");
  }

  static Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    final url = Uri.parse("$baseUrl/auth/login");

    final response = await http.post(
      url,
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "email": email,
        "password": password,
      }),
    );

    return _handleUserResponse(response, fallbackMessage: "Login failed");
  }

  static Future<UserModel> _handleUserResponse(
    http.Response response, {
    required String fallbackMessage,
  }) async {
    final body = response.body.trim();

    if (response.statusCode == 200) {
      final data = jsonDecode(body);
      final user = UserModel.fromJson(data);
      await saveToken(user.token);
      return user;
    }

    if (body.isEmpty) {
      throw Exception("$fallbackMessage (empty server response)");
    }

    try {
      final data = jsonDecode(body);
      throw Exception(data["detail"] ?? fallbackMessage);
    } catch (_) {
      throw Exception(body);
    }
  }

  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString("auth_token", token);
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("auth_token");
  }

  static Future<Map<String, dynamic>> getCurrentUser() async {
    final token = await getToken();

    if (token == null) {
      throw Exception("No token found");
    }

    final url = Uri.parse("$baseUrl/auth/me");

    final response = await http.get(
      url,
      headers: {
        "Authorization": "Bearer $token",
      },
    );

    final body = response.body.trim();

    if (response.statusCode == 200) {
      return jsonDecode(body);
    }

    try {
      final data = jsonDecode(body);
      throw Exception(data["detail"] ?? "Failed to fetch user");
    } catch (_) {
      throw Exception(body.isEmpty ? "Failed to fetch user" : body);
    }
  }

  static Future<Map<String, dynamic>?> getLatestScan() async {
    final token = await getToken();

    if (token == null) {
      throw Exception("No token found");
    }

    final url = Uri.parse("$baseUrl/scans/latest");

    final response = await http.get(
      url,
      headers: {
        "Authorization": "Bearer $token",
      },
    );

    final body = response.body.trim();

    if (response.statusCode == 200) {
      final data = jsonDecode(body);

      if (data is Map<String, dynamic> && data["message"] == "No scan found") {
        return null;
      }

      return data;
    }

    try {
      final data = jsonDecode(body);
      throw Exception(data["detail"] ?? "Failed to fetch latest scan");
    } catch (_) {
      throw Exception(
        body.isEmpty ? "Failed to fetch latest scan" : body,
      );
    }
  }

  static Future<List<dynamic>> getScanHistory() async {
    final token = await getToken();

    if (token == null) {
      throw Exception("No token found");
    }

    final url = Uri.parse("$baseUrl/scans/history");

    final response = await http.get(
      url,
      headers: {
        "Authorization": "Bearer $token",
      },
    );

    final body = response.body.trim();

    if (response.statusCode == 200) {
      return jsonDecode(body);
    }

    try {
      final data = jsonDecode(body);
      throw Exception(data["detail"] ?? "Failed to fetch scan history");
    } catch (_) {
      throw Exception(
        body.isEmpty ? "Failed to fetch scan history" : body,
      );
    }
  }

  static Future<Map<String, dynamic>> predictScan(String imagePath) async {
    final token = await getToken();

    if (token == null) {
      throw Exception("No token found");
    }

    final request = http.MultipartRequest(
      "POST",
      Uri.parse("$baseUrl/predict"),
    );

    request.headers["Authorization"] = "Bearer $token";

    request.files.add(
      await http.MultipartFile.fromPath("file", imagePath),
    );

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    final body = response.body.trim();

    if (response.statusCode == 200) {
      return jsonDecode(body);
    }

    if (body.isEmpty) {
      throw Exception("Prediction failed");
    }

    try {
      final data = jsonDecode(body);
      throw Exception(data["detail"] ?? "Prediction failed");
    } catch (_) {
      throw Exception(body);
    }
  }

  static Future<Map<String, dynamic>> saveScanResult({
    required String result,
    required double confidence,
    double? rawProbability,
    double? tongueScore,
    double? classifierScore,
  }) async {
    final token = await getToken();

    if (token == null) {
      throw Exception("No token found");
    }

    final url = Uri.parse("$baseUrl/scans/save");

    final response = await http.post(
      url,
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
      body: jsonEncode({
        "result": result,
        "confidence": confidence,
        "rawProbability": rawProbability,
        "tongueScore": tongueScore,
        "classifierScore": classifierScore,
      }),
    );

    final body = response.body.trim();

    if (response.statusCode == 200) {
      return jsonDecode(body);
    }

    if (body.isEmpty) {
      throw Exception("Failed to save scan result");
    }

    try {
      final data = jsonDecode(body);
      throw Exception(data["detail"] ?? "Failed to save scan result");
    } catch (_) {
      throw Exception(body);
    }
  }

  static Future<String> chatWithAi({
    required List<Map<String, String>> messages,
    Map<String, dynamic>? latestScan,
  }) async {
    final token = await getToken();

    if (token == null) {
      throw Exception("No token found");
    }

    final url = Uri.parse("$baseUrl/chat");

    final response = await http.post(
      url,
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
      body: jsonEncode({
        "messages": messages,
        "latestScan": latestScan,
      }),
    );

    final body = response.body.trim();

    if (response.statusCode == 200) {
      final data = jsonDecode(body);
      return data["reply"] ?? "No reply received";
    }

    if (body.isEmpty) {
      throw Exception("Chat failed");
    }

    try {
      final data = jsonDecode(body);
      throw Exception(data["detail"] ?? "Chat failed");
    } catch (_) {
      throw Exception(body);
    }
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove("auth_token");
  }
}