# نظام الدراسات العليا — كلية طب الأسنان، جامعة كربلاء

تطبيق ويب (Flutter + Firebase، الخطة المجانية Spark) لتسجيل موظفي الكلية الذين يدرسون دراسات عليا،
مع مراجعة مدير الشعبة، وتنبيهات انتهاء المدة، والتمديد والمباشرة، والأرشيف، وسجل التغييرات.

## المشروع الحالي

- رابط التطبيق (Firebase Hosting): https://dent-kerbala-pg-8324.web.app
- رابط التطبيق (GitHub Pages): https://top2rog.github.io/higher-edu-dentistry/
- مشروع Firebase: `dent-kerbala-pg-8324` (خطة Spark المجانية، Firestore في الدوحة `me-central1`)
- لوحة التحكم: https://console.firebase.google.com/project/dent-kerbala-pg-8324

لنشر تحديث بعد أي تعديل:

```powershell
flutter build web
```
```powershell
firebase deploy --only "firestore:rules,hosting"
```

لتحديث نسخة GitHub Pages: ابنِ بالمسار الفرعي ثم ادفع محتوى `build/web` إلى فرع `gh-pages`:

```powershell
flutter build web --base-href /higher-edu-dentistry/
```

## الإعداد لأول مرة (لمشروع جديد)

1. أنشئ مشروعاً في [Firebase Console](https://console.firebase.google.com) على خطة **Spark** المجانية.
2. من **Authentication ← Sign-in method** فعّل **Email/Password**.
3. من **Firestore Database** أنشئ قاعدة بيانات (Production mode).
4. ثبّت الأدوات واربط التطبيق بالمشروع:

```powershell
npm install -g firebase-tools
```
```powershell
dart pub global activate flutterfire_cli
```
```powershell
firebase login
```
```powershell
flutterfire configure --platforms=web
```

يستبدل الأمر الأخير الملف `lib/firebase_options.dart` بإعدادات مشروعك.

5. انشر قواعد الحماية، ثم ابنِ التطبيق وانشره:

```powershell
firebase deploy --only firestore:rules --project <project-id>
```
```powershell
flutter build web
```
```powershell
firebase deploy --only hosting --project <project-id>
```

6. افتح رابط التطبيق، واضغط **«إعداد النظام لأول مرة»** لإنشاء حساب مدير الشعبة.
   هذا الرابط يعمل مرة واحدة فقط، ثم يختفي.
7. من صفحة **الموظفون** ينشئ المدير حسابات الموظفين ويحدد صلاحيات الإضافة والتعديل والحذف لكل منهم.

## التجربة محلياً (المحاكيات)

لا تحتاج مشروعاً حقيقياً: تستخدم مشروعاً تجريبياً `demo-higher-edu` بياناته محلية فقط.

```powershell
flutter build web --dart-define=USE_EMULATOR=true
```
```powershell
firebase emulators:start --project demo-higher-edu --only auth,firestore,hosting
```

ثم افتح http://localhost:5000 (واجهة المحاكيات: http://localhost:4000).

حسابات التجربة التي أُنشئت أثناء الاختبار (محلية فقط، تُمسح بإيقاف المحاكيات):

| الحساب | البريد | كلمة المرور | الصلاحيات |
|---|---|---|---|
| مدير تجريبي | manager@test.local | test1234 | مدير الشعبة |
| موظف تجريبي | staff@test.local | test1234 | إضافة |
| موظف ثان | staff2@test.local | test1234 | إضافة، تعديل |
| موظف ثالث | staff3@test.local | test1234 | إضافة، حذف |

في وضع المحاكيات فقط تُعاد تحميل الصفحة بعد تسجيل الخروج (لتجنّب خلل في إضافة Firebase للويب).
لا تنشر نسخة مبنية بـ `USE_EMULATOR=true`.

## ملاحظات

- المرفقات (صور الكاميرا أو الجهاز، أو PDF) تُخزَّن داخل Firestore، والحد 900 كيلوبايت للملف؛ الصور تُضغط تلقائياً.
- لا يوجد حذف نهائي: الحذف ينقل التسجيل إلى الأرشيف، والاسترجاع للمدير فقط.
- يظهر التنبيه قبل انتهاء المدة بـ 30 يوماً وعند انتهائها، لجميع الموظفين.
