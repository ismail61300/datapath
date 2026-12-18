# DataPath imzalama ve kurulum

Sistem uzantısı (Network Extension içerik filtresi) yalnızca Developer ID imzalı ve `/Applications` içindeki uygulamayla kurulur. Takım: `95ZCZ29FUS`.

1. **Hazırlık**: Xcode'a Apple hesabı girili olmalı (takım `95ZCZ29FUS`). App ID'ler ve provisioning profile'lar `-allowProvisioningUpdates` ile Xcode tarafından otomatik oluşturulur; portalda elle iş yok. Entitlement dosyalarında `content-filter-provider` yazar (Apple Development profilleri yalnız bunu kabul eder); Developer ID export bunu otomatik olarak `content-filter-provider-systemextension` yapar (`codesign -d --entitlements -` ile doğrulandı).
2. **Export ayarı**: `build/export.plist`:
   ```
   <?xml version="1.0" encoding="UTF-8"?>
   <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
   <plist version="1.0">
   <dict>
     <key>method</key><string>developer-id</string>
     <key>teamID</key><string>95ZCZ29FUS</string>
     <key>signingStyle</key><string>automatic</string>
   </dict>
   </plist>
   ```
3. **Archive ve export** (Developer ID imzalı):
   ```
   xcodegen generate
   xcodebuild -project DataPath.xcodeproj -scheme DataPath -configuration Release \
     -archivePath build/DataPath.xcarchive -allowProvisioningUpdates archive
   xcodebuild -exportArchive -archivePath build/DataPath.xcarchive \
     -exportPath build/export -exportOptionsPlist build/export.plist -allowProvisioningUpdates
   ```
4. **Notarization** (CoPi'deki profil adı `soundpath-notary`), `build/export` içinde:
   ```
   cd build/export
   ditto -c -k --keepParent DataPath.app DataPath.zip
   xcrun notarytool submit DataPath.zip --keychain-profile soundpath-notary --wait
   xcrun stapler staple DataPath.app
   ```
5. **Doğrulama**: `spctl -a -vv DataPath.app` çıktısı "Notarized Developer ID" demeli.
6. **Kurulum**: `DataPath.app`'i `/Applications`'a kopyala (uzantı başka yerden yüklenmez) ve oradan aç: `ditto build/export/DataPath.app /Applications/DataPath.app`.
7. **İlk açılış**: uygulama kurulum isteği gönderir. Sistem Ayarları > Gizlilik ve Güvenlik'te uzantıyı onayla; sonra Genel > Giriş Öğeleri ve Uzantılar > Ağ Uzantıları'nda (veya çıkan istemde) filtreye izin ver.

## Geliştirme notları

- Kurulum sonucu `willCompleteAfterReboot` ise uygulama "yeniden başlatma gerekli" durumuna geçer; yeniden başlatınca filtre etkinleşir. Filtre etkinliği `NEFilterManager.isEnabled` ile okunur; kullanıcı onaylamadan etkin sayılmaz.
- Filtre yalnız `blocked`/`watched` kümelerini `vendorConfiguration` üzerinden alır; engel kaynağı süreç, uygulama (`sourceAppAuditToken`/`sourceProcessAuditToken`) ve sorumlu süreç imza kimliklerinden biri eşleşirse uygulanır; izlenen uygulamaların açık akışları da yeniden denetlenir.
- Durum: `systemextensionsctl list`
- Sıfırlama: `systemextensionsctl reset` (SIP kapalıyken geliştirme için; sistem durumunu değiştirir, dikkatli kullan).
- Kaldırma: Sistem Ayarları > Ağ Uzantıları'ndan kaldır veya uygulamayı silip yeniden başlat.
- Hata ayıklama: `log stream --predicate 'subsystem == "com.apple.networkextension"'`
- NE sistem uzantısının Info.plist'inde `NSSystemExtensionUsageDescription` olmalı ve `NEMachServiceName` öneki olan bir app group (`95ZCZ29FUS.com.datapath.DataPath`) her iki entitlements dosyasında bulunmalı; yoksa sysextd uzantıyı kaldırır (bkz. `/usr/bin/log show --predicate 'process == "sysextd" OR process == "nesessionmanager"'`; zsh'de düz `log` gölgelenir, tam yolu kullan).
