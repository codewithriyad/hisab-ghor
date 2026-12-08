// হিসাব ঘর — সার্ভার (Node.js + Express + PostgreSQL)
// সার্ভারই সত্যের উৎস। সব role/ownership যাচাই সার্ভারে হয় —
// অ্যাপের ফিল্টার শুধু UI সুবিধা, নিরাপত্তা নয়।
require('dotenv').config();
const express = require('express');
const cors = require('cors');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { Pool } = require('pg');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const PORT = process.env.PORT || 3000;
const JWT_SECRET = process.env.JWT_SECRET || 'dev-only-change-me';
const pool = new Pool({
  connectionString: process.env.DATABASE_URL ||
    'postgres://hisabghor:change-me@localhost:5432/hisabghor',
});

const app = express();
app.use(cors());
// base64 পেমেন্টের ছবিসহ বড় বডির জন্য 10MB।
app.use(express.json({ limit: '10mb' }));

// পেমেন্টের প্রমাণের ছবি — রেপোর বাইরে, VPS-এ /root/hisab-ghor/uploads/।
// ফোল্ডার না থাকলে বানানো হয় (লোকাল পরীক্ষায় UPLOAD_DIR env দিয়ে বদলানো যায়)।
const UPLOAD_DIR = process.env.UPLOAD_DIR || '/root/hisab-ghor/uploads';
try { fs.mkdirSync(UPLOAD_DIR, { recursive: true }); }
catch (e) { console.error('আপলোড ফোল্ডার বানানো যায়নি:', e.message); }

// ---------- ওয়েবসাইট: প্যানেল ----------
// প্যানেল শুধু ওয়েবসাইটে — অ্যাপে নয়। প্যানেল ফাইল সার্ভারে আলাদা
// রাখা আছে (/root/hisab-ghor/panel.html) — রিপোতে নেই।
app.get('/', (req, res) =>
  res.sendFile('/root/hisab-ghor/panel.html'));

// ---------- গোপনীয়তা নীতি ----------
// Google OAuth consent screen Publish করতে হোমপেজ ও প্রাইভেসি
// পলিসির লিংক লাগে, তাই এই পাতাটা এখানেই রাখা আছে।
app.get('/privacy', (req, res) => res.type('html').send(`<!DOCTYPE html>
<html lang="bn"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>গোপনীয়তা নীতি — হিসাব ঘর</title>
<style>body{font-family:sans-serif;max-width:720px;margin:40px auto;padding:0 20px;line-height:1.8;color:#222}h1{font-size:24px}h2{font-size:18px;margin-top:28px}</style>
</head><body>
<h1>গোপনীয়তা নীতি — হিসাব ঘর</h1>
<p>সর্বশেষ হালনাগাদ: ৮ ডিসেম্বর ২০২৬</p>
<p>হিসাব ঘর (Swap Tech) দোকানের বাকি খাতার হিসাব রাখার অ্যাপ। এই নীতিতে বলা আছে আমরা কী তথ্য রাখি, কোথায় রাখি, আর কী করি না।</p>
<h2>আমরা কী তথ্য রাখি</h2>
<p>নাম, মোবাইল নম্বর, দোকানের নাম (দোকানদারের ক্ষেত্রে), এবং বাকি/জমা লেনদেনের তারিখ, টাকার পরিমাণ ও নোট। লগইনের জন্য ৪ সংখ্যার পিনের হ্যাশ রাখা হয়, আসল পিন কোথাও লেখা থাকে না।</p>
<h2>তথ্য কোথায় থাকে</h2>
<p>সব তথ্য আমাদের নিজস্ব সার্ভারে (hisabghor.swaptechbd.com) থাকে। ফোনের তথ্য শুধু অফলাইন ক্যাশ।</p>
<h2>Google Drive ব্যাকআপ</h2>
<p>আপনি চাইলে নিজের Google অ্যাকাউন্ট কানেক্ট করে নিজের Google Drive-এ ব্যাকআপ রাখতে পারেন। প্রত্যেকের ব্যাকআপ যায় শুধু তার নিজের Drive-এ — কাস্টমারের ব্যাকআপে শুধু তার নিজের হিসাব, দোকানদারের ব্যাকআপে শুধু তার দোকানের হিসাব থাকে। আমরা আপনার Google Drive ফাইল দেখি না, খুলি না, অন্য কাউকে দিই না। Google সাইন-ইন শুধু ব্যাকআপের কাজে ব্যবহার হয়।</p>
<h2>তথ্য শেয়ার করি না</h2>
<p>আপনার তথ্য কারো কাছে বিক্রি করা হয় না, বিজ্ঞাপনের কাজে ব্যবহার করা হয় না, আর আপনার অনুমতি ছাড়া তৃতীয় পক্ষকে দেওয়া হয় না।</p>
<h2>আপনার অধিকার</h2>
<p>আপনি আপনার হিসাব দেখতে, ভুল এন্ট্রি ঠিক করতে, আর অ্যাকাউন্ট মুছে ফেলতে চাইলে দোকানদার বা আমাদের সাথে যোগাযোগ করতে পারেন।</p>
<h2>যোগাযোগ</h2>
<p>Swap Tech — ডাঃ নুরুজ্জামান প্লাজা, কানাগোলি, সাঁথিয়া বাজার, পাবনা। ফোন: ০৯৬৩৯১৬৫৭২৫।</p>
</body></html>`));

