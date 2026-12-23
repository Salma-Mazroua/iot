# Smart Home — NodeMCU ESP8266 + Firebase

إضاءة ذكية + إنذار غاز، والداتا بتتخزن على **Firebase Realtime Database**، وتطبيق Flutter بيقرأ ويتحكم من نفس الداتابيز.

## 1. التوصيلات

هي نفس التوصيلات بتاعتكم بالظبط. مفيش حساس حرارة.

| القطعة | الرجل | تروح على | ملاحظة |
|---|---|---|---|
| NodeMCU | VU | خط +5V | بيغذّي الـ PIR والـ MQ-5 |
| NodeMCU | G | خط GND | |
| NodeMCU | 3V | خط +3.3V | للـ LDR |
| PIR | VCC / OUT / GND | +5V / **D5** / GND | |
| MQ-5 | VCC / GND / DOUT | +5V / GND / **D6** | الـ AOUT مش متوصل |
| LDR | رجل 1 / رجل 2 | +3.3V / **A0** + 10k للـ GND | |
| LED1 | + / − | **D1** / 330Ω للـ GND | |
| LED2 | + / − | **D2** / 330Ω للـ GND | |
| Buzzer | + / − | **D7** / GND | |

**الـ MQ-5 DOUT:** الكود بيستخدم `INPUT_PULLUP` فهو شغال مع السلك المباشر ومع الدايود. الأأمن هو الدايود (1N4148، الشَّرطة ناحية الـ DOUT)، لأن موديول الـ MQ بيرفع الـ DOUT لـ 5V والـ ESP8266 شغال على 3.3V.

**الـ LDR:** متحطوهوش قريب من الـ LEDs، وإلا لما LED1 ينوّر الـ LDR هيفتكر المكان منوّر ويطفّي LED2. الكود فيه hysteresis صغير (20) بيقلل الرعشة دي، بس مش بيلغيها لو الـ LED بيضرب في الـ LDR مباشرة.

## 2. السيستم بيشتغل إزاي

الجزئين مستقلين، والإنذار المحلي شغال حتى من غير Wi-Fi أو موبايل.

### A. الإضاءة (الـ PIR والـ LDR بس)
| Mode | السلوك |
|---|---|
| `auto` | حركة + ضلمة ← LED1 وLED2. حركة + نور ← LED1 بس. مفيش حركة لمدة `offDelaySec` ← الاتنين يطفوا |
| `manual` | الـ LEDs بتمشي على `led1` و`led2` اللي جايين من التطبيق، والحساسات متغيرش حالتهم |
| `off` | الاتنين مطفيين |

الحركة بتتسجّل في كل الـ Modes، فالتطبيق يقدر يبعت إشعار حركة حتى في Manual.

### B. الغاز (الـ MQ-5 والبازر بس، ملوش دعوة بالـ LEDs)
لما الـ DOUT يبقى LOW البازر بيصفّر على طول، وبيتسجل حدث `Gas detected`، ولما يرجع طبيعي بيتسجل `Gas cleared`.

أول 60 ثانية بعد التشغيل الكود بيتجاهل الـ PIR والـ MQ-5 لحد ما يسخنوا، والحالة بتظهر `warming`. الـ MQ-5 ده حساس تعليمي، ومينفعش يتعامل على إنه إنذار غاز معتمد للبيوت.

## 3. إعداد Firebase (مرة واحدة)

