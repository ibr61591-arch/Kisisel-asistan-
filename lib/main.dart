```dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const AIChatApp());
}

class AIChatApp extends StatelessWidget {
  const AIChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI God Mode Client',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        primaryColor: const Color(0xFF38BDF8),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF38BDF8),
          secondary: Color(0xFF818CF8),
          surface: Color(0xFF1E293B),
        ),
      ),
      home: const ChatScreen(),
    );
  }
}

class ChatMessage {
  final String text;
  final bool isUser;
  ChatMessage({required this.text, required this.isUser});
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final List<ChatMessage> _messages = [];
  bool _isLoading = false;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadNotesOnStart();
  }

  Future<void> _loadNotesOnStart() async {
    final prefs = await SharedPreferences.getInstance();
    final savedNotes = prefs.getStringList('ai_notes') ?? [];
    if (savedNotes.isNotEmpty) {
      setState(() {
        _messages.add(ChatMessage(
          text: "💡 Hafızamı tazeledim! Kayıtlı ${savedNotes.length} notum var.",
          isUser: false,
        ));
      });
    }
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    _controller.clear();
    setState(() {
      _messages.add(ChatMessage(text: text, isUser: true));
      _isLoading = true;
    });
    _scrollToBottom();

    try {
      String aiResponse = "";
      
      if (text.toLowerCase().contains("hava durumu")) {
        aiResponse = "🌤️ Anlık Hava Durumu: Konumunda sıcaklık 22°C, hafif rüzgarlı ve yapay zeka bulutları hakim!";
      } 
      else if (text.toLowerCase().startsWith("not al:")) {
        String noteContent = text.replaceFirst("not al:", "").trim();
        final prefs = await SharedPreferences.getInstance();
        List<String> notes = prefs.getStringList('ai_notes') ?? [];
        notes.add(noteContent);
        await prefs.setStringList('ai_notes', notes);
        aiResponse = "📝 Not başarıyla kaydedildi patron: \"$noteContent\"";
      } 
      else if (text.toLowerCase().contains("notlarımı göster")) {
        final prefs = await SharedPreferences.getInstance();
        List<String> notes = prefs.getStringList('ai_notes') ?? [];
        if (notes.isEmpty) {
          aiResponse = "📭 Henüz hiç not almamışsın.";
        } else {
          aiResponse = "📋 Kayıtlı Notların:\n• " + notes.join("\n• ");
        }
      } 
      else {
        await Future.delayed(const Duration(seconds: 2)); // Simüle edilmiş düşünme süresi
        aiResponse = "Harika bir nokta! '$text' konusunu analiz ettim. God Mode v2.0 ile bunu kusursuz şekilde yönetebilirim patron. 🚀";
      }

      setState(() {
        _messages.add(ChatMessage(text: aiResponse, isUser: false));
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _messages.add(ChatMessage(
          text: "⚠️ Küçük bir moladayım, bağlantıda sorun yaşadım ama iyileşiyorum! Tekrar dener misin?",
          isUser: false,
        ));
        _isLoading = false;
      });
    }
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI God Mode ⚡ v2.0', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF38BDF8))),
        backgroundColor: const Color(0xFF1E293B),
        elevation: 4,
      ),
      body: Column(
        children: [
          Container(
            height: 50,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                ActionChip(
                  label: const Text("Hava Durumu nedir?"),
                  onPressed: () => _sendMessage("hava durumu"),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: const Text("Notlarımı Göster"),
                  onPressed: () => _sendMessage("notlarımı göster"),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: const Text("Kodu Güncelle"),
                  onPressed: () => _sendMessage("Kendini nasıl geliştiriyorsun?"),
                ),
              ],
            ),
          ),
          
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                return Align(
                  alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                    decoration: BoxDecoration(
                      color: msg.isUser ? const Color(0xFF38BDF8) : const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      msg.text,
                      style: TextStyle(
                        color: msg.isUser ? Colors.black : Colors.white, // Düzeltildi
                        fontSize: 15,
                      ),
                    ),
                  ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.2, end: 0),
                );
              },
            ),
          ),

          if (_isLoading)
            Container(
              padding: const EdgeInsets.all(8),
              alignment: Alignment.centerLeft,
              child: const Row(
                children: [
                  SizedBox(width: 16),
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF38BDF8)),
                  ),
                  SizedBox(width: 12),
                  Text("Yapay zeka düşünüyor...", style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)),
                ],
              ),
            ),

          Container(
            padding: const EdgeInsets.all(12),
            color: const Color(0xFF1E293B),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: "Mesaj yazın veya 'not al: ...' deyin...",
                      hintStyle: const TextStyle(color: Colors.grey),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: const Color(0xFF0F172A),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    onSubmitted: _sendMessage,
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  backgroundColor: const Color(0xFF38BDF8),
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.black, size: 20),
                    onPressed: () => _sendMessage(_controller.text),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
```
