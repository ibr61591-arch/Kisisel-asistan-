import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';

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
              color: gold.withValues(alpha: 0.25),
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
  static final Uri _remoteConfigUri = Uri.https(
    'raw.' 'githubusercontent.com',
    '/ibr61591-arch/Kisisel-asistan-/main/uzaktan_ayarlar.json',
  );

  bool _remoteUpdateLoading = false;

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _speech = stt.SpeechToText();
  final _tts = FlutterTts();
  final _picker = ImagePicker();

  final List<Map<String, String>> _messages = [];

  String _apiKey = '';
  String _model = 'gemini-2.5-flash-lite';

  String _systemPrompt =
      'Sen Türkçe konuşan, açık, doğru ve yardımcı bir kişisel yapay zeka asistanısın. '
      'Fotoğrafları dikkatlice incele. Görmediğin ayrıntıları uydurma. '
      'Bilmediğin konularda bunu açıkça belirt.';

  bool _loading = false;
  bool _cancelRequested = false;
  bool _listening = false;
  bool _speaking = false;
  bool _voiceReply = true;

  @override
  void initState() {
    super.initState();
    _initTts();
    _load();
  }

  void _initTts() {
    _tts.setStartHandler(() {
      if (mounted) setState(() => _speaking = true);
    });
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _speaking = false);
    });
    _tts.setCancelHandler(() {
      if (mounted) setState(() => _speaking = false);
    });
    _tts.setErrorHandler((_) {
      if (mounted) setState(() => _speaking = false);
    });
  }

  String _cleanTextForSpeech(String text) {
    return text
        .replaceAll(RegExp(r'```[\s\(\S\)]*?```'), ' Kod bloğu. ')
        .replaceAll(RegExp(r'[*#_`~>]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> _speakText(String text) async {
    if (!_voiceReply) return;
    final clean = _cleanTextForSpeech(text);
    if (clean.isNotEmpty) {
      await _tts.speak(clean);
    }
  }

  Future<void> _stopSpeaking() async {
    await _tts.stop();
    if (mounted) {
      setState(() => _speaking = false);
    }
  }

  Future<void> _checkRemoteSettings({bool showMessage = true}) async {
    if (_remoteUpdateLoading) return;

    setState(() => _remoteUpdateLoading = true);

    try {
      final response = await http.get(
        _remoteConfigUri,
        headers: {
          'Cache-Control': 'no-cache',
          'Pragma': 'no-cache',
        },
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw Exception('GitHub bağlantı hatası: ${response.statusCode}');
      }

      final data = jsonDecode(utf8.decode(response.bodyBytes));

      if (data is! Map<String, dynamic>) {
        throw const FormatException('JSON biçimi geçersiz.');
      }

      if (data['remote_update_enabled'] != true) {
        if (showMessage && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Uzaktan güncelleme kapalı.')),
          );
        }
        return;
      }

      final newModel = data['model'];
      final newPrompt = data['system_prompt'];
      final newVoice = data['voice_reply'];
      final configVersion = data['config_version'];

      final prefs = await SharedPreferences.getInstance();

      if (newModel is String && newModel.trim().isNotEmpty) {
        await prefs.setString('gemini_model', newModel.trim());
      }

      if (newPrompt is String && newPrompt.trim().isNotEmpty) {
        await prefs.setString('system_prompt', newPrompt.trim());
      }

      if (newVoice is bool) {
        await prefs.setBool('voice_reply', newVoice);
      }

      if (configVersion is String) {
        await prefs.setString('remote_config_version', configVersion);
      }

      if (!mounted) return;

      setState(() {
        if (newModel is String && newModel.trim().isNotEmpty) {
          _model = newModel.trim();
        }

        if (newPrompt is String && newPrompt.trim().isNotEmpty) {
          _systemPrompt = newPrompt.trim();
        }

        if (newVoice is bool) {
          _voiceReply = newVoice;
        }
      });

      if (showMessage && mounted) {
        final announcement = data['announcement'];

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              announcement is String && announcement.isNotEmpty
                  ? announcement
                  : 'Uzaktan ayarlar güncellendi.',
            ),
          ),
        );
      }
    } catch (e) {
      if (showMessage && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ayarlar alınamadı: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _remoteUpdateLoading = false);
      }
    }
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();

    if (!mounted) return;

    setState(() {
      _apiKey = prefs.getString('gemini_api_key') ?? '';
      _model = prefs.getString('gemini_model') ?? 'gemini-2.5-flash-lite';
      _systemPrompt = prefs.getString('system_prompt') ?? _systemPrompt;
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
    await _checkRemoteSettings(showMessage: false);

    if (_apiKey.isEmpty && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _settings();
      });
    }
  }
    Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();

    final trimmed = _messages.length > 100
        ? _messages.sublist(_messages.length - 100)
        : _messages;

    final history = trimmed.map((message) {
      return {
        'role': message['role'] ?? '',
        'text': message['text'] ?? '',
      };
    }).toList();

    await prefs.setString(
      'chat_history',
      jsonEncode(history),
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
                        activeThumbColor: gold,
                        value: voice,
                        onChanged: (v) {
                          setDialog(() => voice = v);
                        },
                      ),
                      Text(
                        'API anahtarı cihazda saklanır. '
                        'Kota dolduğunda otomatik olarak yedek modellere geçilir.',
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
                      final prefs = await SharedPreferences.getInstance();

                      final newKey = key.text.trim();
                      final newModel = model.text.trim().isEmpty
                          ? 'gemini-2.5-flash-lite'
                          : model.text.trim();
                      final newPrompt = prompt.text.trim().isEmpty
                          ? _systemPrompt
                          : prompt.text.trim();

                      await prefs.setString('gemini_api_key', newKey);
                      await prefs.setString('gemini_model', newModel);
                      await prefs.setString('system_prompt', newPrompt);
                      await prefs.setBool('voice_reply', voice);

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

  // Son 6 mesajı bağlam olarak alır (hız ve kota tasarrufu sağlar)
  List<Map<String, String>> _recentHistory() {
    final validMessages = _messages
        .where((m) => (m['text'] ?? '').trim().isNotEmpty)
        .toList();

    final previous = validMessages.length > 1
        ? validMessages.sublist(0, validMessages.length - 1)
        : <Map<String, String>>[];

    final recent = previous.length > 6
        ? previous.sublist(previous.length - 6)
        : previous;

    return recent;
  }

  String _makePrompt(String question) {
    final history = _recentHistory().map((m) {
      final role = m['role'] == 'user' ? 'Kullanıcı' : 'Asistan';
      return '$role: ${m['text'] ?? ''}';
    }).join('\n');

    return '''
$_systemPrompt

Önceki konuşma:
$history

Kullanıcının yeni mesajı:
$question
''';
  }

  Future<String> _generateStream(
    Content content,
    void Function(String partialText) onChunk,
  ) async {
    if (_apiKey.trim().isEmpty) {
      return 'Önce Ayarlar bölümünden Gemini API anahtarını eklemelisin.';
    }

    final candidates = <String>{
      _model.trim(),
      'gemini-2.5-flash-lite',
      'gemini-2.5-flash',
      'gemini-2.0-flash',
    }.toList();

    String lastError = '';

    for (final modelName in candidates) {
      if (_cancelRequested) return 'İstek iptal edildi.';

      try {
        final ai = GenerativeModel(
          model: modelName,
          apiKey: _apiKey.trim(),
        );

        final buffer = StringBuffer();
        final stream = ai
            .generateContentStream([content])
            .timeout(const Duration(seconds: 90));

        await for (final chunk in stream) {
          if (_cancelRequested) {
            return buffer.isNotEmpty ? buffer.toString() : 'İstek iptal edildi.';
          }

          final part = chunk.text;
          if (part != null && part.isNotEmpty) {
            buffer.write(part);
            onChunk(buffer.toString());
          }
        }

        final answer = buffer.toString().trim();
        if (answer.isNotEmpty) {
          return answer;
        }
      } catch (e) {
        final error = e.toString().toLowerCase();
        lastError = e.toString();

        final isQuotaOrMissing = error.contains('429') ||
            error.contains('quota') ||
            error.contains('resource_exhausted') ||
            error.contains('not found') ||
            error.contains('404');

        if (isQuotaOrMissing) {
          continue;
        }

        return 'Gemini API hatası: $e';
      }
    }

    return 'Tüm modellerin kotası doldu veya yanıt alınamadı. Lütfen daha sonra tekrar dene.\n($lastError)';
  }

  void _cancelLoading() {
    if (!_loading) return;
    setState(() {
      _cancelRequested = true;
      _loading = false;
    });
  }

  Future<void> _send([String? value]) async {
    final question = (value ?? _input.text).trim();

    if (question.isEmpty || _loading) return;

    await _stopSpeaking();
    _input.clear();

    setState(() {
      _messages.add({
        'role': 'user',
        'text': question,
      });
      _messages.add({
        'role': 'assistant',
        'text': '...',
      });
      _loading = true;
      _cancelRequested = false;
    });

    final assistantIndex = _messages.length - 1;
    _toBottom();

    final prompt = _makePrompt(question);
    final answer = await _generateStream(
      Content.text(prompt),
      (partial) {
        if (!mounted || _cancelRequested) return;
        setState(() {
          _messages[assistantIndex]['text'] = partial;
        });
        _toBottom();
      },
    );

    if (!mounted) return;

    setState(() {
      _messages[assistantIndex]['text'] = answer;
      _loading = false;
    });

    await _saveHistory();
    _toBottom();

    if (!_cancelRequested) {
      await _speakText(answer);
    }
  }
  Future<void> _showImageOptions() async {
    if (_loading) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Fotoğraf ekle',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: gold),
                title: const Text('Galeriden seç'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt, color: gold),
                title: const Text('Kamerayla fotoğraf çek'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.camera);
                },
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  String _getMimeType(String path) {
    final extension = path.split('.').last.toLowerCase();

    switch (extension) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'heic':
        return 'image/heic';
      default:
        return 'image/jpeg';
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_loading) return;

    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      final mimeType = _getMimeType(picked.path);

      if (!mounted) return;

      final questionController = TextEditingController();

      final question = await showDialog<String>(
        context: context,
        builder: (ctx) {
          return AlertDialog(
            backgroundColor: panel,
            title: const Text('Fotoğrafı incele'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    bytes,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: questionController,
                  autofocus: true,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Bu fotoğraf hakkında ne öğrenmek istiyorsun?',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('İptal'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: gold,
                  foregroundColor: Colors.black,
                ),
                onPressed: () {
                  Navigator.pop(ctx, questionController.text);
                },
                child: const Text('Gönder'),
              ),
            ],
          );
        },
      );

      questionController.dispose();

      if (question == null || !mounted) return;

      final prompt = question.trim().isEmpty
          ? 'Bu fotoğrafı ayrıntılı şekilde incele ve bana açıkla.'
          : question.trim();

      await _sendImage(bytes, mimeType, prompt);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Fotoğraf alınamadı: $e'),
        ),
      );
    }
  }

  Future<void> _sendImage(
    Uint8List bytes,
    String mimeType,
    String question,
  ) async {
    if (_loading) return;

    await _stopSpeaking();

    setState(() {
      _messages.add({
        'role': 'user',
        'text': question,
        'image': base64Encode(bytes),
        'mime': mimeType,
      });
      _messages.add({
        'role': 'assistant',
        'text': '...',
      });
      _loading = true;
      _cancelRequested = false;
    });

    final assistantIndex = _messages.length - 1;
    _toBottom();

    final prompt = '''
${_makePrompt(question)}

Kullanıcı ayrıca bir fotoğraf gönderdi.
Fotoğrafı incele ve sorusuna fotoğrafa dayanarak cevap ver.
Görselde seçilemeyen ayrıntılar hakkında kesin konuşma.
''';

    final content = Content.multi([
      TextPart(prompt),
      DataPart(mimeType, bytes),
    ]);

    final answer = await _generateStream(
      content,
      (partial) {
        if (!mounted || _cancelRequested) return;
        setState(() {
          _messages[assistantIndex]['text'] = partial;
        });
        _toBottom();
      },
    );

    if (!mounted) return;

    setState(() {
      _messages[assistantIndex]['text'] = answer;
      _loading = false;
    });

    await _saveHistory();
    _toBottom();

    if (!_cancelRequested) {
      await _speakText(answer);
    }
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;

      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 150),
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

    await _stopSpeaking();

    final available = await _speech.initialize(
      onStatus: (status) {
        if ((status == 'done' || status == 'notListening') && mounted) {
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
      await _stopSpeaking();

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

    Widget _messageContent(Map<String, String> message, bool isUser) {
    final image = message['image'];
    final text = message['text'] ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (image != null && image.isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              base64Decode(image),
              width: 230,
              height: 190,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 10),
        ],
        SelectableText(
          text,
          style: const TextStyle(
            fontSize: 15,
            height: 1.4,
          ),
        ),
        if (!isUser && text.isNotEmpty && text != '...') ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: text));
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Yanıt kopyalandı.'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.copy,
                      size: 14,
                      color: gold.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Kopyala',
                      style: TextStyle(
                        fontSize: 11,
                        color: gold.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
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
          if (_speaking)
            IconButton(
              tooltip: 'Sesi sustur',
              onPressed: _stopSpeaking,
              icon: const Icon(Icons.volume_off, color: Colors.redAccent),
            ),
          IconButton(
            tooltip: 'Uzaktan ayarları güncelle',
            onPressed:
                _remoteUpdateLoading ? null : () => _checkRemoteSettings(),
            icon: _remoteUpdateLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: gold,
                    ),
                  )
                : const Icon(Icons.cloud_sync, color: gold),
          ),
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
                            'Mesaj yazabilir, konuşabilir veya fotoğraf gönderebilirsin.',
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
                      final user = _messages[i]['role'] == 'user';

                      return Align(
                        alignment: user
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * .84,
                          ),
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: user ? const Color(0xFF493A18) : panel,
                            border: Border.all(
                              color: user
                                  ? gold.withValues(alpha: 0.45)
                                  : Colors.white10,
                            ),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: _messageContent(_messages[i], user),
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
              padding: const EdgeInsets.fromLTRB(8, 9, 8, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton.filledTonal(
                    onPressed: _loading ? null : _listen,
                    style: IconButton.styleFrom(
                      backgroundColor:
                          _listening ? Colors.red.shade900 : panel,
                      foregroundColor: _listening ? Colors.white : gold,
                    ),
                    icon: Icon(
                      _listening ? Icons.mic : Icons.mic_none,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Fotoğraf ekle',
                    onPressed: _loading ? null : _showImageOptions,
                    style: IconButton.styleFrom(
                      backgroundColor: panel,
                      foregroundColor: gold,
                    ),
                    icon: const Icon(Icons.add_a_photo_outlined),
                  ),
                  const SizedBox(width: 4),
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
                          horizontal: 14,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    tooltip: _loading ? 'Durdur' : 'Gönder',
                    onPressed: _loading ? _cancelLoading : _send,
                    style: IconButton.styleFrom(
                      backgroundColor: _loading ? Colors.redAccent : gold,
                      foregroundColor: _loading ? Colors.white : Colors.black,
                    ),
                    icon: Icon(
                      _loading ? Icons.stop : Icons.arrow_upward,
                    ),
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
