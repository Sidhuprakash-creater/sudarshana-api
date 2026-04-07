import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:app_links/app_links.dart';
import 'dart:io';
import 'dart:convert';
import 'services/api_service.dart';
import 'package:image_picker/image_picker.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MisinfoGuardApp());
}

// Overlay Entry Point for the Floating Bot
@pragma("vm:entry-point")
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: FloatingAssistantBubble(),
  ));
}


class MisinfoGuardApp extends StatelessWidget {
  const MisinfoGuardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SUDARSHANA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: const Color(0xFF128C7E),
        scaffoldBackgroundColor: const Color(0xFF121B22),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF25D366),
          secondary: Color(0xFF128C7E),
          surface: Color(0xFF1F2C34),
        ),
        textTheme: GoogleFonts.interTextTheme(
          ThemeData.dark().textTheme,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  static const platform = MethodChannel('com.example.misinfo_guard/screen_scanner');
  final TextEditingController _textController = TextEditingController();
  final ApiService _apiService = ApiService();
  final FlutterTts _flutterTts = FlutterTts();
  
  bool _isLoading = false;
  bool _isPlaying = false;
  Map<String, dynamic>? _result;
  String _error = '';
  
  String _selectedLanguage = 'English';
  final List<String> _languages = ['English', 'Hindi', 'Odia', 'Bengali', 'Telugu'];

  late AnimationController _pulseController;
  late AnimationController _shimmerController;
  late Animation<double> _pulseAnimation;

  File? _selectedImage;
  bool _isScanningImage = false;
  bool _isAlreadyPicking = false; // Prevent multiple gallery opens

  @override
  void initState() {
    super.initState();
    _initTts();
    _initAppLinks(); // Handle volume click triggers

    _pulseController = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut));

    _shimmerController = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
    
    // Listen for requests from Overlay
    FlutterOverlayWindow.overlayListener.listen((data) {
      if (data == "REQUEST_SCREEN_SCAN") {
        _scanScreen();
      } else if (data == "REQUEST_CLIPBOARD") {
        _sendClipboardToOverlay();
      } else if (data == "OPEN_APP_AND_PICK") {
        _bringToForegroundAndPick();
      } else if (data == "START_IMAGE_PICK_AND_ANALYZE" || data == "REQUEST_IMAGE_PICK") {
        _pickImageForOverlay();
      }
    });
  }

  Future<void> _pickImageForOverlay() async {
    if (_isAlreadyPicking) return;
    _isAlreadyPicking = true;
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery, 
        imageQuality: 25,
        maxWidth: 800,
        maxHeight: 1200,
      );
      if (picked != null) {
        // Stop the bot's pulsing 
        await FlutterOverlayWindow.shareData("IMAGE_START_PICK");
        // Send loading state to overlay
        await FlutterOverlayWindow.shareData("IMAGE_START_ANALYSIS");
        
        final bytes = await picked.readAsBytes();
        final base64Img = base64Encode(bytes);
        
        // PERFORM ANALYSIS IN MAIN APP CONTEXT
        final result = await _apiService.analyzeImage(base64Img);
        
        // SEND TINY JSON RESULT TO OVERLAY
        await FlutterOverlayWindow.shareData("IMAGE_RESULT:${jsonEncode(result)}");
      } else {
        await FlutterOverlayWindow.shareData("IMAGE_ERROR:Cancelled");
      }
    } catch (e) {
      debugPrint("Error picking image for overlay: $e");
      await FlutterOverlayWindow.shareData("IMAGE_ERROR:$e");
    } finally {
      _isAlreadyPicking = false;
    }
  }

  Future<void> _bringToForegroundAndPick() async {
    try {
      // 1. Force app to foreground via native intent
      await const MethodChannel('com.example.misinfo_guard/screen_scanner').invokeMethod('openApp');
      // 2. Wait for transition to complete
      await Future.delayed(const Duration(milliseconds: 800));
      // 3. Start picker
      await _pickImageForOverlay();
    } catch (e) {
      debugPrint("Foreground pick failed: $e");
    }
  }

  Future<void> _sendClipboardToOverlay() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text ?? '';
      await FlutterOverlayWindow.shareData("CLIPBOARD:$text");
    } catch (e) {
      await FlutterOverlayWindow.shareData("CLIPBOARD:");
    }
  }

  Future<void> _scanScreen() async {
    debugPrint("Scan screen requested in main app");
    try {
      final String? result = await platform.invokeMethod('scanScreen');
      debugPrint("Scan result received: ${result?.length ?? 0} chars");
      
      // Immediately restore overlay and inform UI that we got the pixels/text
      await Future.delayed(const Duration(milliseconds: 500));
      await FlutterOverlayWindow.resizeOverlay(320, 500, false);
      await FlutterOverlayWindow.shareData("SCAN_ACQUIRED");
      
      if (result != null && result.isNotEmpty) {
        bool isImage = result.length > 300 && !result.contains(" ");
        if (isImage) {
           debugPrint("Image detected, fetching combined OCR + LLM result...");
           final responseMap = await _apiService.analyzeImage(result);
           await FlutterOverlayWindow.shareData("SCREEN_RESULT:${jsonEncode(responseMap)}");
        } else {
           await FlutterOverlayWindow.shareData("SCREEN_TEXT:$result");
        }
      } else {
        await FlutterOverlayWindow.shareData("SCREEN_TEXT:No text found on screen.");
      }
    } catch (e) {
      await FlutterOverlayWindow.resizeOverlay(320, 500, false);
      await FlutterOverlayWindow.shareData("SCREEN_TEXT:SCAN_FAILED: $e");
    }
  }

  Future<void> _pickImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 25,
      maxWidth: 800,
      maxHeight: 1200,
    );
    if (image != null) {
      setState(() {
        _selectedImage = File(image.path);
        _result = null; // Clear previous results when new image is uploaded
      });
    }
  }

  Future<void> _initTts() async {
    await _flutterTts.setLanguage("hi-IN");
    _flutterTts.setCompletionHandler(() {
      if (mounted) setState(() => _isPlaying = false);
    });
  }
  
  Future<void> _speak(String text) async {
    if (_isPlaying) {
      await _flutterTts.stop();
      setState(() => _isPlaying = false);
      return;
    }
    if (_selectedLanguage == 'Hindi') await _flutterTts.setLanguage("hi-IN");
    else if (_selectedLanguage == 'Bengali') await _flutterTts.setLanguage("bn-IN");
    else if (_selectedLanguage == 'Odia') await _flutterTts.setLanguage("or-IN");
    else if (_selectedLanguage == 'Telugu') await _flutterTts.setLanguage("te-IN");
    else await _flutterTts.setLanguage("en-IN");
    setState(() => _isPlaying = true);
    await _flutterTts.speak(text);
  }

  Future<void> _launchUrl(String url) async {
    final Uri uri = Uri.parse(url);
    try {
      if (!await launchUrl(uri)) { debugPrint('Could not launch $url'); }
    } catch (e) { debugPrint('Error launching URL: $e'); }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _shimmerController.dispose();
    _flutterTts.stop();
    _textController.dispose();
    super.dispose();
  }

  void _checkMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty && _selectedImage == null) return;
    await _flutterTts.stop();
    setState(() => _isPlaying = false);
    setState(() { _isLoading = true; _result = null; _error = ''; });
    try {
      Map<String, dynamic> result;
      if (_selectedImage != null) {
        debugPrint("Starting image analysis: ${_selectedImage!.path}");
        final bytes = await _selectedImage!.readAsBytes();
        debugPrint("Read ${bytes.length} bytes, encoding to base64...");
        final base64String = base64Encode(bytes);
        debugPrint("Base64 length: ${base64String.length}, sending to API...");
        result = await _apiService.analyzeImage(base64String, targetLanguage: _selectedLanguage);
        debugPrint("API Result received: ${result['status']}");
        if (mounted && result['extracted_claim'] != null) {
          _textController.text = result['extracted_claim'];
        }
      } else {
        debugPrint("Checking text-only claim: $text");
        result = await _apiService.checkMisinfo(text, targetLanguage: _selectedLanguage);
      }
      if (mounted) setState(() => _result = result);
    } catch (e) {
      debugPrint("Verification ERROR: $e");
      if (mounted) setState(() => _error = 'Failed to analyze: $e');
    } finally {
      debugPrint("Analysis flow finished.");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showOverlay() async {
    final granted = await FlutterOverlayWindow.isPermissionGranted();
    if (!granted) {
      await FlutterOverlayWindow.requestPermission();
      return;
    }

    // Check if overlay is already active — toggle it off
    final isActive = await FlutterOverlayWindow.isActive();
    if (isActive) {
      await FlutterOverlayWindow.closeOverlay();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("MisinfoBot closed"),
          backgroundColor: const Color(0xFF1F2C34),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text("Launching MisinfoBot Overlay..."),
        backgroundColor: const Color(0xFF128C7E),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
    await FlutterOverlayWindow.showOverlay(
      enableDrag: true,
      flag: OverlayFlag.focusPointer,
      alignment: OverlayAlignment.center,
      visibility: NotificationVisibility.visibilityPublic,
      height: 150,
      width: 150,   
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1118),
      floatingActionButton: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(colors: [Color(0xFF25D366), Color(0xFF128C7E)]),
          boxShadow: [BoxShadow(color: const Color(0xFF25D366).withOpacity(0.4), blurRadius: 16, spreadRadius: 2)],
        ),
        child: FloatingActionButton(
          onPressed: _showOverlay,
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: const Icon(Icons.smart_toy, color: Colors.white, size: 28),
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          children: [
            // ── HERO HEADER ──
            _buildHeroHeader(),
            
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  const SizedBox(height: 24),

                  // ── LANGUAGE PICKER ──
                  _buildLanguagePicker(),
                  const SizedBox(height: 20),

                  // ── INPUT FIELD ──
                  _buildInputTextField(),
                  const SizedBox(height: 20),

                  // ── VERIFY BUTTON ──
                  _buildCheckButton(),
                  
                  if (_error.isNotEmpty) Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.redAccent.withOpacity(0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_error, style: const TextStyle(color: Colors.redAccent, fontSize: 13))),
                        ],
                      ),
                    ),
                  ),

                  if (_result != null) ...[
                    const SizedBox(height: 24),
                    _buildResultSections(_result!),
                  ],

                  // ── FEATURES SECTION ──
                  if (_result == null) ...[
                    const SizedBox(height: 36),
                    _buildFeaturesSection(),
                    const SizedBox(height: 24),
                    _buildStatsRow(),
                  ],

                  const SizedBox(height: 100),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════
  //  HERO HEADER
  // ═══════════════════════════════════════════
  Widget _buildHeroHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 50, bottom: 30),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0D2137), Color(0xFF0A1118), Color(0xFF0F1F14)],
        ),
      ),
      child: Column(
        children: [
          // App Logo
          AnimatedBuilder(
            animation: _pulseAnimation,
            builder: (context, child) {
              return Transform.scale(
                scale: _pulseAnimation.value,
                child: Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: const Color(0xFFD4A017).withOpacity(0.4 * _pulseAnimation.value), blurRadius: 28, spreadRadius: 6),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset('assets/logo.jpg', fit: BoxFit.cover),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Text(
            'SUDARSHANA',
            style: GoogleFonts.inter(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'AI-Powered Misinformation Detection',
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF25D366).withOpacity(0.8),
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════
  //  LANGUAGE PICKER (Glassmorphism)
  // ═══════════════════════════════════════════
  Widget _buildLanguagePicker() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF25D366).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.translate, color: Color(0xFF25D366), size: 18),
              ),
              const SizedBox(width: 12),
              const Text('Language', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white70, fontSize: 14)),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF25D366).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF25D366).withOpacity(0.2)),
            ),
            child: DropdownButton<String>(
              value: _selectedLanguage,
              underline: const SizedBox(),
              dropdownColor: const Color(0xFF1A2A35),
              icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF25D366), size: 20),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 14),
              items: _languages.map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
              onChanged: (v) { if (v != null) setState(() => _selectedLanguage = v); },
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════
  //  INPUT TEXT FIELD (Glowing Border)
  // ═══════════════════════════════════════════
  Widget _buildInputTextField() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF25D366).withOpacity(0.2), width: 1.5),
        color: Colors.white.withOpacity(0.04),
        boxShadow: [
          BoxShadow(color: const Color(0xFF25D366).withOpacity(0.05), blurRadius: 20, spreadRadius: 0),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 12, right: 16),
            child: Row(
              children: [
                Icon(Icons.chat_bubble_outline, color: const Color(0xFF25D366).withOpacity(0.6), size: 16),
                const SizedBox(width: 8),
                Text('Message to verify', style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
                const Spacer(),
                GestureDetector(
                  onTap: _isScanningImage ? null : _pickImage,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF25D366).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        if (_isScanningImage)
                          const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(color: Color(0xFF25D366), strokeWidth: 2))
                        else
                          const Icon(Icons.add_photo_alternate, color: Color(0xFF25D366), size: 14),
                        const SizedBox(width: 4),
                        Text(_isScanningImage ? 'Scanning' : 'Upload', style: const TextStyle(color: Color(0xFF25D366), fontSize: 11, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_selectedImage != null)
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 8),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(_selectedImage!, height: 80, width: 80, fit: BoxFit.cover),
                  ),
                  Positioned(
                    top: 2, right: 2,
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedImage = null),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                        child: const Icon(Icons.close, size: 14, color: Colors.white),
                      ),
                    ),
                  )
                ],
              ),
            ),
          TextField(
            controller: _textController,
            maxLines: 4,
            style: const TextStyle(fontSize: 15, color: Colors.white, height: 1.5),
            decoration: InputDecoration(
              hintText: 'Paste a WhatsApp message, news article, or any claim you want to verify...',
              hintStyle: TextStyle(color: Colors.white.withOpacity(0.2), fontSize: 14),
              contentPadding: const EdgeInsets.all(16),
              border: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════
  //  VERIFY BUTTON (Gradient + Shimmer)
  // ═══════════════════════════════════════════
  Widget _buildCheckButton() {
    return GestureDetector(
      onTap: _isLoading ? null : _checkMessage,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: _isLoading
              ? LinearGradient(colors: [const Color(0xFF25D366).withOpacity(0.5), const Color(0xFF128C7E).withOpacity(0.5)])
              : const LinearGradient(colors: [Color(0xFF25D366), Color(0xFF128C7E)]),
          boxShadow: [
            if (!_isLoading) BoxShadow(color: const Color(0xFF25D366).withOpacity(0.35), blurRadius: 20, offset: const Offset(0, 6)),
          ],
        ),
        child: _isLoading
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5)),
                  const SizedBox(width: 14),
                  Text('Analyzing...', style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.verified_user, color: Colors.white, size: 22),
                  const SizedBox(width: 10),
                  Text('Verify Information', style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16, letterSpacing: 0.3)),
                ],
              ),
      ),
    );
  }

  // ═══════════════════════════════════════════
  //  FEATURES SECTION (Info Cards)
  // ═══════════════════════════════════════════
  Widget _buildFeaturesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(width: 3, height: 18, decoration: BoxDecoration(color: const Color(0xFF25D366), borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 10),
            Text('How It Works', style: GoogleFonts.inter(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 16),
        _buildFeatureCard(
          Icons.psychology,
          'AI-Powered Analysis',
          'Advanced LLM analyzes claims against verified databases and fact-checking sources.',
          const Color(0xFF6C63FF),
        ),
        const SizedBox(height: 12),
        _buildFeatureCard(
          Icons.language,
          'Multi-Language Support',
          'Verify content in English, Hindi, Odia, Bengali, and Telugu with native responses.',
          const Color(0xFF00BFA6),
        ),
        const SizedBox(height: 12),
        _buildFeatureCard(
          Icons.speed,
          'Real-Time Verification',
          'Get instant credibility scores and detailed explanations with source citations.',
          const Color(0xFFFF6B6B),
        ),
      ],
    );
  }

  Widget _buildFeatureCard(IconData icon, String title, String description, Color accentColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withOpacity(0.15)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accentColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accentColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
                const SizedBox(height: 4),
                Text(description, style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 12.5, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════
  //  STATS ROW
  // ═══════════════════════════════════════════
  Widget _buildStatsRow() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildStatItem('5', 'Languages', Icons.translate),
          Container(width: 1, height: 36, color: Colors.white.withOpacity(0.08)),
          _buildStatItem('AI', 'Powered', Icons.auto_awesome),
          Container(width: 1, height: 36, color: Colors.white.withOpacity(0.08)),
          _buildStatItem('24/7', 'Available', Icons.access_time_filled),
        ],
      ),
    );
  }

  Widget _buildStatItem(String value, String label, IconData icon) {
    return Column(
      children: [
        Icon(icon, color: const Color(0xFF25D366), size: 20),
        const SizedBox(height: 6),
        Text(value, style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 11)),
      ],
    );
  }

  // ═══════════════════════════════════════════
  //  RESULT SECTIONS (Unchanged Logic, Polished)
  // ═══════════════════════════════════════════
  Widget _buildResultSections(Map<String, dynamic> data) {
    final status = data['status'] ?? 'SUSPICIOUS';
    final label = data['label'] ?? status;
    final score = data['credibility_score'] ?? 0;
    Color mainColor = status == 'REAL' ? Colors.greenAccent : (status == 'FAKE' || status == 'MISINFORMATION' ? Colors.redAccent : Colors.orangeAccent);

    return Column(
      children: [
        // VERDICT
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: mainColor.withOpacity(0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: mainColor.withOpacity(0.4), width: 1.5),
            boxShadow: [BoxShadow(color: mainColor.withOpacity(0.1), blurRadius: 20)],
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: mainColor.withOpacity(0.15),
                ),
                child: Icon(
                  status == 'REAL' ? Icons.check_circle : (status == 'FAKE' || status == 'MISINFORMATION' ? Icons.dangerous : Icons.warning),
                  color: mainColor, size: 36,
                ),
              ),
              const SizedBox(height: 12),
              Text(label, style: TextStyle(color: mainColor, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: score / 100, backgroundColor: Colors.white10, color: mainColor, minHeight: 8),
              ),
              const SizedBox(height: 8),
              Text('$score% Credibility Score', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.white70)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildExpandingPart('🔍 Extracted Claim', data['extracted_claim'] ?? '', Icons.fact_check),
        const SizedBox(height: 12),
        _buildExpandingPart(
          '💡 Detailed Explanation', data['explanation'] ?? '', Icons.psychology, 
          action: IconButton(
            icon: Icon(_isPlaying ? Icons.stop_circle : Icons.volume_up, color: Colors.blueAccent),
            onPressed: () => _speak(data['explanation']),
          )
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.link, color: Color(0xFF25D366), size: 20),
                  SizedBox(width: 8),
                  Text('Verified Sources', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ],
              ),
              const Divider(color: Colors.white10),
              ...(data['sources'] as List).map((s) => ListTile(
                dense: true,
                title: Text(s['title'] ?? 'Source', style: const TextStyle(color: Colors.blueAccent, decoration: TextDecoration.underline)),
                onTap: () => _launchUrl(s['url'] ?? 'https://google.com'),
                leading: const Icon(Icons.launch, size: 14, color: Colors.white30),
              )),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExpandingPart(String title, String body, IconData icon, {Widget? action}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: Row(children: [Icon(icon, color: const Color(0xFF25D366), size: 20), const SizedBox(width: 8), Flexible(child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)))])),
              if (action != null) action,
            ],
          ),
          Divider(color: Colors.white.withOpacity(0.06)),
          MarkdownBody(data: body, styleSheet: MarkdownStyleSheet(p: const TextStyle(color: Colors.white70, height: 1.5))),
        ],
      ),
    );
  }

  Future<void> _initAppLinks() async {
    final appLinks = AppLinks();
    // Listen for Volume Click triggers (sudarshana://toggle)
    appLinks.uriLinkStream.listen((uri) async {
       if (uri.toString().contains("toggle")) {
          final isVisible = await FlutterOverlayWindow.isActive();
          if (isVisible) {
             await FlutterOverlayWindow.closeOverlay();
          } else {
             await FlutterOverlayWindow.showOverlay(
                enableDrag: false,
                flag: OverlayFlag.focusPointer,
                visibility: NotificationVisibility.visibilityPublic,
                positionGravity: PositionGravity.right,
                height: WindowSize.matchParent,
                width: WindowSize.matchParent,
             );
          }
          // Minimize the app immediately so the user stays in WhatsApp
          SystemNavigator.pop();
       }
    });
  }
}