// ---------- DB init + seed ----------
async function initDb() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS users (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      name TEXT NOT NULL,
      phone TEXT UNIQUE NOT NULL,
      pin_hash TEXT NOT NULL,
      role TEXT NOT NULL CHECK (role IN ('root','shopkeeper','customer')),
      shopkeeper_id UUID REFERENCES users(id) ON DELETE SET NULL,
      shop_name TEXT,
      created_at TIMESTAMPTZ DEFAULT now()
    );
    CREATE TABLE IF NOT EXISTS ledger (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      customer_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      type TEXT NOT NULL CHECK (type IN ('baki','joma')),
      amount NUMERIC(12,2) NOT NULL CHECK (amount > 0),
      date DATE NOT NULL,
      note TEXT DEFAULT '',
      created_by UUID REFERENCES users(id) ON DELETE SET NULL,
      created_at TIMESTAMPTZ DEFAULT now(),
      updated_at TIMESTAMPTZ DEFAULT now()
    );
    CREATE INDEX IF NOT EXISTS idx_ledger_customer ON ledger(customer_id, date DESC);
    CREATE INDEX IF NOT EXISTS idx_users_shopkeeper ON users(shopkeeper_id);
    CREATE TABLE IF NOT EXISTS settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL DEFAULT ''
    );
    ALTER TABLE ledger ADD COLUMN IF NOT EXISTS payment_method TEXT;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS shop_address TEXT;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS address TEXT;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS last_active_at TIMESTAMPTZ;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS is_blocked BOOLEAN NOT NULL DEFAULT FALSE;
    ALTER TABLE ledger ADD COLUMN IF NOT EXISTS proof_image TEXT;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS app_version TEXT;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS google_connected BOOLEAN NOT NULL DEFAULT FALSE;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS google_email TEXT;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS shop_code TEXT UNIQUE;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS photo_path TEXT;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS is_verified BOOLEAN NOT NULL DEFAULT FALSE;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS verified_source TEXT;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS usage_streak_start TIMESTAMPTZ DEFAULT now();
    CREATE TABLE IF NOT EXISTS login_logs (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      user_id UUID REFERENCES users(id) ON DELETE CASCADE,
      logged_at TIMESTAMPTZ DEFAULT now(),
      app_version TEXT
    );
    CREATE TABLE IF NOT EXISTS announcements (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      title TEXT NOT NULL,
      body TEXT NOT NULL DEFAULT '',
      created_at TIMESTAMPTZ DEFAULT now(),
      created_by UUID REFERENCES users(id) ON DELETE SET NULL
    );
    CREATE TABLE IF NOT EXISTS expenses (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      shopkeeper_id UUID REFERENCES users(id),
      amount NUMERIC NOT NULL,
      note TEXT DEFAULT '',
      category TEXT DEFAULT '',
      date DATE NOT NULL,
      created_at TIMESTAMPTZ DEFAULT now()
    );
  `);
  // দোকান কোড: যেসব দোকানদারের কোড নেই, তাদের র‍্যান্ডম ইউনিক
  // কোড দিয়ে দাও (পুরনো দোকানদাররাও কোড পাবে — কারো বাঁধন বদলাবে না)।
  const { rows: noCode } = await pool.query(
    `SELECT id FROM users WHERE role='shopkeeper' AND shop_code IS NULL`);
  for (const r of noCode) {
    const code = await uniqueShopCode();
    await pool.query('UPDATE users SET shop_code=$1 WHERE id=$2', [code, r.id]);
  }
  // টানা ব্যবহারের শুরু: যাদের streak_start নেই, তাদের অ্যাকাউন্ট
  // খোলার দিন থেকেই টানা ব্যবহার ধরা হয়।
  await pool.query(
    `UPDATE users SET usage_streak_start = created_at WHERE usage_streak_start IS NULL`);
}

// ---------- দোকান কোড ----------
// ফরম্যাট: "HG-" + ৪ ডিজিটের র‍্যান্ডম সংখ্যা (যেমন HG-4821)।
// "HG" = Hisab Ghor। কোড ফোন নম্বর থেকে বানানো হয় না, ক্রমানুসারেও নয়।
const normalizeShopCode = (v) => {
  const digits = String(v || '').replace(/\D/g, '');
  if (!/^\d{4}$/.test(digits)) return null;
  return 'HG-' + digits;
};
const randomShopCode = () =>
  'HG-' + String(Math.floor(1000 + Math.random() * 9000));
// ইউনিক কোড না পাওয়া পর্যন্ত আবার বানাও (সংঘর্ষ হলে)।
async function uniqueShopCode() {
  for (let i = 0; i < 20; i++) {
    const code = randomShopCode();
    const { rows } = await pool.query('SELECT 1 FROM users WHERE shop_code=$1', [code]);
    if (!rows.length) return code;
  }
  throw new Error('দোকান কোড বানানো যায়নি — আবার চেষ্টা করুন');
}

// একজন ইউজারের পুরো রো — কাস্টমারের ক্ষেত্রে তার দোকানের কোডসহ
// (sk_shop_code)। userJson-এ shop_code এখান থেকেই আসে।
async function loadUser(id) {
  const { rows } = await pool.query(
    `SELECT u.*, s.shop_code AS sk_shop_code FROM users u
     LEFT JOIN users s ON s.id = u.shopkeeper_id WHERE u.id=$1`, [id]);
  return rows[0] || null;
}

// অটো ভেরিফাই — টানা ব্যবহারের নিয়ম: দোকানদার টানা ১৮০ দিন
// (৬ মাস) ব্যবহার করলে ব্যাজ পায় (নীল টিক)। ৩০ দিনের বেশি লগইন
// না করলে streak ভেঙে যায় (usage_streak_start আবার শুরু হয় —
// লগইনে আর auth middleware-এ last_active_at আপডেটের সময়)।
// ব্যাজ একবার পেলে পার্মানেন্ট — অটো চেক আর কিছু করে না; শুধু
// মালিক ম্যানুয়ালি তুলতে পারে। মালিক ব্যাজ তুলে নিলে
// (source='revoked') অটো আর দেয় না — মালিকের সিদ্ধান্তই চূড়ান্ত।
// লগইন ও মালিকের users লোডে ডাকা হয়।
async function maybeAutoVerify(user) {
  if (!user || user.role !== 'shopkeeper' || user.is_verified) return user;
  if (user.verified_source === 'revoked' || user.is_blocked) return user;
  const { rows } = await pool.query(
    `UPDATE users SET is_verified=true, verified_at=now(), verified_source='auto'
     WHERE id=$1 AND role='shopkeeper' AND NOT is_blocked
       AND usage_streak_start IS NOT NULL
       AND usage_streak_start <= now() - interval '180 days'
       AND (verified_source IS NULL OR verified_source <> 'revoked')
       AND NOT is_verified
     RETURNING verified_at`, [user.id]);
  if (rows.length) {
    user.is_verified = true;
    user.verified_at = rows[0].verified_at;
    user.verified_source = 'auto';
  }
  return user;
}

const userJson = (u) => ({
  id: u.id, name: u.name, phone: u.phone, role: u.role,
  shopkeeper_id: u.shopkeeper_id, shop_name: u.shop_name,
  shop_code: u.shop_code || u.sk_shop_code || null,
  is_verified: !!u.is_verified,
  verified_at: u.verified_at instanceof Date ? u.verified_at.toISOString() : (u.verified_at || null),
  usage_streak_start: u.usage_streak_start instanceof Date ? u.usage_streak_start.toISOString() : (u.usage_streak_start || null),
  shop_address: u.shop_address || null,
  address: u.address || null,
  app_version: u.app_version || null,
  google_connected: !!u.google_connected,
  google_email: u.google_email || null,
  // প্রোফাইল ছবি — ফাইল নিজে নয়, শুধু URL আর ফ্ল্যাগ
  // (ব্যাকআপেও শুধু এটুকুই যায়; ছবির ফাইল uploads/-এ থাকে)।
  photo_url: u.photo_path ? ('/api/users/' + u.id + '/photo') : null,
  has_photo: !!u.photo_path,
  last_active_at: u.last_active_at instanceof Date ? u.last_active_at.toISOString() : (u.last_active_at || null),
  is_blocked: !!u.is_blocked,
  created_at: u.created_at instanceof Date ? u.created_at.toISOString() : (u.created_at || null),
});

const entryJson = (e) => ({
  id: e.id, customer_id: e.customer_id, customer_name: e.customer_name,
  type: e.type, amount: Number(e.amount),
  date: e.date instanceof Date ? e.date.toISOString().slice(0, 10) : e.date,
  note: e.note || '', created_by: e.created_by,
  payment_method: e.payment_method || null,
  has_proof: !!e.proof_image,
});

// জমার মাধ্যম: শুধু এই তিনটি মানই গ্রহণযোগ্য — অন্য মান এলে NULL রাখা হয়।
const PAYMENT_METHODS = ['cash', 'bkash', 'nagad'];
const validPaymentMethod = (v) =>
  PAYMENT_METHODS.includes(v) ? v : null;

const expenseJson = (e) => ({
  id: e.id, shopkeeper_id: e.shopkeeper_id, amount: Number(e.amount),
  note: e.note || '', category: e.category || '',
  date: e.date instanceof Date ? e.date.toISOString().slice(0, 10) : e.date,
  created_at: e.created_at instanceof Date ? e.created_at.toISOString() : e.created_at,
});

// ---------- Auth ----------
// প্রত্যেক authenticated রিকোয়েস্টে ইউজারের last_active_at আপডেট হয়,
// তবে ৫ মিনিটের মধ্যে আবার লেখা হয় না। ব্লক করা অ্যাকাউন্টের
// টোকেন এখানেই 403 পায় — পুরনো টোকেন দিয়েও আর ঢুকতে পারে না।
async function auth(req, res, next) {
  const h = req.headers.authorization || '';
  const token = h.startsWith('Bearer ') ? h.slice(7) : null;
  if (!token) return res.status(401).json({ error: 'লগইন প্রয়োজন' });
  let payload;
  try {
    payload = jwt.verify(token, JWT_SECRET);
  } catch {
    return res.status(401).json({ error: 'সেশন শেষ — আবার লগইন করুন' });
  }
  try {
    const { rows } = await pool.query(
      'SELECT id, role, is_blocked FROM users WHERE id=$1', [payload.id]);
    if (!rows.length) return res.status(401).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
    if (rows[0].is_blocked) return res.status(403).json({ error: 'অ্যাকাউন্ট বন্ধ আছে' });
    req.user = payload;
    // টানা ব্যবহারের streak: ৩০ দিনের বেশি না এলে streak ভেঙে যায় —
    // তখন থেকে আবার গোনা শুরু (usage_streak_start = এখন)।
    pool.query(
      `UPDATE users SET last_active_at = now(),
         usage_streak_start = CASE
           WHEN last_active_at IS NULL OR last_active_at < now() - interval '30 days'
           THEN now() ELSE usage_streak_start END
       WHERE id=$1
       AND (last_active_at IS NULL OR last_active_at < now() - interval '5 minutes')`,
      [payload.id]).catch(() => {});
    next();
  } catch (e) {
    return res.status(500).json({ error: 'সার্ভার ত্রুটি' });
  }
}

function requireRole(...roles) {
  return (req, res, next) =>
    roles.includes(req.user.role) ? next() : res.status(403).json({ error: 'এই কাজের অধিকার নেই' });
}

// কাস্টমারটি কি এই ব্যবহারকারীর দেখার অধিকারে পড়ে?
async function customerVisibleTo(user, customerId) {
  if (user.role === 'root') return true;
  if (user.role === 'customer') return user.id === customerId;
  const { rows } = await pool.query(
    'SELECT 1 FROM users WHERE id=$1 AND role=$2 AND shopkeeper_id=$3',
    [customerId, 'customer', user.id]);
  return rows.length > 0;
}

async function assertCustomerAccess(req, res, customerId) {
  if (!customerId) return res.status(400).json({ error: 'customer_id দিন' });
  if (!(await customerVisibleTo(req.user, customerId))) {
    res.status(403).json({ error: 'এই কাস্টমারের ডাটা দেখার অধিকার নেই' });
    return false;
  }
  return true;
}

// ---------- Health / Auth ----------
app.get('/api/health', (req, res) => res.json({ ok: true, app: 'hisab-ghor', time: new Date().toISOString() }));

// ---------- সর্বশেষ সংস্করণ (ফোর্স আপডেটের সার্ভার-উৎস) ----------
// অ্যাপ প্রথমে এখান থেকে নতুন সংস্করণ দেখে (সরাসরি GitHub API-তে
// যাওয়ার বদলে) — ফোনে GitHub API ব্লক/রেট-লিমিট হলেও সার্ভার হয়ে
// চেকটা হয়। সার্ভার GitHub releases/latest ফেচ করে ৫ মিনিট ক্যাশে
// রাখে; GitHub ফেইল করলে ক্যাশ থাকলে সেটা দেয়, না থাকলে 503।
const GITHUB_LATEST = 'https://api.github.com/repos/codewithriyad/hisab-ghor/releases/latest';
let versionCache = null; // {at: ms, data: {...}}
async function fetchLatestRelease() {
  const r = await fetch(GITHUB_LATEST, {
    headers: {
      'User-Agent': 'hisab-ghor-server',
      'Accept': 'application/vnd.github+json',
    },
    signal: AbortSignal.timeout(8000),
  });
  if (!r.ok) throw new Error('GitHub ' + r.status);
  const data = await r.json();
  const tag = String(data.tag_name || '');
  let apkUrl = null;
  for (const a of (data.assets || [])) {
    if (String(a.name || '').endsWith('.apk')) { apkUrl = a.browser_download_url || null; break; }
  }
  return {
    version: tag.replace(/^[vV]/, ''),
    tag,
    apk_url: apkUrl,
    published_at: data.published_at || null,
  };
}
app.get('/api/version', async (req, res) => {
  const now = Date.now();
  if (versionCache && now - versionCache.at < 5 * 60 * 1000) {
    return res.json(versionCache.data);
  }
  try {
    const data = await fetchLatestRelease();
    versionCache = { at: now, data };
    res.json(data);
  } catch (e) {
    if (versionCache) return res.json(versionCache.data);
    res.status(503).json({ error: 'সংস্করণের তথ্য এখন পাওয়া যাচ্ছে না — পরে আবার চেষ্টা করুন' });
  }
});

// ---------- সেটিংস (মালিকের দেওয়া) ----------
// Google OAuth Client ID একবার মালিক প্যানেলে দিলে সব অ্যাপ সেখান
// থেকে নেয় — প্রত্যেকে নিজের ফোনের জিমেইল বেছে ব্যাকআপ চালু করে।
// GET-এ লগইন লাগে — টোকেন ছাড়া বাইরে থেকে curl করে ID দেখা যায় না।
app.get('/api/config', auth, async (req, res) => {
  const r = await pool.query(`SELECT value FROM settings WHERE key = 'google_client_id'`);
  res.json({ google_client_id: r.rows[0]?.value || null });
});

app.put('/api/config', auth, requireRole('root'), async (req, res) => {
  const id = String(req.body.google_client_id || '').trim();
  await pool.query(
    `INSERT INTO settings(key, value) VALUES ('google_client_id', $1)
     ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value`,
    [id]);
  res.json({ ok: true, google_client_id: id || null });
});

app.post('/api/auth/login', async (req, res) => {
  const { phone, pin } = req.body || {};
  if (!phone || !pin) return res.status(400).json({ error: 'মোবাইল নম্বর ও পিন দিন' });
  const { rows } = await pool.query(
    `SELECT u.*, s.shop_code AS sk_shop_code FROM users u
     LEFT JOIN users s ON s.id = u.shopkeeper_id WHERE u.phone=$1`, [String(phone).trim()]);
  if (!rows.length) return res.status(401).json({ error: 'মোবাইল নম্বর বা পিন ভুল' });
  const ok = await bcrypt.compare(String(pin), rows[0].pin_hash);
  if (!ok) return res.status(401).json({ error: 'মোবাইল নম্বর বা পিন ভুল' });
  const user = rows[0];
  if (user.is_blocked) return res.status(403).json({ error: 'অ্যাকাউন্ট বন্ধ আছে' });
  // লগইন নিজেই সক্রিয়তা — last_active_at এখন করো; ৩০ দিনের বেশি
  // না এলে streak ভেঙে যায়, তখন থেকে আবার গোনা শুরু।
  const streak = await pool.query(
    `UPDATE users SET last_active_at=now(),
       usage_streak_start = CASE
         WHEN last_active_at IS NULL OR last_active_at < now() - interval '30 days'
         THEN now() ELSE usage_streak_start END
     WHERE id=$1 RETURNING usage_streak_start`,
    [user.id]);
  user.last_active_at = new Date();
  user.usage_streak_start = streak.rows[0]?.usage_streak_start || user.usage_streak_start;
  await maybeAutoVerify(user);
  // অ্যাপ কোন সংস্করণে চলছে — প্যানেলে "কে কোন ভার্সন চালাচ্ছে" দেখাতে।
  const appVersion = String(req.body?.app_version || '').trim().slice(0, 20) || null;
  if (appVersion) {
    pool.query('UPDATE users SET app_version=$1 WHERE id=$2', [appVersion, user.id]).catch(() => {});
  }
  // প্রত্যেক সফল লগইনে একটা রো — লগইন ইতিহাসের জন্য।
  pool.query('INSERT INTO login_logs(user_id, app_version) VALUES($1,$2)',
    [user.id, appVersion]).catch(() => {});
  const token = jwt.sign({ id: user.id, phone: user.phone, role: user.role }, JWT_SECRET, { expiresIn: '30d' });
  res.json({ token, user: userJson(user) });
});

// ---------- নিজে নিজে অ্যাকাউন্ট (পাবলিক নিবন্ধন) ----------
// দোকানদার ও কাস্টমার অ্যাপ থেকেই নিজের অ্যাকাউন্ট খুলতে পারে।
// কাস্টমার দোকান কোড (HG-XXXX) দিয়ে দোকানে যুক্ত হয় — কোনো
// পাবলিক দোকান-তালিকা নেই, তাই কেউ দোকানগুলো দেখতে পায় না।
app.post('/api/auth/register', async (req, res) => {
  const { name, phone, pin, role, shop_name, shop_code } = req.body || {};
  if (!name || !phone || !pin) return res.status(400).json({ error: 'নাম, মোবাইল নম্বর ও পিন দিন' });
  const phoneStr = String(phone).trim();
  if (!/^01[3-9]\d{8}$/.test(phoneStr)) return res.status(400).json({ error: 'সঠিক ১১ সংখ্যার মোবাইল নম্বর দিন' });
  if (!/^\d{4}$/.test(String(pin))) return res.status(400).json({ error: '৪ সংখ্যার পিন দিন' });
  if (!['shopkeeper', 'customer'].includes(role)) return res.status(400).json({ error: 'দোকানদার বা কাস্টমার বেছে নিন' });
  let shopId = null;
  let shopName = null;
  let shopCode = null;
  if (role === 'shopkeeper') {
    if (!shop_name || !String(shop_name).trim()) return res.status(400).json({ error: 'দোকানের নাম দিন' });
    shopName = String(shop_name).trim();
    shopCode = await uniqueShopCode();
  } else {
    if (!shop_code || !String(shop_code).trim()) return res.status(400).json({ error: 'দোকান কোড দিন' });
    const code = normalizeShopCode(shop_code);
    if (!code) return res.status(400).json({ error: 'দোকান কোডটি সঠিক নয় — দোকানদারের কাছ থেকে সঠিক কোড নিয়ে আবার চেষ্টা করুন' });
    const { rows } = await pool.query(
      `SELECT id FROM users WHERE shop_code=$1 AND role='shopkeeper'`, [code]);
    if (!rows.length) return res.status(400).json({ error: 'দোকান কোডটি সঠিক নয় — দোকানদারের কাছ থেকে সঠিক কোড নিয়ে আবার চেষ্টা করুন' });
    shopId = rows[0].id;
  }
  try {
    const hash = await bcrypt.hash(String(pin), 10);
    const { rows } = await pool.query(
      `INSERT INTO users(name,phone,pin_hash,role,shopkeeper_id,shop_name,shop_code)
       VALUES($1,$2,$3,$4,$5,$6,$7) RETURNING *`,
      [String(name).trim(), phoneStr, hash, role, shopId, shopName, shopCode]);
    const user = await loadUser(rows[0].id);
    const appVersion = String(req.body?.app_version || '').trim().slice(0, 20) || null;
    if (appVersion) {
      pool.query('UPDATE users SET app_version=$1 WHERE id=$2', [appVersion, user.id]).catch(() => {});
    }
    pool.query('INSERT INTO login_logs(user_id, app_version) VALUES($1,$2)',
      [user.id, appVersion]).catch(() => {});
    const token = jwt.sign({ id: user.id, phone: user.phone, role: user.role }, JWT_SECRET, { expiresIn: '30d' });
    res.status(201).json({ token, user: userJson(user) });
  } catch (e) {
    if (e.code === '23505') return res.status(409).json({ error: 'এই মোবাইল নম্বরে অ্যাকাউন্ট আছে — লগইন করুন' });
    throw e;
  }
});

app.get('/api/me', auth, async (req, res) => {
  const user = await loadUser(req.user.id);
  if (!user) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  res.json({ user: userJson(user) });
});

// কাস্টমারের নিজের দোকানের তথ্য (PDF হেডারের জন্য) —
// কোনো তালিকা নয়, শুধু নিজের দোকানটাই আসে।
app.get('/api/my-shop', auth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT s.id, s.name, s.phone, s.shop_name, s.shop_address, s.is_verified
     FROM users u LEFT JOIN users s ON s.id = u.shopkeeper_id WHERE u.id=$1`, [req.user.id]);
  if (!rows.length || !rows[0].id) return res.json({ shop: null });
  res.json({ shop: rows[0] });
});

