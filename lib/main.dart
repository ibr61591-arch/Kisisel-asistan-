
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AsistanApp());
}

const gold = Color(0xFFD4AF37);
const bg = Color(0xFF10110F);
const panel = Color(0xFF1B1C19);

class AsistanApp extends StatelessWidget {
  const AsistanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kişisel AI Asistan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          primary: gold,
          secondary: gold,
          surface: panel,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: bg,
          foregroundColor: Colors.white,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: panel,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(
              color: gold.withOpacity(.25),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: gold),
          ),
        ),
      ),
      home: const AsistanEkrani(),
    );
  }
}

class AsistanEkrani extends StatefulWidget {
  const AsistanEkrani({super.key});

  @override
  State<AsistanEkrani> createState() => _AsistanEkraniState();
}

class _AsistanEkraniState extends State<AsistanEkrani> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _speech = stt.SpeechToText();
  final _tts = FlutterTts();

  final List<Map<String, String>> _messages = [];

  String _apiKey = '';
  String _model = 'gemini-3.8-flash';

  String _systemPrompt =
      'Sen Türkçe konuşan, açık, doğru ve yardımcı bir kişisel yapay zeka asistanısın. Bilmediğin konularda bunu açıkça belirt.';

  bool _loading = false;
  bool _listening = false;
  bool _voiceReply = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    setState(() {
      _apiKey = prefs.getString('gemini_api_key') ?? '';

      _model = prefs.getString('gemini_model') ??
          'gemini-3.8-flash';

      _systemPrompt =
          prefs.getString('system_prompt') ?? _systemPrompt;

      _voiceReply = prefs.getBool('voice_reply') ?? true;

      final raw = prefs.getString('chat_history');

      if (raw != null) {
        try {
          final decoded = jsonDecode(raw) as List;

          _messages.addAll(
            decoded.map(
              (e) => Map<String, String>.from(e),
            ),
          );
        } catch (_) {
          _messages.clear();
        }
      }
    });

    await _tts.setLanguage('tr-TR');

    if (_apiKey.isEmpty && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _settings();
      });
    }
  }

  Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(
      'chat_history',
      jsonEncode(_messages),
    );
  }

  Future<void> _settings() async {
    final key = TextEditingController(text: _apiKey);
    final model = TextEditingController(text: _model);
    final prompt = TextEditingController(text: _systemPrompt);

    bool voice = _voiceReply;

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setDialog) {
              return AlertDialog(
                backgroundColor: panel,
                title: const Text('Asistan Ayarları'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: key,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Gemini API anahtarı',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: model,
                        decoration: const InputDecoration(
                          labelText: 'Gemini model adı',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: prompt,
                        minLines: 3,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: 'Asistan talimatı',
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Yanıtları sesli oku'),
                        activeColor: gold,
                        value: voice,
                        onChanged: (v) {
                          setDialog(() => voice = v);
                        },
                      ),
                      Text(
                        'API anahtarı cihazda saklanır. '
                        'APK içerisindeki istemci anahtarı '
                        'tamamen gizli değildir.',
                        style: TextStyle(
                          color: Colors.grey.shade400,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Vazgeç'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () async {
                      final prefs =
                          await SharedPreferences.getInstance();

                      final newKey = key.text.trim();

                      final newModel = model.text.trim().isEmpty
                          ? 'gemini-3.8-flash'
                          : model.text.trim();

                      final newPrompt = prompt.text.trim().isEmpty
                          ? _systemPrompt
                          : prompt.text.trim();

                      await prefs.setString(
                        'gemini_api_key',
                        newKey,
                      );

                      await prefs.setString(
                        'gemini_model',
                        newModel,
                      );

                      await prefs.setString(
                        'system_prompt',
                        newPrompt,
                      );

                      await prefs.setBool(
                        'voice_reply',
                        voice,
                      );

                      if (!mounted) return;

                      setState(() {
                        _apiKey = newKey;
                        _model = newModel;
                        _systemPrompt = newPrompt;
                        _voiceReply = voice;
                      });

                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                    },
                    child: const Text('Kaydet'),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      key.dispose();
      model.dispose();
      prompt.dispose();
    }
  }

  Future<String> _ask(String question) async {
    if (_apiKey.trim().isEmpty) {
      return 'Önce Ayarlar bölümünden Gemini API anahtarını eklemelisin.';
    }

    try {
      final ai = GenerativeModel(
        model: _model.trim(),
        apiKey: _apiKey.trim(),
      );

      // Son eklenen mesaj mevcut sorumuzdur.
      // Bu nedenle geçmişten çıkarıyoruz.
      final previousMessages = _messages.length > 1
          ? _messages.sublist(0, _messages.length - 1)
          : <Map<String, String>>[];

      final recent = previousMessages.length > 12
          ? previousMessages.sublist(
              previousMessages.length - 12,
            )
          : previousMessages;

      final history = recent.map((m) {
        final role = m['role'] == 'user'
            ? 'Kullanıcı'
            : 'Asistan';

        return '$role: ${m['text'] ?? ''}';
      }).join('\n');

      final prompt = '''
$_systemPrompt

Önceki konuşma:
$history

Kullanıcının yeni mesajı:
$question
''';

      for (int attempt = 1; attempt <= 3; attempt++) {
        try {
          final result = await ai.generateContent(
            [Content.text(prompt)],
          ).timeout(
            const Duration(seconds: 120),
          );

          final answer = result.text?.trim();

          if (answer != null && answer.isNotEmpty) {
            return answer;
          }

          return 'Gemini boş yanıt verdi. Tekrar deneyebilirsin.';
        } on TimeoutException {
          if (attempt == 3) {
            return 'Gemini yanıt vermedi. İnternet bağlantını kontrol edip tekrar dene.';
          }
        } catch (e) {
          final error = e.toString().toLowerCase();

          final retryable = error.contains('429') ||
              error.contains('503') ||
              error.contains('unavailable') ||
              error.contains('resource_exhausted') ||
              error.contains('500') ||
              error.contains('server error');

          if (!retryable) {
            return 'Gemini API hatası: $e';
          }

          if (attempt == 3) {
            return 'Gemini sunucusu şu anda yoğun. Biraz sonra tekrar dene. ($e)';
          }
        }

        await Future.delayed(
          Duration(seconds: attempt * 2),
        );
      }

      return 'Bağlantı kurulamadı. Tekrar dene.';
    } catch (e) {
      return 'Gemini bağlantı hatası: $e';
    }
  }

  Future<void> _send([String? value]) async {
    final question = (value ?? _input.text).trim();

    if (question.isEmpty || _loading) return;

    _input.clear();

    setState(() {
      _messages.add({
        'role': 'user',
        'text': question,
      });

      _loading = true;
    });

    await _saveHistory();

    if (!mounted) return;

    _toBottom();

    final answer = await _ask(question);

    if (!mounted) return;

    setState(() {
      _messages.add({
        'role': 'assistant',
        'text': answer,
      });

      _loading = false;
    });

    await _saveHistory();

    if (!mounted) return;

    _toBottom();

    if (_voiceReply) {
      await _tts.speak(answer);
    }
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;

      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _listen() async {
    if (_listening) {
      await _speech.stop();

      if (mounted) {
        setState(() => _listening = false);
      }

      return;
    }

    final available = await _speech.initialize(
      onStatus: (status) {
        if ((status == 'done' ||
                status == 'notListening') &&
            mounted) {
          setState(() => _listening = false);
        }
      },
      onError: (_) {
        if (mounted) {
          setState(() => _listening = false);
        }
      },
    );

    if (!mounted) return;

    if (!available) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ses tanıma kullanılamıyor veya izin verilmedi.',
          ),
        ),
      );

      return;
    }

    setState(() => _listening = true);

    await _speech.listen(
      localeId: 'tr_TR',
      onResult: (result) {
        if (!mounted) return;

        _input.text = result.recognizedWords;

        _input.selection = TextSelection.collapsed(
          offset: _input.text.length,
        );

        if (result.finalResult) {
          setState(() => _listening = false);

          _send(result.recognizedWords);
        }
      },
    );
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: panel,
          title: const Text('Sohbet temizlensin mi?'),
          content: const Text(
            'Bu cihazda saklanan sohbet geçmişi silinecek.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Temizle'),
            ),
          ],
        );
      },
    );

    if (ok == true && mounted) {
      setState(() => _messages.clear());

      await _saveHistory();
      await _tts.stop();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sohbet geçmişi temizlendi.'),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();

    unawaited(_speech.stop());
    unawaited(_tts.stop());

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.auto_awesome, color: gold),
            SizedBox(width: 9),
            Text(
              'Kişisel AI Asistan',
              style: TextStyle(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sohbeti temizle',
            onPressed: _clear,
            icon: const Icon(Icons.delete_outline),
          ),
          IconButton(
            tooltip: 'Ayarlar',
            onPressed: _settings,
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome,
                            size: 56,
                            color: gold,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Merhaba! Nasıl yardımcı olabilirim?',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Mesajını yazabilir veya mikrofonu kullanabilirsin.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(14),
                    itemCount: _messages.length,
                    itemBuilder: (ctx, i) {
                      final user =
                          _messages[i]['role'] == 'user';

                      return Align(
                        alignment: user
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(
                            maxWidth:
                                MediaQuery.of(context).size.width *
                                    .84,
                          ),
                          margin: const EdgeInsets.symmetric(
                            vertical: 6,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: user
                                ? const Color(0xFF493A18)
                                : panel,
                            border: Border.all(
                              color: user
                                  ? gold.withOpacity(.45)
                                  : Colors.white10,
                            ),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: SelectableText(
                            _messages[i]['text'] ?? '',
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1.4,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),

          if (_loading)
            const LinearProgressIndicator(
              minHeight: 2,
              color: gold,
              backgroundColor: panel,
            ),

          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                10,
                9,
                10,
                10,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton.filledTonal(
                    onPressed: _loading ? null : _listen,
                    style: IconButton.styleFrom(
                      backgroundColor: _listening
                          ? Colors.red.shade900
                          : panel,
                      foregroundColor: _listening
                          ? Colors.white
                          : gold,
                    ),
                    icon: Icon(
                      _listening
                          ? Icons.mic
                          : Icons.mic_none,
                    ),
                  ),

                  const SizedBox(width: 7),

                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Mesajını yaz...',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 7),

                  IconButton.filled(
                    onPressed: _loading ? null : _send,
                    style: IconButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: Colors.black,
                    ),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
