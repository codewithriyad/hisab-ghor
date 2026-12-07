#!/usr/bin/env bash
# হিসাব ঘর সার্ভার — VPS ডেপ্লয় স্ক্রিপ্ট (root হিসেবে চালান)
# ব্যবহার: cd /root/hisab-ghor/repo/server && bash deploy.sh
set -euo pipefail
cd "$(dirname "$0")"

if [ ! -f .env ]; then
  echo "!! .env নেই — প্রথমে: cp .env.example .env && nano .env (DB_PASSWORD, JWT_SECRET বদলান)"
  exit 1
fi

# .env থেকে মান পড়ুন (ডকার compose-ও এগুলোই ব্যবহার করে)
set -a; . ./.env; set +a
DB_PASSWORD="${DB_PASSWORD:-}"; JWT_SECRET="${JWT_SECRET:-}"
if [ -z "$DB_PASSWORD" ] || [ "$DB_PASSWORD" = "CHANGE_ME" ] || [ "$DB_PASSWORD" = "change-me-strong-password" ]; then
  echo "!! .env-এ DB_PASSWORD শক্ত মান বসান"; exit 1
fi
if [ -z "$JWT_SECRET" ] || [ "$JWT_SECRET" = "CHANGE_ME_LONG_RANDOM_SECRET" ] || [ "$JWT_SECRET" = "change-me-jwt-secret" ]; then
  echo "!! .env-এ JWT_SECRET শক্ত মান বসান"; exit 1
fi

if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  echo "==> Docker দিয়ে চালানো হচ্ছে…"
  docker compose up -d --build
  sleep 5
  docker compose ps
elif command -v docker >/dev/null 2>&1; then
  echo "!! docker আছে কিন্তু 'docker compose' প্লাগইন নেই — docker-compose-plugin ইনস্টল করুন"; exit 1
else
  echo "==> Docker নেই — Node + PM2 দিয়ে চালানো হচ্ছে…"
  command -v node >/dev/null 2>&1 || { echo "!! Node.js ইনস্টল নেই (Node 22 লাগবে)"; exit 1; }
  if ! pg_isready -h 127.0.0.1 -p 5432 -U hisabghor 2>/dev/null; then
    echo "!! PostgreSQL চলছে না বা hisabghor ইউজার/ডাটাবেস নেই।"
    echo "   একবার চালান: sudo -u postgres psql -c \"CREATE USER hisabghor WITH PASSWORD '<DB_PASSWORD>';\" -c \"CREATE DATABASE hisabghor OWNER hisabghor;\""
    exit 1
  fi
  export DATABASE_URL="postgres://hisabghor:${DB_PASSWORD}@127.0.0.1:5432/hisabghor"
  export JWT_SECRET PORT=3000
  npm install --omit=dev
  if command -v pm2 >/dev/null 2>&1; then
    pm2 start server.js --name hisabghor --update-env || pm2 restart hisabghor --update-env
    pm2 save
  else
    npm install -g pm2
    pm2 start server.js --name hisabghor --update-env
    pm2 save; pm2 startup -y || true
  fi
fi

echo "==> যাচাই…"
sleep 3
curl -fsS http://127.0.0.1:3000/api/health && echo && echo "OK — সার্ভার চলছে (http://127.0.0.1:3000)"
echo
echo "পরের ধাপ: Nginx + HTTPS-এর জন্য DEPLOY.md-এর ৩ নম্বর ধাপ দেখুন।"