// ---------- পিন বদলানো / প্রোফাইল বদলানো ----------
// নিজের পিন নিজে বদলানো — পুরনো পিন মিললে তবেই নতুন পিন বসে।
app.put('/api/auth/pin', auth, async (req, res) => {
  const { old_pin, new_pin } = req.body || {};
  if (!/^\d{4}$/.test(String(old_pin || '')) || !/^\d{4}$/.test(String(new_pin || ''))) {
    return res.status(400).json({ error: 'পুরনো ও নতুন — দুটো পিনই ৪ সংখ্যার হতে হবে' });
  }
  const { rows } = await pool.query('SELECT * FROM users WHERE id=$1', [req.user.id]);
  if (!rows.length) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  const ok = await bcrypt.compare(String(old_pin), rows[0].pin_hash);
  if (!ok) return res.status(401).json({ error: 'পুরনো পিন ভুল' });
  const hash = await bcrypt.hash(String(new_pin), 10);
  await pool.query('UPDATE users SET pin_hash=$1 WHERE id=$2', [hash, req.user.id]);
  res.json({ ok: true });
});

// নিজের নাম / দোকানের নাম / দোকানের ঠিকানা / নিজের ঠিকানা বদলানো।
// দোকানদার শুধু নিজের দোকানের তথ্য বদলাতে পারে; কাস্টমার শুধু
// নিজের নাম আর ঠিকানা বদলাতে পারে (দোকানের ফিল্ড দিলে উপেক্ষা করা হয়)।
app.put('/api/auth/profile', auth, async (req, res) => {
  const { name, shop_name, shop_address, address } = req.body || {};
  const { rows } = await pool.query('SELECT * FROM users WHERE id=$1', [req.user.id]);
  if (!rows.length) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  const cur = rows[0];
  let newName = cur.name;
  let newShopName = cur.shop_name;
  let newShopAddress = cur.shop_address;
  let newAddress = cur.address;
  if (name !== undefined) {
    if (!String(name).trim()) return res.status(400).json({ error: 'নাম খালি রাখা যাবে না' });
    newName = String(name).trim();
  }
  if (cur.role === 'shopkeeper') {
    if (shop_name !== undefined) newShopName = String(shop_name).trim() || null;
    if (shop_address !== undefined) newShopAddress = String(shop_address).trim() || null;
  }
  if (address !== undefined) newAddress = String(address).trim() || null;
  const { rows: upd } = await pool.query(
    `UPDATE users SET name=$1, shop_name=$2, shop_address=$3, address=$4 WHERE id=$5 RETURNING id`,
    [newName, newShopName, newShopAddress, newAddress, req.user.id]);
  res.json({ user: userJson(await loadUser(upd[0].id)) });
});

