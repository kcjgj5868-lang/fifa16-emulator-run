# BASELINE — إعداد التشغيل الصالح (L1)

مثبت من run 53112447723 (workflow fifa16-repro5, عمل L1-old-all): اللعبة وصلت القائمة الرئيسية، بدأت مباراة، وبقيت حية ١٢٠ ثانية.

## المستودع
kcjgj5868-lang/fifa16-emulator-run

## الـworkflow
`.github/workflows/repro5.yml` — العمل `L1-old-all`. أو `.github/workflows/basecave.yml`.

## إعداد المحاكي (حرفياً)
- runs-on: ubuntu-latest
- reactivecircus/android-emulator-runner@v2
- api-level: 28
- target: google_apis
- arch: x86
- disable-animations: true
- emulator-options: `-no-window -no-snapshot -no-audio -no-boot-anim -gpu swiftshader_indirect -memory 4096 -partition-size 12288`
  (بلا `-no-snapshot-save`، وبلا `-memory 6144`)

## السكربت
`probe4.sh` مع `USERMODE=old`.

## user.ini (بلا SKIP_FE، بلا [SKIP_FE_PLAYNOW])
```
[ONLINE]
SERVERS=10.0.2.2
SERVERPORT=25200
FORCE-NON-SECURE=1
NO_VICTORY_SERVER_NEEDED=1
CONNECTION_TIMEOUT=5

[LOGGING]
FILENAME=fifa
FLUSH_FILE=1
FILEONLY_CHANNELS=""
ENABLED_CHANNELS="Default|VictoryClient|OnlineFlow|FeFlow|FUT|Audio|Online|Gameplay|DirtySock|EAStore|FE|File|LUA"
```
يوضع في `/sdcard/Android/data/com.ea.gp.fifaworld/user.ini` و`/sdcard/Android/data/com.ea.gp.fifaworld/data/user.ini`.

## OBB والبيانات
من `pack.tar` الأصلي: `obb/main.13.com.ea.gp.fifaworld.obb` و`data/` تُنسخ كما هي إلى `/sdcard/Android/obb/com.ea.gp.fifaworld/` و`/sdcard/Android/data/com.ea.gp.fifaworld/`.
**ممنوع أي تعديل على OBB — لا patch_nav ولا غيره.**

## الـAPK
`app.apk` الأصلي (md5 552a0bca80e837aed00059e7153add42) بلا تعديل، أو نفس الـAPK والكهف مضاف في `libfifa.so` داخل الـAPK فقط.

## الكهف
في `lib/armeabi-v7a/libfifa.so`: `b 0x267794` في `0x26776c` (JNI_OnLoad) و104 بايت في `0x267794`؛ sockaddr في `0x2677ec` = port 25201 والعنوان 10.0.2.2. يبقى داخل الـAPK فقط.

## النقرات بعد الإطلاق
بعد ٤٥ ثانية، بمقاس 640×320: tap 50%/71% → 14 ث → tap 50%/86% → 12 ث → swipe (72%,55%)→(72%,35%) → tap 50%/86% → 14 ث → tap 50%/50% → 12 ث → tap 50%/90%.
