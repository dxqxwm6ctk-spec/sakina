# سَكِينة — مصحف · تلاوة · حفظ

تطبيق Flutter لـ iOS و Android، مبني على تصميم Claude Design في `../project/`
(`Sakina Prototype.dc.html` و`Mushaf App.dc.html`).

## التشغيل

```bash
flutter pub get
flutter run            # جهاز أو محاكي
flutter test           # اختبارات المنطق (البيانات، تخطيط الصفحات، الحفظ، التسميع)
```

يتطلب Flutter 3.38 أو أحدث (جُرِّب على 3.50).

## ما يعمل دون اتصال وما يحتاج الإنترنت

| الميزة | دون اتصال | عبر الإنترنت |
|---|---|---|
| صفحات المصحف (٦٠٤) | نعم، بخط الحفص العثماني ومواضع الأسطر الرسمية لكل آية | خطوط صفحات مجمع الملك فهد (QCF v2) وتخطيط الكلمات من Quran.com، وتُحفظ على الجهاز |
| تحميل المصحف كاملاً | — | «المزيد ← التحميلات» (نحو ١٥٠ م.ب) ثم يعمل مطابقاً للمطبوع دون اتصال |
| الفهرس، البحث في الآيات والسور والجذر | نعم (النص مضمَّن) | — |
| التفسير (الميسّر، ابن كثير، السعدي، الطبري) | بعد تحميله | Quran.com، ويُحفظ لكل سورة |
| التلاوة والقرّاء | بعد تحميل القارئ | Quran.com مع توقيت الآيات (تمييز الآية المتلوّة) |
| أوقات الصلاة والقبلة | نعم (حساب فلكي على الجهاز) | تحديد اسم المدينة |
| الأذكار والمسبحة والختمة وخطط الحفظ | نعم | — |
| التسميع بالصوت | حسب محرك التعرف على الكلام في الجهاز | — |

## البيانات المضمّنة (`assets/data`)

- `quran.json`: نص المصحف من **مجمع الملك فهد** (KFGQPC Uthmanic Hafs v18) بصفحة كل آية وسطر بدايتها ونهايتها (طبعة المدينة ١٤٢١هـ، وهي نفسها صفحات QCF v2)، مع النص الإملائي للبحث، وبيانات السور (quran-json)، وبدايات الأجزاء (من بيانات المجمع)، وأرباع الأحزاب والسجدات (quran-meta).
- `azkar.json`: «حصن المسلم» مع العدد والمصدر والفضل (azkar-db)، و٤٦ دعاءً من القرآن مأخوذة من نص المجمع نفسه.
- الخطوط: Amiri وAmiri Quran وIBM Plex Sans Arabic (Google Fonts، رخصة OFL) وخط الحفص العثماني من المجمع.

## البنية

```
lib/
  data/        quran.dart (النص والفهارس) · azkar.dart · daily.dart (آية اليوم)
  services/    mushaf_source.dart (صفحات QCF + التخطيط دون اتصال) · audio.dart · tafsir.dart
               prayer.dart · notify.dart · widgets_sync.dart · files.dart
  state/       app_state.dart (الإعدادات، العلامات، الختمة) · hifz_state.dart · worship_state.dart
               tasmee_matcher.dart (مطابقة القراءة بالآيات)
  screens/     splash · onboarding · shell (التبويبات) · mushaf/ · index · today · listen · reciters
               tafsir · search · bookmarks · khatma · prayer · settings · downloads · more
               azkar · tasbeeh · hifz/ (الخطط + التسميع)
  theme/       tokens.dart (ألوان التصميم للوضعين الفاتح والداكن)
  widgets/     common.dart
```

- **المظهر**: الوضع الداكن (أسود وذهبي) والفاتح (ورقي) يطبَّقان على التطبيق كله، مع «نهاري» (صفحة بيضاء) و«تلقائي» حسب الجهاز.
- **Android**: شريط تنقل Material 3 بمؤشر، وتبويبات بخط سفلي، وبحث بارز في الفهرس (تصاميم A1–A3). أما **iOS** فيستخدم تصميم النقطة الماسية.