// ---------- প্রোফাইল ছবি ----------
// নিজের ছবি নিজে সেট করা (কাস্টমার বা দোকানদার — যার যার নিজের)।
// বডিতে base64 JPEG/PNG (ক্লায়েন্টে ৫১২px/JPEG ৮০-তে ছোট হয়)।
// ডিকোড করে ≤৫০০KB, নাহলে 400। ফাইল uploads/profile/<userId>.<ext> —
// একজনের একটাই ছবি (নতুন দিলে পুরনোটা মুছে যায়)। DB-তে শুধু ফাইলের নাম।
const PROFILE_DIR = path.join(UPLOAD_DIR, 'profile');
function saveProfilePhoto(userId, photo) {
  if (typeof photo !== 'string' || !photo.trim()) throw new Error('ছবি দিন');
  let b64 = photo.trim();
  const m = b64.match(/^data:image\/(jpeg|png);base64,/i);
  if (m) b64 = b64.slice(m[0].length);
  b64 = b64.replace(/\s+/g, '');
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(b64)) throw new Error('ছবির ডাটা ঠিক নয়');
  const buf = Buffer.from(b64, 'base64');
  if (buf.length === 0 || buf.length > 500 * 1024) {
    throw new Error('ছবি ৫০০KB-এর বেশি হওয়া যাবে না');
  }
  let ext;
  if (buf[0] === 0xFF && buf[1] === 0xD8 && buf[2] === 0xFF) ext = '.jpg';
  else if (buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4E && buf[3] === 0x47) ext = '.png';
  else throw new Error('ছবি JPEG বা PNG হতে হবে');
  fs.mkdirSync(PROFILE_DIR, { recursive: true });
  const name = userId + ext;
  fs.writeFileSync(path.join(PROFILE_DIR, name), buf);
  return name;
}

function deleteProfilePhotoFile(photoPath) {
  if (!photoPath) return;
  if (!/^[0-9a-f-]+\.(jpg|png)$/i.test(photoPath)) return;
  try { fs.unlinkSync(path.join(PROFILE_DIR, photoPath)); } catch (_) {}
}

app.post('/api/auth/photo', auth, async (req, res) => {
  const { photo } = req.body || {};
  let name;
  try {
    name = saveProfilePhoto(req.user.id, photo);
  } catch (e) {
    return res.status(400).json({ error: e.message || 'ছবি সংরক্ষণ করা যায়নি' });
  }
  const { rows: cur } = await pool.query('SELECT photo_path FROM users WHERE id=$1', [req.user.id]);
  if (cur.length && cur[0].photo_path && cur[0].photo_path !== name) {
    deleteProfilePhotoFile(cur[0].photo_path);
  }
  await pool.query('UPDATE users SET photo_path=$1 WHERE id=$2', [name, req.user.id]);
  res.json({ photo_url: '/api/users/' + req.user.id + '/photo' });
});

app.delete('/api/auth/photo', auth, async (req, res) => {
  const { rows } = await pool.query('SELECT photo_path FROM users WHERE id=$1', [req.user.id]);
  if (rows.length && rows[0].photo_path) deleteProfilePhotoFile(rows[0].photo_path);
  await pool.query('UPDATE users SET photo_path=NULL WHERE id=$1', [req.user.id]);
  res.json({ ok: true });
});

// ছবি দেখার অধিকার: শুধু নিজে, নিজের দোকানের দোকানদার (কাস্টমারের
// ছবি) বা নিজের দোকানদার (কাস্টমার দোকানদারের ছবি দেখে), আর root।
async function photoVisibleTo(user, target) {
  if (user.role === 'root') return true;
  if (user.id === target.id) return true;
  if (target.role === 'customer') return customerVisibleTo(user, target.id);
  if (target.role === 'shopkeeper' && user.role === 'customer') {
    const { rows } = await pool.query(
      'SELECT 1 FROM users WHERE id=$1 AND shopkeeper_id=$2',
      [user.id, target.id]);
    return rows.length > 0;
  }
  return false;
}

app.get('/api/users/:id/photo', auth, async (req, res) => {
  const { rows } = await pool.query('SELECT * FROM users WHERE id=$1', [req.params.id]);
  if (!rows.length) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  const target = rows[0];
  if (!(await photoVisibleTo(req.user, target))) {
    return res.status(403).json({ error: 'এই ছবি দেখার অধিকার নেই' });
  }
  if (!target.photo_path) return res.status(404).json({ error: 'ছবি নেই' });
  if (!/^[0-9a-f-]+\.(jpg|png)$/i.test(target.photo_path)) {
    return res.status(404).json({ error: 'ছবি পাওয়া যায়নি' });
  }
  const file = path.resolve(PROFILE_DIR, target.photo_path);
  if (!file.startsWith(path.resolve(PROFILE_DIR) + path.sep)) {
    return res.status(404).json({ error: 'ছবি পাওয়া যায়নি' });
  }
  res.sendFile(file, (err) => {
    if (err && !res.headersSent) res.status(404).json({ error: 'ছবি পাওয়া যায়নি' });
  });
});

// ---------- Google কানেক্টের অবস্থা ----------
// অ্যাপ গুগল কানেক্ট/ডিসকানেক্ট করলেই জানায় — প্যানেলে "কে গুগল
// কানেক্ট করেছে" দেখাতে। ইমেইল শুধু দেখানোর জন্য, সংবেদনশীল কিছু নয়।
app.post('/api/auth/google-status', auth, async (req, res) => {
  const connected = req.body?.connected === true;
  const email = String(req.body?.email || '').trim().slice(0, 120) || null;
  if (connected && email && !email.includes('@')) {
    return res.status(400).json({ error: 'সঠিক জিমেইল দিন' });
  }
  await pool.query(
    'UPDATE users SET google_connected=$1, google_email=$2 WHERE id=$3',
    [connected, connected ? email : null, req.user.id]);
  res.json({ ok: true, google_connected: connected, google_email: connected ? email : null });
});

// ---------- Users ----------
// কাস্টমারের ক্ষেত্রে তার দোকানের কোডসহ (sk_shop_code)।
const usersWithShopCode = `
  SELECT u.*, s.shop_code AS sk_shop_code FROM users u
  LEFT JOIN users s ON s.id = u.shopkeeper_id`;

app.get('/api/users', auth, async (req, res) => {
  let rows;
  if (req.user.role === 'root') {
    rows = (await pool.query(`${usersWithShopCode} ORDER BY u.role, u.name`)).rows;
  } else if (req.user.role === 'shopkeeper') {
    rows = (await pool.query(
      `${usersWithShopCode} WHERE u.id=$1 OR u.shopkeeper_id=$1 ORDER BY u.role, u.name`, [req.user.id])).rows;
  } else {
    rows = (await pool.query(`${usersWithShopCode} WHERE u.id=$1`, [req.user.id])).rows;
  }
  res.json({ users: rows.map(userJson) });
});

app.get('/api/customers', auth, async (req, res) => {
  let rows;
  if (req.user.role === 'root') {
    rows = (await pool.query(`${usersWithShopCode} WHERE u.role='customer' ORDER BY u.name`)).rows;
  } else if (req.user.role === 'shopkeeper') {
    rows = (await pool.query(
      `${usersWithShopCode} WHERE u.role='customer' AND u.shopkeeper_id=$1 ORDER BY u.name`, [req.user.id])).rows;
  } else {
    rows = (await pool.query(`${usersWithShopCode} WHERE u.id=$1`, [req.user.id])).rows;
  }
  res.json({ customers: rows.map(userJson) });
});

app.post('/api/users', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const { name, phone, pin, role, shopkeeper_id, shop_name } = req.body || {};
  if (!name || !phone || !pin) return res.status(400).json({ error: 'নাম, মোবাইল নম্বর ও পিন দিন' });
  if (req.user.role === 'shopkeeper' && role !== 'customer') {
    return res.status(403).json({ error: 'দোকানদার শুধু কাস্টমার বানাতে পারেন' });
  }
  if (!['root', 'shopkeeper', 'customer'].includes(role)) {
    return res.status(400).json({ error: 'ভুল role' });
  }
  const shopId = role === 'customer'
    ? (req.user.role === 'shopkeeper' ? req.user.id : (shopkeeper_id || null))
    : null;
  try {
    const hash = await bcrypt.hash(String(pin), 10);
    const { rows } = await pool.query(
      `INSERT INTO users(name,phone,pin_hash,role,shopkeeper_id,shop_name)
       VALUES($1,$2,$3,$4,$5,$6) RETURNING id`,
      [name, String(phone).trim(), hash, role, shopId, shop_name || null]);
    res.status(201).json({ user: userJson(await loadUser(rows[0].id)) });
  } catch (e) {
    if (e.code === '23505') return res.status(409).json({ error: 'এই মোবাইল নম্বরে অ্যাকাউন্ট আছে' });
    throw e;
  }
});

app.put('/api/users/:id', auth, async (req, res) => {
  const { name, phone } = req.body || {};
  const { rows: target } = await pool.query('SELECT * FROM users WHERE id=$1', [req.params.id]);
  if (!target.length) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  const t = target[0];
  const allowed = req.user.role === 'root' ||
    (req.user.role === 'shopkeeper' && t.role === 'customer' && t.shopkeeper_id === req.user.id);
  if (!allowed) return res.status(403).json({ error: 'এডিটের অধিকার নেই' });
  const { rows } = await pool.query(
    `UPDATE users SET name=COALESCE($1,name), phone=COALESCE($2,phone) WHERE id=$3 RETURNING id`,
    [name || null, phone ? String(phone).trim() : null, req.params.id]);
  res.json({ user: userJson(await loadUser(rows[0].id)) });
});

