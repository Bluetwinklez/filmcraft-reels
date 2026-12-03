# FilmCraft Reels Windows x64 dağıtımı

## Derleme

`.github/workflows/windows-dist.yml`, `windows-latest` üzerinde x64 MSI üretir. Elle çalıştırırken `channel` alanından `stable` veya `test` seçilir. `dist-vX.Y.Z` etiketi kararlı kanalı çalıştırır. Kaynak depo ve yayın depoları farklıdır.

Hazırlık, [ortak Release işinin Windows matrisi](https://github.com/storytold/craft-common-actions/blob/94c8262155ee5424556db4e4983fe80ef9e779ba/.github/workflows/release.yml#L509) ile aynı girdileri kullanır. İş akışında ortak action'lar bu commit'e sabitlenmiştir.

| Hazırlık | Girdi ve sonuç |
| --- | --- |
| `export-app-build-env` | `FILMCRAFT_VERSION` kök `Cargo.toml` dosyasındaki `[workspace.package]` sürümüdür. `FILMCRAFT_BUILD_DATE` UTC tarihidir, `FILMCRAFT_BUILD_SHA` kaynak commit SHA'sıdır. |
| `checkout-craft-fonts` | Kaynak deponun `release.yml` dosyasında belirtilen `b076417b5880bd4154bd22f00695b1d28c6bea83` revizyonu. Derleme `CRAFT_FONTS_DIR` yolunu ve `CRAFT_FONTS_REQUIRED=1` değerini kullanır. |
| `checkout-craft-i18n` | `craft-i18n.rev` dosyası bulunduğunda çeviri deposunu belirtilen commit'e alır ve `CRAFT_I18N_DIR`, `CRAFT_I18N_REQUIRED=1` değişkenlerini ayarlar. Dosya yoksa bu adım çıktı üretmez. |
| `rust-channel` | `rust-toolchain.toml` varsa oradaki araç zinciri, yoksa Rust stable. Hedef `x86_64-pc-windows-msvc`. MSVC ve Windows SDK'nın `rc.exe`, `signtool.exe` araçları gereklidir. |
| `install-wix` | WiX 5.0.2 kurulur. `package.ps1`, aynı sürümün WiX UI uzantısını ekler. |

`cargo build --release --locked -p filmcraft -p filmcraft-cli --features filmcraft/neural-voices --target x86_64-pc-windows-msvc` gerçek uygulama ve CLI dosyalarını derler. Ortamda `CARGO_TARGET_DIR`, `FILMCRAFT_REQUIRE_WINRES=1`, `FILMCRAFT_BUILD_CHANNEL=stable` ve hedefe özel `-C target-feature=+crt-static` ayarlanır. `test` derlemesi `FILMCRAFT_UPDATE_REPO=Bluetwinklez/filmcraft-releases-test` alır. `stable` derlemesi bu değişkeni kaldırır ve uygulamanın kararlı varsayılanını kullanır. Görev 1, MSI kimliği ve derleme zamanı güncelleme kaynağını [PR #5](https://github.com/Bluetwinklez/filmcraft-reels/pull/5) ile ana dala ekledi. `build.rs` kaynağı doğrulayıp derleyiciye aktarır.

Paketleme `packaging/windows/package.ps1 -Arch x64 -SkipBuild` ile derlenmiş EXE'leri kullanır. `DIST` paketleme çıktısıdır. Script PE mimarisi ve alt sistemini denetler, MSI kurulum politikasını doğrular ve CLI sürüm komutunu çalıştırır. MSI ve sağlama toplamı Actions artifact'ına kopyalanır.

`verify.ps1`, Cargo sürümünü ve varsa etiketi derlemeden önce denetler. X, Y ve Z sırasıyla 0–255, 0–255 ve 0–65535 aralığındadır. MSI oluşturulunca script dosya adını, Windows Installer COM üzerinden `ProductVersion` değerini ve `UpgradeCode={C35F047B-E64A-4D1E-82B0-8679484A5457}` değerini doğrular.

## İmzalama ve yükleme

- `stable` kanalında mevcut paketleyici `WINDOWS_CERTIFICATE` PFX ve `WINDOWS_CERTIFICATE_PASSWORD` ile önce staged EXE'leri, sonra MSI'ı imzalar. PFX yoksa artifact içindeki MSI adı `-unsigned.msi` ile biter ve paket yayın deposuna gitmez. İmzasız kurulum kendini güncelleyemez.
- `test` kanalı her işte geçici bir kod imzalama sertifikası üretir ve EXE'ler ile MSI'ı onunla imzalar. Runner'dan yalnızca açık `filmcraft-test-signing.cer` ayrı artifact olarak çıkar. Özel anahtar işin sonunda silinir.
- `DIST_RELEASES_TOKEN` hedef depolarda yalnızca `contents: write` yetkisiyle kullanılır. İmzalı MSI ve `SHA256SUMS.txt` kararlı depoya `vX.Y.Z` taslağı olarak gider. Test deposunda önce iki varlık yüklenip doğrulanır, sonra taslak yayınlanır. Token yoksa artifact kullanılabilir.
- Aynı etiketteki varlıkların adları ve SHA-256 özetleri karşılaştırılır. Aynı içerik tekrar yüklenmez. Farklı ya da eksik varlık varsa iş hata verir. Yarım kalmış bir taslakta eksik varlıkları doğrulanmış artifact'tan tamamlayıp aynı dosyalarla yayın adımını tekrar çalıştırın.
- `dist-test/v0.21.1` üzerindeki test çalıştırması yayın adımını atlar. Aynı ref'i tekrar kullanmadan önce sürümün hâlâ 0.21.1 olduğunu doğrulayın.

## Pilot

GitHub, elle tetikleme için iş akışı dosyasının varsayılan dalda bulunmasını ister. Dosya varsayılan dalda etkin olduktan sonra geçici `dist-test/v0.21.0` ve `dist-test/v0.21.1` dallarını güncel iş akışından oluşturun. Her iki dalda Reels ürün kimliği, yeni UpgradeCode ve derleme zamanı güncelleme kaynağı bulunmalıdır. Sürüm değişikliği için ikinci dalda `cargo xtask version set 0.21.1` kullanılır.

1. `dist-test/v0.21.0` dalında `channel=test` ile çalıştırın. `v0.21.0` yayımlandıktan sonra `dist-test/v0.21.1` dalında aynı kanalı çalıştırın ve MSI ile sağlama toplamını artifact'tan alın.
2. Yalnızca Windows Sandbox veya anlık görüntüsü alınmış Windows VM'de, iki işin açık sertifikasını da güvenilir köklere ve güvenilir yayıncılara ekleyin. İki çalıştırma farklı geçici sertifikalar kullanır.
3. Test deposundaki `v0.21.0` MSI'ını kullanıcı kapsamında kurun. Uygulamayı açıp örnek bir proje kaydedin. Sürümü, Uygulama Ekle/Kaldır kaydını ve kurulum klasörünü kaydedin.
4. `0.21.1` MSI ve `SHA256SUMS.txt` dosyasını test deposunda `v0.21.1` olarak yayımlayın. FilmCraft'ta **Yardım → Güncellemeleri denetle → Yeniden başlat ve güncelle** yolunu izleyin.
5. `0.21.1` sürümünde aynı projeyi açın. Sürümü, Uygulama Ekle/Kaldır kaydını, kurulum klasörünü ve ekran görüntülerini aşağıya ekleyin.

## Pilot sonucu

3 Aralık 2026 itibarıyla pilot çalıştırılmadı. Kaynak depoda GitHub Actions devre dışıydı. GitHub oturumuyla iki yayın deposu çözümlenemedi, `DIST_RELEASES_TOKEN` tanımlı görünmüyordu ve erişilebilir bir Windows Sandbox ya da anlık görüntülü Windows VM doğrulanamadı. Kaynak deponun `release.yml` iş akışı için GitHub API'de 0 zamanlanmış çalışma bulundu ve raporlanabilir runner süresi yoktu.

Sabit `craft-update` revizyonu, MSI ürün kodunu çözerken yalnızca `Publisher=Learning Machines LLC` kayıtlarını aday kabul ediyor. Pilotun `Bluetwinklez` yayıncısı bu filtreye uymuyor. [Karar kaydı](https://github.com/Bluetwinklez/craft-updater/issues/1) çözülene kadar uygulama içi kurulumun başarılı olduğu varsayılamaz. İki işin sertifika konu adı aynı kalır. Güncelleyici imza denetiminde sertifika parmak izi yerine konu adını karşılaştırıyor.
