import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  // Direct connection to local network IP bypasses localtunnel 503 errors and expires
  final String baseUrl = 'https://sudarshana-api.onrender.com/api';

  Future<Map<String, dynamic>> analyzeImage(String base64Image, {String targetLanguage = "English"}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/analyze_image'),
        headers: {'Content-Type': 'application/json', 'Bypass-Tunnel-Reminder': 'true'},
        body: jsonEncode({'image': base64Image, 'target_language': targetLanguage}),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Server returned ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('API Analysis failed: $e');
    }
  }

  Future<Map<String, dynamic>> checkMisinfo(String text, {String targetLanguage = "English"}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/check'),
        headers: {
          'Content-Type': 'application/json',
          'Bypass-Tunnel-Reminder': 'true'
        },
        body: jsonEncode({'text': text, 'target_language': targetLanguage}),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Server returned ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Failed to connect to API: $e. Make sure FastAPI is running locally on port 8000.');
    }
  }

  Future<String> extractTextFromImage(String base64Image) async {
    try {
      final response = await analyzeImage(base64Image, targetLanguage: "English");
      return response['extracted_claim']?.toString() ?? "No text found in image.";
    } catch (e) {
      return "OCR_FAILED: $e";
    }
  }
}