1. ادخلوا [console.firebase.google.com](https://console.firebase.google.com) واعملوا Project جديد.
2. من **Build ← Realtime Database ← Create database**، اختاروا أقرب location ليكم وابدأوا بـ **locked mode**.
3. خدوا الـ URL اللي فوق الداتابيز (من غير `https://`) وحطوه في `FIREBASE_HOST` في ملف `secrets.h`.
4. من **Project settings ← Service accounts ← Database secrets ← Show**، خدوا الـ secret وحطوه في `FIREBASE_AUTH`.
5. حطوا اسم الـ Wi-Fi والباسورد في `secrets.h`. **متشاركوش الملف ده ومترفعوهوش على GitHub.**

الـ secret بيدّي البوردة صلاحية كاملة على الداتابيز. ده مقبول لمشروع تعليمي، بس تطبيق Flutter بيدخل بـ Firebase Anonymous Authentication مش بالـ secret. القواعد (Rules) وخطوات ربط التطبيق موجودين في [../smart_home_app/README.md](../smart_home_app/README.md). الـ secret بيتخطى القواعد، فالبوردة هتفضل تكتب عادي.

**ليه Firebase Realtime Database؟** (ده الكلام اللي يتقال في البريزنتيشن): مجاني في الخطة المجانية Spark بالحجم ده، وبيتكلم REST فالـ ESP8266 يقدر يكلمه من غير مكتبة تقيلة، وFlutter عنده الباكدج الرسمية `firebase_database` اللي بتوصّل التغييرات للتطبيق لحظيًا، وكمان فيه Firebase Authentication في نفس المشروع.

## 4. شكل الداتا

```
smartHome/
  status/        البوردة بتكتبه كل 3 ثواني، وفورًا مع أي تغيير
    mode, led1, led2, motion, light (0..1023), lightPct, dark,
    gas (warming|ok|detected), buzzer, rssi, uptime,
    lastSeen          ← وقت السيرفر بالملّي ثانية
  control/       التطبيق بيكتبه، والبوردة بتقراه كل 1.5 ثانية
    mode ("auto"|"manual"|"off"), led1, led2,
    settings/ darkThreshold, offDelaySec
  history/<id>   حدث: { type, msg, ts }
    type = motion | led | gas | mode | network
  readings/<id>  عينة كل دقيقة للإحصائيات: { ts, lightPct, motions, gas, led1, led2 }
  appSettings/   خاص بالتطبيق بس (تفضيلات الإشعارات، جدول إشعارات الحركة)
```

- **هل البوردة Online؟** التطبيق بيقارن `status/lastSeen` بالوقت الحالي، ولو الفرق أكتر من 15 ثانية يعتبرها **Disconnected** ويسجّل الحدث. البوردة نفسها مش هتقدر تبلّغ إنها فصلت، بس لما ترجع بتسجّل `Board connected to Wi-Fi`.
- **لو النت قطع:** آخر 16 حدث بيستنوا في الذاكرة ويترفعوا لما النت يرجع، بوقتهم الحقيقي (من NTP).

## 5. الرفع على البوردة

1. من Library Manager نزّلوا **ArduinoJson** (نسخة 7).
2. اكتبوا بياناتكم في `secrets.h`.
3. اختاروا البورد **NodeMCU 1.0 (ESP-12E Module)** واضغطوا Upload، وافتحوا الـ Serial Monitor على سرعة 115200.
4. لو البازر Active، خلّوا `BUZZER_PASSIVE` قيمته `false` في أول الكود.
5. استنوا دقيقة لحد ما الحساسات تسخن. بعدها افتحوا Realtime Database في الـ console، والمفروض تلاقوا `smartHome/status` بيتحدّث، وأول ما تغيروا `control/mode` لـ `manual` و`led1` لـ `true` من الـ console، LED1 هينوّر.

## 6. شاشات التطبيق مع الداتا

| الشاشة | بتقرا من | بتكتب في |
|---|---|---|
| Home Dashboard | `status` (mode وLEDs والحركة والنور والغاز والاتصال) | — |
| Lighting Control | `status`, `control` | `control/mode`, `control/led1`, `control/led2`, `control/settings/offDelaySec` |
| Alerts & Notifications | `history` (gas/network), `status/lastSeen` | `appSettings` |
| Activity History | `history` مترتّبة بالـ `ts` | — |
| Settings | `control/settings`, `appSettings` | `control/settings/*`, `appSettings/*` |
| Statistics (جوه Home أو شاشة لوحدها) | `readings` (منحنى النور، عدد الحركات، وقت تشغيل الـ LEDs) | — |
