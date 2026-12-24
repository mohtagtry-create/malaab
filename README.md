# ملعب TV

## استخراج APK بدون تثبيت شيء
1. أنشئ مستودعاً خاصاً في GitHub وارفع محتويات هذا المجلد (ومنها المجلد المخفي .github).
2. افتح Actions ثم apk وانتظر انتهاء البناء.
3. نزّل الملف malaab-apk من أسفل صفحة البناء.

## على الكمبيوتر
flutter create --platforms=android --project-name malaab .
أضف في android/app/src/main/AndroidManifest.xml إذن INTERNET و android:usesCleartextTraffic="true"
ثم: flutter build apk --release

## المشغل
زر HD يعرض جودات الرابط الفعلية وقنوات السيرفر البديلة بنفس الاسم، وزر الصوت يعرض مسارات التعليق الموجودة.
إذا تقطع البث يعيد الاتصال تلقائياً.

## السيرفر (داخل التطبيق)
في GitHub: Settings ثم Secrets and variables ثم Actions، وأضف HOST و XUSER و PASS (أو M3U وحده).
بدونها يعرض التطبيق قنوات iptv-org العامة.