// --- FLOATING ASSISTANT OVERLAY ---

class FloatingAssistantBubble extends StatefulWidget {
  const FloatingAssistantBubble({super.key});

  @override
  State<FloatingAssistantBubble> createState() => _FloatingAssistantBubbleState();
}

class _FloatingAssistantBubbleState extends State<FloatingAssistantBubble> {
  bool _isExpanded = false;
  final TextEditingController _botController = TextEditingController();
  final ApiService _apiService = ApiService();
  static const _platform = MethodChannel('com.example.misinfo_guard/screen_scanner');
  bool _isLoading = false;
  bool _isAppAwake = false; // Flag to stop pulsing when gallery opens
  bool _isScanning = false;
  Map<String, dynamic>? _botResult;
  String _error = '';
  OverlayPosition? _currentPosition;

  @override
  void initState() {
    super.initState();
    FlutterOverlayWindow.overlayListener.listen((data) async {
      if (data is Map<String, dynamic>) {
        if (mounted) {
          setState(() {
            final text = data["extracted_text"]?.toString() ?? "";
            _botResult = data;
            if (text.isEmpty || text == "No text found") {
              _isLoading = false;
            } else {
               _botController.text = text;
               if (text.isNotEmpty && !text.contains("No text found")) {
                 _analyzeText(text);
               } else {
                 _isLoading = false;
               }
            }
          });
        }
      } else if (data == "SCAN_ACQUIRED") {
        if (mounted) {
          setState(() {
            _isScanning = false;
            _isLoading = true;
            _botController.text = "Extracting and analyzing screen context...";
          });
        }
      } else if (data is String && data.startsWith("SCREEN_RESULT:")) {
        final resultStr = data.replaceFirst("SCREEN_RESULT:", "");
        if (mounted) {
          setState(() {
            _isScanning = false;
            _isLoading = false;
            try {
              _botResult = jsonDecode(resultStr);
              _botController.text = _botResult!['extracted_claim']?.toString() ?? "Image Analysis Complete";
            } catch (e) {
              _error = "Error parsing result";
            }
          });
        }
      } else if (data is String && data.startsWith("SCREEN_TEXT:")) {
        final text = data.replaceFirst("SCREEN_TEXT:", "");
        if (mounted) {
          setState(() {
            _isScanning = false;
            if (text.startsWith("SCAN_FAILED:")) {
               _isLoading = false;
               _error = text;
               _botController.clear();
            } else {
               _botController.text = text;
               if (text.isNotEmpty && !text.contains("No text found")) {
                 _analyzeText(text);
               } else {
                 _isLoading = false;
               }
            }
          });
        }
      } else if (data is String && data.startsWith("CLIPBOARD:")) {
        final text = data.replaceFirst("CLIPBOARD:", "");
        if (mounted) {
          setState(() {
            if (text.isNotEmpty) {
              _botController.text = text;
              _botController.selection = TextSelection.fromPosition(TextPosition(offset: text.length));
            } else {
              _error = "Clipboard is empty — copy some text first!";
            }
          });
        }
      } else if (data == "IMAGE_START_ANALYSIS") {
        if (mounted) setState(() { _isLoading = true; _botResult = null; _isAppAwake = true; });
      } else if (data is String && data.startsWith("IMAGE_RESULT:")) {
        if (mounted) setState(() { _botResult = jsonDecode(data.substring(13)); _isLoading = false; _isAppAwake = true; });
      } else if (data is String && data.startsWith("IMAGE_ERROR:")) {
        if (mounted) setState(() { _error = data.substring(12); _isLoading = false; _isAppAwake = true; });
      } else if (data == "IMAGE_START_PICK") {
        if (mounted) setState(() { _isAppAwake = true; });
      }
    });
  }

