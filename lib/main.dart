import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const AsistanApp());
}

class AsistanApp extends StatelessWidget {
  const AsistanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kişisel AI Asistan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        primaryColor: Colors.blueAccent,
        scaffoldBackgroundColor: const Color(0xFF121212),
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
  final TextEditingController _textController = TextEditingController();
  final List<Map<String, String>> _mesajlar = [];
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();

  final String _githubKullanici = 'ibr61591-arch';
  final String _githubRepo = 'Kisisel-asistan-';
  final String _ayarDosyasi = 'uzaktan_ayarlar.json';

  String _apiKey = '';
  String _githubToken = '';
  String _aktifModel = 'gemini-2.5-flash';
  String _sistemTalimati =
      'Sen kullanıcının kişisel, samimi ve zeki yapay zeka asistanısın. Dünya piyasalarını ve iş fırsatlarını analiz edip ticaret fikirleri verirsin.';

  bool _dinliyorMu = false;
  bool _yukleniyor = false;
  bool _internetVarMi = true;
  GenerativeModel? _arastirmaModeli;
  GenerativeModel? _komutModeli;
  ChatSession? _chat;

  @override
  void initState() {
    super.initState();
    _baslangicAyarlari();
  }

  Future<void> _baslangicAyarlari() async {
    await [
      Permission.microphone,
      Permission.contacts,
      Permission.phone,
    ].request();

    await _tts.setLanguage("tr-TR");
    await _tts.setSpeechRate(0.5);

    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _apiKey = prefs.getString('gemini_api_key') ?? '';
      _githubToken = prefs.getString('github_token') ?? '';
      _aktifModel = prefs.getString('aktif_model') ?? _aktifModel;
      _sistemTalimati = prefs.getString('sistem_talimati') ?? _sistemTalimati;
    });

    await _uzaktanGuncelle(sessiz: true);

    if (_apiKey.isNotEmpty) {
      _modeliBaslat();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _anahtarlariSor());
    }
  }

  Future<void> _uzaktanGuncelle({bool sessiz = false}) async {
    final url = 'https://githubusercontent.com';
    try {
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final prefs = await SharedPreferences.getInstance();

        setState(() {
          _aktifModel = data['aktif_model'] ?? _aktifModel;
          _sistemTalimati = data['sistem_talimati'] ?? _sistemTalimati;
        });

        await prefs.setString('aktif_model', _aktifModel);
        await prefs.setString('sistem_talimati', _sistemTalimati);

        if (_apiKey.isNotEmpty) {
          _modeliBaslat();
        }

        if (!sessiz && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Güncellendi! (Sürüm: ${data['versiyon']})')),
          );
        }
      }
    } catch (_) {
      if (!sessiz && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Güncelleme kontrol edilemedi.')),
        );
      }
    }
  }

  Future<String> _kendiniOtonomGuncelle(String yeniTalimatIstegi) async {
    if (_githubToken.isEmpty) {
      return 'Otonom güncelleme yapabilmem için sağ üstteki anahtar ikonundan GitHub Token bilgisini girmelisin.';
    }

    try {
      final gelistiriciModel = GenerativeModel(model: _aktifModel, apiKey: _apiKey);
      final prompt = 'Mevcut sistem talimatın şu: "$_sistemTalimati". '
          'Kullanıcı senden kendini şu yönde güncellemeni istedi: "$yeniTalimatIstegi". '
          'Eski yeteneklerini kaybetmeden bu yeni özelliği de ekleyen güncel, net ve akıcı tek paragraflık yeni sistem talimatını yaz. Sadece yeni talimat metnini döndür.';
      final aiRes = await gelistiriciModel.generateContent([Content.text(prompt)]);
      final yeniSistemTalimati = aiRes.text?.trim() ?? _sistemTalimati;

      final apiUrl = 'https://github.com';
      final getRes = await http.get(
        Uri.parse(apiUrl),
        headers: {'Authorization': 'token $_githubToken', 'Accept': 'application/vnd.github.v3+json'},
      );

      String? sha;
      if (getRes.statusCode == 200) {
        sha = jsonDecode(getRes.body)['sha'];
      }

      final yeniJson = jsonEncode({
        'versiyon': 'otonom-${DateTime.now().hour}.${DateTime.now().minute}',
        'aktif_model': _aktifModel,
        'sistem_talimati': yeniSistemTalimati,
      });

      final putBody = {
        'message': 'Asistan kendini otonom guncelledi',
        'content': base64Encode(utf8.encode(yeniJson)),
        if (sha != null) 'sha': sha,
      };

      final putRes = await http.put(
        Uri.parse(apiUrl),
        headers: {'Authorization': 'token $_githubToken', 'Accept': 'application/vnd.github.v3+json'},
        body: jsonEncode(putBody),
      );

      if (putRes.statusCode == 200 || putRes.statusCode == 201) {
        final prefs = await SharedPreferences.getInstance();
        setState(() {
          _sistemTalimati = yeniSistemTalimati;
        });
        await prefs.setString('sistem_talimati', _sistemTalimati);
        _modeliBaslat();
        return 'Kendimi başarıyla güncelledim ve yeni yeteneklerimi GitHub depoma kaydettim!';
      } else {
        return 'GitHub güncellemesi başarısız oldu (Kod: ${putRes.statusCode}). Token yetkisini kontrol et.';
      }
    } catch (e) {
      return 'Otonom güncelleme sırasında hata oluştu: $e';
    }
  }

  void _modeliBaslat() {
    _arastirmaModeli = GenerativeModel(
      model: _aktifModel,
      apiKey: _apiKey,
      systemInstruction: Content.system(_sistemTalimati),
      tools: [Tool(googleSearch: GoogleSearch())],
    );

    _komutModeli = GenerativeModel(
      model: _aktifModel,
      apiKey: _apiKey,
      tools: [
        Tool(functionDeclarations: [
          FunctionDeclaration(
            'arama_yap',
            'Telefon rehberinden bir kişiyi bulup telefon araması başlatır.',
            Schema(
              SchemaType.object,
              properties: {
                'kisi_adi': Schema(SchemaType.string, description: 'Aranacak kişinin rehberdeki adı'),
              },
              requiredProperties: ['kisi_adi'],
            ),
          ),
          FunctionDeclaration(
            'youtube_ac',
            'YouTube uygulamasında şarkı, müzik veya video aratıp açar.',
            Schema(
              SchemaType.object,
              properties: {
                'arama_terimi': Schema(SchemaType.string, description: 'YouTube da aranacak şarkı veya video adı'),
              },
              requiredProperties: ['arama_terimi'],
            ),
          ),
        ]),
      ],
    );
    _chat = _arastirmaModeli!.startChat();
  }

  Future<void> _anahtarlariSor() async {
    final apiController = TextEditingController(text: _apiKey);
    final ghController = TextEditingController(text: _githubToken);
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('API & Otonom Güncelleme Anahtarları'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: apiController,
              decoration: const InputDecoration(labelText: 'Gemini API Key (Zorunlu)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ghController,
              decoration: const InputDecoration(labelText: 'GitHub Token (Otonom Güncelleme İçin)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('gemini_api_key', apiController.text.trim());
              await prefs.setString('github_token', ghController.text.trim());
              setState(() {
                _apiKey = apiController.text.trim();
                _githubToken = ghController.text.trim();
              });
              _modeliBaslat();
              if (mounted) Navigator.pop(context);
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }

  Future<void> _mesajGonder(String metin) async {
    if (metin.trim().isEmpty) return;

    setState(() {
      _mesajlar.add({'rol': 'kullanici', 'icerik': metin});
      _yukleniyor = true;
    });
    _textController.clear();

    var connectivityResult = await Connectivity().checkConnectivity();
    _internetVarMi = !connectivityResult.contains(ConnectivityResult.none);

    if (!_internetVarMi) {
      await _cevrimdisiKomutIsle(metin);
      return;
    }

    try {
      String kucuk = metin.toLowerCase();

      if (kucuk.contains('kendini güncelle') || kucuk.contains('kendini geliştir')) {
