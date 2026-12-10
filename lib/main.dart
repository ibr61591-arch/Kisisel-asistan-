import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';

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
            borderSide: const BorderSide(color:gold),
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
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  static final Uri _remoteConfigUri = Uri.https(
    'raw.githubusercontent.com',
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
  String _groqApiKey = '';
  String _provider = 'gemini';
  String _groqModel = 'openai/gpt-oss-20b';
  String _model = 'gemini-3.5-flash-lite';
  List<String> _notes = [];
  List<String> _memories = [];
  bool _appUpdateLoading = false;
  static final Uri _latestReleaseUri = Uri.https('api.github.com', '/repos/ibr61591-arch/Kisisel-asistan-/releases', {'per_page': '20'});
  double _speechRate = 0.48;
  String _weatherCity = 'Kahramanmaraş';

  String _systemPrompt =
      'Sen Türkçe konuşan, samimi, sıcakkanlı, empati kurabilen ve karşısındaki insanla doğal bir sohbetteymiş gibi konuşan bir kişisel yapay zeka asistanısın. '
      'Robotik ifadelerden, aşırı resmi kalıplardan kaçın. '
      'Güncel bilgiler, haberler, hava durumu ve fiyatlar için Google Arama aracını kullan. '
      'Fotoğrafları dikkatlice incele. Görmediğin ayrıntıları uydurma. İnternet arama sonuçları verildiyse tarih ve kaynak bağlamını belirt; sonuç yoksa güncelmiş gibi konuşma.';

  List<String> _quickPrompts = [
    '/canli',
    '/altin',
    '/haber Türkiye gündem',
    '/piyasa',
    '/saat',
    '/ara Güncel altın ve dolar fiyatları',
    '/ara Bugün Türkiye gündeminde neler var?',
    '/hava Kahramanmaraş',
    '/notlar',
    'Bana pratik bir akşam yemeği öner',
    'Bu metni özetle',
  ];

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
    String cleaned = text
        .replaceAll(RegExp(r'[*#_`~>]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    cleaned = cleaned
        .replaceAll('...', ',, ')
        .replaceAll('!', '! ')
        .replaceAll('?', '? ')
        .replaceAll('.', '. ');

    return cleaned;
  }

  Future<void> _speakText(String text) async {
    if (!_voiceReply) return;
    final clean = _cleanTextForSpeech(text);
    if (clean.isNotEmpty) {
      await _tts.setSpeechRate(_speechRate);
      await _tts.setPitch(1.03);
      await _tts.speak(clean);
    }
  }

  Future<void> _stopSpeaking() async {
    await _tts.stop();
    if (mounted) {
      setState(() => _speaking = false);
    }
  }


  int _compareVersions(String a, String b) {
    List<int> parts(String value) => value.replaceFirst(RegExp(r'^[vV]'), '').split(RegExp(r'[.+-]')).map((part) => int.tryParse(part) ?? 0).toList();
    final left = parts(a);
    final right = parts(b);
    for (var i = 0; i < (left.length > right.length ? left.length : right.length); i++) {
      final x = i < left.length ? left[i] : 0;
      final y = i < right.length ? right[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }

  Future<void> _checkGithubLatestRelease() async {
    try {
      final response = await http.get(_latestReleaseUri, headers: {'Accept': 'application/vnd.github+json', 'Cache-Control': 'no-cache'}).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw Exception('GitHub son sürüm bilgisi alınamadı: ${response.statusCode}');
      final releases = jsonDecode(utf8.decode(response.bodyBytes));
      if (releases is! List) throw const FormatException('Sürüm listesi geçersiz.');
      final stableReleases = releases
          .whereType<Map<String, dynamic>>()
          .where((item) => item['draft'] != true && item['prerelease'] != true)
          .toList()
        ..sort((a, b) => _compareVersions(
              (b['tag_name'] ?? '').toString(),
              (a['tag_name'] ?? '').toString(),
            ));
      if (stableReleases.isEmpty) throw const FormatException('Yayınlanmış sürüm bulunamadı.');
      final release = stableReleases.first;
      final tag = (release['tag_name'] ?? '').toString();
      final name = (release['name'] ?? tag).toString();
      final body = (release['body'] ?? 'Açıklama girilmemiş.').toString();
      final publishedAt = (release['published_at'] ?? '').toString();
      final htmlUrl = (release['html_url'] ?? '').toString();

      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: panel,
          title: Row(
            children: [
              const Icon(Icons.new_releases, color: gold),
              const SizedBox(width: 8),
              Expanded(child: Text('Son Sürüm: $name', overflow: TextOverflow.ellipsis)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tag / Sürüm: $tag', style: const TextStyle(fontWeight: FontWeight.bold, color: gold)),
                if (publishedAt.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Yayınlanma Tarihi: ${publishedAt.split('T').first}', style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
                ],
                const SizedBox(height: 12),
                const Text('Sürüm Notları:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: gold.withValues(alpha: 0.2)),
                  ),
                  child: SelectableText(body, style: const TextStyle(fontSize: 13)),
                ),
                if (htmlUrl.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Bağlantı: $htmlUrl', style: TextStyle(color: Colors.blue.shade300, fontSize: 12)),
                ]
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Kapat'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Son sürüm incelenemedi: $e')));
      }
    }
  }

  Future<void> _checkAppUpdate({bool showMessage = true}) async {
    if (_appUpdateLoading) return;
    setState(() => _appUpdateLoading = true);
    try {
      final response = await http.get(_latestReleaseUri, headers: {'Accept': 'application/vnd.github+json', 'Cache-Control': 'no-cache'}).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw Exception('Güncelleme kontrolü başarısız: ${response.statusCode}');
      final releases = jsonDecode(utf8.decode(response.bodyBytes));
      if (releases is! List) throw const FormatException('Sürüm listesi geçersiz.');
      final stableReleases = releases
          .whereType<Map<String, dynamic>>()
          .where((item) => item['draft'] != true && item['prerelease'] != true)
          .toList()
        ..sort((a, b) => _compareVersions(
              (b['tag_name'] ?? '').toString(),
              (a['tag_name'] ?? '').toString(),
            ));
      if (stableReleases.isEmpty) throw const FormatException('Yayınlanmış sürüm bulunamadı.');
      final release = stableReleases.first;
      final tag = (release['tag_name'] ?? '').toString();
      final assets = release['assets'];
      if (tag.isEmpty || assets is! List) throw const FormatException('APK bilgisi bulunamadı.');
      final packageInfo = await PackageInfo.fromPlatform();
      final installedVersion = packageInfo.version.trim();
      if (installedVersion.isEmpty || _compareVersions(tag, installedVersion) <= 0) {
        if (showMessage && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Uygulama zaten güncel.')));
        return;
      }
      final apkAssets = assets.whereType<Map<String, dynamic>>().where((asset) => (asset['name'] ?? '').toString().toLowerCase().endsWith('.apk')).toList();
      if (apkAssets.isEmpty) throw Exception('Son sürümde APK dosyası yok.');
      final apkAsset = apkAssets.first;
      final downloadUri = Uri.tryParse((apkAsset['browser_download_url'] ?? '').toString());
      final digest = (apkAsset['digest'] ?? '').toString().toLowerCase();
      if (downloadUri == null ||
          downloadUri.scheme != 'https' ||
          downloadUri.host != 'github.com' ||
          !downloadUri.path.contains('/releases/download/')) {
        throw Exception('Güvenli GitHub APK bağlantısı doğrulanamadı.');
      }
      final digestMatch = RegExp(r'^sha256:([a-f0-9]{64})
      if (!mounted) return;
      final shouldInstall = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: panel,
          title: const Text('Yeni güncelleme var'),
          content: Text('$releaseName sürümü bulundu. APK uygulama tarafından indirilecek; kurulumu Android ekranında onaylaman gerekecek.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Daha sonra')),
            FilledButton(style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black), onPressed: () => Navigator.pop(ctx, true), child: const Text('İndir ve yükle')),
          ],
        ),
      );
      if (shouldInstall != true || !mounted) return;
      final download = await http.get(downloadUri, headers: {'Accept': 'application/octet-stream'}).timeout(const Duration(minutes: 3));
      if (download.statusCode != 200) {
        throw Exception('APK indirilemedi: HTTP ${download.statusCode}');
      }
      final actualDigest = sha256.convert(download.bodyBytes).toString();
      if (actualDigest != digestMatch.group(1)) {
        throw Exception('APK SHA-256 doğrulaması başarısız; dosya kurulmayacak.');
      }
      final directory = await getTemporaryDirectory();
      final apkFile = File('${directory.path}/kisisel-asistan-$tag.apk');
      await apkFile.writeAsBytes(download.bodyBytes, flush: true);
      final result = await OpenFilex.open(apkFile.path, type: 'application/vnd.android.package-archive');
      if (result.type != ResultType.done) throw Exception('Android kurulum ekranı açılamadı: ${result.message}');
    } catch (e) {
      if (showMessage && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Güncelleme hatası: $e')));
    } finally {
      if (mounted) setState(() => _appUpdateLoading = false);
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
      final newWeatherCity = data['weather_city'];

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
      if (newWeatherCity is String && newWeatherCity.trim().isNotEmpty) {
        await prefs.setString('weather_city', newWeatherCity.trim());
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
        if (newWeatherCity is String && newWeatherCity.trim().isNotEmpty) {
          _weatherCity = newWeatherCity.trim();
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
  Future<String> _readSecret(
    SharedPreferences prefs,
    String key,
  ) async {
    try {
      final secureValue = await _secureStorage.read(key: key);
      if (secureValue != null && secureValue.isNotEmpty) {
        await prefs.remove(key);
        return secureValue;
      }
    } catch (_) {
      return prefs.getString(key) ?? '';
    }

    final legacyValue = prefs.getString(key) ?? '';
    if (legacyValue.isNotEmpty) {
      try {
        await _secureStorage.write(key: key, value: legacyValue);
        await prefs.remove(key);
      } catch (_) {}
    }
    return legacyValue;
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final geminiKey = await _readSecret(prefs, 'gemini_api_key');
    final groqKey = await _readSecret(prefs, 'groq_api_key');
    try { await _secureStorage.delete(key: 'github_token'); } catch (_) {}

    if (!mounted) return;

    setState(() {
      _apiKey = geminiKey;
      _groqApiKey = groqKey;
      _provider = prefs.getString('ai_provider') ?? 'gemini';
      _groqModel = prefs.getString('groq_model') ?? 'openai/gpt-oss-20b';
      _notes = prefs.getStringList('assistant_notes') ?? [];
      _memories = prefs.getStringList('assistant_memories') ?? [];
      _model = prefs.getString('gemini_model') ?? 'gemini-3.5-flash-lite';
      _systemPrompt = prefs.getString('system_prompt') ?? _systemPrompt;
      _voiceReply = prefs.getBool('voice_reply') ?? true;
      _speechRate = prefs.getDouble('speech_rate') ?? 0.48;
      _weatherCity = prefs.getString('weather_city') ?? 'Kahramanmaraş';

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
    await _tts.setPitch(1.03);
    await _checkRemoteSettings(showMessage: false);
    await _checkAppUpdate(showMessage: false);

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

    var savedImageCharacters = 0;
    final history = trimmed.map((message) {
      final imageData = message['image'];
      final keepImage = imageData != null &&
          imageData.isNotEmpty &&
          imageData.length <= 1000000 &&
          savedImageCharacters + imageData.length <= 3000000;

      if (keepImage) {
        savedImageCharacters += imageData.length;
      }

      return {
        'role': message['role'] ?? '',
        'text': message['text'] ?? '',
        if (message['fileName'] != null) 'fileName': message['fileName']!,
        if (message['fileMime'] != null) 'fileMime': message['fileMime']!,
        if (keepImage) 'image': imageData,
        if (keepImage && message['mime'] != null) 'mime': message['mime']!,
      };
    }).toList();

    await prefs.setString('chat_history', jsonEncode(history));
  }
  Future<void> _settings() async {
    final key = TextEditingController(text: _apiKey);
    final groqKey = TextEditingController(text: _groqApiKey);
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
                        initialValue: provider,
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
                      final newModel = model.text.trim().isEmpty
                          ? 'gemini-3.5-flash-lite'
                          : model.text.trim();
                      final newPrompt = prompt.text.trim().isEmpty
                          ? _systemPrompt
                          : prompt.text.trim();

                      try {
                        await _secureStorage.write(
                          key: 'gemini_api_key',
                          value: newKey,
                        );
                        await _secureStorage.write(
                          key: 'groq_api_key',
                          value: newGroqKey,
                        );
                        await prefs.remove('gemini_api_key');
                        await prefs.remove('groq_api_key');
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text('Güvenli kayıt başarısız: $e'),
                            ),
                          );
                        }
                        return;
                      }

                      await prefs.setString('ai_provider', provider);
                      await prefs.setString('groq_model', 'openai/gpt-oss-20b');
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
      model.dispose();
      prompt.dispose();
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

  Future<Map<String, dynamic>?> _yahooQuote(String symbol) async {
    try {
      final uri = Uri.https('query1.finance.yahoo.com', '/v8/finance/chart/$symbol', {'range':'1d','interval':'5m'});
      final response = await http.get(uri, headers:{'User-Agent':'Mozilla/5.0'}).timeout(const Duration(seconds:15));
      if (response.statusCode != 200) return null;
      final root = jsonDecode(utf8.decode(response.bodyBytes));
      final result = root['chart']?['result'];
      if (result is! List || result.isEmpty) return null;
      final meta = result.first['meta'] as Map<String,dynamic>?;
      if (meta == null) return null;
      final price = (meta['regularMarketPrice'] as num?)?.toDouble();
      final previous = (meta['chartPreviousClose'] as num?)?.toDouble() ?? (meta['previousClose'] as num?)?.toDouble();
      if (price == null) return null;
      return {'price':price,'change':previous == null || previous == 0 ? null : (price-previous)/previous*100,'currency':meta['currency'] ?? ''};
    } catch (_) { return null; }
  }

  String _quoteLine(String label, Map<String,dynamic>? quote) {
    if (quote == null) return label + ': Veri alınamadı';
    final price = (quote['price'] as num).toDouble();
    final change = quote['change'] as num?;
    final currency = quote['currency']?.toString() ?? '';
    final changeText = change == null ? '' : ' (' + (change >= 0 ? '+' : '') + change.toStringAsFixed(2) + '%)';
    return label + ': ' + price.toStringAsFixed(2) + ' ' + currency + changeText;
  }

  Future<String> _fetchRatesAndGold() async {
    try {
      final response = await http.get(Uri.https('api.frankfurter.app','/latest',{'from':'USD','to':'TRY,EUR'})).timeout(const Duration(seconds:15));
      if (response.statusCode != 200) throw Exception('Kur servisi HTTP ' + response.statusCode.toString());
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final rates = data['rates'] as Map<String,dynamic>;
      final usdTry = (rates['TRY'] as num).toDouble();
      final eurTry = usdTry / (rates['EUR'] as num).toDouble();
      final gold = await _yahooQuote('GC=F');
      final goldUsd = gold?['price'] as num?;
      final gramTry = goldUsd == null ? null : goldUsd.toDouble() * usdTry / 31.1034768;
      return 'CANLI ALTIN VE DÖVİZ\nUSD/TRY: ' + usdTry.toStringAsFixed(4) + ' TL\nEUR/TRY: ' + eurTry.toStringAsFixed(4) + ' TL\nGram altın (yaklaşık spot): ' + (gramTry == null ? 'Alınamadı' : gramTry.toStringAsFixed(2) + ' TL') + '\nAltın hesabı: ons altın vadeli fiyatı × USD/TRY ÷ 31,1035. Kuyumcu alış/satış makası, işçilik ve vergiler dahil değildir.\nKaynak: Frankfurter ve Yahoo Finance\nKontrol zamanı: ' + DateTime.now().toLocal().toString();
    } catch (e) { return 'Canlı altın/döviz verisi alınamadı: ' + e.toString(); }
  }

  Future<String> _fetchMarket() async {
    const symbols = <String,String>{'BIST 100':'XU100.IS','S&P 500':'^GSPC','NASDAQ':'^IXIC','Bitcoin':'BTC-USD'};
    final lines = await Future.wait(symbols.entries.map((entry) async => _quoteLine(entry.key, await _yahooQuote(entry.value))));
    return 'CANLI PİYASA TAKİBİ\n' + lines.join('\n') + '\nKaynak: Yahoo Finance. Borsa verileri gecikmeli olabilir.\nKontrol zamanı: ' + DateTime.now().toLocal().toString();
  }

  String _decodeXml(String value) => value.replaceAll('&amp;','&').replaceAll('&quot;','"').replaceAll('&#39;',"'").replaceAll('&apos;',"'").replaceAll('&lt;','<').replaceAll('&gt;','>');

  Future<String> _fetchNews(String query) async {
    try {
      final term = query.trim().isEmpty ? 'Türkiye gündem' : query.trim();
      final uri = Uri.https('news.google.com','/rss/search',{'q':term,'hl':'tr','gl':'TR','ceid':'TR:tr'});
      final response = await http.get(uri,headers:{'User-Agent':'Mozilla/5.0'}).timeout(const Duration(seconds:15));
      if (response.statusCode != 200) return 'Haber akışı alınamadı (HTTP ' + response.statusCode.toString() + ').';
      final xml = utf8.decode(response.bodyBytes,allowMalformed:true);
      final items = RegExp(r'<item>(.*?)</item>',dotAll:true).allMatches(xml).take(8);
      final lines = <String>[];
      for (final match in items) {
        final item = match.group(1) ?? '';
        String tag(String name) {
          final found = RegExp('<' + name + r'[^>]*>(.*?)</' + name + '>',dotAll:true).firstMatch(item);
          return _decodeXml((found?.group(1) ?? '').replaceAll(RegExp(r'<[^>]+>'),'').trim());
        }
        final title = tag('title');
        final link = tag('link');
        final source = tag('source');
        if (title.isNotEmpty) lines.add('• ' + title + (source.isEmpty ? '' : ' — ' + source) + '\n' + link);
      }
      if (lines.isEmpty) return 'Haber servisi yanıt verdi ancak haber bulunamadı.';
      return 'CANLI HABERLER — ' + term + '\n' + lines.join('\n\n') + '\nKaynak: Google News RSS. Yayıncı ve haber tarihini bağlantıdan kontrol et.\nKontrol zamanı: ' + DateTime.now().toLocal().toString();
    } catch (e) { return 'Canlı haberler alınamadı: ' + e.toString(); }
  }

  Future<String> _fetchLiveCommand(String question) async {
    final q = question.trim();
    final lower = q.toLowerCase();
    if (lower.startsWith('/saat') || lower.startsWith('/zaman')) {
      final now = DateTime.now();
      return 'Cihazın yerel tarih ve saati: ' + now.toLocal().toString() + '\nSaat dilimi: ' + now.timeZoneName + ' (UTC' + now.timeZoneOffset.toString() + ')';
    }
    if (lower.startsWith('/haber')) return _fetchNews(q.replaceFirst(RegExp(r'^/haber\s*',caseSensitive:false),''));
    if (lower.startsWith('/altin') || lower.startsWith('/kur') || lower.startsWith('/doviz') || lower.startsWith('/döviz')) return _fetchRatesAndGold();
    if (lower.startsWith('/piyasa')) return _fetchMarket();
    if (lower.startsWith('/canli')) {
      final weather = await _fetchWeather(_weatherCity);
      final rates = await _fetchRatesAndGold();
      final market = await _fetchMarket();
      final news = await _fetchNews('Türkiye gündem');
      return weather + '\n\n' + rates + '\n\n' + market + '\n\n' + news + '\n\nPanel kontrol zamanı: ' + DateTime.now().toLocal().toString();
    }
    return '';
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
      final place = city.trim().isEmpty ? _weatherCity : city.trim();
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

  Future<void> _handleMemoryCommand(String question) async {
    final q = question.trim();
    final lower = q.toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    if (lower.startsWith('/hatirla ') || lower.startsWith('/hatırla ') || lower.startsWith('bunu hatırla')) {
      final memory = q.replaceFirst(RegExp(r'^(\/hatirla|\/hatırla|bunu hatırla)\s*', caseSensitive: false), '').trim();
      if (memory.isEmpty) {
        _addLocalReply('Hatırlamamı istediğin bilgiyi de yaz. Örnek: /hatırla Türkçe cevapları tercih ediyorum.');
        return;
      }
      if (_memories.length >= 30) {
        _addLocalReply('Hafıza dolu (30 kayıt). Önce /unut 1 gibi bir komutla eski bir kaydı silebilirsin.');
        return;
      }
      _memories.add(memory);
      await prefs.setStringList('assistant_memories', _memories);
      _addLocalReply('Bunu hafızama kaydettim. İstediğinde /hafiza yazarak görebilirsin.');
      return;
    }
    if (lower == '/hafiza' || lower == '/hafıza') {
      final text = _memories.isEmpty
          ? 'Henüz kayıtlı hafıza bilgin yok. Eklemek için: /hatırla [bilgi]'
          : 'Hafızamdaki bilgiler:\n' + _memories.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n') + '\n\nSilmek için: /unut [numara]';
      _addLocalReply(text);
      return;
    }
    if (lower.startsWith('/unut ')) {
      final index = int.tryParse(q.substring(6).trim());
      if (index == null || index < 1 || index > _memories.length) {
        _addLocalReply('Geçerli bir kayıt numarası yaz. Önce /hafiza ile listeleyebilirsin.');
        return;
      }
      final removed = _memories.removeAt(index - 1);
      await prefs.setStringList('assistant_memories', _memories);
      _addLocalReply('Hafızadan sildim: $removed');
    }
  }

  void _addLocalReply(String text) {
    if (!mounted) return;
    setState(() => _messages.add({'role': 'assistant', 'text': text}));
    unawaited(_saveHistory());
    _toBottom();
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

    final memoryContext = _memories.isEmpty ? 'Kayıtlı kullanıcı hafızası yok.' : _memories.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n');
    return '$_systemPrompt\n\nKULLANICININ AÇIKÇA KAYDETTİĞİ HAFIZA (yalnızca ilgiliyse kullan):\n$memoryContext\n\nÖnceki konuşma:\n$history\n\nKullanıcının yeni mesajı:\n$question';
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
    final apiKey = _apiKey.trim();
    final modelName = _model.trim();

    if (apiKey.isEmpty) {
      return 'Önce Ayarlar bölümünden Gemini API anahtarını eklemelisin.';
    }
    if (modelName.isEmpty) {
      return 'Gemini model adı boş. Ayarlar bölümünden geçerli bir model seç.';
    }

    try {
      final ai = GenerativeModel(
        model: modelName,
        apiKey: apiKey,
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
      if (answer.isNotEmpty) return answer;
      return 'Gemini boş yanıt verdi. Bir kez daha deneyebilirsin.';
    } on SocketException catch (e) {
      return 'Telefon Gemini sunucusuna ağ bağlantısı kuramadı. Hata: ${e.message}. Uygulamanın internet izni ve telefonun ağ bağlantısı kontrol edilmeli.';
    } on TimeoutException {
      return 'Gemini isteği zaman aşımına uğradı. İnternet bağlantısını kontrol edip tekrar dene.';
    } catch (e) {
      final error = e.toString().toLowerCase();
      if (error.contains('failed host lookup') ||
          error.contains('no address associated with hostname')) {
        return 'Gemini sunucusunun adresi çözümlenemedi (DNS). Uygulama internet iznini ve telefonun DNS bağlantısını kontrol et.';
      }
      if (error.contains('401') || error.contains('403') ||
          error.contains('api key') || error.contains('permission denied')) {
        return 'Gemini API anahtarı veya erişim yetkisi reddedildi. Ayarlardaki API anahtarını kontrol et. Ayrıntı: $e';
      }
      if (error.contains('404') || error.contains('not found')) {
        return 'Gemini model adı bulunamadı: $modelName. Ayarlar bölümündeki model adını kontrol et. Ayrıntı: $e';
      }
      if (error.contains('429') || error.contains('quota') ||
          error.contains('resource_exhausted')) {
        return 'Gemini kullanım kotası dolmuş veya istek sınırına ulaşılmış. Bir süre sonra tekrar dene. Ayrıntı: $e';
      }
      return 'Gemini API hatası: $e';
    }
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

    final lowerQuestion = question.toLowerCase();
    if (lowerQuestion.startsWith('/hatirla ') || lowerQuestion.startsWith('/hatırla ') || lowerQuestion.startsWith('bunu hatırla') || lowerQuestion == '/hafiza' || lowerQuestion == '/hafıza' || lowerQuestion.startsWith('/unut ')) {
      _input.clear();
      setState(() => _messages.add({'role': 'user', 'text': question}));
      await _handleMemoryCommand(question);
      return;
    }
    if (lowerQuestion.startsWith('/not ') || lowerQuestion == '/notlar' || lowerQuestion.startsWith('bunu not al') || lowerQuestion.contains('notlarımı göster')) {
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
    final liveCommand = await _fetchLiveCommand(question);
    if (liveCommand.isNotEmpty) {
      prompt = '$prompt\n\n$liveCommand';
    } else if (question.toLowerCase().startsWith('/hava')) {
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
      listenOptions: stt.SpeechListenOptions(localeId: 'tr_TR'),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/logo.png',
                width: 34,
                height: 34,
                fit: BoxFit.cover,
              ),
            ),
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
            tooltip: 'GitHub son sürümünü incele',
            onPressed: _checkGithubLatestRelease,
            icon: const Icon(Icons.code, color: gold),
          ),
          IconButton(
            tooltip: 'Uygulama güncellemesini kontrol et',
            onPressed: _appUpdateLoading ? null : () => _checkAppUpdate(),
            icon: _appUpdateLoading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: gold)) : const Icon(Icons.system_update, color: gold),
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
                ActionChip(label: const Text('Hava durumu'), onPressed: _loading ? null : () => _send('/hava $_weatherCity')),
                const SizedBox(width: 6),
                ActionChip(label: const Text('Güncel ara'), onPressed: _loading ? null : () => _send('/ara Türkiye güncel haberler')),
                const SizedBox(width: 6),
                ActionChip(label: const Text('Notlarım'), onPressed: _loading ? null : () => _send('/notlar')),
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
}).firstMatch(digest);
      if (digestMatch == null) {
        throw Exception('Yayın SHA-256 özeti bulunamadı; güvenlik nedeniyle güncelleme durduruldu.');
      }
      final releaseName = (release['name'] ?? tag).toString();
      if (!mounted) return;
      final shouldInstall = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: panel,
          title: const Text('Yeni güncelleme var'),
          content: Text('$releaseName sürümü bulundu. APK uygulama tarafından indirilecek; kurulumu Android ekranında onaylaman gerekecek.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Daha sonra')),
            FilledButton(style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black), onPressed: () => Navigator.pop(ctx, true), child: const Text('İndir ve yükle')),
          ],
        ),
      );
      if (shouldInstall != true || !mounted) return;
      final apkFile = File('${directory.path}/kisisel-asistan-$tag.apk');
      await apkFile.writeAsBytes(download.bodyBytes, flush: true);
      final result = await OpenFilex.open(apkFile.path, type: 'application/vnd.android.package-archive');
      if (result.type != ResultType.done) throw Exception('Android kurulum ekranı açılamadı: ${result.message}');
    } catch (e) {
      if (showMessage && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Güncelleme hatası: $e')));
    } finally {
      if (mounted) setState(() => _appUpdateLoading = false);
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
      final newWeatherCity = data['weather_city'];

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
      if (newWeatherCity is String && newWeatherCity.trim().isNotEmpty) {
        await prefs.setString('weather_city', newWeatherCity.trim());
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
        if (newWeatherCity is String && newWeatherCity.trim().isNotEmpty) {
          _weatherCity = newWeatherCity.trim();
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
  Future<String> _readSecret(
    SharedPreferences prefs,
    String key,
  ) async {
    try {
      final secureValue = await _secureStorage.read(key: key);
      if (secureValue != null && secureValue.isNotEmpty) {
        await prefs.remove(key);
        return secureValue;
      }
    } catch (_) {
      return prefs.getString(key) ?? '';
    }

    final legacyValue = prefs.getString(key) ?? '';
    if (legacyValue.isNotEmpty) {
      try {
        await _secureStorage.write(key: key, value: legacyValue);
        await prefs.remove(key);
      } catch (_) {}
    }
    return legacyValue;
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final geminiKey = await _readSecret(prefs, 'gemini_api_key');
    final groqKey = await _readSecret(prefs, 'groq_api_key');
    try { await _secureStorage.delete(key: 'github_token'); } catch (_) {}

    if (!mounted) return;

    setState(() {
      _apiKey = geminiKey;
      _groqApiKey = groqKey;
      _provider = prefs.getString('ai_provider') ?? 'gemini';
      _groqModel = prefs.getString('groq_model') ?? 'openai/gpt-oss-20b';
      _notes = prefs.getStringList('assistant_notes') ?? [];
      _memories = prefs.getStringList('assistant_memories') ?? [];
      _model = prefs.getString('gemini_model') ?? 'gemini-3.5-flash-lite';
      _systemPrompt = prefs.getString('system_prompt') ?? _systemPrompt;
      _voiceReply = prefs.getBool('voice_reply') ?? true;
      _speechRate = prefs.getDouble('speech_rate') ?? 0.48;
      _weatherCity = prefs.getString('weather_city') ?? 'Kahramanmaraş';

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
    await _tts.setPitch(1.03);
    await _checkRemoteSettings(showMessage: false);
    await _checkAppUpdate(showMessage: false);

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

    var savedImageCharacters = 0;
    final history = trimmed.map((message) {
      final imageData = message['image'];
      final keepImage = imageData != null &&
          imageData.isNotEmpty &&
          imageData.length <= 1000000 &&
          savedImageCharacters + imageData.length <= 3000000;

      if (keepImage) {
        savedImageCharacters += imageData.length;
      }

      return {
        'role': message['role'] ?? '',
        'text': message['text'] ?? '',
        if (message['fileName'] != null) 'fileName': message['fileName']!,
        if (message['fileMime'] != null) 'fileMime': message['fileMime']!,
        if (keepImage) 'image': imageData,
        if (keepImage && message['mime'] != null) 'mime': message['mime']!,
      };
    }).toList();

    await prefs.setString('chat_history', jsonEncode(history));
  }
  Future<void> _settings() async {
    final key = TextEditingController(text: _apiKey);
    final groqKey = TextEditingController(text: _groqApiKey);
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
                        initialValue: provider,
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
                      final newModel = model.text.trim().isEmpty
                          ? 'gemini-3.5-flash-lite'
                          : model.text.trim();
                      final newPrompt = prompt.text.trim().isEmpty
                          ? _systemPrompt
                          : prompt.text.trim();

                      try {
                        await _secureStorage.write(
                          key: 'gemini_api_key',
                          value: newKey,
                        );
                        await _secureStorage.write(
                          key: 'groq_api_key',
                          value: newGroqKey,
                        );
                        await prefs.remove('gemini_api_key');
                        await prefs.remove('groq_api_key');
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text('Güvenli kayıt başarısız: $e'),
                            ),
                          );
                        }
                        return;
                      }

                      await prefs.setString('ai_provider', provider);
                      await prefs.setString('groq_model', 'openai/gpt-oss-20b');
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
      model.dispose();
      prompt.dispose();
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

  Future<Map<String, dynamic>?> _yahooQuote(String symbol) async {
    try {
      final uri = Uri.https('query1.finance.yahoo.com', '/v8/finance/chart/$symbol', {'range':'1d','interval':'5m'});
      final response = await http.get(uri, headers:{'User-Agent':'Mozilla/5.0'}).timeout(const Duration(seconds:15));
      if (response.statusCode != 200) return null;
      final root = jsonDecode(utf8.decode(response.bodyBytes));
      final result = root['chart']?['result'];
      if (result is! List || result.isEmpty) return null;
      final meta = result.first['meta'] as Map<String,dynamic>?;
      if (meta == null) return null;
      final price = (meta['regularMarketPrice'] as num?)?.toDouble();
      final previous = (meta['chartPreviousClose'] as num?)?.toDouble() ?? (meta['previousClose'] as num?)?.toDouble();
      if (price == null) return null;
      return {'price':price,'change':previous == null || previous == 0 ? null : (price-previous)/previous*100,'currency':meta['currency'] ?? ''};
    } catch (_) { return null; }
  }

  String _quoteLine(String label, Map<String,dynamic>? quote) {
    if (quote == null) return label + ': Veri alınamadı';
    final price = (quote['price'] as num).toDouble();
    final change = quote['change'] as num?;
    final currency = quote['currency']?.toString() ?? '';
    final changeText = change == null ? '' : ' (' + (change >= 0 ? '+' : '') + change.toStringAsFixed(2) + '%)';
    return label + ': ' + price.toStringAsFixed(2) + ' ' + currency + changeText;
  }

  Future<String> _fetchRatesAndGold() async {
    try {
      final response = await http.get(Uri.https('api.frankfurter.app','/latest',{'from':'USD','to':'TRY,EUR'})).timeout(const Duration(seconds:15));
      if (response.statusCode != 200) throw Exception('Kur servisi HTTP ' + response.statusCode.toString());
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final rates = data['rates'] as Map<String,dynamic>;
      final usdTry = (rates['TRY'] as num).toDouble();
      final eurTry = usdTry / (rates['EUR'] as num).toDouble();
      final gold = await _yahooQuote('GC=F');
      final goldUsd = gold?['price'] as num?;
      final gramTry = goldUsd == null ? null : goldUsd.toDouble() * usdTry / 31.1034768;
      return 'CANLI ALTIN VE DÖVİZ\nUSD/TRY: ' + usdTry.toStringAsFixed(4) + ' TL\nEUR/TRY: ' + eurTry.toStringAsFixed(4) + ' TL\nGram altın (yaklaşık spot): ' + (gramTry == null ? 'Alınamadı' : gramTry.toStringAsFixed(2) + ' TL') + '\nAltın hesabı: ons altın vadeli fiyatı × USD/TRY ÷ 31,1035. Kuyumcu alış/satış makası, işçilik ve vergiler dahil değildir.\nKaynak: Frankfurter ve Yahoo Finance\nKontrol zamanı: ' + DateTime.now().toLocal().toString();
    } catch (e) { return 'Canlı altın/döviz verisi alınamadı: ' + e.toString(); }
  }

  Future<String> _fetchMarket() async {
    const symbols = <String,String>{'BIST 100':'XU100.IS','S&P 500':'^GSPC','NASDAQ':'^IXIC','Bitcoin':'BTC-USD'};
    final lines = await Future.wait(symbols.entries.map((entry) async => _quoteLine(entry.key, await _yahooQuote(entry.value))));
    return 'CANLI PİYASA TAKİBİ\n' + lines.join('\n') + '\nKaynak: Yahoo Finance. Borsa verileri gecikmeli olabilir.\nKontrol zamanı: ' + DateTime.now().toLocal().toString();
  }

  String _decodeXml(String value) => value.replaceAll('&amp;','&').replaceAll('&quot;','"').replaceAll('&#39;',"'").replaceAll('&apos;',"'").replaceAll('&lt;','<').replaceAll('&gt;','>');

  Future<String> _fetchNews(String query) async {
    try {
      final term = query.trim().isEmpty ? 'Türkiye gündem' : query.trim();
      final uri = Uri.https('news.google.com','/rss/search',{'q':term,'hl':'tr','gl':'TR','ceid':'TR:tr'});
      final response = await http.get(uri,headers:{'User-Agent':'Mozilla/5.0'}).timeout(const Duration(seconds:15));
      if (response.statusCode != 200) return 'Haber akışı alınamadı (HTTP ' + response.statusCode.toString() + ').';
      final xml = utf8.decode(response.bodyBytes,allowMalformed:true);
      final items = RegExp(r'<item>(.*?)</item>',dotAll:true).allMatches(xml).take(8);
      final lines = <String>[];
      for (final match in items) {
        final item = match.group(1) ?? '';
        String tag(String name) {
          final found = RegExp('<' + name + r'[^>]*>(.*?)</' + name + '>',dotAll:true).firstMatch(item);
          return _decodeXml((found?.group(1) ?? '').replaceAll(RegExp(r'<[^>]+>'),'').trim());
        }
        final title = tag('title');
        final link = tag('link');
        final source = tag('source');
        if (title.isNotEmpty) lines.add('• ' + title + (source.isEmpty ? '' : ' — ' + source) + '\n' + link);
      }
      if (lines.isEmpty) return 'Haber servisi yanıt verdi ancak haber bulunamadı.';
      return 'CANLI HABERLER — ' + term + '\n' + lines.join('\n\n') + '\nKaynak: Google News RSS. Yayıncı ve haber tarihini bağlantıdan kontrol et.\nKontrol zamanı: ' + DateTime.now().toLocal().toString();
    } catch (e) { return 'Canlı haberler alınamadı: ' + e.toString(); }
  }

  Future<String> _fetchLiveCommand(String question) async {
    final q = question.trim();
    final lower = q.toLowerCase();
    if (lower.startsWith('/saat') || lower.startsWith('/zaman')) {
      final now = DateTime.now();
      return 'Cihazın yerel tarih ve saati: ' + now.toLocal().toString() + '\nSaat dilimi: ' + now.timeZoneName + ' (UTC' + now.timeZoneOffset.toString() + ')';
    }
    if (lower.startsWith('/haber')) return _fetchNews(q.replaceFirst(RegExp(r'^/haber\s*',caseSensitive:false),''));
    if (lower.startsWith('/altin') || lower.startsWith('/kur') || lower.startsWith('/doviz') || lower.startsWith('/döviz')) return _fetchRatesAndGold();
    if (lower.startsWith('/piyasa')) return _fetchMarket();
    if (lower.startsWith('/canli')) {
      final weather = await _fetchWeather(_weatherCity);
      final rates = await _fetchRatesAndGold();
      final market = await _fetchMarket();
      final news = await _fetchNews('Türkiye gündem');
      return weather + '\n\n' + rates + '\n\n' + market + '\n\n' + news + '\n\nPanel kontrol zamanı: ' + DateTime.now().toLocal().toString();
    }
    return '';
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
      final place = city.trim().isEmpty ? _weatherCity : city.trim();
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

  Future<void> _handleMemoryCommand(String question) async {
    final q = question.trim();
    final lower = q.toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    if (lower.startsWith('/hatirla ') || lower.startsWith('/hatırla ') || lower.startsWith('bunu hatırla')) {
      final memory = q.replaceFirst(RegExp(r'^(\/hatirla|\/hatırla|bunu hatırla)\s*', caseSensitive: false), '').trim();
      if (memory.isEmpty) {
        _addLocalReply('Hatırlamamı istediğin bilgiyi de yaz. Örnek: /hatırla Türkçe cevapları tercih ediyorum.');
        return;
      }
      if (_memories.length >= 30) {
        _addLocalReply('Hafıza dolu (30 kayıt). Önce /unut 1 gibi bir komutla eski bir kaydı silebilirsin.');
        return;
      }
      _memories.add(memory);
      await prefs.setStringList('assistant_memories', _memories);
      _addLocalReply('Bunu hafızama kaydettim. İstediğinde /hafiza yazarak görebilirsin.');
      return;
    }
    if (lower == '/hafiza' || lower == '/hafıza') {
      final text = _memories.isEmpty
          ? 'Henüz kayıtlı hafıza bilgin yok. Eklemek için: /hatırla [bilgi]'
          : 'Hafızamdaki bilgiler:\n' + _memories.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n') + '\n\nSilmek için: /unut [numara]';
      _addLocalReply(text);
      return;
    }
    if (lower.startsWith('/unut ')) {
      final index = int.tryParse(q.substring(6).trim());
      if (index == null || index < 1 || index > _memories.length) {
        _addLocalReply('Geçerli bir kayıt numarası yaz. Önce /hafiza ile listeleyebilirsin.');
        return;
      }
      final removed = _memories.removeAt(index - 1);
      await prefs.setStringList('assistant_memories', _memories);
      _addLocalReply('Hafızadan sildim: $removed');
    }
  }

  void _addLocalReply(String text) {
    if (!mounted) return;
    setState(() => _messages.add({'role': 'assistant', 'text': text}));
    unawaited(_saveHistory());
    _toBottom();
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

    final memoryContext = _memories.isEmpty ? 'Kayıtlı kullanıcı hafızası yok.' : _memories.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n');
    return '$_systemPrompt\n\nKULLANICININ AÇIKÇA KAYDETTİĞİ HAFIZA (yalnızca ilgiliyse kullan):\n$memoryContext\n\nÖnceki konuşma:\n$history\n\nKullanıcının yeni mesajı:\n$question';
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
    final apiKey = _apiKey.trim();
    final modelName = _model.trim();

    if (apiKey.isEmpty) {
      return 'Önce Ayarlar bölümünden Gemini API anahtarını eklemelisin.';
    }
    if (modelName.isEmpty) {
      return 'Gemini model adı boş. Ayarlar bölümünden geçerli bir model seç.';
    }

    try {
      final ai = GenerativeModel(
        model: modelName,
        apiKey: apiKey,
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
      if (answer.isNotEmpty) return answer;
      return 'Gemini boş yanıt verdi. Bir kez daha deneyebilirsin.';
    } on SocketException catch (e) {
      return 'Telefon Gemini sunucusuna ağ bağlantısı kuramadı. Hata: ${e.message}. Uygulamanın internet izni ve telefonun ağ bağlantısı kontrol edilmeli.';
    } on TimeoutException {
      return 'Gemini isteği zaman aşımına uğradı. İnternet bağlantısını kontrol edip tekrar dene.';
    } catch (e) {
      final error = e.toString().toLowerCase();
      if (error.contains('failed host lookup') ||
          error.contains('no address associated with hostname')) {
        return 'Gemini sunucusunun adresi çözümlenemedi (DNS). Uygulama internet iznini ve telefonun DNS bağlantısını kontrol et.';
      }
      if (error.contains('401') || error.contains('403') ||
          error.contains('api key') || error.contains('permission denied')) {
        return 'Gemini API anahtarı veya erişim yetkisi reddedildi. Ayarlardaki API anahtarını kontrol et. Ayrıntı: $e';
      }
      if (error.contains('404') || error.contains('not found')) {
        return 'Gemini model adı bulunamadı: $modelName. Ayarlar bölümündeki model adını kontrol et. Ayrıntı: $e';
      }
      if (error.contains('429') || error.contains('quota') ||
          error.contains('resource_exhausted')) {
        return 'Gemini kullanım kotası dolmuş veya istek sınırına ulaşılmış. Bir süre sonra tekrar dene. Ayrıntı: $e';
      }
      return 'Gemini API hatası: $e';
    }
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

    final lowerQuestion = question.toLowerCase();
    if (lowerQuestion.startsWith('/hatirla ') || lowerQuestion.startsWith('/hatırla ') || lowerQuestion.startsWith('bunu hatırla') || lowerQuestion == '/hafiza' || lowerQuestion == '/hafıza' || lowerQuestion.startsWith('/unut ')) {
      _input.clear();
      setState(() => _messages.add({'role': 'user', 'text': question}));
      await _handleMemoryCommand(question);
      return;
    }
    if (lowerQuestion.startsWith('/not ') || lowerQuestion == '/notlar' || lowerQuestion.startsWith('bunu not al') || lowerQuestion.contains('notlarımı göster')) {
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
    final liveCommand = await _fetchLiveCommand(question);
    if (liveCommand.isNotEmpty) {
      prompt = '$prompt\n\n$liveCommand';
    } else if (question.toLowerCase().startsWith('/hava')) {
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
      listenOptions: stt.SpeechListenOptions(localeId: 'tr_TR'),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/logo.png',
                width: 34,
                height: 34,
                fit: BoxFit.cover,
              ),
            ),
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
            tooltip: 'GitHub son sürümünü incele',
            onPressed: _checkGithubLatestRelease,
            icon: const Icon(Icons.code, color: gold),
          ),
          IconButton(
            tooltip: 'Uygulama güncellemesini kontrol et',
            onPressed: _appUpdateLoading ? null : () => _checkAppUpdate(),
            icon: _appUpdateLoading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: gold)) : const Icon(Icons.system_update, color: gold),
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
                ActionChip(label: const Text('Hava durumu'), onPressed: _loading ? null : () => _send('/hava $_weatherCity')),
                const SizedBox(width: 6),
                ActionChip(label: const Text('Güncel ara'), onPressed: _loading ? null : () => _send('/ara Türkiye güncel haberler')),
                const SizedBox(width: 6),
                ActionChip(label: const Text('Notlarım'), onPressed: _loading ? null : () => _send('/notlar')),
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