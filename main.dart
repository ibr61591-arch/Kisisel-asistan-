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

const Color gold = Color(0xFFD6B15E);
const Color panel = Color(0xFF1B1B1B);

class AsistanApp extends StatelessWidget {
  const AsistanApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Kişisel AI Asistan',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF090909),
          colorScheme: ColorScheme.fromSeed(
            seedColor: gold,
            brightness: Brightness.dark,
            primary: gold,
            surface: panel,
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF090909),
            foregroundColor: gold,
            centerTitle: false,
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: panel,
            hintStyle: TextStyle(color: Colors.grey.shade500),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        home: const AsistanEkrani(),
      );
}

class AsistanEkrani extends StatefulWidget {
  const AsistanEkrani({super.key});
  @override
  State<AsistanEkrani> createState() => _AsistanEkraniState();
}

class _AsistanEkraniState extends State<AsistanEkrani> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final _speech = stt.SpeechToText();
  final _tts = FlutterTts();
  final List<Map<String, String>> _mesajlar = [];

  String _apiKey = '';
  String _model = 'gemini-3.8-flash';
  String _talimat = 'Sen Türkçe konuşan, açık, doğru ve yardımcı bir kişisel yapay zeka asistanısın. Bilmediğin konularda bunu açıkça söyle. Güncel bilgi gerektiren konularda canlı internete erişimin olmadığını belirt.';
  bool _dinliyor = false;
  bool _yukleniyor = false;
  bool _sesliOkuma = true;

  @override
  void initState() {
    super.initState();
    _baslat();
  }

  Future<void> _baslat() async {
    final prefs = await SharedPreferences.getInstance();
    final kayitli = prefs.getString('chat_history');
    if (kayitli != null) {
      try {
        final liste = jsonDecode(kayitli) as List;
        _mesajlar.addAll(liste.map((e) => Map<String, String>.from(e)));
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _apiKey = prefs.getString('ai_api_key') ?? '';
      _model = prefs.getString('ai_model') ?? _model;
      _talimat = prefs.getString('system_prompt') ?? _talimat;
      _sesliOkuma = prefs.getBool('voice_reply') ?? true;
    });
    await _tts.setLanguage('tr-TR');
    await _tts.setSpeechRate(0.48);
    if (_apiKey.isEmpty && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ayarlarPenceresi());
    }
  }

  Future<void> _gecmisiKaydet() async {
    final prefs = await SharedPreferences.getInstance();
    final sonMesajlar = _mesajlar.length > 80
        ? _mesajlar.sublist(_mesajlar.length - 80)
        : _mesajlar;
    await prefs.setString('chat_history', jsonEncode(sonMesajlar));
  }

  Future<String> _aiSor(String prompt) async {
    final key = _apiKey.trim();
    if (key.isEmpty) return 'Önce Ayarlar bölümünden Gemini API anahtarını eklemelisin.';

    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/${_model.trim()}:generateContent',
      {'key': key},
    );

    final contents = <Map<String, dynamic>>[];
    // API'ye son konuşma bağlamını gönder; yerel geçmişin tamamını göndermiyoruz.
    for (final m in _mesajlar.take(_mesajlar.length - 1).toList().reversed.take(16).toList().reversed) {
      contents.add({
        'role': m['rol'] == 'ben' ? 'user' : 'model',
        'parts': [{'text': m['txt'] ?? ''}],
      });
    }
    contents.add({'role': 'user', 'parts': [{'text': prompt}]});

    try {
      final res = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'systemInstruction': {'parts': [{'text': _talimat}]},
              'contents': contents,
              'generationConfig': {
                'temperature': 0.7,
                'maxOutputTokens': 2048,
              },
            }),
          )
          .timeout(const Duration(seconds: 45));

      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200) {
        final parts = data['candidates']?[0]?['content']?['parts'] as List?;
        final answer = parts
            ?.map((p) => (p['text'] ?? '').toString())
            .join('\n')
            .trim();
        return (answer == null || answer.isEmpty)
            ? 'Yanıt alınamadı. Lütfen tekrar dene.'
            : answer;
      }
      final message = data['error']?['message']?.toString() ?? 'Bilinmeyen API hatası';
      if (res.statusCode == 400 || res.statusCode == 404) {
        return 'Model veya istek hatası (${res.statusCode}): $message\nAyarlar bölümünden model adını kontrol et.';
      }
      if (res.statusCode == 403) {
        return 'Erişim reddedildi (403): $message\nAPI anahtarının doğru olduğunu ve Gemini API erişiminin açık olduğunu kontrol et.';
      }
      if (res.statusCode == 429) {
        return 'Ücretsiz kullanım kotası veya istek sınırı dolmuş olabilir (429). Bir süre sonra tekrar dene.';
      }
      return 'Gemini API hatası (${res.statusCode}): $message';
    } on http.ClientException catch (e) {
      return 'Ağ bağlantısı hatası: $e';
    } catch (e) {
      return 'Bağlantı veya yanıt işleme hatası: $e';
    }
  }

  Future<void> _gonder(String metin) async {
    final text = metin.trim();
    if (text.isEmpty || _yukleniyor) return;
    setState(() {
      _mesajlar.add({'rol': 'ben', 'txt': text});
      _yukleniyor = true;
    });
    _ctrl.clear();
    await _gecmisiKaydet();
    _altaKaydir();

    try {
      final connectivity = await Connectivity().checkConnectivity();
      if (connectivity.contains(ConnectivityResult.none)) {
        _bitir('İnternet bağlantısı yok. AI yanıtı almak için internete bağlan.');
        return;
      }
      final lower = text.toLowerCase();
      if (lower.contains('youtube')) {
        final query = text
            .replaceAll(RegExp('youtube', caseSensitive: false), '')
            .replaceAll(RegExp('aç', caseSensitive: false), '')
            .trim();
        final url = Uri.https('www.youtube.com', '/results', {'search_query': query});
        final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
        _bitir(ok ? 'YouTube araması açıldı.' : 'YouTube açılamadı.');
        return;
      }
      if (lower.endsWith('ara') || lower.contains('kişisini ara')) {
        final name = lower
            .replaceAll('kişisini ara', '')
            .replaceAll('ara', '')
            .trim();
        _bitir(await _rehberdeAra(name));
        return;
      }
      _bitir(await _aiSor(text));
    } catch (e) {
      _bitir('Bir hata oluştu: $e');
    }
  }

  void _bitir(String cevap) async {
    if (!mounted) return;
    setState(() {
      _mesajlar.add({'rol': 'ai', 'txt': cevap});
      _yukleniyor = false;
    });
    await _gecmisiKaydet();
    _altaKaydir();
    if (_sesliOkuma && cevap.isNotEmpty) await _tts.speak(cevap);
  }

  void _altaKaydir() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<String> _rehberdeAra(String isim) async {
    final permission = await Permission.contacts.request();
    if (!permission.isGranted) return 'Rehber erişim izni verilmedi.';
    if (!await FlutterContacts.requestPermission()) return 'Rehber erişim izni gerekli.';
    final contacts = await FlutterContacts.getContacts(withProperties: true);
    for (final c in contacts) {
      if (c.displayName.toLowerCase().contains(isim.toLowerCase()) && c.phones.isNotEmpty) {
        final phone = Uri(scheme: 'tel', path: c.phones.first.number);
        final ok = await launchUrl(phone);
        return ok ? '${c.displayName} için arama ekranı açıldı.' : 'Arama ekranı açılamadı.';
      }
    }
    return 'Rehberde "$isim" bulunamadı.';
  }

  Future<void> _sesDinle() async {
    if (_dinliyor) {
      await _speech.stop();
      if (mounted) setState(() => _dinliyor = false);
      return;
    }
    final permission = await Permission.microphone.request();
    if (!permission.isGranted) {
      _uyari('Sesli giriş için mikrofon izni gerekli.');
      return;
    }
    final ready = await _speech.initialize();
    if (!ready) {
      _uyari('Bu cihazda ses tanıma başlatılamadı.');
      return;
    }
    setState(() => _dinliyor = true);
    await _speech.listen(
      localeId: 'tr_TR',
      onResult: (result) {
        if (!mounted) return;
        setState(() => _ctrl.text = result.recognizedWords);
        if (result.finalResult) {
          setState(() => _dinliyor = false);
          _gonder(result.recognizedWords);
        }
      },
    );
  }

  void _uyari(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _ayarlarPenceresi() async {
    final keyController = TextEditingController(text: _apiKey);
    final modelController = TextEditingController(text: _model);
    final promptController = TextEditingController(text: _talimat);
    bool showKey = false;
    bool voice = _sesliOkuma;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: panel,
          title: const Text('Asistan Ayarları', style: TextStyle(color: gold)),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: keyController,
                    obscureText: !showKey,
                    decoration: InputDecoration(
                      labelText: 'Gemini API anahtarı',
                      suffixIcon: IconButton(
                        onPressed: () => setDialogState(() => showKey = !showKey),
                        icon: Icon(showKey ? Icons.visibility_off : Icons.visibility),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: modelController,
                    decoration: const InputDecoration(labelText: 'Model adı'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: promptController,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(labelText: 'Asistan talimatı'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Yanıtları sesli oku'),
                    activeColor: gold,
                    value: voice,
                    onChanged: (v) => setDialogState(() => voice = v),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Not: API anahtarı bu cihazda yerel olarak saklanır. Uygulamanın içine gömülen anahtarlar tamamen gizli kabul edilmemelidir. Ücretsiz kullanım sınırları Google tarafından değiştirilebilir.',
                    style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                final newKey = keyController.text.trim();
                final newModel = modelController.text.trim();
                final newPrompt = promptController.text.trim();
                await prefs.setString('ai_api_key', newKey);
                await prefs.setString('ai_model', newModel.isEmpty ? 'gemini-3.8-flash' : newModel);
                await prefs.setString('system_prompt', newPrompt.isEmpty ? _talimat : newPrompt);
                await prefs.setBool('voice_reply', voice);
                if (!mounted) return;
                setState(() {
                  _apiKey = newKey;
                  _model = newModel.isEmpty ? 'gemini-3.8-flash' : newModel;
                  _talimat = newPrompt.isEmpty ? _talimat : newPrompt;
                  _sesliOkuma = voice;
                });
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
    keyController.dispose();
    modelController.dispose();
    promptController.dispose();
  }

  Future<void> _sohbetiTemizle() async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Sohbet temizlensin mi?'),
        content: const Text('Bu cihazda saklanan sohbet geçmişi silinecek.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Temizle')),
        ],
      ),
    );
    if (onay == true) {
      setState(_mesajlar.clear);
      await _gecmisiKaydet();
      await _tts.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Row(
            children: [
              Icon(Icons.auto_awesome, color: gold),
              SizedBox(width: 9),
              Text('Kişisel AI Asistan', style: TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          actions: [
            IconButton(tooltip: 'Sohbeti temizle', onPressed: _sohbetiTemizle, icon: const Icon(Icons.delete_outline)),
            IconButton(tooltip: 'Ayarlar', onPressed: _ayarlarPenceresi, icon: const Icon(Icons.tune)),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: _mesajlar.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.auto_awesome, size: 54, color: gold),
                            const SizedBox(height: 16),
                            const Text('Merhaba! Nasıl yardımcı olabilirim?', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 8),
                            Text('Sorunu yazabilir veya mikrofon düğmesini kullanabilirsin.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade500)),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                      itemCount: _mesajlar.length,
                      itemBuilder: (ctx, i) {
                        final user = _mesajlar[i]['rol'] == 'ben';
                        return Align(
                          alignment: user ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .84),
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                            decoration: BoxDecoration(
                              color: user ? const Color(0xFF57451F) : panel,
                              border: Border.all(color: user ? gold.withOpacity(.45) : Colors.white10),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: SelectableText(_mesajlar[i]['txt'] ?? '', style: const TextStyle(fontSize: 15, height: 1.4)),
                          ),
                        );
                      },
                    ),
            ),
            if (_yukleniyor)
              const LinearProgressIndicator(minHeight: 2, color: gold, backgroundColor: panel),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    IconButton.filledTonal(
                      onPressed: _sesDinle,
                      style: IconButton.styleFrom(backgroundColor: _dinliyor ? Colors.red.shade900 : panel, foregroundColor: _dinliyor ? Colors.white : gold),
                      icon: Icon(_dinliyor ? Icons.mic : Icons.mic_none),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _gonder,
                        decoration: const InputDecoration(hintText: 'Mesajını yaz...', contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 13)),
                      ),
                    ),
                    const SizedBox(width: 7),
                    IconButton.filled(
                      onPressed: _yukleniyor ? null : () => _gonder(_ctrl.text),
                      style: IconButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black),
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
