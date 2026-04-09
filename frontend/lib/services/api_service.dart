import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  // Using current local network IP to access the PC backend
  // Using local network IP for maximum stability on same Wi-Fi
  final String baseUrl = 'http://10.57.32.140:8000/api';
  // Backup: https://sudarshana-ai-check.loca.lt/api



  Future<Map<String, dynamic>> analyzeImage(String base64Image, {String targetLanguage = "English"}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/analyze_image'),
        headers: {'Content-Type': 'application/json', 'Bypass-Tunnel-Reminder': 'true'},
        body: jsonEncode({'image': base64Image, 'target_language': targetLanguage}),
      ).timeout(const Duration(hours: 5));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } on http.ClientException catch (e) {
      throw Exception("Connection Error: Please ensure you are connected to the internet or on the same Wi-Fi as your PC. Details: $e");
    } catch (e) {
      throw Exception('Analysis failed: $e');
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
      ).timeout(const Duration(hours: 5));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Server returned ${response.statusCode}');
      }
    } on http.ClientException catch (e) {
      throw Exception("Connection Error: Please ensure you are connected to the internet or on the same Wi-Fi as your PC. Details: $e");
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

  Future<List<dynamic>> fetchEarlyWarnings({String region = "India", String targetLanguage = "English"}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/early_warnings?region=$region&target_language=$targetLanguage'),
        headers: {'Bypass-Tunnel-Reminder': 'true'},
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
         return jsonDecode(response.body) as List<dynamic>;
      } else {
         return [];
      }
    } catch (e) {
      print('Error fetching early warnings: $e');
      return [];
    }
  }

  Future<Map<String, dynamic>> analyzeApk(String filePath) async {
    try {
      var request = http.MultipartRequest('POST', Uri.parse('$baseUrl/analyze_apk'));
      request.files.add(await http.MultipartFile.fromPath('file', filePath));
      request.headers.addAll({'Bypass-Tunnel-Reminder': 'true'});
      
      var streamedResponse = await request.send().timeout(const Duration(hours: 5));
      var response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        return {'status': 'ERROR', 'analysis_summary': 'Server error: ${response.statusCode}'};
      }
    } on http.ClientException catch (e) {
       return {'status': 'ERROR', 'analysis_summary': 'Connection Error: Please ensure you are connected to the internet. Details: $e'};
    } catch (e) {
      return {'status': 'ERROR', 'analysis_summary': 'APK Analysis failed: $e'};
    }
  }
}
