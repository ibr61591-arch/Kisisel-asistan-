# Kişisel AI Asistan 2.0

Flutter tabanlı Android uygulaması.

- Gemini API ile sohbet
- Son 12 mesajı bağlam olarak kullanma ve sohbet geçmişini cihazda saklama
- Türkçe sesli giriş ve yanıtları sesli okuma
- Siyah-altın arayüz
- Model ve asistan talimatı ayarları

## APK derleme
GitHub deposuna bu klasörün içeriğini yükleyin. Codemagic'te `android-apk-workflow` iş akışını başlatın. Başarılı derlemeden sonra `app-release.apk` dosyasını indirin.

## API anahtarı
İlk açılışta Ayarlar bölümüne Gemini API anahtarınızı girin. Anahtar uygulama tercihlerinde cihazda saklanır. İstemci APK'sına girilen anahtar tamamen gizli değildir; geniş dağıtım için sunucu tarafı proxy kullanılması önerilir. Ücretsiz API erişiminde kota ve hız sınırları bulunur ve değişebilir.

Varsayılan model: `gemini-3.8-flash`.