  Future<void> _analyzeText(String text) async {
    if (text.trim().isEmpty) return;
    setState(() {
      _isLoading = true;
      _error = '';
    });

    try {
      final result = await _apiService.checkMisinfo(text);
      if (mounted) setState(() => _botResult = result);
    } catch (e) {
      if (mounted) setState(() => _error = 'Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final botWidth = _isScanning ? 60.0 : (_isExpanded ? 300.0 : 70.0);
    final botHeight = _isScanning ? 60.0 : (_isExpanded ? 480.0 : 70.0);
    
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            bottom: _isScanning ? 20 : (size.height / 2 - botHeight / 2),
            right: _isScanning ? 20 : (size.width / 2 - botWidth / 2),
            child: GestureDetector(
              onTap: () async {
                if (!_isScanning && !_isExpanded) {
                  setState(() => _isExpanded = true);
                  await FlutterOverlayWindow.resizeOverlay(320, 500, false);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: botWidth, 
                height: botHeight,
                decoration: BoxDecoration(
                  color: const Color(0xFF1F2C34),
                  borderRadius: BorderRadius.circular((_isExpanded && !_isScanning) ? 20 : 35),
                  boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 10)],
                  border: Border.all(color: Color(_isScanning ? 0xFF2196F3 : 0xFF25D366), width: 2),
                ),
                child: (_isExpanded && !_isScanning) ? _buildBotView() : const Center(child: Text("🛡️", style: TextStyle(fontSize: 24))),
              ),
            ),
          ),
          
          if (_isScanning) _buildScanningAnimation(),
        ],
      ),
    );
  }

  Widget _buildScanningAnimation() {
    return _ScanningOverlay(onComplete: () {
      // Logic handled after screenshot
    });
  }

  DateTime _lastDragTime = DateTime.now();

  Widget _buildBotView() {
    return Column(
      children: [
        // Premium Header
        GestureDetector(
          onPanStart: (details) async {
            _currentPosition = await FlutterOverlayWindow.getOverlayPosition();
            _lastDragTime = DateTime.now();
          },
          onPanUpdate: (details) {
            if (_currentPosition != null) {
              _currentPosition = OverlayPosition(
                _currentPosition!.x + details.delta.dx,
                _currentPosition!.y + details.delta.dy,
              );
              
              final now = DateTime.now();
              if (now.difference(_lastDragTime).inMilliseconds > 16) {
                _lastDragTime = now;
                FlutterOverlayWindow.moveOverlay(_currentPosition!);
              }
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF25D366), Color(0xFF128C7E)]),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              boxShadow: [BoxShadow(color: const Color(0xFF25D366).withOpacity(0.2), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        shape: BoxShape.circle,
                      ),
                      child: ClipOval(
                        child: Image.asset('assets/logo.jpg', fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text("SUDARSHANA", style: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 14, color: Colors.white, letterSpacing: 0.5)),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () async {
                        setState(() {
                          _isExpanded = false;
                          _botResult = null;
                          _error = '';
                        });
                        await FlutterOverlayWindow.resizeOverlay(150, 150, true);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(color: Colors.black.withOpacity(0.15), borderRadius: BorderRadius.circular(6)),
                        child: const Icon(Icons.horizontal_rule, size: 18, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () async {
                        setState(() {
                          _isExpanded = false;
                          _botResult = null;
                          _error = '';
                          _botController.clear();
                        });
                        await FlutterOverlayWindow.closeOverlay();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(color: Colors.black.withOpacity(0.15), borderRadius: BorderRadius.circular(6)),
                        child: const Icon(Icons.close, size: 18, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF1A262E), Color(0xFF0F171A)],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("Assistant", style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 15, color: Colors.white70)),
                      GestureDetector(
                        onTap: _isLoading ? null : () async {
                          if (mounted) setState(() { _isLoading = true; _botResult = null; _error = ''; });
                          // Force main app to foreground via Universal URL Scheme
                          try {
                            const url = "sudarshana://open";
                            await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                          } catch (e) {
                            debugPrint("URL Scheme failed: $e");
                            await FlutterOverlayWindow.shareData("OPEN_APP_AND_PICK");
                          }
                          
                          // PERSISTENT PULSE: Send wakeup signal repeatedly for 10 seconds 
                          // to handle splash screen duration and slow wakeups.
                          _isAppAwake = false;
                          for (int i = 0; i < 20; i++) {
                             if (!_isLoading || _botResult != null || _error.isNotEmpty || _isAppAwake) break; 
                             // Wait briefly between pulses
                             await Future.delayed(const Duration(milliseconds: 500));
                             await FlutterOverlayWindow.shareData("START_IMAGE_PICK_AND_ANALYZE");
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF25D366).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF25D366).withOpacity(0.3)),
                          ),
                          child: Row(
                            children: [
                              if (_isLoading)
                                const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF25D366)))
                              else
                                const Icon(Icons.image_search_rounded, size: 12, color: Color(0xFF25D366)),
                              const SizedBox(width: 6),
                              Text(_isLoading ? "Analyzing..." : "Upload Image", style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: const Color(0xFF25D366))),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.03),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withOpacity(0.08)),
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 10, offset: const Offset(0, 4))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _botController,
                          maxLines: 4,
                          style: GoogleFonts.inter(fontSize: 13, color: Colors.white, height: 1.5),
                          decoration: InputDecoration(
                            hintText: 'Paste text or tap "Upload Image" to analyze a screenshot...',
                            contentPadding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                            border: InputBorder.none,
                            hintStyle: GoogleFonts.inter(fontSize: 12, color: Colors.white.withOpacity(0.3)),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              GestureDetector(
                                onTap: () async {
                                  // Relay clipboard read through main app (overlay can't read clipboard directly on Android)
                                  await FlutterOverlayWindow.shareData("REQUEST_CLIPBOARD");
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(color: const Color(0xFF25D366).withOpacity(0.12), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF25D366).withOpacity(0.3))),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    const Icon(Icons.content_paste_rounded, size: 13, color: Color(0xFF25D366)),
                                    const SizedBox(width: 4),
                                    Text('Paste', style: GoogleFonts.inter(fontSize: 11, color: const Color(0xFF25D366), fontWeight: FontWeight.w600)),
                                  ]),
                                ),
                              ),
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: () => setState(() => _botController.clear()),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(8)),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    Icon(Icons.clear_rounded, size: 13, color: Colors.white.withOpacity(0.4)),
                                    const SizedBox(width: 4),
                                    Text('Clear', style: GoogleFonts.inter(fontSize: 11, color: Colors.white.withOpacity(0.4), fontWeight: FontWeight.w600)),
                                  ]),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: _isLoading ? null : () => _analyzeText(_botController.text),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        gradient: _isLoading
                            ? LinearGradient(colors: [const Color(0xFF25D366).withOpacity(0.5), const Color(0xFF128C7E).withOpacity(0.5)])
                            : const LinearGradient(colors: [Color(0xFF25D366), Color(0xFF128C7E)]),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: _isLoading ? [] : [BoxShadow(color: const Color(0xFF25D366).withOpacity(0.3), blurRadius: 12, offset: const Offset(0, 4))],
                      ),
                      child: Center(
                        child: _isLoading 
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                                const SizedBox(width: 10),
                                Text("Analyzing...", style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: Colors.white, fontSize: 13)),
                              ],
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.verified, color: Colors.white, size: 16),
                                const SizedBox(width: 8),
                                Text("Verify Text", style: GoogleFonts.inter(fontWeight: FontWeight.w700, color: Colors.white, fontSize: 14)),
                              ],
                            ),
                      ),
                    ),
                  ),
                  if (_error.isNotEmpty) Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(color: Colors.redAccent.withOpacity(0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.redAccent.withOpacity(0.3))),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Colors.redAccent, size: 14),
                          const SizedBox(width: 6),
                          Expanded(child: Text(_error, style: GoogleFonts.inter(color: Colors.redAccent, fontSize: 11))),
                        ],
                      ),
                    ),
                  ),
                  if (_botResult != null) ...[
                    const SizedBox(height: 20),
                    _buildMiniResult(_botResult!),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMiniResult(Map<String, dynamic> data) {
    final status = data['status'] ?? 'UNKNOWN';
    final label = data['label'] ?? status;
    final score = data['credibility_score'] ?? 0;
    Color mainColor = status == 'REAL' ? const Color(0xFF25D366) : (status == 'FAKE' || status == 'MISINFORMATION' ? const Color(0xFFFF4B4B) : const Color(0xFFFFB300));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: mainColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: mainColor.withOpacity(0.3), width: 1.5),
        boxShadow: [BoxShadow(color: mainColor.withOpacity(0.05), blurRadius: 15)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: mainColor.withOpacity(0.15), shape: BoxShape.circle),
                child: Icon(status == 'REAL' ? Icons.check_circle : (status == 'FAKE' || status == 'MISINFORMATION' ? Icons.dangerous : Icons.warning_amber), color: mainColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: GoogleFonts.inter(color: mainColor, fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: score / 100, backgroundColor: Colors.white.withOpacity(0.1), color: mainColor, minHeight: 4),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text("$score%", style: GoogleFonts.inter(color: mainColor, fontWeight: FontWeight.w900, fontSize: 18)),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(color: Colors.white10, height: 1),
          const SizedBox(height: 12),
          Text("Explanation", style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 11, color: Colors.white54, letterSpacing: 0.5)),
          const SizedBox(height: 6),
          MarkdownBody(
            data: data['explanation'] ?? 'No explanation available.',
            styleSheet: MarkdownStyleSheet(p: GoogleFonts.inter(color: Colors.white.withOpacity(0.85), fontSize: 12, height: 1.5)),
          ),
        ],
      ),
    );
  }
}

class _ScanningOverlay extends StatefulWidget {
  final VoidCallback onComplete;
  const _ScanningOverlay({required this.onComplete});

  @override
  State<_ScanningOverlay> createState() => _ScanningOverlayState();
}

class _ScanningOverlayState extends State<_ScanningOverlay> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenHeight = constraints.maxHeight > 100 ? constraints.maxHeight : 2000.0;
        
        return AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Stack(
              children: [
                // Scanning Line
                Positioned(
                  top: screenHeight * _controller.value,
                  left: 0,
                  right: 0,
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(color: Colors.blueAccent.withOpacity(0.9), blurRadius: 40, spreadRadius: 20),
                      ],
                      gradient: const LinearGradient(
                        colors: [Colors.transparent, Colors.blueAccent, Colors.transparent],
                      ),
                    ),
                  ),
                ),
                // Tint
                Container(color: Colors.blueAccent.withOpacity(0.2)),
              ],
            );
          },
        );
      }
    );
  }
}