app.delete('/api/users/:id', auth, requireRole('root'), async (req, res) => {
  if (req.params.id === req.user.id) return res.status(400).json({ error: 'নিজের অ্যাকাউন্ট মোছা যায় না' });
  const { rows: target } = await pool.query('SELECT photo_path FROM users WHERE id=$1', [req.params.id]);
  const r = await pool.query('DELETE FROM users WHERE id=$1', [req.params.id]);
  if (!r.rowCount) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  // প্রোফাইল ছবি থাকলে ফাইলটাও মুছে দাও।
  if (target.length && target[0].photo_path) deleteProfilePhotoFile(target[0].photo_path);
  res.json({ ok: true });
});

app.post('/api/users/:id/reset-pin', auth, async (req, res) => {
  const { pin } = req.body || {};
  if (!pin || String(pin).length !== 4) return res.status(400).json({ error: '৪ সংখ্যার পিন দিন' });
  const { rows: target } = await pool.query('SELECT * FROM users WHERE id=$1', [req.params.id]);
  if (!target.length) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  const t = target[0];
  const allowed = req.user.role === 'root' ||
    (req.user.role === 'shopkeeper' && t.role === 'customer' && t.shopkeeper_id === req.user.id);
  if (!allowed) return res.status(403).json({ error: 'পিন রিসেটের অধিকার নেই' });
  const hash = await bcrypt.hash(String(pin), 10);
  await pool.query('UPDATE users SET pin_hash=$1 WHERE id=$2', [hash, req.params.id]);
  res.json({ ok: true });
});

// ---------- Ledger ----------
// পেমেন্টের প্রমাণের ছবি — জমা এন্ট্রির সাথে base64 আসে (data URI
// বা শুধু base64)। সর্বোচ্চ 2MB, শুধু JPEG/PNG। ফাইল uploads/
// ফোল্ডারে থাকে, DB-তে শুধু ফাইলের নাম।
function saveProofImage(proof) {
  if (typeof proof !== 'string' || !proof.trim()) return null;
  let b64 = proof.trim();
  const m = b64.match(/^data:image\/(jpeg|png);base64,/i);
  if (m) b64 = b64.slice(m[0].length);
  b64 = b64.replace(/\s+/g, '');
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(b64)) throw new Error('ছবির ডাটা ঠিক নয়');
  const buf = Buffer.from(b64, 'base64');
  if (buf.length === 0 || buf.length > 2 * 1024 * 1024) {
    throw new Error('ছবি 2MB-এর বেশি হওয়া যাবে না');
  }
  let ext;
  if (buf[0] === 0xFF && buf[1] === 0xD8 && buf[2] === 0xFF) ext = '.jpg';
  else if (buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4E && buf[3] === 0x47) ext = '.png';
  else throw new Error('ছবি JPEG বা PNG হতে হবে');
  const name = crypto.randomUUID() + ext;
  fs.writeFileSync(path.join(UPLOAD_DIR, name), buf);
  return name;
}

app.get('/api/ledger', auth, async (req, res) => {
  const customerId = req.query.customer_id;
  let rows;
  if (req.user.role === 'root') {
    rows = customerId
      ? (await pool.query(
          `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id
           WHERE l.customer_id=$1 ORDER BY l.date DESC, l.created_at DESC`, [customerId])).rows
      : (await pool.query(
          `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id
           ORDER BY l.date DESC, l.created_at DESC`)).rows;
  } else if (req.user.role === 'shopkeeper') {
    if (customerId && !(await customerVisibleTo(req.user, customerId))) {
      return res.status(403).json({ error: 'এই কাস্টমারের ডাটা দেখার অধিকার নেই' });
    }
    rows = customerId
      ? (await pool.query(
          `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id
           WHERE l.customer_id=$1 ORDER BY l.date DESC`, [customerId])).rows
      : (await pool.query(
          `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id
           WHERE u.shopkeeper_id=$1 ORDER BY l.date DESC`, [req.user.id])).rows;
  } else {
    // কাস্টমার: অন্যের customer_id চাইলেও 403 — শুধু নিজেরটাই।
    if (customerId && customerId !== req.user.id) {
      return res.status(403).json({ error: 'এই কাস্টমারের ডাটা দেখার অধিকার নেই' });
    }
    rows = (await pool.query(
      `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id
       WHERE l.customer_id=$1 ORDER BY l.date DESC`, [req.user.id])).rows;
  }
  res.json({ entries: rows.map(entryJson) });
});

app.get('/api/ledger/totals', auth, async (req, res) => {
  const customerId = req.query.customer_id || (req.user.role === 'customer' ? req.user.id : null);
  if (customerId && !(await assertCustomerAccess(req, res, customerId))) return;
  let q, args;
  if (customerId) { q = 'WHERE customer_id=$1'; args = [customerId]; }
  else if (req.user.role === 'shopkeeper') {
    q = 'WHERE customer_id IN (SELECT id FROM users WHERE shopkeeper_id=$1)'; args = [req.user.id];
  } else { q = ''; args = []; }
  const { rows } = await pool.query(
    `SELECT COALESCE(SUM(CASE WHEN type='baki' THEN amount ELSE 0 END),0) AS total_baki,
            COALESCE(SUM(CASE WHEN type='joma' THEN amount ELSE 0 END),0) AS total_joma
     FROM ledger ${q}`, args);
  res.json({ total_baki: Number(rows[0].total_baki), total_joma: Number(rows[0].total_joma) });
});

app.post('/api/ledger', auth, async (req, res) => {
  const { customer_id, type, amount, date, note, payment_method, proof_image } = req.body || {};
  if (!(await assertCustomerAccess(req, res, customer_id))) return;
  if (!['baki', 'joma'].includes(type)) return res.status(400).json({ error: 'type বাকি বা জমা হতে হবে' });
  const amt = Number(amount);
  if (!amt || amt <= 0) return res.status(400).json({ error: 'সঠিক টাকার পরিমাণ দিন' });
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(date || ''))) return res.status(400).json({ error: 'তারিখ YYYY-MM-DD হতে হবে' });
  // পেমেন্টের ছবি শুধু বিকাশ/নগদ জমার সাথে — ক্যাশে ছবি লাগে না।
  let proofName = null;
  if (proof_image != null && String(proof_image).trim() !== '') {
    if (type !== 'joma' || !['bkash', 'nagad'].includes(validPaymentMethod(payment_method))) {
      return res.status(400).json({ error: 'পেমেন্টের ছবি শুধু বিকাশ/নগদ জমার সাথে দেওয়া যায়' });
    }
    try {
      proofName = saveProofImage(proof_image);
    } catch (e) {
      return res.status(400).json({ error: e.message || 'ছবি সংরক্ষণ করা যায়নি' });
    }
  }
  const { rows } = await pool.query(
    `INSERT INTO ledger(customer_id,type,amount,date,note,created_by,payment_method,proof_image)
     VALUES($1,$2,$3,$4,$5,$6,$7,$8) RETURNING *`,
    [customer_id, type, amt, date, note || '', req.user.id, validPaymentMethod(payment_method), proofName]);
  const named = await pool.query(
    `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id WHERE l.id=$1`,
    [rows[0].id]);
  res.status(201).json({ entry: entryJson(named.rows[0]) });
});

// জমা এন্ট্রির প্রমাণের ছবি — শুধু যার দেখার অধিকার আছে সে-ই পাবে।
app.get('/api/entries/:id/proof', auth, async (req, res) => {
  const { rows } = await pool.query('SELECT * FROM ledger WHERE id=$1', [req.params.id]);
  if (!rows.length) return res.status(404).json({ error: 'এন্ট্রি পাওয়া যায়নি' });
  const e = rows[0];
  if (!(await customerVisibleTo(req.user, e.customer_id))) {
    return res.status(403).json({ error: 'এই ছবি দেখার অধিকার নেই' });
  }
  if (!e.proof_image) return res.status(404).json({ error: 'এই এন্ট্রিতে ছবি নেই' });
  if (!/^[0-9a-f-]+\.(jpg|png)$/i.test(e.proof_image)) {
    return res.status(404).json({ error: 'ছবি পাওয়া যায়নি' });
  }
  const file = path.resolve(UPLOAD_DIR, e.proof_image);
  if (!file.startsWith(path.resolve(UPLOAD_DIR) + path.sep)) {
    return res.status(404).json({ error: 'ছবি পাওয়া যায়নি' });
  }
  res.sendFile(file, (err) => {
    if (err && !res.headersSent) res.status(404).json({ error: 'ছবি পাওয়া যায়নি' });
  });
});

