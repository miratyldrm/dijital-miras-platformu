# ER Diyagramı

`sql/01_schema.sql` dosyasındaki 10 tablonun varlık-ilişki diyagramı.

![ER diyagramı](er_diyagram.png)

Aşağıda aynı diyagramın Mermaid kodu var:

```mermaid
erDiagram
    rol ||--o{ kullanici : "rolü belirler"
    kullanici ||--o{ kasa : "sahibi"
    kasa ||--o{ kasa_ogesi : "içerir"
    kasa ||--o{ kasa_varis : "varisleri"
    kullanici ||--o{ kasa_varis : "varis olur"
    kasa ||--o{ tetikleyici : "teslim şartı"
    kasa ||--o{ onay_adimi : "onay zinciri"
    kullanici ||--o{ onay_adimi : "onaylayıcı"
    kasa_varis ||--o| teslimat : "teslim edilir"
    kullanici ||--o{ bildirim : "alıcı"
    kasa ||--o{ bildirim : "ilgili kasa"
    kullanici |o--o{ erisim_logu : "işlem yapar"
    kasa |o--o{ erisim_logu : "hedef kasa"

    rol {
        smallint rol_id PK
        varchar rol_adi UK
    }
    kullanici {
        int kullanici_id PK
        smallint rol_id FK
        varchar ad
        varchar soyad
        varchar eposta UK
        text sifre_hash
        varchar telefon
        char tc_no UK
        boolean aktif
        timestamptz olusturma_tarihi
    }
    kasa {
        int kasa_id PK
        int sahip_id FK
        varchar baslik
        text aciklama
        varchar durum
        timestamptz olusturma_tarihi
        timestamptz teslim_tarihi
    }
    kasa_ogesi {
        int oge_id PK
        int kasa_id FK
        varchar tur
        varchar baslik
        text icerik
        timestamptz olusturma_tarihi
    }
    kasa_varis {
        int kasa_id PK, FK
        int varis_id PK, FK
        varchar yakinlik
    }
    tetikleyici {
        int tetikleyici_id PK
        int kasa_id FK
        varchar tur
        timestamptz tetik_tarihi
        varchar durum
    }
    onay_adimi {
        int adim_id PK
        int kasa_id FK
        int onaylayici_id FK
        smallint sira
        varchar durum
        timestamptz onay_tarihi
    }
    teslimat {
        int teslimat_id PK
        int kasa_id FK
        int varis_id FK
        timestamptz teslim_zamani
        varchar durum
    }
    bildirim {
        int bildirim_id PK
        int alici_id FK
        int kasa_id FK
        text mesaj
        boolean okundu
        timestamptz olusturma_tarihi
    }
    erisim_logu {
        bigint log_id PK
        int kullanici_id FK
        int kasa_id FK
        varchar islem
        timestamptz zaman
        inet ip_adresi
    }
```

## Normalizasyon notları

- **1NF:** Her sütun tek değer tutar (liste yok). Varisler tek sütunda virgülle yazılmak yerine ayrı satırlarda tutulur.
- **2NF:** `kasa_varis` bileşik anahtarlıdır (`kasa_id`, `varis_id`) ve `yakinlik` sütunu anahtarın tamamına bağlıdır.
- **3NF:** Kullanıcı bilgisi tek yerde (`kullanici`) durur. Sahip, varis ve onaylayıcı ayrı tablo değil, `rol` ile ayrılmış aynı kişi kaydıdır. Rol adı `kullanici` içinde tekrar edilmez, `rol_id` ile başvurulur.
- **Çoka-çok ilişki:** `kasa` ↔ `kullanici` (varis) ilişkisi `kasa_varis` ara tablosuyla çözülmüştür.
- **Bileşik yabancı anahtar:** `teslimat (kasa_id, varis_id)` → `kasa_varis`. Sadece kasanın gerçek varisine teslimat yazılabilir.
