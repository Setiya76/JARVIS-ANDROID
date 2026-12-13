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

class _JarvisHomeState extends State<JarvisHome> with WidgetsBindingObserver {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  bool _busy = false;
  bool _starting = false;
  bool _active = false;
  String _status = 'Menyiapkan mikrofon…';
  String _heard = 'Belum ada perintah.';
  String _reply = 'Silakan ucapkan perintah.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setup();
  }

  Future<void> _setup() async {
    try {
      await _tts.setLanguage('id-ID');
      await _tts.setSpeechRate(0.40);
      await _tts.setPitch(0.88);
      // Prefer a locally installed Indonesian voice with a male-sounding
      // variant when the device TTS engine exposes one.
      try {
        final voices = await _tts.getVoices;
        if (voices is List) {
          final idVoices = voices.where((v) {
            if (v is! Map) return false;
            final locale = (v['locale'] ?? '').toString().toLowerCase();
            return locale == 'id-id' || locale.startsWith('id-');
          }).toList();
          if (idVoices.isNotEmpty) {
            final preferred = idVoices.firstWhere(
              (v) => (v['name'] ?? '').toString().toLowerCase().contains('male'),
              orElse: () => idVoices.first,
            );
            await _tts.setVoice({
              'name': preferred['name'].toString(),
              'locale': preferred['locale'].toString(),
            });
          }
        }
      } catch (_) {
        // Keep the device's default Indonesian voice if voice selection fails.
      }
      _ready = await _speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'notListening' && _active && !_busy && !_starting) {
            _scheduleListen();
          }
        },
        onError: (error) {
          if (!mounted) return;
          // no_match means the recognizer heard no usable phrase; it is not fatal.
          if (error.errorMsg != 'error_no_match' &&
              error.errorMsg != 'error_speech_timeout') {
            setState(() => _status = 'Pengenal suara: ${error.errorMsg}');
          }
          if (_active && !_busy) _scheduleListen();
        },
      );
      if (!_ready) {
        if (mounted) setState(() => _status = 'Layanan suara tidak tersedia. Periksa izin mikrofon dan layanan Google.');
        return;
      }
      _active = true;
      if (mounted) setState(() => _status = 'Mendengarkan perintah…');
      _listen();
    } catch (e) {
      if (mounted) setState(() => _status = 'Gagal memulai mikrofon: $e');
    }
  }

  void _scheduleListen() {
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted && _active && !_busy && !_speech.isListening) _listen();
    });
  }

  Future<void> _listen() async {
    if (!_active || !_ready || _busy || _starting || _speech.isListening) return;
    _starting = true;
    try {
      await _speech.listen(
        localeId: 'id_ID',
        listenFor: const Duration(minutes: 10),
        pauseFor: const Duration(seconds: 60),
        partialResults: true,
        cancelOnError: false,
        listenMode: stt.ListenMode.dictation,
        onResult: (result) {
          final words = result.recognizedWords.trim();
          if (words.isEmpty || !mounted) return;
          setState(() {
            _heard = words;
            _status = 'Mengenali suara…';
          });
          // Speech recognizer may keep returning partial results without a finalResult.
          // Execute supported commands as soon as the full command phrase is visible.
          final normalized = words.toLowerCase();
          final commandReady = normalized.contains('buka youtube') ||
              normalized.contains('buka google') ||
              normalized.contains('buka whatsapp') ||
              normalized.contains('buka wa') ||
              normalized.contains('buka kamera') ||
              normalized.contains('buka pengaturan') ||
              normalized.contains('buka setelan') ||
              normalized.contains('jam berapa') ||
              normalized.contains('berhenti mendengarkan');
          if (result.finalResult || commandReady) _handleCommand(words);
        },
      );
    } finally {
      _starting = false;
    }
  }

  Future<void> _handleCommand(String command) async {
    if (_busy) return;
    final text = command.toLowerCase().trim();
    String answer = 'Maaf, perintah "$command" belum saya kenali.';
    String? packageName;
    String? webUrl;

    if (text.contains('youtube')) {
      answer = 'Baik, membuka YouTube.';
      packageName = 'com.google.android.youtube';
    } else if (text.contains('google')) {
      answer = 'Baik, membuka Google.';
      packageName = 'com.android.chrome';
      webUrl = 'https://www.google.com';
    } else if (text.contains('whatsapp') || text == 'buka wa') {
      answer = 'Baik, membuka WhatsApp.';
      packageName = 'com.whatsapp';
    } else if (text.contains('kamera')) {
      answer = 'Baik, membuka kamera.';
      packageName = 'camera';
    } else if (text.contains('pengaturan') || text.contains('setelan')) {
      answer = 'Baik, membuka pengaturan.';
      packageName = 'settings';
    } else if (text.contains('jam berapa')) {
      answer = 'Sekarang pukul ${TimeOfDay.now().format(context)}.';
    } else if (text == 'berhenti mendengarkan') {
      _active = false;
      answer = 'Baik, JARVIS berhenti mendengarkan. Buka ulang aplikasi untuk mengaktifkannya.';
    }

    setState(() {
      _busy = true;
      _reply = answer;
      _status = 'Memproses perintah…';
    });
    await _speech.stop();
    try {
      await _tts.setLanguage('id-ID');
      await _tts.awaitSpeakCompletion(true);
      await _tts.speak(answer);
      if (packageName != null) {
        try {
          if (packageName == 'camera') {
            await const AndroidIntent(action: 'android.media.action.IMAGE_CAPTURE').launch();
          } else if (packageName == 'settings') {
            await const AndroidIntent(action: 'android.settings.SETTINGS').launch();
          } else if (webUrl != null && packageName == 'com.android.chrome') {
            // Explicitly target Chrome for the Google URL. This avoids
            // Android's "Complete action using" app chooser.
            await AndroidIntent(
              action: 'android.intent.action.VIEW',
              data: webUrl,
              package: 'com.android.chrome',
            ).launch();
          } else {
            await AndroidIntent(
              action: 'android.intent.action.MAIN',
              category: 'android.intent.category.LAUNCHER',
              package: packageName,
            ).launch();
          }
        } catch (_) {
          if (webUrl != null && packageName == 'com.android.chrome') {
            try {
              // If Chrome is unavailable, try the Google app directly before
              // falling back to Android's generic link chooser.
              await const AndroidIntent(
                action: 'android.intent.action.MAIN',
                category: 'android.intent.category.LAUNCHER',
                package: 'com.google.android.googlequicksearchbox',
              ).launch();
            } catch (_) {
              if (mounted) {
                setState(() => _reply = 'Chrome dan aplikasi Google tidak ditemukan di HP ini.');
              }
            }
          } else if (mounted) {
            setState(() => _reply = 'Aplikasi tidak ditemukan atau tidak bisa dibuka di perangkat ini.');
          }
        }
      }
    } catch (_) {
      // Keep the assistant available even if text-to-speech fails.
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = _active ? 'Mendengarkan perintah…' : 'JARVIS dijeda';
        });
      }
      if (_active) _scheduleListen();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // This first stable version listens only while the app is visible.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _speech.stop();
    } else if (state == AppLifecycleState.resumed && _active && !_busy) {
      _scheduleListen();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _active = false;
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
                      style: TextStyle(letterSpacing: 4, fontSize: 19, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFF17618A)),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.circle, size: 8, color: Color(0xFF35E6B0)),
                        const SizedBox(width: 7),
                        const Text('LISTENING', style: TextStyle(fontSize: 10, letterSpacing: 1.2)),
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
                  border: Border.all(color: const Color(0xFF1379B7).withValues(alpha: .45), width: 1.5),
                  boxShadow: [BoxShadow(color: const Color(0xFF008DFF).withValues(alpha: .14), blurRadius: 55, spreadRadius: 12)],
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
                      border: Border.all(color: const Color(0xFF23B8FF), width: 2),
                    ),
                    child: const Icon(Icons.graphic_eq, color: Color(0xFF65D7FF), size: 76),
                  ),
                ),
              ),
              const SizedBox(height: 34),
              const Text('JARVIS', style: TextStyle(fontSize: 32, letterSpacing: 8, fontWeight: FontWeight.w300)),
              const SizedBox(height: 10),
              Text(_status, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF6ECFFF), fontSize: 13)),
              const SizedBox(height: 28),
              _infoPanel('ANDA', _heard),
              const SizedBox(height: 12),
              _infoPanel('JARVIS', _reply),
              const Spacer(),
              const Icon(Icons.mic, color: Color(0xFF72D9FF), size: 52),
              const SizedBox(height: 12),
              const Text('MIKROFON OTOMATIS AKTIF',
                  style: TextStyle(fontSize: 10, letterSpacing: 2, color: Colors.white70)),
              const SizedBox(height: 14),
              const Text('Ucapkan perintah langsung. Contoh: “Buka Google” atau “Buka YouTube”.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.white38)),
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
            Text(title, style: const TextStyle(color: Color(0xFF52C8FF), fontSize: 9, letterSpacing: 2)),
            const SizedBox(height: 6),
            Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
          ],
        ),
      );
}
