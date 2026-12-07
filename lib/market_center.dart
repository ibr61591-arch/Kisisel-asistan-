import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const _marketGold = Color(0xFFD4AF37);
const _marketBg = Color(0xFF10110F);
const _marketPanel = Color(0xFF1B1C19);

class MarketCenterPage extends StatefulWidget {
  const MarketCenterPage({super.key});

  @override
  State<MarketCenterPage> createState() => _MarketCenterPageState();
}

class _MarketCenterPageState extends State<MarketCenterPage> {
  bool _loading = false;
  String? _fxError;
  String? _cryptoError;
  List<Map<String, dynamic>> _rates = [];
  List<Map<String, dynamic>> _coins = [];
  String? _fxDate;
  DateTime? _cryptoFetchedAt;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _fxError = null;
      _cryptoError = null;
    });

    await Future.wait([
      _loadRates(),
      _loadCrypto(),
    ]);

    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadRates() async {
    try {
      final uri = Uri.https('api.frankfurter.dev', '/v2/rates', {
        'base': 'USD',
        'quotes': 'TRY,EUR,GBP,JPY,CHF',
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) throw const FormatException('Kur verisi okunamadı.');
      final rates = decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      if (!mounted) return;
      setState(() {
        _rates = rates;
        _fxDate = rates.isNotEmpty ? rates.first['date']?.toString() : null;
      });
    } catch (e) {
      if (mounted) setState(() => _fxError = 'Döviz verisi alınamadı: $e');
    }
  }

  Future<void> _loadCrypto() async {
    try {
      final uri = Uri.https('api.coingecko.com', '/api/v3/coins/markets', {
        'vs_currency': 'usd',
        'order': 'market_cap_desc',
        'per_page': '10',
        'page': '1',
        'sparkline': 'false',
        'price_change_percentage': '24h',
      });
      final response = await http.get(uri, headers: {
        'accept': 'application/json',
      }).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode} (istek sınırı veya servis yoğunluğu olabilir)');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) throw const FormatException('Kripto verisi okunamadı.');
      final coins = decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      if (!mounted) return;
      setState(() {
        _coins = coins;
        _cryptoFetchedAt = DateTime.now();
      });
    } catch (e) {
      if (mounted) setState(() => _cryptoError = 'Kripto verisi alınamadı: $e');
    }
  }

  String _money(dynamic value, {int digits = 2}) {
    if (value is! num) return '—';
    return value.toStringAsFixed(digits);
  }

  String _localTime(DateTime? value) {
    if (value == null) return 'Henüz alınmadı';
    final d = value.toLocal();
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Widget _sectionTitle(String title, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
          ],
        ],
      ),
    );
  }

  Widget _panel({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _marketPanel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _marketGold.withValues(alpha: 0.20)),
      ),
      child: child,
    );
  }

  Widget _errorText(String? error) {
    if (error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(error, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _marketBg,
      appBar: AppBar(
        title: const Text('Piyasa Merkezi', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Verileri yenile',
            onPressed: _loading ? null : _refresh,
            icon: _loading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: _marketGold))
                : const Icon(Icons.refresh, color: _marketGold),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: _marketGold,
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            _panel(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, color: _marketGold),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Bu ekran bilgilendirme amaçlıdır. Veriler gecikmeli veya son yayımlanan referans değerleri olabilir; yatırım tavsiyesi ya da fiyat tahmini değildir.',
                      style: TextStyle(color: Colors.grey.shade300, height: 1.4, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            _sectionTitle('Döviz kurları', subtitle: 'USD bazlı günlük referans kurları • Anlık banka veya döviz bürosu fiyatı değildir.'),
            _panel(
              child: Column(
                children: [
                  if (_rates.isEmpty && _fxError == null)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator(color: _marketGold)),
                    ),
                  ..._rates.map((rate) {
                    final quote = rate['quote']?.toString() ?? '';
                    final symbols = {'TRY': '₺', 'EUR': '€', 'GBP': '£', 'JPY': '¥', 'CHF': 'CHF'};
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(child: Text('1 USD → $quote', style: const TextStyle(fontWeight: FontWeight.w600))),
                          Text('${symbols[quote] ?? ''} ${_money(rate['rate'], digits: quote == 'JPY' ? 2 : 4)}',
                              style: const TextStyle(color: _marketGold, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    );
                  }),
                  _errorText(_fxError),
                  if (_fxDate != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Kaynak tarih: $_fxDate', style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                    ),
                ],
              ),
            ),
            _sectionTitle('Kripto piyasası', subtitle: 'Piyasa değerine göre ilk 10 varlık • Fiyatlar USD cinsindendir.'),
            _panel(
              child: Column(
                children: [
                  if (_coins.isEmpty && _cryptoError == null)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator(color: _marketGold)),
                    ),
                  ..._coins.map((coin) {
                    final change = coin['price_change_percentage_24h'];
                    final positive = change is num && change >= 0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        children: [
                          if (coin['image'] is String)
                            ClipOval(
                              child: Image.network(
                                coin['image'] as String,
                                width: 30,
                                height: 30,
                                errorBuilder: (_, __, ___) => const Icon(Icons.currency_bitcoin, color: _marketGold),
                              ),
                            )
                          else
                            const Icon(Icons.currency_bitcoin, color: _marketGold),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(coin['name']?.toString() ?? '—', style: const TextStyle(fontWeight: FontWeight.w600)),
                                Text((coin['symbol']?.toString() ?? '').toUpperCase(),
                                    style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('$ ${_money(coin['current_price'], digits: 4)}',
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text(
                                change is num ? '${positive ? '+' : ''}${change.toStringAsFixed(2)}% / 24 sa.' : 'Değişim yok',
                                style: TextStyle(
                                  color: change is! num ? Colors.grey : (positive ? Colors.greenAccent : Colors.redAccent),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                  _errorText(_cryptoError),
                  if (_cryptoFetchedAt != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Uygulamanın veriyi aldığı zaman: ${_localTime(_cryptoFetchedAt)}',
                          style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                    ),
                ],
              ),
            ),
            _sectionTitle('Veri kaynakları'),
            _panel(
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• Döviz: Frankfurter API (merkez bankalarının yayımladığı referans veriler)', style: TextStyle(fontSize: 12, height: 1.5)),
                  SizedBox(height: 6),
                  Text('• Kripto: CoinGecko Public API. Güncelleme sıklığı ve istek sınırları servise bağlıdır.', style: TextStyle(fontSize: 12, height: 1.5)),
                  SizedBox(height: 6),
                  Text('Hisse senedi ve borsa endeksi verileri bu ücretsiz sürümde henüz bağlı değildir.', style: TextStyle(color: Colors.orangeAccent, fontSize: 12, height: 1.5)),
                  SizedBox(height: 6),
                  InkWell(
                    onTap: () => launchUrl(
                      Uri.parse('https://www.coingecko.com/en/api'),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: const Text(
                      'Kripto verisi: Data provided by CoinGecko ↗',
                      style: TextStyle(
                        color: _marketGold,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
