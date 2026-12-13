import 'dart:async';
import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

void main() => runApp(const JarvisApp());

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'JARVIS',
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF050B16),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF16B9FF),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: const JarvisHome(),
      );
}

class JarvisHome extends StatefulWidget {
  const JarvisHome({super.key});

  @override
  State<JarvisHome> createState() => _JarvisHomeState();
}

class _JarvisHomeState extends State<JarvisHome> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();
  bool _enabled = false;
  bool _ready = false;
  bool _busy = false;
  String _status = 'Tekan tombol untuk mengaktifkan suara';
  String _heard = 'Saya siap menerima perintah.';
  String _reply = 'Ucapkan “Hey Jarvis” untuk memulai.';

  @override
  void initState() {
    super.initState();
    _setupTts();
  }

  Future<void> _setupTts() async {
    await _tts.setLanguage('id-ID');
    await _tts.setSpeechRate(0.46);
    await _tts.setPitch(0.95);
  }

  Future<void> _toggleListening() async {
    if (_enabled) {
      await _speech.stop();
      setState(() {
        _enabled = false;
        _busy = false;
        _status = 'Mikrofon nonaktif';
      });
      return;
    }
    final available = await _speech.initialize(
      onStatus: (status) {
        if (!mounted) return;
        if (_enabled && status == 'notListening') {
          Future.delayed(const Duration(milliseconds: 500), () {
            if (mounted && _enabled && !_busy) _listen();
          });
        }
      },
      onError: (error) {
        if (!mounted) return;
        setState(() => _status = 'Suara tidak tersedia: ${error.errorMsg}');
      },
    );
    if (!available) {
      setState(() => _status = 'Layanan pengenal suara tidak tersedia');
      return;
    }
    setState(() {
      _ready = true;
      _enabled = true;
      _status = 'Mendengarkan “Hey Jarvis”…';
    });
    _listen();
  }

  Future<void> _listen() async {
    if (!_enabled || !_ready || _busy || _speech.isListening) return;
    await _speech.listen(
      localeId: 'id_ID',
      listenFor: const Duration(seconds: 20),
      pauseFor: const Duration(seconds: 3),
      partialResults: true,
      onResult: (result) {
        final words = result.recognizedWords.trim();
        if (words.isEmpty || !mounted) return;
        setState(() => _heard = words);
        final lower = words.toLowerCase();
        if (lower.contains('hey jarvis') || lower.contains('hei jarvis') ||
            lower.contains('hai jarvis')) {
          _respondToWake();
        } else if (_reply == 'Hello, Sir. How can I help you?' &&
            result.finalResult) {
          _handleCommand(words);
        }
      },
    );
  }

  Future<void> _respondToWake() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = 'JARVIS aktif';
      _reply = 'Hello, Sir. How can I help you?';
    });
    await _speech.stop();
    await _tts.setLanguage('en-US');
    await _tts.speak('Hello, Sir. How can I help you?');
    await _tts.awaitSpeakCompletion(true);
    await _tts.setLanguage('id-ID');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _reply = 'Silakan berikan perintah dalam bahasa Indonesia.';
      _status = 'Menunggu perintah…';
    });
    _listen();
  }

  Future<void> _handleCommand(String command) async {
    if (_busy) return;
    final text = command.toLowerCase().trim();
    String answer = 'Maaf, perintah itu belum saya kenali.';
    String? packageName;
    if (text.contains('youtube')) {
      answer = 'Baik, saya akan membuka YouTube.';
      packageName = 'com.google.android.youtube';
    } else if (text.contains('whatsapp') || text.contains('wa')) {
      answer = 'Baik, saya akan membuka WhatsApp.';
      packageName = 'com.whatsapp';
    } else if (text.contains('kamera') || text.contains('camera')) {
      answer = 'Baik, saya akan membuka kamera.';
      packageName = 'camera';
    } else if (text.contains('pengaturan') || text.contains('setting')) {
      answer = 'Baik, saya akan membuka pengaturan.';
      packageName = 'settings';
    } else if (text.contains('jam berapa')) {
      final now = TimeOfDay.now();
      answer = 'Sekarang pukul ${now.format(context)}.';
    }
    setState(() {
      _busy = true;
      _reply = answer;
      _status = 'Menjalankan perintah…';
    });
    await _speech.stop();
    await _tts.setLanguage('id-ID');
    await _tts.speak(answer);
    if (packageName != null) {
      try {
        final intent = AndroidIntent(
          action: 'action_view',
          data: packageName == 'camera'
              ? 'content://media/external/images/media'
              : packageName == 'settings'
                  ? 'package:com.android.settings'
                  : 'https://play.google.com/store/apps/details?id=$packageName',
          package: packageName == 'camera' || packageName == 'settings'
              ? null
              : packageName,
        );
        await intent.launch();
      } catch (_) {
        // Some phones restrict direct app launching; the spoken reply remains available.
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = _enabled ? 'Mendengarkan “Hey Jarvis”…' : 'Siap';
    });
    if (_enabled) _listen();
  }

  @override
  void dispose() {
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.memory, color: Color(0xFF16B9FF), size: 28),
                  const SizedBox(width: 10),
                  const Text('J.A.R.V.I.S',
                      style: TextStyle(
                        letterSpacing: 4,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      )),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFF17618A)),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.circle,
                            size: 8,
                            color: _enabled
                                ? const Color(0xFF35E6B0)
                                : Colors.grey),
                        const SizedBox(width: 7),
                        Text(_enabled ? 'ONLINE' : 'STANDBY',
                            style: const TextStyle(
                                fontSize: 10, letterSpacing: 1.2)),
                      ],
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Container(
                width: 230,
                height: 230,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: const Color(0xFF1379B7).withValues(alpha: .45),
                      width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF008DFF).withValues(alpha: .14),
                      blurRadius: 55,
                      spreadRadius: 12,
                    )
                  ],
                ),
                child: Center(
                  child: Container(
                    width: 174,
                    height: 174,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        const Color(0xFF126A9D).withValues(alpha: .55),
                        const Color(0xFF08182B),
                      ]),
                      border: Border.all(
                          color: const Color(0xFF23B8FF), width: 2),
                    ),
                    child: const Icon(Icons.graphic_eq,
                        color: Color(0xFF65D7FF), size: 76),
                  ),
                ),
              ),
              const SizedBox(height: 34),
              const Text('JARVIS',
                  style: TextStyle(
                      fontSize: 32,
                      letterSpacing: 8,
                      fontWeight: FontWeight.w300)),
              const SizedBox(height: 10),
              Text(_status,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Color(0xFF6ECFFF), fontSize: 13)),
              const SizedBox(height: 28),
              _infoPanel('ANDA', _heard),
              const SizedBox(height: 12),
              _infoPanel('JARVIS', _reply),
              const Spacer(),
              GestureDetector(
                onTap: _toggleListening,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 82,
                  height: 82,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _enabled
                        ? const Color(0xFF123E5B)
                        : const Color(0xFF0C2138),
                    border: Border.all(
                        color: const Color(0xFF24BFFF), width: 2),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x3324BFFF),
                          blurRadius: 24,
                          spreadRadius: 3)
                    ],
                  ),
                  child: Icon(
                    _enabled ? Icons.mic : Icons.mic_none,
                    color: const Color(0xFF72D9FF),
                    size: 34,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(_enabled ? 'MATIKAN MIKROFON' : 'AKTIFKAN MIKROFON',
                  style: const TextStyle(
                      fontSize: 10, letterSpacing: 2, color: Colors.white70)),
              const SizedBox(height: 14),
              const Text('JARVIS hanya mendengarkan saat aplikasi aktif.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, color: Colors.white38)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoPanel(String title, String value) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1728),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF17334C)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    color: Color(0xFF52C8FF),
                    fontSize: 9,
                    letterSpacing: 2)),
            const SizedBox(height: 6),
            Text(value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13)),
          ],
        ),
      );
}