app.put('/api/ledger/:id', auth, async (req, res) => {
  const { rows: cur } = await pool.query('SELECT * FROM ledger WHERE id=$1', [req.params.id]);
  if (!cur.length) return res.status(404).json({ error: 'এন্ট্রি পাওয়া যায়নি' });
  if (!(await assertCustomerAccess(req, res, cur[0].customer_id))) return;
  // কাস্টমার শুধু নিজের দেওয়া এন্ট্রি এডিট করতে পারে; দোকানদারের
  // দেওয়া এন্ট্রি শুধু দোকানদার (বা মালিক) বদলাতে পারে।
  // দোকানদার কাস্টমারের ভুল এন্ট্রিও এডিট করে সঠিক করতে পারে।
  if (req.user.role === 'customer' && cur[0].created_by !== req.user.id) {
    return res.status(403).json({ error: 'দোকানদারের দেওয়া এন্ট্রি শুধু দোকানদারই এডিট করতে পারেন' });
  }
  const { type, amount, date, note, payment_method } = req.body || {};
  const amt = amount === undefined ? cur[0].amount : Number(amount);
  if (type && !['baki', 'joma'].includes(type)) return res.status(400).json({ error: 'type বাকি বা জমা হতে হবে' });
  if (amount !== undefined && (!amt || amt <= 0)) return res.status(400).json({ error: 'সঠিক টাকার পরিমাণ দিন' });
  // payment_method না দিলে আগেরটাই থাকে; দিলে বৈধ মান বসে, অবৈধ মান এলে NULL হয়।
  const hasPm = payment_method !== undefined;
  const { rows } = await pool.query(
    `UPDATE ledger SET type=COALESCE($1,type), amount=$2, date=COALESCE($3,date),
       note=COALESCE($4,note),
       payment_method=CASE WHEN $6 THEN $5 ELSE payment_method END,
       updated_at=now() WHERE id=$7 RETURNING *`,
    [type || null, amt, date || null, note ?? null,
     hasPm ? validPaymentMethod(payment_method) : null, hasPm, req.params.id]);
  const named = await pool.query(
    `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id WHERE l.id=$1`,
    [rows[0].id]);
  res.json({ entry: entryJson(named.rows[0]) });
});

app.delete('/api/ledger/:id', auth, async (req, res) => {
  const { rows: cur } = await pool.query('SELECT * FROM ledger WHERE id=$1', [req.params.id]);
  if (!cur.length) return res.status(404).json({ error: 'এন্ট্রি পাওয়া যায়নি' });
  if (!(await assertCustomerAccess(req, res, cur[0].customer_id))) return;
  if (req.user.role === 'customer' && cur[0].created_by !== req.user.id) {
    return res.status(403).json({ error: 'দোকানদারের দেওয়া এন্ট্রি শুধু দোকানদারই মুছতে পারেন' });
  }
  await pool.query('DELETE FROM ledger WHERE id=$1', [req.params.id]);
  // প্রমাণের ছবি থাকলে ফাইলটাও মুছে দাও (না মুছলেও এন্ট্রি মোছা ঠিক থাকে)।
  if (cur[0].proof_image) {
    try { fs.unlinkSync(path.join(UPLOAD_DIR, cur[0].proof_image)); } catch (_) {}
  }
  res.json({ ok: true });
});

// ---------- খরচের খাতা (দোকানের নিজের খরচ) ----------
// শুধু দোকানদার (নিজেরটা) আর মালিক (সবারটা) দেখতে/বানাতে পারে;
// কাস্টমারের এখানে কোনো কাজ নেই।
app.get('/api/expenses', auth, async (req, res) => {
  if (req.user.role === 'customer') {
    return res.status(403).json({ error: 'খরচের খাতা শুধু দোকানদারের জন্য' });
  }
  const rows = req.user.role === 'root'
    ? (await pool.query(
        `SELECT * FROM expenses ORDER BY date DESC, created_at DESC`)).rows
    : (await pool.query(
        `SELECT * FROM expenses WHERE shopkeeper_id=$1 ORDER BY date DESC, created_at DESC`,
        [req.user.id])).rows;
  res.json({ expenses: rows.map(expenseJson) });
});

app.post('/api/expenses', auth, async (req, res) => {
  if (req.user.role === 'customer') {
    return res.status(403).json({ error: 'খরচের খাতা শুধু দোকানদারের জন্য' });
  }
  const { amount, note, category, date, shopkeeper_id } = req.body || {};
  const amt = Number(amount);
  if (!amt || amt <= 0) return res.status(400).json({ error: 'সঠিক টাকার পরিমাণ দিন' });
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(date || ''))) return res.status(400).json({ error: 'তারিখ YYYY-MM-DD হতে হবে' });
  // দোকানদারের খরচ তার নিজের নামেই; মালিক চাইলে অন্য দোকানদারের
  // নামে খরচ লিখতে পারে (বডিতে shopkeeper_id দিলে)।
  let ownerId = req.user.id;
  if (req.user.role === 'root' && shopkeeper_id) {
    const { rows: target } = await pool.query('SELECT id FROM users WHERE id=$1', [shopkeeper_id]);
    if (!target.length) return res.status(400).json({ error: 'দোকানদার খুঁজে পাওয়া যায়নি — সঠিক দোকানদার দিন' });
    ownerId = target[0].id;
  }
  const { rows } = await pool.query(
    `INSERT INTO expenses(shopkeeper_id,amount,note,category,date)
     VALUES($1,$2,$3,$4,$5) RETURNING *`,
    [ownerId, amt, note || '', category || '', date]);
  res.status(201).json({ expense: expenseJson(rows[0]) });
});

app.delete('/api/expenses/:id', auth, async (req, res) => {
  const { rows: cur } = await pool.query('SELECT * FROM expenses WHERE id=$1', [req.params.id]);
  if (!cur.length) return res.status(404).json({ error: 'খরচ পাওয়া যায়নি' });
  if (req.user.role !== 'root' && cur[0].shopkeeper_id !== req.user.id) {
    return res.status(403).json({ error: 'এই খরচ মোছার অধিকার নেই' });
  }
  await pool.query('DELETE FROM expenses WHERE id=$1', [req.params.id]);
  res.json({ ok: true });
});

// ---------- মালিক প্যানেল (root-only) ----------
// আজকের তারিখ Asia/Dhaka অনুযায়ী — সার্ভার UTC-তে চললেও "আজ" মানে ঢাকার আজ।
const dhakaToday = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Dhaka' });

app.get('/api/owner/stats', auth, requireRole('root'), async (req, res) => {
  const today = dhakaToday();
  const [shops, customers, totals, todayTotals, perShop] = await Promise.all([
    pool.query(`SELECT COUNT(*)::int AS n FROM users WHERE role='shopkeeper'`),
    pool.query(`SELECT COUNT(*)::int AS n FROM users WHERE role='customer'`),
    pool.query(
      `SELECT COALESCE(SUM(CASE WHEN type='baki' THEN amount ELSE 0 END),0) AS b,
              COALESCE(SUM(CASE WHEN type='joma' THEN amount ELSE 0 END),0) AS j FROM ledger`),
    pool.query(
      `SELECT COALESCE(SUM(CASE WHEN type='baki' THEN amount ELSE 0 END),0) AS b,
              COALESCE(SUM(CASE WHEN type='joma' THEN amount ELSE 0 END),0) AS j,
              COUNT(*)::int AS c FROM ledger WHERE date=$1`, [today]),
    pool.query(
      `SELECT u.id AS shopkeeper_id, u.name AS shopkeeper_name, u.shop_name,
              COUNT(DISTINCT c.id)::int AS customers,
              COALESCE(SUM(CASE WHEN l.type='baki' THEN l.amount ELSE 0 END),0) AS total_baki,
              COALESCE(SUM(CASE WHEN l.type='joma' THEN l.amount ELSE 0 END),0) AS total_joma
       FROM users u
       LEFT JOIN users c ON c.role='customer' AND c.shopkeeper_id=u.id
       LEFT JOIN ledger l ON l.customer_id=c.id
       WHERE u.role='shopkeeper'
       GROUP BY u.id, u.name, u.shop_name
       ORDER BY u.shop_name NULLS LAST, u.name`),
  ]);
  res.json({
    shopkeepers: shops.rows[0].n,
    customers: customers.rows[0].n,
    total_baki: Number(totals.rows[0].b),
    total_joma: Number(totals.rows[0].j),
    today: { baki: Number(todayTotals.rows[0].b), joma: Number(todayTotals.rows[0].j), count: todayTotals.rows[0].c },
    shops: perShop.rows.map(r => ({
      shopkeeper_id: r.shopkeeper_id, shopkeeper_name: r.shopkeeper_name,
      shop_name: r.shop_name, customers: r.customers,
      total_baki: Number(r.total_baki), total_joma: Number(r.total_joma),
    })),
  });
});

// সব ইউজার: লাস্ট এন্ট্রি, লাস্ট অ্যাকটিভ, বাকি, এন্ট্রি সংখ্যা, ব্লক অবস্থা।
// কাস্টমারের লাস্ট এন্ট্রি = তার customer_id-র MAX(created_at);
// দোকানদারের লাস্ট এন্ট্রি = তার দোকানের MAX(created_at)।
app.get('/api/owner/users', auth, requireRole('root'), async (req, res) => {
  const q = String(req.query.q || '').trim();
  const args = [];
  let where = '';
  if (q) { args.push('%' + q + '%'); where = `WHERE (u.name ILIKE $1 OR u.phone ILIKE $1)`; }
  const { rows } = await pool.query(
    `SELECT u.id, u.name, u.phone, u.role, u.shop_name, u.shopkeeper_id, u.created_at,
            u.last_active_at, u.is_blocked, u.app_version, u.google_connected, u.google_email,
            u.shop_code, s.shop_code AS sk_shop_code,
            u.is_verified, u.verified_at,
            (SELECT MAX(l.created_at) FROM ledger l WHERE l.customer_id = u.id) AS last_entry_cust,
            (SELECT MAX(l.created_at) FROM ledger l JOIN users c ON c.id = l.customer_id WHERE c.shopkeeper_id = u.id) AS last_entry_shop,
            (SELECT COUNT(*)::int FROM ledger l WHERE l.customer_id = u.id) AS entries_count,
            (SELECT COALESCE(SUM(CASE WHEN l.type='baki' THEN l.amount ELSE 0 END),0)
                    - COALESCE(SUM(CASE WHEN l.type='joma' THEN l.amount ELSE 0 END),0)
             FROM ledger l WHERE l.customer_id = u.id) AS balance
     FROM users u LEFT JOIN users s ON s.id = u.shopkeeper_id ${where} ORDER BY u.role, u.name`,
    args);
  // মালিক তালিকা খুললেই অটো ভেরিফাই যাচাই হয় — যোগ্য দোকানদার ব্যাজ পায়।
  for (const r of rows) {
    if (r.role === 'shopkeeper') await maybeAutoVerify(r);
  }
  res.json({ users: rows.map(r => {
    const lastEntry = r.role === 'shopkeeper' ? r.last_entry_shop : r.last_entry_cust;
    return {
      id: r.id, name: r.name, phone: r.phone, role: r.role,
      shop_name: r.shop_name, shopkeeper_id: r.shopkeeper_id,
      shop_code: r.shop_code || r.sk_shop_code || null,
      is_verified: !!r.is_verified,
      verified_at: r.verified_at ? r.verified_at.toISOString() : null,
      created_at: r.created_at ? r.created_at.toISOString() : null,
      last_active_at: r.last_active_at ? r.last_active_at.toISOString() : null,
      last_entry_at: lastEntry ? lastEntry.toISOString() : null,
      entries_count: r.entries_count, balance: Number(r.balance || 0),
      is_blocked: !!r.is_blocked,
      app_version: r.app_version || null,
      google_connected: !!r.google_connected,
      google_email: r.google_email || null,
    };
  }) });
});

