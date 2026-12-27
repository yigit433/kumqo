<p align="center"><img src="Resources/Brand/KumqoIcon.png" width="128" alt="Kumqo"></p>
<h1 align="center">Kumqo</h1>

[English](README.md)

Kumqo, macOS için dosya dönüştürme ve düzenleme uygulamasıdır: dosyaları sürükle, bir tuşu basılı tut, çarka bırak. Orkun Işıtmak ve katkıda bulunanların geliştirdiği [Nashi](https://github.com/orkunisitmak/nashi-app)'den türetildi ve onun bütün araçlarını korur.

## Kumqo'nun eklediği: Tarifler

Tarif, birkaç adımı art arda tek hamlede çalıştırır. Dosyaları sürüklerken **⌥ Option** tuşunu basılı tutarak tarifler çarkını aç veya ana ekranda çarkın üstünden Tarifler'i seç. Yalnızca bitmiş dosya, orijinalin yanına kaydedilir; orijinal hiç değişmez.

| Tarif | Adımlar | Çalıştığı dosyalar |
| --- | --- | --- |
| Web'e Hazırla | Uzun kenar 1920 px → WebP → en fazla 500 KB → meta verileri sil | JPG, PNG, WebP, HEIC, TIFF |
| E-postaya Sığdır | Dosya başına en fazla 10 MB | Görsel, PDF, ses, video |
| Gizliliği Temizle | Meta verileri sil | Görsel, PDF, ses, video |

Kendi tarifini **Ayarlar › Tarifler** bölümünde oluştur: hazır bir tarifi çoğalt veya boş bir tarifle başla; adım ekle, sırala, kaldır (orana göre kırp, boyutları sınırla, biçimi dönüştür, dosya boyutunu sınırla, meta verileri sil).

### Sihirli klasörler

**Ayarlar › Sihirli klasörler** bölümünde bir klasöre tarif ata; Kumqo oraya koyduğun her yeni dosyaya tarifi kendiliğinden uygular. Sonuçlar klasörün içindeki `Kumqo` klasörüne kaydedilir; orijinallere ve önceden orada olan dosyalara dokunulmaz. Kumqo'nun açık olması gerekir: kapalıyken gelen dosyalar, uygulamayı bir sonraki açışında işlenir.

## İndir

[Mac için Kumqo'yu indir](https://github.com/yigit433/kumqo/releases/latest/download/Kumqo-macOS-arm64.zip) (Apple Silicon, macOS 13 veya üzeri). Kumqo, Apple tarafından onaylanmış (notarized) değil: ilk açılışta Sistem Ayarları › Gizlilik ve Güvenlik bölümünden **Yine de Aç**'ı seç. Yeni sürümler arka planda indirilir, Kumqo'yu yeniden başlattığında veya kapattığında kurulur.

## Derleme

Apple Silicon işlemcili, macOS 13 veya üzeri bir Mac gerekir.

```sh
swift build --product Kumqo
scripts/setup-exiftool.sh
scripts/build-app.sh
```

WebP çıktısı ve medya dosyaları FFmpeg, görsel meta verilerini silmek ExifTool gerektirir.

## Geliştiriciler için

- Sürümler ve güncelleme kanalı bu depoda. Sürüm çıkarma adımları [CONTRIBUTING.md](CONTRIBUTING.md) dosyasında.
- `windows/` klasöründe devralınan Windows uygulaması var. Kumqo adını taşıyor, ama ad değişikliğinden sonra derlenip denenmedi.

## Lisans

Nashi gibi MIT. Bkz. [LICENSE](LICENSE) ve [THIRD-PARTY-NOTICES.txt](Resources/THIRD-PARTY-NOTICES.txt).
