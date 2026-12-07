# 🦊 Tilki: Claude Kullanım Göstergesi

Ekranın üstünde, her zaman üstte duran küçük bir piksel sanat göstergesi. Claude'un
**5 saatlik oturum** ve **haftalık** kullanım limitlerinden ne kadarını harcadığını gösterir.
Bu sırada piksel bir ormanda yaşayan tilki seninle vakit geçirir.

<p align="center"><img src="docs/tanitim.gif" alt="Tilkiye tıklama, besleme ve Tilkiye sor sohbetini gösteren kısa tanıtım" width="640"></p>

Tek bir PowerShell betiğidir (WPF). Kurulum, derleme ya da ek paket gerektirmez.

## Özellikler
- **Kullanım göstergesi:** oturum ve haftalık limit yüzdeleri ile sıfırlanma zamanı.
  Veri, Claude Code'un durum satırından gelir; claude.ai ve Claude Code kullanımının toplamıdır.
  Geçmiş kullanım kaydedilir ve grafikli bir bilgi kutusunda gösterilir
- **Yaşayan sahne:** piksel orman manzarası. Güneş, ay, bulutlar ve yıldızlar gerçek saate göre
  şafak/gündüz/akşam/gece olur (gün doğumu ve batımı ayarlardaki konuma göre hesaplanır)
- **Tilki:** göz kırpar, tıklayınca zıplayıp kalp çıkarır. **Beslenmeyi** bekler (tokluk barı)
- **Tilkiye sor:** çift tıklayınca açılan kutuya yazdığın soruyu Claude Code (`claude -p`)
  seçtiğin çalışma klasöründe cevaplar
  - Varsayılan olarak yalnızca **okuma** araçları izinlidir. Claude bir dosyayı değiştirmek isterse
    tilki önce onay ister. Komut çalıştırma araçları her durumda kapalıdır
  - Hazır sorular ("Son değişiklikler" vb.), sohbet geçmişi (son 200 kayıt), klavye kısayolu
- Gizle/göster sekmesi, sağ tık menüsü, sürükleyerek konumlandırma

<p align="center"><img src="docs/ekran.png" alt="Gece sahnesinde tilki ve 5 saatlik / haftalık kullanım barları" width="540"></p>

## Kurulum (Windows)
1. Bu klasörü istediğin bir yere koy.
2. Claude Code'un durum satırını göstergeye bağla. `%USERPROFILE%\.claude\settings.json` içine ekle
   (yolu kendi klasörünle değiştir):
   ```json
   "statusLine": {
     "type": "command",
     "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"C:\\yol\\token-gostergesi\\DurumSatiri.ps1\""
   }
   ```
3. `Baslat.vbs` dosyasına çift tıkla (konsol penceresi açmadan başlatır).
4. "Tilkiye sor" özelliği için [Claude Code](https://docs.claude.com/en/docs/claude-code) kurulu
   ve `claude` komutu PATH'te olmalı.

Claude Code'da bir mesaj gönderdiğinde gösterge dolmaya başlar.

## Nasıl çalışır?
```
Claude Code ──(her güncellemede JSON)──► DurumSatiri.ps1 ──► canli.json
                                                               │
                                         TokenGostergesi.ps1 ◄─┘  (WPF penceresi, sahne, tilki, sohbet)
                                                │
                                                └── claude -p  (Tilkiye sor)
```

| Dosya | Görevi |
|---|---|
| `TokenGostergesi.ps1` | Gösterge penceresi, sahne çizimi, animasyonlar, sohbet |
| `DurumSatiri.ps1` | Claude Code durum satırı betiği; veriyi `canli.json`'a yazar |
| `Baslat.vbs` | Göstergeyi gizli konsolla başlatır |
| `tilki.png` | 17×17 piksel tilki görseli |
| `fonts/` | [Monocraft](https://github.com/IdreesInc/Monocraft) yazı tipi (SIL OFL 1.1) |

Çalışırken oluşan `ayarlar.json`, `canli.json`, `sohbet_gecmisi.json` ve `kullanim_gecmisi.csv`
kişisel olduğu için depoya eklenmez.

> Bu proje Anthropic'in resmi bir ürünü değildir; kişisel bir hobi projesidir.