## الودجت

- **Android**: ست ودجت جاهزة (`android/app/src/main/kotlin/.../SakinaWidgets.kt`): مواقيت اليوم (عريضة، مع عد تنازلي وتاريخ هجري، فاتح/داكن حسب الجهاز)، الصلاة القادمة، تابع القراءة، ورد اليوم، آية اليوم، الصلاة والورد.
- **iOS**: نفس الودجت إضافة إلى ودجت شاشة القفل (iOS 16+): الصلاة القادمة مع العد، حلقة الورد، وسطر مختصر.
- التطبيق يكتب مواقيت ثلاثة أيام، فتنتقل الودجت للصلاة التالية وحدها دون فتح التطبيق. معاينة الودجت وطريقة الإضافة في: المزيد ← أدوات الشاشة الرئيسية.
- **iOS**: امتداد الودجت `SakinaWidgetsExtension` مضاف لمشروع Xcode (`ios/SakinaWidgets/`) مع App Group `group.app.alhasan.sakina`؛ لا يحتاج خطوات يدوية.

## البناء عبر GitHub Actions

الملف `.github/workflows/build.yml` يبني مع كل push إلى `main`:

- **Android**: `sakina.apk` جاهز للتثبيت (من تبويب Actions ← آخر تشغيل ← Artifacts ← `sakina-android`).
- **iOS (Sideloadly)**: الـ workflow `sideloadly.yml` يبني `sakina.ipa` مع كل push وينشره رابط تحميل مباشر في صفحة Releases ← «سَكِينة · IPA لـ Sideloadly» (الوسم `sakina-ipa`، دائماً آخر نسخة). يُشغَّل يدوياً أيضاً من Actions ← Sideloadly IPA ← Run workflow.
- وسم `v1.0.0` (`git tag v1.0.0 && git push --tags`) ينشر الملفين في صفحة Releases.

**توقيع Android دائم (اختياري، يُنصح به):** بدونه يُستخدم مفتاح debug محفوظ في ذاكرة Actions، وقد يتغيّر إذا لم يُبنَ المشروع ٧ أيام، فيلزم حذف التطبيق قبل تثبيت الجديد.
لإضافته: أنشئ مفتاحاً مرة واحدة

```
keytool -genkey -v -keystore sakina.jks -keyalg RSA -keysize 2048 -validity 10000 -alias sakina
base64 -w0 sakina.jks   # على macOS: base64 -i sakina.jks
```

ثم في GitHub: Settings ← Secrets and variables ← Actions أضف `ANDROID_KEYSTORE_BASE64` (ناتج الأمر)، `ANDROID_KEYSTORE_PASSWORD`، `ANDROID_KEY_ALIAS` (`sakina`)، و`ANDROID_KEY_PASSWORD` (إن اختلفت). احتفظ بملف `sakina.jks` عندك.

## رفع النسخة إلى TestFlight وApp Store Connect

الملف `.github/workflows/testflight.yml` يؤرشف التطبيق ويوقّعه للمتجر ويرفعه إلى App Store Connect. يُشغَّل يدوياً من Actions ← TestFlight ← Run workflow، أو تلقائياً مع وسم `v*`. رقم البناء يُولَّد تلقائياً (تاريخ ووقت) فلا يتكرر.

**مرة واحدة فقط:**

