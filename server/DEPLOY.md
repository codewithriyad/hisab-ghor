# হিসাব ঘর — VPS-এ ডেপ্লয় (সার্ভার + ওয়েবসাইট অ্যাডমিন প্যানেল)

> ⚠️ **DNS IP যাচাই করুন:** এই ডকুমেন্টে VPS IP ধরা হয়েছে **64.120.92.10**
> (২০২৬-১২-০৩-এ যাচাই করা `hosting.swaptechbd.com`-এর A রেকর্ড — Hestia VPS)।
> টাস্কে লেখা 115.187.18.23 হলো hotspotos/cPanel সার্ভারের IP, Hestia VPS-এর নয়।
> ডেপ্লয়ের আগে VPS-এ চালিয়ে নিশ্চিত হোন: `dig +short hosting.swaptechbd.com`
> যে IP দেখায়, DNS-এ সেই IP-ই বসান।

## ১. DNS (Cloudflare — হাতে করতে হবে, API কানেক্ট নেই)

Cloudflare → swaptechbd.com → DNS → Add record:

| Type | Name | Content | Proxy status | TTL |
|---|---|---|---|---|
| A | `hisabghor` | `<VPS IP — উপরের যাচাই করা IP>` | DNS only (ধূসর মেঘ) | Auto |

DNS-only রাখুন (প্রক্সি নয়), যাতে Certbot ও অ্যাপ সরাসরি VPS-এ পৌঁছায়।

## ২. VPS-এ সার্ভার বসানো

VPS-এ root হিসেবে SSH করুন, তারপর:

```bash
# ১) কোড নিন (প্রথমবার)
mkdir -p /root/hisab-ghor
cd /root/hisab-ghor
git clone https://github.com/codewithriyad/hisab-ghor.git repo
cd repo/server
# পরেরবার আপডেট: git pull

# ২) .env বানান (শক্ত পাসওয়ার্ড নিজে বসান — কখনো গিটে দেবেন না)
cp .env.example .env
nano .env   # DB_PASSWORD ও JWT_SECRET বদলান

# ৩) ডেপ্লয় স্ক্রিপ্ট চালান (Docker থাকলে Docker, না থাকলে Node+PM2)
bash deploy.sh
```

`deploy.sh` যা করে: Docker থাকলে `docker compose up -d --build`;
না থাকলে Node 22 + PostgreSQL 16 + PM2 দিয়ে চালায়; শেষে
`curl http://127.0.0.1:3000/api/health` দিয়ে যাচাই করে।

## ৩. Nginx + HTTPS

```bash
# Nginx সার্ভার ব্লক বসান (deploy.sh-এর শেষে উদাহরণ ছাপা হয়)
cat > /etc/nginx/conf.d/hisabghor.conf <<'EOF'
server {
  listen 80;
  server_name hisabghor.swaptechbd.com;
  location / {
    proxy_pass http://127.0.0.1:3000;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
  }
}
EOF
nginx -t && systemctl reload nginx

# HTTPS (Certbot)
certbot --nginx -d hisabghor.swaptechbd.com --non-interactive --agree-tos -m admin@swaptechbd.com
```

> Hestia নোট: Hestia নিজের vhost টেমপ্লেট দিয়ে ডোমেইন বানায়। এই
> conf.d ব্লক Hestia-র বাইরে, তাই Hestia-তে `hisabghor.swaptechbd.com`
> ডোমেইন **আগে থেকে বানাবেন না** — বানালে দুটো server block
> সংঘর্ষ করবে। শুধু উপরের conf.d ফাইলটাই ব্যবহার করুন।

## ৪. যাচাই (লাইভ)

```bash
curl -s https://hisabghor.swaptechbd.com/api/health
# {"ok":true,"app":"hisab-ghor",...} আসতে হবে

# অ্যাডমিন প্যানেল ব্রাউজারে খুলুন:
# https://hisabghor.swaptechbd.com/  →  সুপার অ্যাডমিন লগইন পেজ
```

## ৫. লাইভে যাওয়ার আগে অবশ্যই

1. **আসল সুপার অ্যাডমিন অ্যাকাউন্ট বানান:** সার্ভারে কোনো ডেমো অ্যাকাউন্ট নেই — নিজের আসল মোবাইল নম্বর ও পিন দিয়ে সুপার অ্যাডমিন অ্যাকাউন্ট ডাটাবেসে বানান, তারপর অ্যাডমিন প্যানেলে লগইন করুন।
2. `.env`-এ `JWT_SECRET` ও `DB_PASSWORD` শক্ত মান দিন।
3. PostgreSQL শুধু localhost-এ (`127.0.0.1:5432`) — বাইরে থেকে বন্ধ রাখুন।
4. Google Drive ব্যাকআপের OAuth সেটআপ এখনো বাকি (অ্যাপের Settings →
   "Google সেটআপের ধাপ" দেখুন) — সার্ভার সিঙ্ক এতে আটকায় না।

## অ্যাডমিন প্যানেল — যা যা আছে

- লগইন: ফোন + পিন, শুধু সুপার অ্যাডমিন (অন্য role লগইন করলে ফিরিয়ে দেয়)
- ড্যাশবোর্ড: মোট কাস্টমার / দোকানদার / মোট বাকি / মোট জমা + সাম্প্রতিক লেনদেন
- দোকানদার তালিকা + নতুন দোকানদার যোগ
- কাস্টমার তালিকা + খোঁজা, নামে ক্লিক করলে পুরো হিস্ট্রি (বাকি/জমা, তারিখ, নোট)
- লেজার এন্ট্রি যোগ / এডিট / ডিলিট
- সব ব্যবহারকারী: এডিট, পিন রিসেট, ডিলিট
- সব লেনদেনের তালিকা

অ্যাপে সুপার অ্যাডমিন প্যানেল **নেই** — অ্যাপে সুপার অ্যাডমিন লগইন করলে
ওয়েবসাইটে যাওয়ার নোটিশ দেখায়।
