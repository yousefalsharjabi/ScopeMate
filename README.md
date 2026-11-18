# MicroSlide

تطبيق Flutter (Android / iOS) لتصوير الشرائح المجهرية عبر الهاتف المثبّت على ستاند المجهر، وتنظيمها ومراجعتها.

> **حالة الكود:** كُتب بالكامل لكنه **لم يُجمَّع ولم يُشغَّل بعد** (بيئة الكتابة لا تحتوي Flutter). توقّع بعض التعديلات الصغيرة عند أول `flutter run` (إصدارات الحزم، أو تغيّر بسيط في واجهة حزمة).

## التشغيل

```bash
flutter create micro_slide          # يولّد مجلدي android/ و ios/
# انسخ فوقه: lib/  pubspec.yaml  backend/  من هذا المشروع
cd micro_slide
flutter pub get                     # إن ظهر تعارض إصدارات: flutter pub upgrade --major-versions
flutter run                         # على هاتف حقيقي (الكاميرا لا تعمل على المحاكي)
```

### إعدادات Android
`android/app/build.gradle(.kts)`:
- `minSdk = 21` (أو أعلى)، و`compileSdk = 35` (أو أعلى).
- تفعيل desugaring (مطلوب لـ flutter_local_notifications):
  `compileOptions { isCoreLibraryDesugaringEnabled = true }` و
  `dependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4") }`

`android/app/src/main/AndroidManifest.xml` داخل `<manifest>`:
```xml
<uses-permission android:name="android.permission.CAMERA"/>
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
```
وداخل `<application>` (ليبقى التذكير بعد إعادة تشغيل الهاتف):
```xml
<receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"/>
<receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
  <intent-filter>
    <action android:name="android.intent.action.BOOT_COMPLETED"/>
    <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
  </intent-filter>
</receiver>
```

### إعدادات iOS
`ios/Runner/Info.plist`:
```xml
<key>NSCameraUsageDescription</key><string>Used to photograph microscope slides.</string>
```
وفي `Podfile` اجعل `platform :ios, '13.0'` على الأقل.

## خادم الذكاء الاصطناعي (الميزة 7 و 8)

مفتاح الـ API **لا يوضع داخل التطبيق** أبداً. شغّل الوسيط الصغير:

```bash
cd backend
ANTHROPIC_API_KEY=sk-ant-... APP_TOKEN=سر-من-اختيارك node server.js
```
ثم في التطبيق: Settings ← AI slide recognition server ← ضع عنوان الخادم (`http://IP:8787/analyze`) والـ token.
للاستخدام خارج شبكتك المحلية ضعه خلف HTTPS. النموذج الافتراضي `claude-sonnet-5-5` ويمكن تغييره بالمتغير `CLAUDE_MODEL`.

## الميزات وأين تجدها

| الميزة | الملفات |
|---|---|
| 1. Smart Image Capture | `screens/capture_screen.dart`, `services/image_quality.dart` |
| 2. Slide Information | `screens/slide_form_screen.dart`, `models/slide.dart` |
| 3. Personal Library | `screens/library_screen.dart` (تجميع حسب الجهاز/العضو/المرض/المحاضرة) |
| 4. Advanced Search | `screens/search_screen.dart`, `slide_store.dart` (بحث + شرائح ذات صلة + QR) |
| 5. Memory & Smart Quiz | `screens/quiz_screen.dart`, `services/quiz_generator.dart`, `notifications.dart` |
| 6. QR Code | `screens/qr_screen.dart`, `services/slide_qr.dart`, `scanner_screen.dart` |
| 7. AI Slide Recognition | `services/ai_service.dart`, `backend/server.js`, `slide_detail_screen.dart` |
| 8. User Type & Learning Mode | `services/settings.dart`, `settings_screen.dart`, عرض النتائج في `slide_detail_screen.dart` |

## كيف يعمل التصوير الذكي

- بث الكاميرا يُحلَّل 5 مرات/ثانية: **حدّة الصورة** = تباين (variance) مرشّح Laplacian على مركز الإطار، و**الإضاءة** = متوسط اللمعان.
- **التقاط تلقائي** عندما تجتمع 4 شروط لمدة (افتراضياً 1.2 ث): الحدّة مستقرة، قريبة من أعلى قيمة حديثة، فوق الحد الأدنى، **والهاتف غير مهتز** (مقياس التسارع).
- أدوات يدوية: ضغطة للتركيز/القياس على نقطة، تعويض تعريض (Exposure)، زوم، قفل التركيز، وزر التقاط يدوي.
- **يلزم معايرة الحد الأدنى للحدّة** (أيقونة الضبط أعلى الشاشة) لأن قيمها تختلف حسب المجهر والهاتف.
- الدقة الحالية `ResolutionPreset.veryHigh` (≈1080p). يمكن رفعها في `capture_screen.dart`، لكن البث بدقة أعلى يبطئ التحليل.

## حدود معروفة (قرارات تصميم)

- **رمز QR** يحمل **معلومات** الشريحة فقط (يتّسع لنحو 3 KB ولا يتّسع لصورة). على نفس الهاتف يفتح الشريحة، وعلى هاتف آخر يستورد المعلومات بلا صورة. زر Share يرسل الصورة مع رمز QR. فتح الصورة نفسها عند أي شخص بمسح الرمز يحتاج خادماً سحابياً لرفع الصور.
- **التذكيرات** يومية بنص ثابت؛ لا تتغير حسب عدد الشرائح المستحقة. الشارة على تبويب Memory تعرض العدد.
- **اقتراح التشخيص بالذكاء الاصطناعي** أداة مساعدة للدراسة وليست تشخيصاً سريرياً، ودقّته تتأثر بجودة الصورة؛ والتطبيق يعرض ذلك صراحة.
- الواجهة بالإنجليزية (مصطلحات طبية)؛ إضافة العربية/RTL ممكنة لاحقاً عبر `flutter_localizations`.
- البيانات محلية على الهاتف (SQLite) بلا حساب أو مزامنة.


## ربط الذكاء الاصطناعي خطوة بخطوة (Windows)

1. ثبّت Node.js (الإصدار 18 أو أحدث)، وأنشئ مفتاح API من console.anthropic.com (الـ API حساب منفصل عن اشتراك Claude ويُحاسَب بالاستهلاك).
2. في PowerShell داخل مجلد `backend`:
   ```
   $env:ANTHROPIC_API_KEY="sk-ant-..."
   $env:APP_TOKEN="كلمة-سر-من-اختيارك"
   node server.js
   ```
3. اعرف عنوان حاسوبك بالأمر `ipconfig` (IPv4)، ويجب أن يكون الهاتف والحاسوب على نفس شبكة الواي فاي. اسمح لـ Node في جدار حماية Windows إن سأل.
4. أندرويد يمنع HTTP افتراضياً: أضف في `AndroidManifest.xml` على وسم `<application` الصفة `android:usesCleartextTraffic="true"` (للتجربة فقط).
5. في التطبيق: الإعدادات ← خادم الذكاء الاصطناعي: العنوان `http://192.168.x.x:8787/analyze` ورمز الوصول نفسه.
6. للاستخدام الحقيقي ارفع `server.js` على استضافة بـ HTTPS (Render أو Railway أو Fly.io) واحذف `usesCleartextTraffic`.
