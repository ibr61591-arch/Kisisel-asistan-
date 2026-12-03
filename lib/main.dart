import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const AsistanApp());

class AsistanApp extends StatelessWidget {
  const AsistanApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kişisel AI Asistan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(scaffoldBackgroundColor: const Color(0xFF121212)),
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
  final TextEditingController _ctrl = TextEditingController();
  final List<Map<String, String>> _mesajlar = [];
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();

  final String _ghUser = 'ibr61591-arch';
  final String _ghRepo = 'kisisel-asistan';
  final String _ayarDosya = 'uzaktan_ayarlar.json';

  String _apiKey = '';
  String _ghToken = '';
  String _apiUrl = 'https://googleapis.com';
  String _groqUrl = 'https://groq.com';
  String _groqModel = 'llama-3.3-70b-versatile';
  String _talimat = 'Sen kullanıcının kişisel zeki asistanısın. Dünya piyasalarını ve iş fırsatlarını analiz edip ticaret fikirleri verirsin.';
  bool _dinliyor = false;
  bool _yukleniyor = false;

  @override
  void initState() {
    super.initState();
    _baslat();
  }

  Future<void> _baslat() async {
    await [Permission.microphone, Permission.contacts, Permission.phone].request();
    await _tts.setLanguage("tr-TR");
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _apiKey = prefs.getString('gemini_api_key') ?? '';
      _ghToken = prefs.getString('github_token') ?? '';
      _apiUrl = prefs.getString('api_url') ?? _apiUrl;
      _groqUrl = prefs.getString('groq_url') ?? _groqUrl;
      _groqModel = prefs.getString('groq_model') ?? _groqModel;
      _talimat = prefs.getString('sistem_talimati') ?? _talimat;
    });
    await _uzaktanGuncelle(sessiz: true);
    if (_apiKey.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _anahtarSor());
  }

  Future<void> _uzaktanGuncelle({bool sessiz = false}) async {
    try {
      final res = await http.get(Uri.parse('https://githubusercontent.com{DateTime.now().millisecondsSinceEpoch}')).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final d = jsonDecode(utf8.decode(res.bodyBytes));
        final prefs = await SharedPreferences.getInstance();
        setState(() {
          if (d['api_url'] != null) _apiUrl = d['api_url'];
          if (d['groq_url'] != null) _groqUrl = d['groq_url'];
          if (d['groq_model'] != null) _groqModel = d['groq_model'];
          if (d['sistem_talimati'] != null) _talimat = d['sistem_talimati'];
        });
        await prefs.setString('api_url', _apiUrl);
        await prefs.setString('groq_url', _groqUrl);
        await prefs.setString('groq_model', _groqModel);
        await prefs.setString('sistem_talimati', _talimat);
        if (!sessiz && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Uzaktan Güncellendi: ${d['versiyon']}')));
      }
    } catch (_) {}
  }
  Future<String> _otonomGuncelle(String istek) async {
    if (_ghToken.isEmpty) return 'Sağ üstteki anahtar ikonundan GitHub Token girmelisin.';
    try {
      final yeniTalimat = await _aiSor('Mevcut talimatın: "$_talimat". İstek: "$istek". Eski yeteneklerini koruyarak bu isteği ekleyen tek paragraflık yeni talimat metnini yaz.', arama: false);
      final ghApi = 'https://github.com';
      final getRes = await http.get(Uri.parse(ghApi), headers: {'Authorization': 'token $_ghToken'});
      String? sha = getRes.statusCode == 200 ? jsonDecode(getRes.body)['sha'] : null;

      final yeniJson = jsonEncode({
        'versiyon': 'otonom-${DateTime.now().hour}.${DateTime.now().minute}',
        'api_url': _apiUrl,
        'groq_url': _groqUrl,
        'groq_model': _groqModel,
        'sistem_talimati': yeniTalimat,
      });
      final putRes = await http.put(
        Uri.parse(ghApi),
        headers: {'Authorization': 'token $_ghToken'},
        body: jsonEncode({'message': 'Otonom guncelleme', 'content': base64Encode(utf8.encode(yeniJson)), if (sha != null) 'sha': sha}),
      );
      if (putRes.statusCode == 200 || putRes.statusCode == 201) {
        final prefs = await SharedPreferences.getInstance();
        setState(() => _talimat = yeniTalimat);
        await prefs.setString('sistem_talimati', _talimat);
        return 'Kendimi güncelledim ve GitHub depoma kaydettim!';
      }
      return 'GitHub hatası: ${putRes.statusCode}';
    } catch (e) {
      return 'Hata: $e';
    }
  }

  Future<String> _aiSor(String prompt, {bool arama = true}) async {
    final temizKey = _apiKey.trim();
    if (temizKey.isEmpty) return 'Sağ üstteki anahtar ikonundan API anahtarını gir.';

    if (temizKey.startsWith('gsk_') || temizKey.startsWith('ghp_') || temizKey.startsWith('sk-')) {
      final res = await http.post(
        Uri.parse(_groqUrl),
        headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $temizKey'},
        body: jsonEncode({
          'model': _groqModel,
          'messages': [
            {'role': 'system', 'content': _talimat},
            {'role': 'user', 'content': prompt},
          ],
        }),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        return data['choices']?[0]?['message']?['content'] ?? 'Cevap alınamadı.';
      }
      return 'Groq Hatası (${res.statusCode}): ${res.body}';
    }

    final body = {
      'systemInstruction': {'parts': [{'text': _talimat}]},
      'contents': [{'parts': [{'text': prompt}]}],
      if (arama) 'tools': [{'googleSearch': {}}],
    };
    final res = await http.post(
      Uri.parse(_apiUrl),
      headers: {'Content-Type': 'application/json', 'x-goog-api-key': temizKey},
      body: jsonEncode(body),
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      return data['candidates']?[0]?['content']?['parts']?[0]?['text'] ?? 'Cevap alınamadı.';
    }
    return 'API Hatası (${res.statusCode}). APK indirmene gerek yok; ://groq.com adresinden ücretsiz gsk_ anahtarı alıp sağ üstteki anahtar ikonuna yapıştırabilir veya uzaktan_ayarlar.json içinden api_url değiştirebilirsin.';
  }

  Future<void> _gonder(String metin) async {
    if (metin.trim().isEmpty) return;
    setState(() {
      _mesajlar.add({'rol': 'ben', 'txt': metin});
      _yukleniyor = true;
    });
    _ctrl.clear();

    var net = await Connectivity().checkConnectivity();
    String kucuk = metin.toLowerCase();

    if (net.contains(ConnectivityResult.none)) {
      String c = kucuk.contains('ara') ? await _ara(kucuk.replaceAll('ara', '').replaceAll('yı', '').replaceAll('yi', '').trim()) : 'İnternet yok. Sadece arama yapabilirim.';
      _bitir(c);
      return;
    }

    if (kucuk.contains('kendini güncelle') || kucuk.contains('kendini geliştir')) {
      _bitir(await _otonomGuncelle(metin));
      return;
    }

    if (kucuk.endsWith('ara') || kucuk.contains('kişisini ara')) {
      String isim = kucuk.replaceAll('kişisini ara', '').replaceAll('ara', '').replaceAll('yı', '').replaceAll('yi', '').trim();
      _bitir(await _ara(isim));
      return;
    }

    if (kucuk.contains('youtube')) {
      String sarki = kucuk.replaceAll('youtube', '').replaceAll('dan', '').replaceAll('den', '').replaceAll('aç', '').trim();
      await launchUrl(Uri.parse('https://youtube.com{Uri.encodeComponent(sarki)}'), mode: LaunchMode.externalApplication);
      _bitir('$sarki YouTube üzerinde açılıyor...');
      return;
    }

    _bitir(await _aiSor(metin, arama: true));
  }

  void _bitir(String cevap) async {
    setState(() {
      _mesajlar.add({'rol': 'ai', 'txt': cevap});
      _yukleniyor = false;
    });
    await _tts.speak(cevap);
  }

  Future<String> _ara(String isim) async {
    if (await FlutterContacts.requestPermission()) {
      for (var c in await FlutterContacts.getContacts(withProperties: true)) {
        if (c.displayName.toLowerCase().contains(isim.toLowerCase()) && c.phones.isNotEmpty) {
          await launchUrl(Uri(scheme: 'tel', path: c.phones.first.number));
          return '${c.displayName} aranıyor...';
        }
      }
      return 'Rehberde $isim bulunamadı.';
    }
    return 'Rehber izni gerekli.';
  }

  void _sesDinle() async {
    if (!_dinliyor && await _speech.initialize()) {
      setState(() => _dinliyor = true);
      _speech.listen(localeId: 'tr_TR', onResult: (v) {
        setState(() => _ctrl.text = v.recognizedWords);
        if (v.finalResult) {
          setState(() => _dinliyor = false);
          _gonder(v.recognizedWords);
        }
      });
    } else {
      setState(() => _dinliyor = false);
      _speech.stop();
    }
  }

  Future<void> _anahtarSor() async {
    final c1 = TextEditingController(text: _apiKey);
    final c2 = TextEditingController(text: _ghToken);
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Anahtarlar'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: c1, decoration: const InputDecoration(labelText: 'AI API Key (Groq gsk_ veya Gemini)')),
          TextField(controller: c2, decoration: const InputDecoration(labelText: 'GitHub Token')),
        ]),
        actions: [
          TextButton(
            onPressed: () async {
              final p = await SharedPreferences.getInstance();
              await p.setString('gemini_api_key', c1.text.trim());
              await p.setString('github_token', c2.text.trim());
              setState(() { _apiKey = c1.text.trim(); _ghToken = c2.text.trim(); });
              if (mounted) Navigator.pop(ctx);
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kişisel AI Asistan'),
        actions: [
          IconButton(icon: const Icon(Icons.sync), onPressed: () => _uzaktanGuncelle(sessiz: false)),
          IconButton(icon: const Icon(Icons.key), onPressed: _anahtarSor),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: _mesajlar.length,
              itemBuilder: (ctx, i) {
                final ben = _mesajlar[i]['rol'] == 'ben';
                return Align(
                  alignment: ben ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: ben ? Colors.blueAccent : const Color(0xFF262626), borderRadius: BorderRadius.circular(14)),
                    child: Text(_mesajlar[i]['txt'] ?? '', style: const TextStyle(color: Colors.white, fontSize: 15)),
                  ),
                );
              },
            ),
          ),
          if (_yukleniyor) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                FloatingActionButton(mini: true, backgroundColor: _dinliyor ? Colors.red : Colors.blueAccent, onPressed: _sesDinle, child: Icon(_dinliyor ? Icons.mic : Icons.mic_none)),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _ctrl, decoration: const InputDecoration(hintText: 'Sor veya komut ver...', filled: true, fillColor: Color(0xFF262626)), onSubmitted: _gonder)),
                IconButton(icon: const Icon(Icons.send, color: Colors.blueAccent), onPressed: () => _gonder(_ctrl.text)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
