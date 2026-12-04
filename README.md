# V2Box Pro (Flutter Android App + Node.js Backend + 3x-ui)

اپلیکیشن اندروید شبیه به **V2Box** ساخته شده با **Flutter** و هسته **Xray (`flutter_v2ray`)** به همراه **سرور بک‌اند سبک Node.js** برای ثبت‌نام آنلاین کاربران از گوشی‌های مختلف، پنل مدیریت ادمین و اتصال امن به **API پنل 3x-ui (سنایی)**.

---

## معماری امن پروژه
- **اپلیکیشن اندروید (`lib/`)**: رابط کاربری V2Box، ثبت‌نام/ورود کاربر، داشبورد ادمین و هسته Xray VPN. هیچ رمز عبوری از پنل 3x-ui روی گوشی کاربران ذخیره نمی‌شود.
- **سرور بک‌اند (`backend/`)**: سرور Node.js + Express با احراز هویت JWT که لیست کاربران در انتظار تایید، اطلاعات اتصال پنل 3x-ui و ساخت/حذف خودکار کلاینت‌ها روی 3x-ui را مدیریت می‌کند.

---

## راه‌اندازی سرور بک‌اند (روی VPS)

### روش ۱: با Docker Compose (سریع‌ترین روش)
```bash
cd backend
docker compose up -d --build
```
*(قبل از اجرا حتماً مقدار `JWT_SECRET` و `DEFAULT_ADMIN_PASS` را در `backend/docker-compose.yml` تغییر دهید.)*

### روش ۲: مستقیم با Node.js
```bash
cd backend
cp .env.example .env
npm install
npm start
```
سرور به صورت پیش‌فرض روی پورت `3000` اجرا می‌شود (`http://YOUR_SERVER_IP:3000`).  
سپس داخل اپلیکیشن، از بالای صفحه ورود روی **«آدرس سرور»** بزنید و آدرس سرور بک‌اند خود را وارد کنید.

---

## دانلود فایل APK از GitHub Releases
با هر بار Push به شاخه `main` (یا ایجاد تگ `v*`)، ورک‌فلو [build-apk.yml](.github/workflows/build-apk.yml) به‌صورت خودکار فایل‌های APK را ساخته و در بخش **Releases** گیت‌هاب منتشر می‌کند:
- `V2BoxPro-arm64-v8a.apk` (مناسب اکثر گوشی‌های اندروید)
- `V2BoxPro-universal.apk` (نسخه همگانی)
