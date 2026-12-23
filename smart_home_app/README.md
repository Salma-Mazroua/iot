# Smart Home — تطبيق Flutter

التطبيق بيتحكم في السيستم وبيعرض بياناته. بيقرا ويكتب في نفس مكان Firebase Realtime Database اللي البوردة بتكتب فيه (`/smartHome`). شكل الداتا مشروح في [../smart_home_esp8266/README.md](../smart_home_esp8266/README.md).

## الشاشات

| الشاشة | فيها إيه |
|---|---|
| **Home** | حالة الاتصال بالـ ESP8266، والـ Mode، وLED 1 وLED 2، والحركة، والنور، والغاز، والبازر، وإنذار أحمر لو فيه غاز، وآخر 5 أحداث |
| **Lighting** | Automatic وManual وOff، وكل LED لوحده (لو غيرتي LED وانتي في Automatic، التطبيق بيحوّل لـ Manual لوحده)، وAll on وAll off، ومدة الإطفاء. ولو البوردة لسه منفّذتش الأمر، بيظهر "waiting for the board" |
| **Alerts** | الإنذارات الحالية، وتشغيل وقفل كل نوع إشعارات، وآخر 30 إنذار |
| **History** | كل الأحداث متقسمة بالأيام، وفيها فلتر (حركة، إضاءة، غاز، Mode، سيستم) |
| **Settings** | حد الضلمة (ومعاه زرار "Use current reading" للمعايرة)، ومدة الإطفاء، وجدول إشعارات الحركة (الأيام والساعات)، وتفضيلات الإشعارات |
| **Statistics** (من Home) | لآخر 6 ساعات أو 24 ساعة أو 7 أيام: متوسط النور، وعدد الحركات، ونسبة الوقت اللي كل LED كان منوّر فيه، وعدد إنذارات الغاز، وعدد العينات اللي جت من البوردة، ورسم للنور، وأعمدة لعدد الحركات |

## Demo mode

لحد ما تربطوا Firebase، التطبيق بيشتغل على **بوردة متخيّلة** ماشية بنفس قواعد الفيرموير. ده بيخليكم تجربوا التطبيق وتصمموا البريزنتيشن قبل ما الهاردوير يخلص. في آخر Settings فيه **Demo tools** بتعمل حركة، وضلمة، وتسريب غاز لمدة 10 ثواني.

ولو عايزين Demo mode حتى بعد ما Firebase يشتغل:

```
flutter run --dart-define=DEMO=true
```

## الربط بـ Firebase (مرة واحدة)

1. اعملوا الـ Project والـ Realtime Database الأول (الخطوات في README الفيرموير).
2. من **Build ← Authentication ← Get started ← Sign-in method**، فعّلوا **Anonymous**. التطبيق بيدخل بيه أوتوماتيك.
3. حطوا القواعد دي في **Realtime Database ← Rules** واضغطوا Publish:

   ```json
   {
     "rules": {
       "smartHome": {
         ".read": "auth != null",
         "control":     { ".write": "auth != null" },
         "appSettings": { ".write": "auth != null" },
         "history":     { ".write": "auth != null", ".indexOn": ["ts"] },
         "readings":    { ".indexOn": ["ts"] }
       }
     }
   }
   ```

   التطبيق مش هيقدر يكتب في `status` أو `readings`، دول للبوردة بس، والبوردة بتتخطى القواعد بالـ secret.
4. نزّلوا أدوات الربط وشغّلوها جوه فولدر التطبيق:

   ```
   npm install -g firebase-tools
   firebase login
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```

   اختاروا الـ Project بتاعكم والمنصات (android وweb). الأمر ده هيكتب `lib/firebase_options.dart` من جديد، ومن ساعتها التطبيق هيقرا من Firebase بدل الـ Demo. **اعملوا الـ Realtime Database الأول قبل `flutterfire configure`**، عشان رابط الداتابيز يتكتب في الملف.

## التشغيل

```
flutter pub get
flutter run              # موبايل متوصل بالـ USB أو emulator
flutter run -d chrome    # في المتصفح
flutter build apk        # ملف APK تنزّلوه على أي موبايل أندرويد
```

## إزاي التطبيق بيعرف حاجات

- **البوردة Online ولا لأ:** البوردة بتكتب `status/lastSeen` كل 3 ثواني بوقت السيرفر. لو عدّى أكتر من 15 ثانية من غير تحديث، التطبيق بيعرض *ESP8266 disconnected*، وبيسجّل الحدث في History، وبيبعت إشعار لو System alerts شغالة.
- **الأوامر:** التطبيق بيكتب في `control`، والبوردة بتقراه كل 1.5 ثانية. لو الـ Mode أو حالة الـ LEDs في `status` لسه مختلفين عن `control`، التطبيق بيعرض إن الأمر مستني التنفيذ.
- **الإشعارات:** على أندرويد وiOS بتظهر كإشعارات عادية على الموبايل، وفي المتصفح بتظهر كشريط جوه التطبيق. إشعارات الحركة مش بتتبعت غير لو Motion alerts شغالة، وفي الأيام والساعات اللي في الجدول بس (مثلًا 22:00 لحد 06:00).
- **حدود الإشعارات:** الإشعارات بتشتغل طول ما التطبيق مفتوح أو شغال في الخلفية. عشان توصل والتطبيق مقفول خالص، محتاجين Firebase Cloud Messaging مع Cloud Functions، وده محتاج خطة Blaze المدفوعة. البازر اللي على البوردة شغال في كل الأحوال.

