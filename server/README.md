# হিসাব ঘর — সার্ভার (VPS-এ বসানো)

সার্ভারই সত্যের উৎস। ফোনের SQLite শুধু অফলাইন ক্যাশ।

## ওয়েবসাইট: সুপার অ্যাডমিন প্যানেল

অ্যাডমিন প্যানেল শুধু ওয়েবসাইটে — অ্যাপে নয়। সার্ভার চালু হলে প্যানেল পাওয়া
যাবে এখানে: **https://hisabghor.swaptechbd.com/** (আর `/admin`-এও)।
ফাইল: `public/admin/index.html` — সার্ভারের সঙ্গেই ডেপ্লয় হয়।

প্যানেলে আছে: ফোন+পিন লগইন (শুধু সুপার অ্যাডমিন), ড্যাশবোর্ড (মোট কাস্টমার /
দোকানদার / বাকি / জমা), দোকানদার ও কাস্টমার তালিকা, কাস্টমারের পুরো হিস্ট্রি,
লেজার এন্ট্রি যোগ/এডিট/ডিলিট, ব্যবহারকারী এডিট/পিন রিসেট/ডিলিট।

ডেপ্লয়ের পুরো ধাপ: **[DEPLOY.md](DEPLOY.md)** দেখুন (DNS, VPS, Nginx, HTTPS)।

## ১. VPS-এ চালানো (Docker — সুপারিশকৃত)

```bash
# সার্ভারে (Debian/Ubuntu, Docker ইনস্টল করা থাকতে হবে)
cd /root/hisab-ghor/server
cp .env.example .env
nano .env        # DB_PASSWORD ও JWT_SECRET শক্ত মান দিন
docker compose up -d --build
docker compose logs -f api
curl http://127.0.0.1:3000/api/health
```

## ২. Docker ছাড়া (Node 22 + PostgreSQL 16)

```bash
cp .env.example .env   # DATABASE_URL, JWT_SECRET বসান
npm install
npm start
# PM2 দিয়ে চালু রাখতে: pm2 start server.js --name hisabghor
```

## ৩. ডোমেইন + HTTPS (Nginx)

`hisabghor.swaptechbd.com` → VPS IP (Cloudflare DNS-only বা প্রক্সি)।
Nginx-এ `/api/` → `http://127.0.0.1:3000/api/` প্রক্সি করুন, Certbot দিয়ে HTTPS নিন।
অ্যাপের Settings-এ সার্ভার URL হবে: `https://hisabghor.swaptechbd.com/api`

Nginx উদাহরণ:

```nginx
server {
  listen 443 ssl;
  server_name hisabghor.swaptechbd.com;
  ssl_certificate /etc/letsencrypt/live/hisabghor.swaptechbd.com/fullchain.pem;
  ssl_certificate_key /etc/letsencrypt/live/hisabghor.swaptechbd.com/privkey.pem;
  location /api/ {
    proxy_pass http://127.0.0.1:3000/api/;
    proxy_set_header Host $host;
  }
}
```

## ডেমো অ্যাকাউন্ট (প্রথম চালুতে সিড হয়, PIN ১২৩৪)

| ভূমিকা | ফোন | পিন |
|---|---|---|
| সুপার অ্যাডমিন | 01700000000 | 1234 |
| দোকানদার | 01711111111 | 1234 |
| কাস্টমার (রহিম উদ্দিন) | 01722222222 | 1234 |

**লাইভে যাওয়ার আগে অবশ্যই:** ডেমো পিন বদলান (অ্যাডমিন প্যানেল → পিন রিসেট), JWT_SECRET ও DB_PASSWORD শক্ত করুন, PostgreSQL শুধু localhost-এ রাখুন।

## API সংক্ষেপ

- `POST /api/auth/login` — ফোন + পিন → JWT
- `GET /api/users`, `GET /api/customers` — role অনুযায়ী ফিল্টার
- `POST /api/users`, `PUT /api/users/:id`, `DELETE /api/users/:id`, `POST /api/users/:id/reset-pin`
- `GET /api/ledger?customer_id=`, `GET /api/ledger/totals?customer_id=`
- `POST /api/ledger`, `PUT /api/ledger/:id`, `DELETE /api/ledger/:id`
- `GET /api/dashboard` (শুধু সুপার অ্যাডমিন)
- `GET /api/backup/export`, `POST /api/backup/import` — নিজের অধিকারের ডাটা পর্যন্তই

## ব্যাকআপের মালিকানা

সার্ভারের ব্যাকআপ এক্সপোর্টও role অনুযায়ী ফিল্টার করে: কাস্টমার শুধু নিজের,
দোকানদার শুধু নিজের দোকানের, সুপার অ্যাডমিন সব। Google Drive ব্যাকআপ
প্রত্যেকের নিজের Drive-এ যায় — সুপার অ্যাডমিন অন্যের Drive খোলেন না;
তিনি সবার ডাটা দেখেন সার্ভারের অ্যাডমিন প্যানেল থেকে।