1. حساب Apple Developer مدفوع.
2. في [App Store Connect](https://appstoreconnect.apple.com): التطبيقات ← «+» ← تطبيق جديد، بمعرّف الحزمة `app.alhasan.sakina` (يظهر في القائمة بعد أول تشغيل للـ workflow إن لم يكن مسجلاً؛ إن كان محجوزاً لغيرك اختر معرّفاً آخر وضعه في المتغير `IOS_BUNDLE_ID`).
3. مفتاح API: App Store Connect ← Users and Access ← Integrations ← App Store Connect API ← «+» بصلاحية **Admin**، ونزّل ملف `AuthKey_XXXX.p8` (يُنزَّل مرة واحدة فقط).
4. في GitHub ← Settings ← Secrets and variables ← Actions أضف:
   - `APPLE_TEAM_ID`: معرّف الفريق (developer.apple.com ← Membership).
   - `APP_STORE_CONNECT_KEY_ID`: معرّف المفتاح.
   - `APP_STORE_CONNECT_ISSUER_ID`: Issuer ID (فوق قائمة المفاتيح).
   - `APP_STORE_CONNECT_KEY`: محتوى ملف `.p8` كاملاً.
   - (اختياري، في تبويب Variables) `IOS_BUNDLE_ID` لمعرّف حزمة مختلف؛ تتبعه مجموعة التطبيق تلقائياً `group.<المعرّف>`.

الشهادة وملفات التعريف ومعرّفات التطبيق والودجت تُنشأ تلقائياً عبر المفتاح (Xcode automatic signing). بعد الرفع تظهر النسخة في TestFlight خلال ١٠–٣٠ دقيقة؛ أضف المختبرين من تبويب TestFlight، وللنشر في المتجر اختر النسخة في صفحة الإصدار وأرسلها للمراجعة.

إن فشل التوقيع بسبب App Group: سجّل `group.app.alhasan.sakina` يدوياً من developer.apple.com ← Identifiers ← App Groups ثم أعد التشغيل.

## ملاحظات

- عناوين السور والبسملة في الصفحات بخط Amiri والحفص العثماني، وليس بخط زخارف المصحف المطبوع.
- «مزامنة» في «المزيد» تعمل نسخاً احتياطياً بملف (تصدير واستيراد)، لأن المزامنة السحابية تحتاج خادماً.
- البحث بالجذر تقريبي (حروف الجذر بالترتيب مع حروف العلة والزوائد).
- قبل النشر: أضف أيقونة التطبيق ومفتاح توقيع الإصدار في `android/app/build.gradle.kts`.

## نسخة Windows

- **البناء:** Actions ← **Windows** ← Run workflow. بيطلع Artifact اسمه `sakina-windows` فيه:
  - `Sakina-Setup-<الإصدار>.exe`: مثبّت للمستخدم الحالي، بدون صلاحيات مدير، مع اختصار بقائمة ابدأ وسطح المكتب اختياري.
  - `Sakina-<الإصدار>-portable.zip`: نسخة بتشتغل بدون تثبيت.
  - أي tag بيبلّش بـ `v` بيرفق الملفين بإصدار GitHub كمان.
- **على الشاشة الكبيرة (عرض 820 أو أكتر):** شريط أقسام جانبي، وصفحة المصحف كاملة على طول النافذة، وباقي الشاشات بعمود بعرض 760 بالنص. وتقليب الصفحات بالأسهم.
- **مش متوفر على Windows:** البوصلة (القبلة بتبيّن الاتجاه نسبةً للشمال)، والودجت، وإشعارات Firebase، ومتابعة التلاوة بالذكاء الاصطناعي، وتنبيهات الأذان المجدولة. الصوت بيشتغل عبر libmpv (`just_audio_media_kit`)، وSQLite عبر FFI.
- **الملف التنفيذي مش موقّع:** بيطلع تحذير SmartScreen لأول مرة. لتوقيعه بتحتاج شهادة Code Signing.

## حل مشكلة البناء على Windows

إذا فشل `flutter run` على Android برسالة `Could not close incremental caches` لعدة إضافات Kotlin
(مثل home_widget وshare_plus وshared_preferences_android)، فالسبب غالباً أن المشروع وذاكرة Pub
(`%LOCALAPPDATA%\Pub\Cache`) على قرصين مختلفين. الإعداد `kotlin.incremental=false` في
`android/gradle.properties` يحل ذلك. بعد سحب التعديل نظّف البناء القديم:

```bat
flutter clean
cd android
gradlew.bat --stop
cd ..
flutter pub get
flutter run
```

بديل يحافظ على البناء التدريجي: انقل المشروع إلى نفس قرص ذاكرة Pub، أو اضبط متغير البيئة
`PUB_CACHE` على مجلد في قرص المشروع ثم شغّل `flutter pub get`.
