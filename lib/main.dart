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

  String _apiKey = '';
  String _talimat = 'Sen kullanıcının kişisel, samimi ve zeki yapay zeka asistanısın. Dünya piyasalarını, ekonomiyi ve iş fırsatlarını analiz edip net ticaret fikirleri verirsin.';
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
      _talimat = prefs.getString('sistem_talimati') ?? _talimat;
    });
    if (_apiKey.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _anahtarSor());
  }
  Future<String> _googleAiSor(String prompt) async {
    final temizKey = _apiKey.replaceAll(RegExp(r'\s+'), '');
    if (temizKey.isEmpty) return 'Sağ üstteki anahtar ikonundan API anahtarını gir.';

    // Google'in operatör engeline takilmayan resmi ana sunuculari
    final adresler = [
      'https://googleapis.com',
      'https://googleapis.com',
      'https://sambanova.ai',
    ];

    // Eger SambaNova anahtari girildiyse dogrudan SambaNova'ya git
    if (!temizKey.startsWith('AIza') && !temizKey.startsWith('AQ.')) {
      try {
        final res = await http.post(
          Uri.parse('https://sambanova.ai'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $temizKey'},
          body: jsonEncode({
            'model': 'Meta-Llama-3.3-70B-Instruct',
            'messages': [
              {'role': 'system', 'content': _talimat},
              {'role': 'user', 'content': prompt},
            ],
          }),
        ).timeout(const Duration(seconds: 20));
        if (res.statusCode == 200) {
          final data = jsonDecode(utf8.decode(res.bodyBytes));
          return data['choices']?[0]?['message']?['content'] ?? 'Cevap alınamadı.';
        }
        return 'SambaNova Hatası (${res.statusCode}): ${res.body}';
      } catch (e) {
        return 'SambaNova Bağlantı Hatası: $e';
      }
    }

    String sonHata = '';
    for (final url in adresler.take(2)) {
      try {
        final res = await http.post(
          Uri.parse(url),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'systemInstruction': {'parts': [{'text': _talimat}]},
            'contents': [{'role': 'user', 'parts': [{'text': prompt}]}],
            'tools': [{'googleSearch': {}}],
          }),
        ).timeout(const Duration(seconds: 20));

        if (res.statusCode == 200) {
          final data = jsonDecode(utf8.decode(res.bodyBytes));
          return data['candidates']?[0]?['content']?['parts']?[0]?['text'] ?? 'Cevap alınamadı.';
        }
        sonHata = 'Kod ${res.statusCode}: ${res.body}';
      } catch (e) {
        sonHata = '$e';
      }
    }
    return 'Google Hatası: $sonHata';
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

    if (kucuk.contains('kendini güncelle')) {
      final yeniTalimat = await _googleAiSor('Mevcut talimatın: "$_talimat". İstek: "$metin". Bunu ekleyen tek paragraflık yeni talimat yaz.');
      final p = await SharedPreferences.getInstance();
      setState(() => _talimat = yeniTalimat);
      await p.setString('sistem_talimati', _talimat);
      _bitir('Kendimi güncelledim ve hafızama kaydettim!');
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

    _bitir(await _googleAiSor(metin));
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
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('API Anahtarı'),
        content: TextField(controller: c1, decoration: const InputDecoration(labelText: 'Google (AQ. / AIza) veya SambaNova Anahtarı')),
        actions: [
          TextButton(
            onPressed: () async {
              final p = await SharedPreferences.getInstance();
              final k1 = c1.text.replaceAll(RegExp(r'\s+'), '');
              await p.setString('gemini_api_key', k1);
              setState(() => _apiKey = k1);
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
        actions: [IconButton(icon: const Icon(Icons.key), onPressed: _anahtarSor)],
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
