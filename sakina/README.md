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

- **Android**: أربع ودجت جاهزة (`android/app/src/main/kotlin/.../SakinaWidgets.kt`): الصلاة القادمة، ورد اليوم، آية اليوم، الصلاة والورد.
- **iOS**: الكود في `ios/SakinaWidgets/SakinaWidgets.swift`. يلزم مرة واحدة في Xcode: File ← New ← Target ← Widget Extension باسم `SakinaWidgets`، واستبدال ملفه بهذا الملف، وإضافة App Group باسم `group.app.sakina` للتطبيق والامتداد معاً.

## ملاحظات

- عناوين السور والبسملة في الصفحات بخط Amiri والحفص العثماني، وليس بخط زخارف المصحف المطبوع.
- «مزامنة» في «المزيد» تعمل نسخاً احتياطياً بملف (تصدير واستيراد)، لأن المزامنة السحابية تحتاج خادماً.
- البحث بالجذر تقريبي (حروف الجذر بالترتيب مع حروف العلة والزوائد).
- قبل النشر: أضف أيقونة التطبيق ومفتاح توقيع الإصدار في `android/app/build.gradle.kts`.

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
