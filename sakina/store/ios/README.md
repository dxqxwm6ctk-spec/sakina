# App Store: التحديث

النصوص بهالمجلد بتنحط لحالها على صفحة التطبيق لما يشتغل `iOS · App Store`:
`description.txt` (الوصف) و`whats_new.txt` (الجديد)، و`name.txt` و`subtitle.txt` (الإسم والعنوان الفرعي بالعربي)، و`name_en.txt` و`subtitle_en.txt` (بالإنجليزي).

## App Privacy (بتتعبّى يدويًا في App Store Connect)
Data collection: **Yes**. ولا نوع منهم مربوط بالهوية (Not linked)، وولا واحد للتتبع (No tracking).

| النوع | الغرض | السبب |
|---|---|---|
| Identifiers → Device ID | App Functionality, Analytics | Firebase Messaging، وML Kit |
| Usage Data → Product Interaction | Analytics | ML Kit |
| Diagnostics → Performance Data | Analytics | ML Kit |
| Diagnostics → Other Diagnostic Data | Analytics | ML Kit |

الموقع والصوت والكتابة ما بينجمعوا: بينعالجوا على الجهاز أو بخدمة النظام.

المصادر: https://developers.google.com/ml-kit/ios-data-disclosure
و https://firebase.google.com/docs/ios/app-store-data-collection
