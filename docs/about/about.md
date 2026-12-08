# توثيق فيتشر «عن التطبيق» و«عن المطوّر» (`about`)

> **النطاق:** الشاشات التعريفية الثابتة لمعلومات التطبيق والمطوّر ووسائل التواصل المباشر (البريد الإلكتروني، الاتصال الهاتفي، وواتساب) المرتبطة بالقائمة الجانبية `AppDrawer` وشاشة `/more`.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** شاشتَي `AboutAppScreen` و`AboutDeveloperScreen` وخدمة `ExternalLinkLauncher` (`externalLinkLauncherProvider`) لتشغيل الروابط الخارجية عبر `url_launcher`.
- **لا تعتمد على SQLite:** شاشات عرض وتواصل محلي لا تقرأ ولا تعدّل قاعدة البيانات.

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **Presentation (`lib/features/about/presentation/`):**
  - `screens/`: `about_app_screen.dart`, `about_developer_screen.dart`
  - `services/`: `external_link_launcher.dart`
- **ملفات التكامل المشتركة:**
  - `lib/core/router/app_routes.dart`, `lib/core/router/app_router.dart`
  - `lib/core/presentation/shell/app_drawer.dart`, `lib/core/presentation/shell/shell_placeholder_screens.dart`
  - `android/app/src/main/AndroidManifest.xml` (قسم `<queries>`).

---

## 3. المسارات والتنقل (Routes & Navigation)

| الثابت (`AppRoutes`) | المسار / الاسم | الشاشة | نقاط الدخول |
| --- | --- | --- | --- |
| `aboutApp` | `/about-app` (`about-app`) | `AboutAppScreen` | `AppDrawer` و`MorePlaceholderScreen` (`/more`) |
| `aboutDeveloper` | `/about-developer` (`about-developer`) | `AboutDeveloperScreen` | `AppDrawer` و`MorePlaceholderScreen` (`/more`) |

- كلتا الشاشتين مسجّلتان على `rootNavigatorKey` مع `buildRtlTransitionPage` وزر رجوع متوافق مع `GoRouter` (`context.canPop() ? context.pop() : context.go(AppRoutes.home)`).

---

## 4. المحتوى والسلوك التفاعلي

### 4.1 `AboutAppScreen` («عن التطبيق»)
- يعرض شعار `assets/logo/logo.png`، الاسم الرسمي `مِداد المحاسبي`، والوصف:
  `«تطبيق محاسبي يساعد أصحاب الأنشطة التجارية على إدارة المنتجات والمخزون والمبيعات والصندوق، ومتابعة العمليات المالية وإعداد التقارير، بطريقة بسيطة ومنظمة.»`

### 4.2 `AboutDeveloperScreen` («عن المطوّر»)
- الثوابت التعريفية في الكلاس:
  - `developerName = 'م. أنيس عامر الشوافي'`
  - `developerEmail = '4nis.dev@gmail.com'`
  - `developerPhone = '+967776434968'` / `developerPhoneDigits = '967776434968'`
- **تفاعل البريد الإلكتروني:** النقر يستدعي `openEmail(developerEmail)` (`mailto:4nis.dev@gmail.com`).
- **تفاعل رقم الهاتف:** النقر يفتح `AlertDialog` بعنوان `«كيف تحب تتواصل معنا؟»` بثلاثة خيارات:
  1. `اتصال` ← `openPhoneDialer('+967776434968')` (`tel:+967776434968`).
  2. `مراسلة عبر واتساب` ← `openWhatsApp('967776434968')`.
  3. `إلغاء` ← يغلق النافذة دون إجراء.
- في حال الفشل يظهر `SnackBar` واضح للمستخدم.

### 4.3 `ExternalLinkLauncher` (`external_link_launcher.dart`)
- الواجهة `ExternalLinkLauncher` (قابلة للـ Fake في الاختبارات عبر `externalLinkLauncherProvider.overrideWithValue(...)`).
- التنفيذ الافتراضي `UrlLauncherExternalLinkLauncher`:
  - `openWhatsApp`: ينظف الرقم لأرقام دولية فقط، يجرب `whatsapp://send?phone=$sanitized` عبر `canLaunchUrl` + `launchUrl`، وإذا تعذر يتجه تلقائياً إلى `https://wa.me/$sanitized` بالمتصفح الخارجي.

---

## 5. إعدادات Android (`AndroidManifest.xml`)
- `<queries>` يتضمن نوايا `ACTION_VIEW` لكل من `mailto`, `tel`, و`https` لتعمل روابط الاتصال والبريد وواتساب على Android 11+ (API 30+).
- اسم التطبيق على اللانشر مضبوط إلى `android:label="مِداد المحاسبي"` مع `android:icon="@mipmap/launcher_icon"`.

---

## 6. الاختبارات المرتبطة (Tests)
- **Widget:** `test/widget/features/about/about_and_onboarding_test.dart` (يغطي فتح الشاشتين من `AppDrawer`، النقر على البريد، حوار الهاتف/واتساب، وأيضاً تدفق `WelcomeOnboardingScreen`).