// সব লেনদেন: দোকান/তারিখ/নাম-নম্বর ফিল্টার, নতুন প্রথমে, সর্বোচ্চ ৫০০টি।
app.get('/api/owner/entries', auth, requireRole('root'), async (req, res) => {
  const { shopkeeper_id, from, to, q } = req.query;
  const conds = [];
  const args = [];
  if (shopkeeper_id) { args.push(shopkeeper_id); conds.push(`c.shopkeeper_id = $${args.length}`); }
  if (/^\d{4}-\d{2}-\d{2}$/.test(String(from || ''))) { args.push(from); conds.push(`l.date >= $${args.length}`); }
  if (/^\d{4}-\d{2}-\d{2}$/.test(String(to || ''))) { args.push(to); conds.push(`l.date <= $${args.length}`); }
  if (q && String(q).trim()) { args.push('%' + String(q).trim() + '%'); conds.push(`(c.name ILIKE $${args.length} OR c.phone ILIKE $${args.length})`); }
  const where = conds.length ? 'WHERE ' + conds.join(' AND ') : '';
  const { rows } = await pool.query(
    `SELECT l.id, l.type, l.amount, l.date, l.note, l.payment_method, l.created_at,
            c.name AS customer_name, c.phone AS customer_phone,
            s.name AS shopkeeper_name, s.shop_name,
            cb.name AS created_by_name
     FROM ledger l
     JOIN users c ON c.id = l.customer_id
     LEFT JOIN users s ON s.id = c.shopkeeper_id
     LEFT JOIN users cb ON cb.id = l.created_by
     ${where}
     ORDER BY l.created_at DESC
     LIMIT 500`, args);
  res.json({ entries: rows.map(r => ({
    id: r.id, type: r.type, amount: Number(r.amount),
    date: r.date instanceof Date ? r.date.toISOString().slice(0, 10) : r.date,
    note: r.note || '', payment_method: r.payment_method || null,
    created_at: r.created_at ? r.created_at.toISOString() : null,
    customer_name: r.customer_name, customer_phone: r.customer_phone,
    shopkeeper_name: r.shopkeeper_name, shop_name: r.shop_name,
    created_by_name: r.created_by_name,
  })) });
});

// বকেয়া বেশি কাস্টমার: বাকি > ০, বেশি প্রথমে, সর্বোচ্চ ৫০ জন।
app.get('/api/owner/defaulters', auth, requireRole('root'), async (req, res) => {
  const { rows } = await pool.query(
    `SELECT u.id, u.name, u.phone, s.shop_name,
            COALESCE(SUM(CASE WHEN l.type='baki' THEN l.amount ELSE 0 END),0)
            - COALESCE(SUM(CASE WHEN l.type='joma' THEN l.amount ELSE 0 END),0) AS balance,
            MAX(l.created_at) AS last_entry_at
     FROM users u
     JOIN ledger l ON l.customer_id = u.id
     LEFT JOIN users s ON s.id = u.shopkeeper_id
     WHERE u.role='customer'
     GROUP BY u.id, u.name, u.phone, s.shop_name
     HAVING COALESCE(SUM(CASE WHEN l.type='baki' THEN l.amount ELSE 0 END),0)
            - COALESCE(SUM(CASE WHEN l.type='joma' THEN l.amount ELSE 0 END),0) > 0
     ORDER BY balance DESC
     LIMIT 50`);
  res.json({ defaulters: rows.map(r => ({
    id: r.id, name: r.name, phone: r.phone, shop_name: r.shop_name,
    balance: Number(r.balance),
    last_entry_at: r.last_entry_at ? r.last_entry_at.toISOString() : null,
  })) });
});

// অ্যাকাউন্ট বন্ধ/চালু: মালিকের অ্যাকাউন্ট বন্ধ করা যায় না, নিজেরটাও না।
app.put('/api/owner/users/:id/block', auth, requireRole('root'), async (req, res) => {
  const blocked = req.body?.blocked === true;
  const { rows } = await pool.query('SELECT * FROM users WHERE id=$1', [req.params.id]);
  if (!rows.length) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  const t = rows[0];
  if (t.role === 'root') return res.status(400).json({ error: 'মালিকের অ্যাকাউন্ট বন্ধ করা যায় না' });
  if (t.id === req.user.id) return res.status(400).json({ error: 'নিজের অ্যাকাউন্ট বন্ধ করা যায় না' });
  await pool.query('UPDATE users SET is_blocked=$1 WHERE id=$2', [blocked, req.params.id]);
  res.json({ ok: true, is_blocked: blocked });
});

// ভেরিফাইড ব্যাজ দেওয়া/তোলা (মালিকের সিদ্ধান্তই চূড়ান্ত):
// দিলে source='manual', তুলে নিলে source='revoked' — তখন অটোও আর
// ব্যাজ দেয় না। শুধু দোকানদারকে ভেরিফাই করা যায়।
app.put('/api/owner/users/:id/verify', auth, requireRole('root'), async (req, res) => {
  const verified = req.body?.verified === true;
  const { rows } = await pool.query('SELECT * FROM users WHERE id=$1', [req.params.id]);
  if (!rows.length) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  if (rows[0].role !== 'shopkeeper') return res.status(400).json({ error: 'শুধু দোকানদারকে ভেরিফাই করা যায়' });
  const upd = await pool.query(
    verified
      ? `UPDATE users SET is_verified=true, verified_at=now(), verified_source='manual' WHERE id=$1 RETURNING id`
      : `UPDATE users SET is_verified=false, verified_at=NULL, verified_source='revoked' WHERE id=$1 RETURNING id`,
    [req.params.id]);
  res.json({ user: userJson(await loadUser(upd.rows[0].id)) });
});

// মাসিক রিপোর্ট (সব দোকান): মোট বাকি/জমা/নিট/লেনদেন + দোকানভিত্তিক ভাগ।
app.get('/api/owner/report', auth, requireRole('root'), async (req, res) => {
  const m = String(req.query.month || '');
  if (!/^\d{4}-\d{2}$/.test(m)) return res.status(400).json({ error: 'মাস YYYY-MM হতে হবে' });
  const [y, mo] = m.split('-').map(Number);
  const from = `${m}-01`;
  const nextY = mo === 12 ? y + 1 : y;
  const nextM = mo === 12 ? 1 : mo + 1;
  const to = `${nextY}-${String(nextM).padStart(2, '0')}-01`;
  const totals = await pool.query(
    `SELECT COALESCE(SUM(CASE WHEN type='baki' THEN amount ELSE 0 END),0) AS b,
            COALESCE(SUM(CASE WHEN type='joma' THEN amount ELSE 0 END),0) AS j,
            COUNT(*)::int AS c FROM ledger WHERE date >= $1 AND date < $2`, [from, to]);
  const perShop = await pool.query(
    `SELECT s.id AS shopkeeper_id, s.name AS shopkeeper_name, s.shop_name,
            COALESCE(SUM(CASE WHEN l.type='baki' THEN l.amount ELSE 0 END),0) AS baki,
            COALESCE(SUM(CASE WHEN l.type='joma' THEN l.amount ELSE 0 END),0) AS joma,
            COUNT(l.id)::int AS count
     FROM ledger l JOIN users c ON c.id = l.customer_id
     LEFT JOIN users s ON s.id = c.shopkeeper_id
     WHERE l.date >= $1 AND l.date < $2
     GROUP BY s.id, s.name, s.shop_name
     ORDER BY baki DESC`, [from, to]);
  res.json({
    month: m,
    total_baki: Number(totals.rows[0].b),
    total_joma: Number(totals.rows[0].j),
    net: Number(totals.rows[0].b) - Number(totals.rows[0].j),
    count: totals.rows[0].c,
    shops: perShop.rows.map(r => ({
      shopkeeper_id: r.shopkeeper_id, shopkeeper_name: r.shopkeeper_name, shop_name: r.shop_name,
      total_baki: Number(r.baki), total_joma: Number(r.joma), count: r.count,
    })),
  });
});

