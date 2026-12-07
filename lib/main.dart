import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:http/http.dart' as http;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'market_center.dart';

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

class _AsistanEkraniState extends State<AsistanEkrani>
    with SingleTickerProviderStateMixin {
  static const String _repoOwner = 'ibr61591-arch';
  static const String _repoName = 'Kisisel-asistan-';
  static const String _codeFilePath = 'lib/main.dart';

  static final Uri _remoteConfigUri = Uri.https(
    'raw.' 'githubusercontent.com',
    '/$_repoOwner/$_repoName/main/uzaktan_ayarlar.json',
  );

  bool _remoteUpdateLoading = false;
  bool _selfCoding = false;

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _speech = stt.SpeechToText();
  final _tts = FlutterTts();
  final _picker = ImagePicker();

  final List<Map<String, String>> _messages = [];

  String _apiKey = '';
  String _groqApiKey = '';
  String _provider = 'gemini';
  String _groqModel = 'openai/gpt-oss-20b';
  String _githubToken = '';
  String _model = 'gemini-2.5-flash';
  String _profileName = 'Kullanıcı';
  String _profileEmail = '';
  String _profileBio = '';
  String _profilePhotoPath = '';
  List<String> _notes = [];
  double _speechRate = 0.52;

  String _systemPrompt =
      'Sen Türkçe konuşan, açık, doğru ve yardımcı bir kişisel yapay zeka asistanısın. '
      'Güncel bilgiler, haberler, hava durumu ve fiyatlar için Google Arama aracını kullan. '
      'Fotoğrafları dikkatlice incele. Görmediğin ayrıntıları uydurma. İnternet arama sonuçları verildiyse tarih ve kaynak bağlamını belirt; sonuç yoksa güncelmiş gibi konuşma.';

  List<String> _quickPrompts = [
    '/ara Güncel altın ve dolar fiyatları',
    '/ara Bugün Türkiye gündeminde neler var?',
    '/hava Kayseri',
    '/notlar',
    'Bana pratik bir akşam yemeği öner',
    'Bu metni özetle',
  ];

  bool _loading = false;
  bool _cancelRequested = false;
  bool _listening = false;
  bool _speaking = false;
  bool _voiceReply = true;
  late final AnimationController _voicePulse;

  @override
  void initState() {
    super.initState();
    _voicePulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..repeat(reverse: true);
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
        .replaceAll(RegExp(r'[*#_`~>]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> _speakText(String text) async {
    if (!_voiceReply) return;
    final clean = _cleanTextForSpeech(text);
    if (clean.isNotEmpty) {
      await _tts.setSpeechRate(_speechRate);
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
      final newRate = data['speech_rate'];
      final newQuick = data['quick_prompts'];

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
      if (newRate is num) {
        await prefs.setDouble('speech_rate', newRate.toDouble());
      }
      if (newQuick is List) {
        final list = newQuick
            .map((e) => e.toString())
            .where((e) => e.trim().isNotEmpty)
            .toList();
        if (list.isNotEmpty) {
          await prefs.setStringList('quick_prompts', list);
        }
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
        if (newRate is num) {
          _speechRate = newRate.toDouble();
        }
        if (newQuick is List) {
          final list = newQuick
              .map((e) => e.toString())
              .where((e) => e.trim().isNotEmpty)
              .toList();
          if (list.isNotEmpty) {
            _quickPrompts = list;
          }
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
      _groqApiKey = prefs.getString('groq_api_key') ?? '';
      _provider = prefs.getString('ai_provider') ?? 'gemini';
      _groqModel = prefs.getString('groq_model') ?? 'openai/gpt-oss-20b';
      _notes = prefs.getStringList('assistant_notes') ?? [];
      _githubToken = prefs.getString('github_token') ?? '';
      _model = prefs.getString('gemini_model') ?? 'gemini-2.5-flash';
      _profileName = prefs.getString('profile_name') ?? 'Kullanıcı';
      _profileEmail = prefs.getString('profile_email') ?? '';
      _profileBio = prefs.getString('profile_bio') ?? '';
      _profilePhotoPath = prefs.getString('profile_photo_path') ?? '';
      _systemPrompt = prefs.getString('system_prompt') ?? _systemPrompt;
      _voiceReply = prefs.getBool('voice_reply') ?? true;
      _speechRate = prefs.getDouble('speech_rate') ?? 0.52;

      final savedQuick = prefs.getStringList('quick_prompts');
      if (savedQuick != null && savedQuick.isNotEmpty) {
        _quickPrompts = savedQuick;
      }

      final raw = prefs.getString('chat_history');
      if (raw != null) {
        try {
          final decoded = jsonDecode(raw) as List;
          _messages.addAll(
            decoded.map((e) => Map<String, String>.from(e)),
          );
        } catch (_) {
          _messages.clear();
        }
      }
    });

    await _tts.setLanguage('tr-TR');
    await _tts.setSpeechRate(_speechRate);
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
        if (message['fileName'] != null) 'fileName': message['fileName']!,
        if (message['fileMime'] != null) 'fileMime': message['fileMime']!,
      };
    }).toList();

    await prefs.setString('chat_history', jsonEncode(history));
  }
  Future<void> _showProfile() async {
    final name = TextEditingController(text: _profileName);
    final email = TextEditingController(text: _profileEmail);
    final bio = TextEditingController(text: _profileBio);
    String photoPath = _profilePhotoPath;

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            backgroundColor: panel,
            title: const Text('Profil hesabım'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      CircleAvatar(
                        radius: 46,
                        backgroundColor: const Color(0xFF493A18),
                        backgroundImage: photoPath.isNotEmpty && File(photoPath).existsSync()
                            ? FileImage(File(photoPath))
                            : null,
                        child: photoPath.isEmpty || !File(photoPath).existsSync()
                            ? const Icon(Icons.person, size: 48, color: gold)
                            : null,
                      ),
                      IconButton.filled(
                        tooltip: 'Fotoğraf seç',
                        onPressed: () async {
                          final picked = await _picker.pickImage(
                            source: ImageSource.gallery,
                            imageQuality: 85,
                            maxWidth: 900,
                          );
                          if (picked != null) {
                            setDialogState(() => photoPath = picked.path);
                          }
                        },
                        icon: const Icon(Icons.camera_alt, size: 18),
                        style: IconButton.styleFrom(
                          backgroundColor: gold,
                          foregroundColor: Colors.black,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Ad / Görünen ad',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'E-posta (isteğe bağlı)',
                      prefixIcon: Icon(Icons.mail_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bio,
                    maxLines: 3,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: 'Hakkımda',
                      prefixIcon: Icon(Icons.notes),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Bu profil şimdilik yalnızca bu cihazda saklanır. Çevrim içi giriş veya hesap eşitlemesi yapmaz.',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 11),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: gold,
                  foregroundColor: Colors.black,
                ),
                onPressed: () async {
                  final prefs = await SharedPreferences.getInstance();
                  final savedName = name.text.trim().isEmpty
                      ? 'Kullanıcı'
                      : name.text.trim();
                  await prefs.setString('profile_name', savedName);
                  await prefs.setString('profile_email', email.text.trim());
                  await prefs.setString('profile_bio', bio.text.trim());
                  await prefs.setString('profile_photo_path', photoPath);
                  if (!mounted) return;
                  setState(() {
                    _profileName = savedName;
                    _profileEmail = email.text.trim();
                    _profileBio = bio.text.trim();
                    _profilePhotoPath = photoPath;
                  });
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                },
                child: const Text('Profili kaydet'),
              ),
            ],
          ),
        ),
      );
    } finally {
      name.dispose();
      email.dispose();
      bio.dispose();
    }
  }

  Future<void> _settings() async {
    final key = TextEditingController(text: _apiKey);
    final groqKey = TextEditingController(text: _groqApiKey);
    final ghToken = TextEditingController(text: _githubToken);
    final model = TextEditingController(text: _model);
    final prompt = TextEditingController(text: _systemPrompt);

    bool voice = _voiceReply;
    String provider = _provider;
    double rate = _speechRate;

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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: key,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Gemini API anahtarı',
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: provider,
                        decoration: const InputDecoration(labelText: 'Yapay zekâ sağlayıcısı'),
                        items: const [
                          DropdownMenuItem(value: 'gemini', child: Text('Google Gemini')),
                          DropdownMenuItem(value: 'groq', child: Text('Groq – GPT-OSS 20B (ücretsiz katman)')),
                        ],
                        onChanged: (v) { if (v != null) setDialog(() => provider = v); },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: groqKey,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Groq API anahtarı (ücretsiz katman)'),
                      ),
                      const SizedBox(height: 5),
                      Text('Not: Fotoğraf ve dosya analizi Gemini API anahtarını kullanır.', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                      const SizedBox(height: 12),
                      TextField(
                        controller: ghToken,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'GitHub Token (Kendini Geliştirme)',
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
                      if (voice) ...[
                        Text(
                          'Okuma Hızı: ${(rate * 2).toStringAsFixed(1)}x',
                          style: TextStyle(
                            color: Colors.grey.shade300,
                            fontSize: 13,
                          ),
                        ),
                        Slider(
                          value: rate,
                          min: 0.3,
                          max: 0.9,
                          divisions: 6,
                          activeColor: gold,
                          onChanged: (v) {
                            setDialog(() => rate = v);
                          },
                        ),
                      ],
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
                      final newGroqKey = groqKey.text.trim();
                      final newGh = ghToken.text.trim();
                      final newModel = model.text.trim().isEmpty
                          ? 'gemini-2.5-flash'
                          : model.text.trim();
                      final newPrompt = prompt.text.trim().isEmpty
                          ? _systemPrompt
                          : prompt.text.trim();

                      await prefs.setString('gemini_api_key', newKey);
                      await prefs.setString('groq_api_key', newGroqKey);
                      await prefs.setString('ai_provider', provider);
                      await prefs.setString('groq_model', 'openai/gpt-oss-20b');
                      await prefs.setString('github_token', newGh);
                      await prefs.setString('gemini_model', newModel);
                      await prefs.setString('system_prompt', newPrompt);
                      await prefs.setBool('voice_reply', voice);
                      await prefs.setDouble('speech_rate', rate);

                      if (!mounted) return;

                      setState(() {
                        _apiKey = newKey;
                        _groqApiKey = newGroqKey;
                        _provider = provider;
                        _groqModel = 'openai/gpt-oss-20b';
                        _githubToken = newGh;
                        _model = newModel;
                        _systemPrompt = newPrompt;
                        _voiceReply = voice;
                        _speechRate = rate;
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
      groqKey.dispose();
      ghToken.dispose();
      model.dispose();
      prompt.dispose();
    }
  }
  Future<void> _showSelfImproveDialog() async {
    if (_loading || _selfCoding) return;

    if (_githubToken.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Önce Ayarlar bölümünden GitHub Token eklemelisin.'),
        ),
      );
      _settings();
      return;
    }

    final featureController = TextEditingController();

    final request = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: panel,
          title: const Row(
            children: [
              Icon(Icons.auto_fix_high, color: gold),
              SizedBox(width: 8),
              Text('Kendini Geliştir'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Uygulamaya hangi yeni özelliği eklemek istiyorsun? Asistan mevcut kodunu okuyup güncelleyecek ve doğrudan GitHub depona yazacak.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: featureController,
                autofocus: true,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText:
                      'Örn: Üst bara tüm sohbeti tek tıkla kopyalama butonu ekle...',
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
                Navigator.pop(ctx, featureController.text);
              },
              child: const Text('Kodu Yaz & Gönder'),
            ),
          ],
        );
      },
    );

    featureController.dispose();

    if (request == null || request.trim().isEmpty || !mounted) return;
    await _runSelfImprove(request.trim());
  }

  Future<void> _runSelfImprove(String featureRequest) async {
    setState(() {
      _selfCoding = true;
      _messages.add({
        'role': 'user',
        'text': '[Kendini Geliştir]: $featureRequest',
      });
      _messages.add({
        'role': 'assistant',
        'text': '1/3: GitHub deposundan mevcut kod okunuyor...',
      });
    });

    final msgIndex = _messages.length - 1;
    _toBottom();

    try {
      final apiUri = Uri.https(
        'api.github.com',
        '/repos/$_repoOwner/$_repoName/contents/$_codeFilePath',
      );

      final headers = {
        'Authorization': 'Bearer ${_githubToken.trim()}',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      };

      final getRes = await http
          .get(apiUri, headers: headers)
          .timeout(const Duration(seconds: 20));

      if (getRes.statusCode != 200) {
        throw Exception('GitHub dosya okuma hatası: ${getRes.statusCode}');
      }

      final fileJson = jsonDecode(getRes.body) as Map<String, dynamic>;
      final sha = fileJson['sha'] as String;
      final rawContent = (fileJson['content'] as String).replaceAll('\n', '');
      final currentCode = utf8.decode(base64Decode(rawContent));

      if (!mounted) return;
      setState(() {
        _messages[msgIndex]['text'] =
            '2/3: Google araştırılıyor ve yeni kod yazılıyor (30-60 sn sürebilir)...';
      });
      _toBottom();

      final ai = GenerativeModel(
        model: _model.trim(),
        apiKey: _apiKey.trim(),
      );

      final codingPrompt =
          'Sen kıdemli bir Flutter geliştiricisisin. Aşağıda lib/main.dart dosyasının tam kodu var.\n'
          'Kullanıcının yeni özellik isteği: "$featureRequest"\n'
          'Kurallar:\n'
          '1. Mevcut hiçbir özelliği bozmadan ve silmeden yeni özelliği koda entegre et.\n'
          '2. Ekstra pubspec.yaml paketi gerektirmeyen yerleşik Flutter kodları kullan.\n'
          '3. SADECE ve SADECE lib/main.dart dosyasının yeni tam Dart kodunu döndür. Açıklama veya markdown bloğu ekleme.\n\n'
          'MEVCUT KOD:\n$currentCode';

      final response = await ai
          .generateContent([Content.text(codingPrompt)])
          .timeout(const Duration(seconds: 120));

      var newCode = (response.text ?? '').trim();
      final lines = newCode.split('\n');
      if (lines.isNotEmpty && lines.first.trim().startsWith('```')) {
        lines.removeAt(0);
      }
      if (lines.isNotEmpty && lines.last.trim().startsWith('```')) {
        lines.removeLast();
      }
      newCode = lines.join('\n').trim();

      if (newCode.length < 1500 ||
          !newCode.contains('void main()') ||
          !newCode.endsWith('}')) {
        throw Exception(
          'Üretilen kod eksik kaldı, deponun bozulmaması için iptal edildi.',
        );
      }

      if (!mounted) return;
      setState(() {
        _messages[msgIndex]['text'] =
            '3/3: Yeni kod GitHub deposuna kaydediliyor...';
      });
      _toBottom();

      final putBody = jsonEncode({
        'message': 'AI Self-Update: $featureRequest',
        'content': base64Encode(utf8.encode(newCode)),
        'sha': sha,
      });

      final putRes = await http
          .put(apiUri, headers: headers, body: putBody)
          .timeout(const Duration(seconds: 25));

      if (putRes.statusCode != 200 && putRes.statusCode != 201) {
        throw Exception('GitHub yazma hatası: ${putRes.statusCode}');
      }

      const successMsg =
          'İşlem Tamam! Yeni özellik kodlandı ve GitHub depona (lib/main.dart) başarıyla yazıldı.\n\nŞimdi Codemagic üzerinden yeni APK derlemesini başlatıp kurabilirsin!';

      if (!mounted) return;
      setState(() {
        _messages[msgIndex]['text'] = successMsg;
        _selfCoding = false;
      });

      await _saveHistory();
      _toBottom();
      await _speakText(
        'Yeni özellik kodlandı ve GitHub depona yazıldı. APK derleyip kurabilirsin.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages[msgIndex]['text'] = 'Kendini geliştirme başarısız oldu: $e';
        _selfCoding = false;
      });
      await _saveHistory();
    }
  }
  bool _needsLiveSearch(String question) {
    final q = question.toLowerCase();
    return q.startsWith('/ara ') || q.startsWith('/hava') ||
        RegExp(r'\b(güncel|bugün|şu an|şimdi|son dakika|haber|hava durumu|kaç tl|fiyatı|kur|dolar|euro|altın|gram altın|bitcoin|son durum|2026)\b').hasMatch(q);
  }

  String _decodeHtml(String value) => value
      .replaceAll('&amp;', '&').replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'").replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<').replaceAll('&gt;', '>');

  Future<String> _searchInternet(String query) async {
    try {
      final uri = Uri.https('html.duckduckgo.com', '/html/', {'q': query});
      final response = await http.get(uri, headers: {
        'User-Agent': 'Mozilla/5.0 (Android) AppleWebKit/537.36 Chrome/120 Safari/537.36'
      }).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return 'Canlı arama şu an yanıt vermedi.';
      final html = utf8.decode(response.bodyBytes, allowMalformed: true);
      final results = <String>[];
      final anchors = RegExp(r'<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>(.*?)</a>', dotAll: true)
          .allMatches(html).toList();
      final snippets = RegExp(r'<a[^>]*class="result__snippet"[^>]*>(.*?)</a>|<div[^>]*class="result__snippet"[^>]*>(.*?)</div>', dotAll: true)
          .allMatches(html).toList();
      for (var i = 0; i < anchors.length && i < 5; i++) {
        final anchor = anchors[i];
        final url = _decodeHtml(anchor.group(1) ?? '');
        final title = _decodeHtml((anchor.group(2) ?? '').replaceAll(RegExp(r'<[^>]+>'), '')).trim();
        final rawSnippet = i < snippets.length ? (snippets[i].group(1) ?? snippets[i].group(2) ?? '') : '';
        final snippet = _decodeHtml(rawSnippet.replaceAll(RegExp(r'<[^>]+>'), '')).trim();
        results.add('$title\n$snippet\nKaynak: $url');
      }
      return results.isEmpty ? 'Arama sonuçları alınamadı; yanıtında güncel olduğunu iddia etme.'
          : 'İNTERNET ARAMA SONUÇLARI (kaynak metinleri):\n${results.join('\n\n')}\n\nBu bilgileri kaynakların güncelliğini belirterek özetle; sonuçlarda olmayan ayrıntıları uydurma.';
    } catch (e) {
      return 'Canlı internet araması başarısız oldu: $e';
    }
  }

  String _weatherDescription(int code) {
    if (code == 0) return 'Açık';
    if (code <= 3) return 'Az bulutlu / parçalı bulutlu';
    if (code == 45 || code == 48) return 'Sisli';
    if (code >= 51 && code <= 57) return 'Çisenti';
    if (code >= 61 && code <= 67) return 'Yağmurlu';
    if (code >= 71 && code <= 77) return 'Kar yağışlı';
    if (code >= 80 && code <= 82) return 'Sağanak yağışlı';
    if (code >= 85 && code <= 86) return 'Kar sağanağı';
    if (code >= 95) return 'Gök gürültülü fırtına';
    return 'Değişken hava koşulları';
  }

  Future<String> _fetchWeather(String city) async {
    try {
      final place = city.trim().isEmpty ? 'Kayseri' : city.trim();
      final geo = await http.get(Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
        'name': place, 'count': '1', 'language': 'tr', 'format': 'json'
      })).timeout(const Duration(seconds: 12));
      final geoData = jsonDecode(utf8.decode(geo.bodyBytes));
      final locations = geoData['results'] as List?;
      if (locations == null || locations.isEmpty) return '$place için konum bulunamadı.';
      final location = locations.first;
      final lat = location['latitude'];
      final lon = location['longitude'];
      final forecast = await http.get(Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': '$lat', 'longitude': '$lon',
        'current': 'temperature_2m,relative_humidity_2m,apparent_temperature,precipitation,weather_code,wind_speed_10m',
        'timezone': 'auto'
      })).timeout(const Duration(seconds: 12));
      final data = jsonDecode(utf8.decode(forecast.bodyBytes));
      final current = data['current'];
      if (current == null) return 'Hava durumu bilgisi şu anda alınamadı.';
      return 'CANLI HAVA DURUMU – ${location['name']}, ${location['country']}\n'
          'Sıcaklık: ${current['temperature_2m']} °C\n'
          'Hissedilen: ${current['apparent_temperature']} °C\n'
          'Nem: %${current['relative_humidity_2m']}\n'
          'Rüzgâr: ${current['wind_speed_10m']} km/sa\n'
          'Yağış: ${current['precipitation']} mm\n'
          'Durum: ${_weatherDescription((current['weather_code'] as num).toInt())}\n'
          'Ölçüm zamanı: ${current['time']}\n'
          'Bu ölçümü kullanıcıya açıkla; hava kodunu kesin hava durumu metnine çeviremiyorsan kodu belirt.';
    } catch (e) {
      return 'Canlı hava durumu alınamadı: $e';
    }
  }

  Future<void> _handleNoteCommand(String question) async {
    final q = question.trim();
    final lower = q.toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    if (lower.startsWith('/not ' ) || lower.startsWith('bunu not al')) {
      final note = lower.startsWith('/not ') ? q.substring(5).trim()
          : q.replaceFirst(RegExp('bunu not al', caseSensitive: false), '').trim();
      if (note.isEmpty) return;
      _notes.add(note);
      await prefs.setStringList('assistant_notes', _notes);
      if (mounted) setState(() => _messages.add({'role':'assistant','text':'Notunu kaydettim: $note'}));
      await _saveHistory();
      return;
    }
    if (lower == '/notlar' || lower.contains('notlarımı göster') || lower.contains('notlarimı göster')) {
      final text = _notes.isEmpty ? 'Henüz kayıtlı notun yok.'
          : 'Kayıtlı notların:\n${_notes.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n')}';
      if (mounted) setState(() => _messages.add({'role':'assistant','text':text}));
      await _saveHistory();
      return;
    }
  }

  List<Map<String, String>> _recentHistory() {
    final validMessages = _messages
        .where((m) => (m['text'] ?? '').trim().isNotEmpty)
        .toList();

    final previous = validMessages.length > 1
        ? validMessages.sublist(0, validMessages.length - 1)
        : <Map<String, String>>[];

    return previous.length > 6
        ? previous.sublist(previous.length - 6)
        : previous;
  }

  String _makePrompt(String question) {
    final history = _recentHistory().map((m) {
      final role = m['role'] == 'user' ? 'Kullanıcı' : 'Asistan';
      return '$role: ${m['text'] ?? ''}';
    }).join('\n');

    return '$_systemPrompt\n\nÖnceki konuşma:\n$history\n\nKullanıcının yeni mesajı:\n$question';
  }

  Future<String> _generateGroq(String prompt, void Function(String) onChunk) async {
    if (_groqApiKey.trim().isEmpty) {
      return 'Groq seçili. Önce Ayarlar bölümünden ücretsiz Groq API anahtarını eklemelisin.';
    }
    try {
      final response = await http.post(
        Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer ${_groqApiKey.trim()}',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': _groqModel,
          'messages': [{'role': 'user', 'content': prompt}],
          'max_completion_tokens': 4096,
        }),
      ).timeout(const Duration(seconds: 90));
      if (response.statusCode != 200) {
        return 'Groq bağlantı/API hatası (${response.statusCode}): ${response.body}';
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final choices = data is Map ? data['choices'] : null;
      final message = choices is List && choices.isNotEmpty ? choices.first['message'] : null;
      final answer = message is Map ? (message['content']?.toString().trim() ?? '') : '';
      if (answer.isEmpty) return 'Groq boş yanıt verdi. Tekrar deneyebilirsin.';
      onChunk(answer);
      return answer;
    } on TimeoutException {
      return 'Groq yanıt vermekte gecikti. Tekrar deneyebilirsin.';
    } catch (e) {
      return 'Groq bağlantı hatası: $e';
    }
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
      'gemini-2.5-flash',
      'gemini-2.5-flash-lite',
      'gemini-2.0-flash',
    }.toList();

    String lastError = '';

    for (final modelName in candidates) {
      if (_cancelRequested) return 'İstek iptal edildi.';

      for (final useSearch in [true, false]) {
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
              return buffer.isNotEmpty
                  ? buffer.toString()
                  : 'İstek iptal edildi.';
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

          if (useSearch &&
              (error.contains('tool') ||
                  error.contains('search') ||
                  error.contains('grounding') ||
                  error.contains('not supported'))) {
            continue;
          }

          final shouldSwitchModel = error.contains('429') ||
              error.contains('quota') ||
              error.contains('resource_exhausted') ||
              error.contains('not found') ||
              error.contains('404') ||
              error.contains('503') ||
              error.contains('500') ||
              error.contains('high demand') ||
              error.contains('overloaded') ||
              error.contains('unavailable');

          if (shouldSwitchModel) {
            break;
          }

          return 'Gemini API hatası: $e';
        }
      }
    }

    return 'Tüm modeller şu anda yoğun veya kotası dolu. Lütfen biraz sonra tekrar dene.\n($lastError)';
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

    if (question.isEmpty || _loading || _selfCoding) return;

    if (question.toLowerCase().startsWith('/not ') || question.toLowerCase() == '/notlar' || question.toLowerCase().startsWith('bunu not al') || question.toLowerCase().contains('notlarımı göster')) {
      _input.clear();
      setState(() => _messages.add({'role':'user','text':question}));
      await _handleNoteCommand(question);
      return;
    }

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

    var prompt = _makePrompt(question);
    if (question.toLowerCase().contains('json')) {
      prompt += '\n\nKullanıcı JSON istediğinde yalnızca geçerli JSON döndür; Markdown kod bloğu ekleme.';
    }
    if (question.toLowerCase().startsWith('/hava')) {
      final city = question.replaceFirst(RegExp(r'^/hava\s*', caseSensitive: false), '').trim();
      prompt = '$prompt\n\n${await _fetchWeather(city)}';
    } else if (_needsLiveSearch(question)) {
      final query = question.replaceFirst(RegExp(r'^/ara\s*', caseSensitive: false), '');
      final liveContext = await _searchInternet(query);
      prompt = '$prompt\n\n$liveContext';
    }
    final answer = _provider == 'groq'
        ? await _generateGroq(prompt, (partial) {
            if (!mounted || _cancelRequested) return;
            setState(() => _messages[assistantIndex]['text'] = partial);
            _toBottom();
          })
        : await _generateStream(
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

  Future<void> _pickAndSendFile() async {
    if (_loading || _selfCoding) return;

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'txt', 'csv', 'md', 'json'],
        allowMultiple: false,
        withData: true,
      );

      if (result == null || result.files.isEmpty || !mounted) return;

      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Dosya okunamadı. Lütfen tekrar seç.');
      }

      // Gemini inline dosya gönderimi için boyutu sınırlı tutuyoruz.
      if (bytes.length > 15 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dosya 15 MB sınırını aşıyor.')),
        );
        return;
      }

      final extension = (file.extension ?? '').toLowerCase();
      final mimeType = switch (extension) {
        'pdf' => 'application/pdf',
        'csv' => 'text/csv',
        'md' => 'text/markdown',
        'json' => 'application/json',
        _ => 'text/plain',
      };

      final questionController = TextEditingController();
      final question = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: panel,
          title: const Text('Dosyayı gönder'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.insert_drive_file, color: gold, size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      file.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: questionController,
                autofocus: true,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Bu dosyayla ilgili ne yapmamı istersin? (İsteğe bağlı)',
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
              onPressed: () => Navigator.pop(ctx, questionController.text),
              child: const Text('Gönder'),
            ),
          ],
        ),
      );
      questionController.dispose();

      if (question == null || !mounted) return;
      final prompt = question.trim().isEmpty
          ? 'Gönderdiğim dosyayı incele, içeriğini özetle ve önemli noktaları açıkla.'
          : question.trim();
      await _sendFile(bytes, mimeType, file.name, prompt);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dosya seçilemedi veya gönderilemedi: $e')),
      );
    }
  }

  Future<void> _sendFile(
    Uint8List bytes,
    String mimeType,
    String fileName,
    String question,
  ) async {
    if (_loading || _selfCoding) return;
    if (_apiKey.trim().isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Dosya analizi Gemini üzerinden çalışıyor. Ayarlara Gemini API anahtarı ekle.')));
      return;
    }

    await _stopSpeaking();
    _input.clear();

    setState(() {
      _messages.add({
        'role': 'user',
        'text': question,
        'fileName': fileName,
        'fileMime': mimeType,
      });
      _messages.add({'role': 'assistant', 'text': '...'});
      _loading = true;
      _cancelRequested = false;
    });

    final assistantIndex = _messages.length - 1;
    _toBottom();
    final prompt = '${_makePrompt(question)}\n\n'
        'Kullanıcı "$fileName" adlı bir dosya gönderdi. '
        'Dosyanın içeriğini inceleyerek isteğini yanıtla. '
        'Dosyada bulunmayan bilgileri varmış gibi gösterme.';
    final content = Content.multi([
      TextPart(prompt),
      DataPart(mimeType, bytes),
    ]);

    final answer = await _generateStream(content, (partial) {
      if (!mounted || _cancelRequested) return;
      setState(() => _messages[assistantIndex]['text'] = partial);
      _toBottom();
    });

    if (!mounted) return;
    setState(() {
      _messages[assistantIndex]['text'] = answer;
      _loading = false;
    });
    await _saveHistory();
    _toBottom();
    if (!_cancelRequested) await _speakText(answer);
  }

  Future<void> _showImageOptions() async {
    if (_loading || _selfCoding) return;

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
    if (_loading || _selfCoding) return;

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
    if (_loading || _selfCoding) return;
    if (_apiKey.trim().isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Görsel analizi Gemini üzerinden çalışıyor. Ayarlara Gemini API anahtarı ekle.')));
      return;
    }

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

    final prompt =
        '${_makePrompt(question)}\n\nKullanıcı ayrıca bir fotoğraf gönderdi. '
        'Fotoğrafı incele ve sorusuna fotoğrafa dayanarak cevap ver. '
        'Görselde seçilemeyen ayrıntılar hakkında kesin konuşma.';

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
          content: Text('Ses tanıma kullanılamıyor veya izin verilmedi.'),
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
    _voicePulse.dispose();
    unawaited(_speech.stop());
    unawaited(_tts.stop());
    super.dispose();
  }
  Widget _messageContent(
    Map<String, String> message,
    bool isUser,
    int index,
  ) {
    final image = message['image'];
    final fileName = message['fileName'];
    final text = message['text'] ?? '';

    final canRetry = !isUser &&
        !_loading &&
        !_selfCoding &&
        index > 0 &&
        _messages[index - 1]['role'] == 'user' &&
        (_messages[index - 1]['image'] ?? '').isEmpty &&
        (_messages[index - 1]['fileName'] ?? '').isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (fileName != null && fileName.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: bg.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: gold.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.insert_drive_file, color: gold, size: 28),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    fileName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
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
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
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
              if (canRetry) ...[
                const SizedBox(width: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    final prevQuestion = _messages[index - 1]['text'] ?? '';
                    if (prevQuestion.isNotEmpty) {
                      _send(prevQuestion);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.refresh,
                          size: 14,
                          color: gold.withValues(alpha: 0.8),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Yenile',
                          style: TextStyle(
                            fontSize: 11,
                            color: gold.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildActivityIndicator() {
    final isActive = _speaking || _listening || _loading || _selfCoding;
    final color = _listening ? Colors.redAccent : gold;
    final label = _speaking
        ? 'Asistan konuşuyor'
        : _listening
            ? 'Seni dinliyorum'
            : _selfCoding
                ? 'Kod üzerinde çalışıyor'
                : _loading
                    ? 'Yanıt hazırlanıyor'
                    : 'Hazır';

    return AnimatedBuilder(
      animation: _voicePulse,
      builder: (context, child) {
        final phase = _voicePulse.value * math.pi * 2;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: isActive ? 0.55 : 0.22)),
            boxShadow: isActive
                ? [BoxShadow(color: color.withValues(alpha: 0.12 + _voicePulse.value * 0.12), blurRadius: 16, spreadRadius: 1)]
                : const [],
          ),
          child: Row(
            children: [
              Icon(
                _speaking ? Icons.graphic_eq : _listening ? Icons.mic : Icons.auto_awesome,
                color: color,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              SizedBox(
                width: 66,
                height: 25,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: List.generate(7, (i) {
                    final wave = (math.sin(phase + i * 0.72).abs());
                    final height = isActive ? 5.0 + wave * 18.0 : 4.0;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 100),
                      width: 4,
                      height: height,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: isActive ? 0.65 + wave * 0.35 : 0.35),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    );
                  }),
                ),
              ),
              if (_speaking) ...[
                const SizedBox(width: 8),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                  padding: EdgeInsets.zero,
                  tooltip: 'Sesi sustur',
                  onPressed: _stopSpeaking,
                  icon: const Icon(Icons.stop_circle_outlined, color: Colors.redAccent, size: 20),
                ),
              ],
            ],
          ),
        );
      },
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
          IconButton(
            tooltip: 'Piyasa Merkezi',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const MarketCenterPage()),
              );
            },
            icon: const Icon(Icons.insights, color: gold),
          ),
          IconButton(
            tooltip: 'Profil hesabım',
            onPressed: _showProfile,
            icon: CircleAvatar(
              radius: 15,
              backgroundColor: const Color(0xFF493A18),
              backgroundImage: _profilePhotoPath.isNotEmpty && File(_profilePhotoPath).existsSync()
                  ? FileImage(File(_profilePhotoPath))
                  : null,
              child: _profilePhotoPath.isEmpty || !File(_profilePhotoPath).existsSync()
                  ? const Icon(Icons.person, color: gold, size: 19)
                  : null,
            ),
          ),
          if (_speaking)
            IconButton(
              tooltip: 'Sesi sustur',
              onPressed: _stopSpeaking,
              icon: const Icon(Icons.volume_off, color: Colors.redAccent),
            ),
          IconButton(
            tooltip: 'Kendini Geliştir (Kod Yaz)',
            onPressed: (_loading || _selfCoding) ? null : _showSelfImproveDialog,
            icon: _selfCoding
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: gold,
                    ),
                  )
                : const Icon(Icons.auto_fix_high, color: gold),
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
          if (_speaking || _listening || _loading || _selfCoding)
            _buildActivityIndicator(),
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClipOval(
                         child: Image.asset(
                         'assets/logo.png',
                           width: 96,
                           height: 96,
                           fit: BoxFit.cover,
                            ),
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
                            'Mesaj yazabilir, konuşabilir, fotoğraf gönderebilir veya sağ üstteki sihirli değnekle bana yeni özellik ekleyebilirsin.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.grey.shade500,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: _quickPrompts.map((prompt) {
                              return ActionChip(
                                backgroundColor: panel,
                                side: BorderSide(
                                  color: gold.withValues(alpha: 0.35),
                                ),
                                label: Text(
                                  prompt,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                onPressed: () => _send(prompt),
                              );
                            }).toList(),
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
                          child: _messageContent(_messages[i], user, i),
                        ),
                      );
                    },
                  ),
          ),
          if (_loading || _selfCoding)
            Column(
              children: [
                const LinearProgressIndicator(minHeight: 2, color: gold, backgroundColor: panel),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text(_selfCoding ? 'Kod güncelleniyor...' : 'Asistan düşünüyor...', style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                ),
              ],
            ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                ActionChip(label: const Text('Hava durumu'), onPressed: _loading ? null : () => _send('/hava Kayseri')),
                const SizedBox(width: 6),
                ActionChip(label: const Text('Güncel ara'), onPressed: _loading ? null : () => _send('/ara Türkiye güncel haberler')),
                const SizedBox(width: 6),
                ActionChip(label: const Text('Notlarım'), onPressed: _loading ? null : () => _send('/notlar')),
                const SizedBox(width: 6),
                ActionChip(
                  avatar: const Icon(Icons.insights, size: 16, color: gold),
                  label: const Text('Piyasa Merkezi'),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const MarketCenterPage()),
                    );
                  },
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 9, 8, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton.filledTonal(
                    onPressed: (_loading || _selfCoding) ? null : _listen,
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
                    onPressed:
                        (_loading || _selfCoding) ? null : _showImageOptions,
                    style: IconButton.styleFrom(
                      backgroundColor: panel,
                      foregroundColor: gold,
                    ),
                    icon: const Icon(Icons.add_a_photo_outlined),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Dosya gönder',
                    onPressed:
                        (_loading || _selfCoding) ? null : _pickAndSendFile,
                    style: IconButton.styleFrom(
                      backgroundColor: panel,
                      foregroundColor: gold,
                    ),
                    icon: const Icon(Icons.attach_file),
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
                    onPressed:
                        _selfCoding ? null : (_loading ? _cancelLoading : _send),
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
