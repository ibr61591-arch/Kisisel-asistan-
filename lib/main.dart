import 'package:flutter/material.dart';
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

  String _apiKey = '';
  bool _dinliyorMu = false;
  bool _yukleniyor = false;
  bool _internetVarMi = true;
  GenerativeModel? _model;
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
    });

    if (_apiKey.isNotEmpty) {
      _modeliBaslat();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _apiKeySor());
    }
  }

  void _modeliBaslat() {
    _model = GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: _apiKey,
      systemInstruction: Content.system(
        'Sen kullanıcının kişisel, samimi ve zeki yapay zeka asistanısın. '
        'Aynı zamanda dünya piyasalarını, ekonomiyi, e-ticaret trendlerini ve iş fırsatlarını yakından takip eden bir ticaret danışmanısın. '
        'Kullanıcı piyasa veya iş fikri sorduğunda güncel verilerle analiz yap ve uygulanabilir, net ticaret fikirleri ver. '
        'Cevapların sesli okunacağı için doğal, akıcı ve gereksiz sembollerden uzak olsun.',
      ),
      tools: [
        Tool(googleSearch: GoogleSearch()),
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
    _chat = _model!.startChat();
  }

  Future<void> _apiKeySor() async {
    final controller = TextEditingController(text: _apiKey);
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Gemini API Anahtarı'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'AIzaSy... veya API anahtarınızı yapıştırın'),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('gemini_api_key', controller.text.trim());
              setState(() {
                _apiKey = controller.text.trim();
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
      var response = await _chat!.sendMessage(Content.text(metin));

      if (response.functionCalls.isNotEmpty) {
        for (var call in response.functionCalls) {
          if (call.name == 'arama_yap') {
            String kisi = call.args['kisi_adi'].toString();
            String sonuc = await _rehberdenAra(kisi);
            response = await _chat!.sendMessage(
              Content.functionResponse(call.name, {'sonuc': sonuc}),
            );
          } else if (call.name == 'youtube_ac') {
            String sarki = call.args['arama_terimi'].toString();
            await _youtubeAc(sarki);
            response = await _chat!.sendMessage(
              Content.functionResponse(call.name, {'sonuc': '$sarki YouTube üzerinde açıldı.'}),
            );
          }
        }
      }

      final cevap = response.text ?? 'Anlaşıldı.';
      setState(() {
        _mesajlar.add({'rol': 'asistan', 'icerik': cevap});
        _yukleniyor = false;
      });
      await _tts.speak(cevap);
    } catch (e) {
      setState(() {
        _mesajlar.add({'rol': 'asistan', 'icerik': 'Bir hata oluştu: $e'});
        _yukleniyor = false;
      });
    }
  }

  Future<void> _cevrimdisiKomutIsle(String metin) async {
    String kucukMetin = metin.toLowerCase();
    String cevap = '';

    if (kucukMetin.contains('ara')) {
      String kisi = kucukMetin.replaceAll('ara', '').replaceAll('yı', '').replaceAll('yi', '').trim();
      cevap = await _rehberdenAra(kisi);
    } else {
      cevap = 'Şu an internet bağlantısı yok. Çevrimdışı modda sadece rehberden arama yapabilirim. Örnek: "Annemi ara" diyebilirsin.';
    }

    setState(() {
      _mesajlar.add({'rol': 'asistan', 'icerik': cevap});
      _yukleniyor = false;
    });
    await _tts.speak(cevap);
  }

  Future<String> _rehberdenAra(String isim) async {
    if (await FlutterContacts.requestPermission()) {
      final contacts = await FlutterContacts.getContacts(withProperties: true);
      for (var c in contacts) {
        if (c.displayName.toLowerCase().contains(isim.toLowerCase()) && c.phones.isNotEmpty) {
          final tel = c.phones.first.number;
          final Uri launchUri = Uri(scheme: 'tel', path: tel);
          await launchUrl(launchUri);
          return '${c.displayName} aranıyor...';
        }
      }
      return 'Rehberde $isim isminde biri bulunamadı.';
    }
    return 'Rehber izni verilmediği için arama yapamıyorum.';
  }

  Future<void> _youtubeAc(String terim) async {
    final encoded = Uri.encodeComponent(terim);
    final Uri url = Uri.parse('https://youtube.com');
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  void _dinlemeyiBaslatDurdur() async {
    if (!_dinliyorMu) {
      bool available = await _speech.initialize();
      if (available) {
        setState(() => _dinliyorMu = true);
        _speech.listen(
          localeId: 'tr_TR',
          onResult: (val) {
            setState(() {
              _textController.text = val.recognizedWords;
            });
            if (val.finalResult) {
              setState(() => _dinliyorMu = false);
              _mesajGonder(val.recognizedWords);
            }
          },
        );
      }
    } else {
      setState(() => _dinliyorMu = false);
      _speech.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kişisel AI Asistan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.key),
            onPressed: _apiKeySor,
            tooltip: 'API Anahtarını Değiştir',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _mesajlar.length,
              itemBuilder: (context, index) {
                final m = _mesajlar[index];
                final benMiyim = m['rol'] == 'kullanici';
                return Align(
                  alignment: benMiyim ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(14),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                    decoration: BoxDecoration(
                      color: benMiyim ? Colors.blueAccent : const Color(0xFF262626),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      m['icerik'] ?? '',
                      style: const TextStyle(fontSize: 16, color: Colors.white),
                    ),
                  ),
                );
                