## فكرة لفيديو الديمو (حسب الكرايتيريا)

1. Home: البوردة Online، والنور بيتحدّث لما تغطّوا الـ LDR بإيدكم.
2. اعملوا حركة قدام الـ PIR، فـ LED1 ينوّر في الحقيقة، والتطبيق يعرض Motion: Detected ويسجل الحدث.
3. من Lighting اختاروا Manual وشغّلوا LED2، فاللمبة تنوّر على البوردة.
4. قرّبوا ولّاعة (من غير ما تولّعوها) من الـ MQ-5، فالبازر يزمّر، والتطبيق يطلّع إشعار Gas detected.
5. افتحوا Statistics وHistory عشان يبان إن الداتا اتخزنت على الكلاود.

## الربط فين بالظبط؟ (للبريزنتيشن)

السيستم ماشي كده: **الحساسات ← ESP8266 ← Wi-Fi ← Firebase Realtime Database ← تطبيق Flutter**، والأوامر بترجع في الاتجاه العكسي. البوردة والتطبيق مش بيكلموا بعض مباشرة، الاتنين بيقروا ويكتبوا في نفس المكان على Firebase (`/smartHome`).

### في الفيرموير (`smart_home_esp8266/`)

| الحاجة | المكان |
|---|---|
| بيانات الاتصال (Wi-Fi ورابط الداتابيز والـ secret) | `secrets.h` |
| الاتصال بالـ Wi-Fi | `WiFi.begin(...)` جوه `setup()` |
| كل طلب لـ Firebase (HTTPS REST) | `firebaseRequest()`، السطر اللي بيبني الـ URL: `https://<FIREBASE_HOST>/smartHome/<path>.json?auth=<secret>` |
| رفع الحالة الحية كل 3 ثواني ← `status` | `pushStatus()` |
| قراية أوامر التطبيق كل 1.5 ثانية ← `control` | `pollControl()` |
| رفع الأحداث ← `history` | `sendOldestEvent()` |
| رفع عينة كل دقيقة للإحصائيات ← `readings` | `pushReading()` |
| ترتيب الطلبات دي | `cloudStep()` |

### في التطبيق (`smart_home_app/lib/`)

| الحاجة | المكان |
|---|---|
| بيانات مشروع Firebase (بيكتبها `flutterfire configure`) | `firebase_options.dart` |
| اختيار Firebase ولا Demo، وتشغيل Firebase، والدخول Anonymous | `main.dart` (`Firebase.initializeApp` و`signInAnonymously`) |
| كل القراية والكتابة من Firebase | `data/firebase_repository.dart` (`ref('smartHome')`، وبعدين `child('status').onValue`، و`child('control').update(...)`، إلخ) |
| البوردة Online ولا لأ، وتحويل الأحداث لإشعارات | `app_state.dart` |
| البوردة المتخيّلة (مش متوصلة بحاجة) | `data/demo_repository.dart` |

`onValue` معناها إن Firebase بيبعت للتطبيق أي تغيير أول ما يحصل، فالتطبيق مش محتاج يسأل كل شوية. ده اللي بيخلي الشاشة تتحدث لحظيًا.

### إزاي تتأكدوا إن الداتا حقيقية مش Demo

1. **في التطبيق:** شريط *Demo mode* الأزرق فوق في Home لازم يختفي. وفي Settings ← System، لازم *Data source* تبقى `Firebase Realtime Database` مش `Demo (simulated board)`.
2. **في Firebase console:** افتحوا Realtime Database ← Data، وافتحوا `smartHome/status`. لازم تشوفوا `uptime` بيزيد و`lastSeen` بيتغير كل 3 ثواني (الخانة بتنوّر لما تتغير).
3. **غطّوا الـ LDR بإيدكم:** `light` و`lightPct` في الـ console بيقلّوا، وفي التطبيق *Room brightness* بيتغير في خلال ثواني.
4. **اتحركوا قدام الـ PIR:** `motion` بيبقى `true`، وLED1 بينوّر في الحقيقة، وفي التطبيق Motion: Detected، وبيظهر حدث جديد في History وفي `smartHome/history`.
5. **من التطبيق اختاروا Manual وشغّلوا LED2:** في الـ console `control/led2` بيبقى `true`، واللمبة بتنوّر على البوردة، وبعدها `status/led2` كمان بيبقى `true`.
6. **افصلوا البوردة من الكهربا:** بعد حوالي 15 ثانية التطبيق بيعرض *ESP8266 disconnected*. ده دليل إن التطبيق بيقرا من البوردة الحقيقية.
7. **الـ Serial Monitor** (115200) بيطبع نفس القيم كل ثانية، فتقدروا تقارنوها بالتطبيق.