// সব লেনদেনের CSV ডাউনলোড (BOM সহ — Excel-এ বাংলা ঠিক দেখায়)।
app.get('/api/owner/export', auth, requireRole('root'), async (req, res) => {
  if (req.query.format !== 'csv') return res.status(400).json({ error: 'format=csv দিন' });
  const { rows } = await pool.query(
    `SELECT l.date, l.type, l.amount, l.note, l.payment_method, l.created_at,
            c.name AS customer_name, c.phone AS customer_phone,
            s.shop_name
     FROM ledger l
     JOIN users c ON c.id = l.customer_id
     LEFT JOIN users s ON s.id = c.shopkeeper_id
     ORDER BY l.date DESC, l.created_at DESC`);
  const pm = { cash: 'ক্যাশ', bkash: 'বিকাশ', nagad: 'নগদ' };
  const cell = (v) => '"' + String(v ?? '').replace(/"/g, '""') + '"';
  const lines = ['তারিখ,দোকান,কাস্টমার,ফোন,ধরন,পরিমাণ,মাধ্যম,নোট'];
  for (const r of rows) {
    const d = r.date instanceof Date ? r.date.toISOString().slice(0, 10) : r.date;
    lines.push([d, r.shop_name || '', r.customer_name, r.customer_phone,
      r.type === 'baki' ? 'বাকি' : 'জমা', Number(r.amount),
      pm[r.payment_method] || '', r.note || ''].map(cell).join(','));
  }
  res.setHeader('Content-Type', 'text/csv; charset=utf-8');
  res.setHeader('Content-Disposition', `attachment; filename="hisab-ghor-ledger-${dhakaToday()}.csv"`);
  res.send('\uFEFF' + lines.join('\r\n'));
});

// ---------- মালিক: ডাটা ব্যাকআপ ডাউনলোড ----------
// পুরো ডাটা JSON ফাইল হিসেবে নামে (pin_hash ছাড়া — userJson-এ
// pin_hash কখনো থাকে না)। ফাইলনামে ঢাকার আজকের তারিখ।
app.get('/api/owner/backup', auth, requireRole('root'), async (req, res) => {
  const users = (await pool.query(
    `SELECT u.*, s.shop_code AS sk_shop_code FROM users u
     LEFT JOIN users s ON s.id = u.shopkeeper_id ORDER BY u.role, u.name`)).rows;
  const entries = (await pool.query(
    `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id ORDER BY l.date DESC, l.created_at DESC`)).rows;
  const expenses = (await pool.query(
    `SELECT * FROM expenses ORDER BY date DESC, created_at DESC`)).rows;
  const announcements = (await pool.query(
    `SELECT a.*, u.name AS created_by_name FROM announcements a LEFT JOIN users u ON u.id=a.created_by ORDER BY a.created_at DESC`)).rows;
  const data = {
    app: 'hisab-ghor',
    exported_at: new Date().toISOString(),
    users: users.map(userJson),
    entries: entries.map(entryJson),
    expenses: expenses.map(expenseJson),
    announcements: announcements.map(a => ({
      id: a.id, title: a.title, body: a.body || '',
      created_at: a.created_at ? a.created_at.toISOString() : null,
      created_by: a.created_by, created_by_name: a.created_by_name || null,
    })),
  };
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Content-Disposition', `attachment; filename="hisab-ghor-backup-${dhakaToday()}.json"`);
  res.send(JSON.stringify(data, null, 2));
});

// ---------- মালিক: লগইন ইতিহাস ----------
// নতুন লগইন আগে। user_id দিলে শুধু সেই ব্যবহারকারীর; limit 1–500 (ডিফল্ট 200)।
app.get('/api/owner/logins', auth, requireRole('root'), async (req, res) => {
  const limit = Math.min(500, Math.max(1, parseInt(String(req.query.limit || '200'), 10) || 200));
  const userId = String(req.query.user_id || '').trim();
  const args = [];
  let where = '';
  if (userId) { args.push(userId); where = 'WHERE ll.user_id = $1'; }
  args.push(limit);
  const { rows } = await pool.query(
    `SELECT ll.id, ll.user_id, ll.logged_at, ll.app_version,
            u.name, u.phone, u.role,
            COALESCE(u.shop_name, s.shop_name) AS shop_name
     FROM login_logs ll
     JOIN users u ON u.id = ll.user_id
     LEFT JOIN users s ON s.id = u.shopkeeper_id
     ${where}
     ORDER BY ll.logged_at DESC
     LIMIT $${args.length}`,
    args);
  res.json({ logins: rows.map(r => ({
    id: r.id, user_id: r.user_id,
    name: r.name, phone: r.phone, role: r.role, shop_name: r.shop_name || null,
    logged_at: r.logged_at ? r.logged_at.toISOString() : null,
    app_version: r.app_version || null,
  })) });
});

// ---------- মালিক: ঘোষণা ----------
// মালিক ঘোষণা দিলে সব অ্যাপের হোমে ব্যানার দেখায়। সর্বশেষ ৫টি
// অ্যাপে যায় (GET /api/announcements), প্যানেলে সবগুলো।
app.get('/api/announcements', auth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT a.*, u.name AS created_by_name FROM announcements a
     LEFT JOIN users u ON u.id=a.created_by ORDER BY a.created_at DESC LIMIT 5`);
  res.json({ announcements: rows.map(a => ({
    id: a.id, title: a.title, body: a.body || '',
    created_at: a.created_at ? a.created_at.toISOString() : null,
  })) });
});

app.get('/api/owner/announcements', auth, requireRole('root'), async (req, res) => {
  const { rows } = await pool.query(
    `SELECT a.*, u.name AS created_by_name FROM announcements a
     LEFT JOIN users u ON u.id=a.created_by ORDER BY a.created_at DESC`);
  res.json({ announcements: rows.map(a => ({
    id: a.id, title: a.title, body: a.body || '',
    created_at: a.created_at ? a.created_at.toISOString() : null,
    created_by: a.created_by, created_by_name: a.created_by_name || null,
  })) });
});

app.post('/api/owner/announcements', auth, requireRole('root'), async (req, res) => {
  const title = String(req.body?.title || '').trim();
  const body = String(req.body?.body || '').trim();
  if (!title) return res.status(400).json({ error: 'ঘোষণার শিরোনাম দিন' });
  if (title.length > 200) return res.status(400).json({ error: 'শিরোনাম ২০০ অক্ষরের বেশি হওয়া যাবে না' });
  if (body.length > 2000) return res.status(400).json({ error: 'লেখা ২০০০ অক্ষরের বেশি হওয়া যাবে না' });
  const { rows } = await pool.query(
    `INSERT INTO announcements(title, body, created_by) VALUES($1,$2,$3) RETURNING *`,
    [title, body, req.user.id]);
  const a = rows[0];
  res.status(201).json({ announcement: {
    id: a.id, title: a.title, body: a.body || '',
    created_at: a.created_at ? a.created_at.toISOString() : null,
    created_by: a.created_by,
  } });
});

app.delete('/api/owner/announcements/:id', auth, requireRole('root'), async (req, res) => {
  const r = await pool.query('DELETE FROM announcements WHERE id=$1', [req.params.id]);
  if (!r.rowCount) return res.status(404).json({ error: 'ঘোষণা পাওয়া যায়নি' });
  res.json({ ok: true });
});

// ---------- Dashboard / Backup ----------
app.get('/api/dashboard', auth, requireRole('root'), async (req, res) => {
  const c = await pool.query(`SELECT COUNT(*)::int AS n FROM users WHERE role='customer'`);
  const s = await pool.query(`SELECT COUNT(*)::int AS n FROM users WHERE role='shopkeeper'`);
  const t = await pool.query(
    `SELECT COALESCE(SUM(CASE WHEN type='baki' THEN amount ELSE 0 END),0) AS b,
            COALESCE(SUM(CASE WHEN type='joma' THEN amount ELSE 0 END),0) AS j FROM ledger`);
  res.json({
    total_customers: c.rows[0].n, total_shopkeepers: s.rows[0].n,
    total_baki: Number(t.rows[0].b), total_joma: Number(t.rows[0].j),
  });
});

// নিজের দেখার অধিকারের ডাটা এক্সপোর্ট — Drive ব্যাকআপের সার্ভার-উৎস।
app.get('/api/backup/export', auth, async (req, res) => {
  let users, entries;
  if (req.user.role === 'root') {
    users = (await pool.query('SELECT * FROM users ORDER BY role, name')).rows;
    entries = (await pool.query(
      `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id ORDER BY l.date DESC`)).rows;
  } else if (req.user.role === 'shopkeeper') {
    users = (await pool.query(
      `SELECT * FROM users WHERE id=$1 OR shopkeeper_id=$1 ORDER BY role, name`, [req.user.id])).rows;
    entries = (await pool.query(
      `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id
       WHERE u.shopkeeper_id=$1 ORDER BY l.date DESC`, [req.user.id])).rows;
  } else {
    users = (await pool.query('SELECT * FROM users WHERE id=$1', [req.user.id])).rows;
    entries = (await pool.query(
      `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id
       WHERE l.customer_id=$1 ORDER BY l.date DESC`, [req.user.id])).rows;
  }
  res.json({
    app: 'hisab-ghor', owner_phone: req.user.phone, owner_role: req.user.role,
    created_at: new Date().toISOString(),
    users: users.map(userJson), entries: entries.map(entryJson),
  });
});

app.post('/api/backup/import', auth, async (req, res) => {
  const entries = Array.isArray(req.body?.entries) ? req.body.entries : [];
  let imported = 0, skipped = 0;
  for (const e of entries) {
    const cid = e.customer_id;
    if (!cid || !(await customerVisibleTo(req.user, cid))) { skipped++; continue; }
    if (!['baki', 'joma'].includes(e.type) || !Number(e.amount) || !/^\d{4}-\d{2}-\d{2}$/.test(String(e.date || ''))) { skipped++; continue; }
    await pool.query(
      `INSERT INTO ledger(customer_id,type,amount,date,note,created_by)
       VALUES($1,$2,$3,$4,$5,$6)
       ON CONFLICT DO NOTHING`,
      [cid, e.type, Number(e.amount), e.date, e.note || '', req.user.id]);
    imported++;
  }
  res.json({ ok: true, imported, skipped });
});

// ---------- Errors / start ----------
app.use((err, req, res, next) => {
  console.error(err);
  res.status(500).json({ error: 'সার্ভার ত্রুটি' });
});

initDb().then(() => {
  app.listen(PORT, () => console.log(`হিসাব ঘর সার্ভার চলছে: http://localhost:${PORT}`));
}).catch((e) => {
  console.error('DB চালু হয়নি:', e.message);
  process.exit(1);
});
