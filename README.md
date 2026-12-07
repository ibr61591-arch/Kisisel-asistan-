# Kişisel AI Asistan 2.5

Flutter tabanlı Android kişisel asistan uygulaması. Mevcut Gemini sohbet altyapısı korunarak ikinci sağlayıcı, canlı bilgi ve yerel not özellikleri eklenmiştir.

## Özellikler
- Google Gemini ile sohbet
- Groq üzerinden OpenAI GPT-OSS 20B ile alternatif sohbet (ücretsiz katman, kullanım limitleri geçerlidir)
- Güncel bilgi ve haberler için DuckDuckGo web araması (`/ara sorgu`)
- Open-Meteo üzerinden canlı hava durumu (`/hava şehir`; şehir yazılmazsa Kahramanmaraş)
- Yerel not defteri (`/not not metni`, `/notlar`, ayrıca “Bunu not al ...”)
- PDF, TXT, CSV, Markdown ve JSON dosyalarını Gemini ile inceleme
- Fotoğraf analizi, Türkçe sesli giriş ve sesli yanıt
- Sohbet geçmişini cihazda saklama; isteklerde son konuşmalardan sınırlı bağlam kullanma
- Hızlı eylem çipleri ve yanıt hazırlanırken durum göstergesi

## API ayarları
1. Uygulamada Ayarlar bölümünü açın.
2. Sağlayıcı olarak Google Gemini veya Groq seçin.
3. Seçtiğiniz sağlayıcının API anahtarını girin ve kaydedin.
4. Dosya ve görsel analizi Gemini kullandığından bu özellikler için Gemini anahtarı gereklidir.

Groq GPT-OSS 20B erişimi ücretsiz kullanım katmanında sunulabilir; hız ve günlük kullanım limitleri hesap ve sağlayıcı politikalarına göre değişebilir. API anahtarları Android Keystore tabanlı şifreli güvenli depolamada tutulur. Eski sürümde uygulama tercihlerinde saklanan anahtarlar ilk açılışta güvenli depolamaya taşınır. Yine de kullanıcı cihazında çalışan bir uygulamadaki anahtar, profesyonel sunucu tarafı saklama kadar güçlü bir gizlilik sağlamaz; anahtarları kimseyle paylaşmayın.

## Canlı internet ve hava durumu
- `/ara Türkiye gündemi` gibi bir komutla web araması başlatılabilir. Güncel haber, fiyat, kur ve benzeri ifadeler otomatik olarak arama tetikler.
- `/hava Kahramanmaraş` gibi bir komutla güncel hava verisi alınır. Hava durumu Open-Meteo servisinden, web araması DuckDuckGo HTML sonuçlarından alınır. Üçüncü taraf servislerin erişilebilirliği ve sonuçları değişebilir.

## Notlar
- `/not Dişçi randevusunu ara` not kaydeder.
- `/notlar` kayıtlı notları gösterir.
- Notlar cihazda yerel olarak saklanır. Bu sürüm işletim sistemi bildirimi/arka plan alarmı göndermez.

## APK derleme
GitHub deposuna bu klasörün içeriğini yükleyin. Codemagic'te `android-apk-workflow` iş akışını başlatın. Başarılı derlemeden sonra `app-release.apk` dosyasını indirin.


## Android derleme notu (v2.2)
Codemagic iş akışı Android projesini oluşturduktan sonra Android SDK 36'yı kurar
ve `android/app` derleme ayarını API 36 olarak günceller. Bu, `file_picker`
bağımlılığının `flutter_plugin_android_lifecycle` üzerinden istediği minimum
compile SDK gereksinimini karşılamak içindir.


## v2.3 - Android SDK 36 derleme düzeltmesi
Codemagic iş akışı Android uygulama Gradle dosyasındaki `compileSdk` değerini
API 36 olarak zorunlu biçimde günceller ve derleme öncesinde değeri günlükte gösterir.
Bu değişiklik `targetSdk` ve `minSdk` değerlerini değiştirmez.


## Android derleme notu (v2.4)
SDK 36 kurulum adımı artık `sdkmanager` komutunu yalnızca PATH'te aramaz;
ANDROID_SDK_ROOT/ANDROID_HOME altındaki standart konumları da kontrol eder.
Platform 36 zaten yüklüyse yeniden kurulum yapmadan devam eder.


## v2.5 - Güvenlik ve sohbet geçmişi iyileştirmeleri
- Gemini, Groq ve GitHub erişim bilgileri güvenli depolamaya taşındı.
- Eski sürümdeki API anahtarları ilk açılışta otomatik olarak taşınır.
- Sohbet geçmişine uygun boyuttaki fotoğraflar da kaydedilir; depolama sınırı aşılırsa metin geçmişi korunur.
- Android yedeklemesi, güvenli depolama anahtarlarının cihaz dışına kopyalanmasını önlemek için kapatılır.
- Android eklentileri için SDK 36 derleme uyumluluğu korunur.
