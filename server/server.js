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
    -- একাধিক দোকান (v1.3.5): প্রতিটা দোকান/ব্রাঞ্চ/ব্যবসা আলাদা রো।
    -- নাম, ঠিকানা, কোড, ভেরিফাইড ব্যাজ, streak — সব দোকান-ভিত্তিক;
    -- এক দোকানের ব্যাজ অন্য দোকানে ছড়ায় না।
    CREATE TABLE IF NOT EXISTS shops (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      address TEXT,
      code TEXT UNIQUE NOT NULL,
      is_verified BOOLEAN NOT NULL DEFAULT FALSE,
      verified_at TIMESTAMPTZ,
      verified_source TEXT,
      usage_streak_start TIMESTAMPTZ DEFAULT now(),
      created_at TIMESTAMPTZ DEFAULT now()
    );
    CREATE INDEX IF NOT EXISTS idx_shops_owner ON shops(owner_id, created_at);
    -- কাস্টমার/কর্মচারী কোন দোকানের (shopkeeper_id আগের মতোই মালিক)।
    ALTER TABLE users ADD COLUMN IF NOT EXISTS shop_id UUID REFERENCES shops(id) ON DELETE SET NULL;
    -- কর্মচারী অনুমোদন: দোকানদার অনুমোদন না দিলে false থাকে,
    -- লগইন/ডাটা পায় না। বাকি সব রোলের জন্য ডিফল্ট true।
    ALTER TABLE users ADD COLUMN IF NOT EXISTS is_approved BOOLEAN NOT NULL DEFAULT TRUE;
    ALTER TABLE expenses ADD COLUMN IF NOT EXISTS shop_id UUID REFERENCES shops(id) ON DELETE SET NULL;
    ALTER TABLE ledger ADD COLUMN IF NOT EXISTS trx_id TEXT;
    -- কাস্টমারের জমা অনুরোধ (v1.3.5): কাস্টমার অনুরোধ পাঠায়,
    -- দোকানদার অনুমোদন করলেই জমা এন্ট্রি তৈরি হয়।
    CREATE TABLE IF NOT EXISTS joma_requests (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      customer_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      shop_id UUID NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      amount NUMERIC(12,2) NOT NULL CHECK (amount > 0),
      method TEXT NOT NULL DEFAULT 'cash',
      trx_id TEXT,
      proof_image TEXT,
      note TEXT DEFAULT '',
      status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
      ledger_entry_id UUID REFERENCES ledger(id) ON DELETE SET NULL,
      created_at TIMESTAMPTZ DEFAULT now(),
      decided_at TIMESTAMPTZ,
      decided_by UUID REFERENCES users(id) ON DELETE SET NULL
    );
    CREATE INDEX IF NOT EXISTS idx_joma_requests_shop ON joma_requests(shop_id, status, created_at DESC);
    CREATE INDEX IF NOT EXISTS idx_joma_requests_customer ON joma_requests(customer_id, created_at DESC);
    CREATE INDEX IF NOT EXISTS idx_users_shop ON users(shop_id);
    -- v1.3.8: মুছে ফেলা এন্ট্রি (soft delete) — মুছলে deleted_at বসে,
    -- "মুছে ফেলা" তালিকা থেকে ফেরত/স্থায়ী মুছা যায়। ব্যালেন্স/রিপোর্টে
    -- deleted_at থাকা এন্ট্রি গোনা হয় না; পুরনো অ্যাপেও দেখা যায় না
    -- (সার্ভার ফিল্টার করে)।
    ALTER TABLE ledger ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
    ALTER TABLE ledger ADD COLUMN IF NOT EXISTS deleted_by UUID REFERENCES users(id) ON DELETE SET NULL;
    -- v1.3.8: কাস্টমার আর্কাইভ — তালিকা থেকে সরে যায়, হিসাব থাকে।
    ALTER TABLE users ADD COLUMN IF NOT EXISTS is_archived BOOLEAN NOT NULL DEFAULT FALSE;
    -- v1.3.8: পিন রিসেট হলে পুরনো টোকেন অকার্যকর — টোকেনে tv
    -- (token version) থাকে; পিন বদলালে version বাড়ে। পুরনো
    -- টোকেনে tv নেই — সেগুলো তখনই মরবে যখন version ০ থেকে
    -- বেড়ে যাবে (অর্থাৎ পিন রিসেট হলেই), অকারণে নয়।
    ALTER TABLE users ADD COLUMN IF NOT EXISTS token_version INTEGER NOT NULL DEFAULT 0;
    -- v1.3.8: পিন রিকভারি কোড — হ্যাশ করে রাখা হয়, আসল কোড
    -- কোথাও থাকে না। মেয়াদ ১০ মিনিট, ভুল চেষ্টা সীমিত।
    CREATE TABLE IF NOT EXISTS pin_reset_codes (
      user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
      code_hash TEXT NOT NULL,
      expires_at TIMESTAMPTZ NOT NULL,
      attempts INTEGER NOT NULL DEFAULT 0,
      last_sent_at TIMESTAMPTZ NOT NULL DEFAULT now(),
      created_at TIMESTAMPTZ DEFAULT now()
    );
    -- v1.3.8: এন্ট্রি বদলানোর ইতিহাস — কে, কখন, আগের/নতুন মান।
    -- এন্ট্রি স্থায়ীভাবে মুছলেও ইতিহাস থাকে (entry_id শুধু মান,
    -- FK নয় — নাহলে স্থায়ী মোছায় ইতিহাসও মুছে যেত)।
    CREATE TABLE IF NOT EXISTS entry_history (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      entry_id UUID NOT NULL,
      customer_id UUID NOT NULL,
      shop_id UUID,
      action TEXT NOT NULL CHECK (action IN ('edit','delete','restore')),
      actor_id UUID REFERENCES users(id) ON DELETE SET NULL,
      actor_name TEXT,
      old_type TEXT, old_amount NUMERIC(12,2), old_note TEXT, old_date DATE,
      new_type TEXT, new_amount NUMERIC(12,2), new_note TEXT, new_date DATE,
      created_at TIMESTAMPTZ DEFAULT now()
    );
    CREATE INDEX IF NOT EXISTS idx_entry_history_entry ON entry_history(entry_id, created_at DESC);
    CREATE INDEX IF NOT EXISTS idx_entry_history_customer ON entry_history(customer_id, created_at DESC);
    -- v1.4.0: দোকানদারের নিজের নোট — শুধু নিজের অ্যাকাউন্টে,
    -- অন্য কেউ (মালিকও নয়) API দিয়ে দেখতে পায় না।
    CREATE TABLE IF NOT EXISTS user_notes (
      id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
      user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      body TEXT NOT NULL,
      created_at TIMESTAMPTZ DEFAULT now(),
      updated_at TIMESTAMPTZ DEFAULT now()
    );
    CREATE INDEX IF NOT EXISTS idx_user_notes_user ON user_notes(user_id, updated_at DESC);
  `);
  // role CHECK-এ 'employee' যোগ (কর্মচারী) — পুরনো constraint-এর
  // নাম যাই হোক, role নিয়ে থাকা CHECK খুঁজে বদলে দাও। ইতিমধ্যে
  // 'employee' থাকলে কিছু করো না (idempotent)।
  const { rows: roleChecks } = await pool.query(
    `SELECT conname, pg_get_constraintdef(oid) AS def FROM pg_constraint
     WHERE conrelid = 'users'::regclass AND contype = 'c'`);
  const roleCon = roleChecks.filter(r => /role/.test(r.def));
  if (!roleCon.some(r => r.def.includes('employee'))) {
    for (const r of roleCon) {
      await pool.query(`ALTER TABLE users DROP CONSTRAINT "${r.conname}"`);
    }
    await pool.query(
      `ALTER TABLE users ADD CONSTRAINT users_role_check
       CHECK (role IN ('root','shopkeeper','customer','employee'))`);
  }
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
  // একাধিক দোকানের মাইগ্রেশন (idempotent): যেসব দোকানদারের এখনো
  // কোনো shop রো নেই, তাদের বর্তমান দোকান (নাম/ঠিকানা/কোড/
  // ভেরিফাইড ব্যাজ/streak) দিয়ে প্রথম দোকান তৈরি হয়। বিদ্যমান
  // কোড (যেমন HG-3432) হুবহু থাকে — কাস্টমার রেজিস্ট্রেশনে আগের
  // মতোই কাজ করে। ব্যাজ শুধু প্রথম দোকানেই যায়।
  await pool.query(
    `INSERT INTO shops(owner_id, name, address, code, is_verified,
       verified_at, verified_source, usage_streak_start, created_at)
     SELECT u.id, COALESCE(u.shop_name, u.name), u.shop_address, u.shop_code,
       u.is_verified, u.verified_at, u.verified_source,
       COALESCE(u.usage_streak_start, u.created_at), u.created_at
     FROM users u
     WHERE u.role='shopkeeper' AND u.shop_code IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM shops s WHERE s.owner_id = u.id)`);
  // পুরনো কাস্টমাররা মালিকের প্রথম দোকানে যাবে (হিসাব একটাও বদলাবে না)।
  await pool.query(
    `UPDATE users c SET shop_id = (
       SELECT s.id FROM shops s WHERE s.owner_id = c.shopkeeper_id
       ORDER BY s.created_at, s.id LIMIT 1)
     WHERE c.role='customer' AND c.shop_id IS NULL AND c.shopkeeper_id IS NOT NULL`);
  // পুরনো খরচও প্রথম দোকানে।
  await pool.query(
    `UPDATE expenses e SET shop_id = (
       SELECT s.id FROM shops s WHERE s.owner_id = e.shopkeeper_id
       ORDER BY s.created_at, s.id LIMIT 1)
     WHERE e.shop_id IS NULL AND e.shopkeeper_id IS NOT NULL`);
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
// কোড users.shop_code (পুরনো আয়না) আর shops.code — দুই জায়গাতেই
// ইউনিক থাকতে হবে।
async function uniqueShopCode() {
  for (let i = 0; i < 20; i++) {
    const code = randomShopCode();
    const { rows } = await pool.query(
      `SELECT 1 FROM users WHERE shop_code=$1
       UNION ALL SELECT 1 FROM shops WHERE code=$1`, [code]);
    if (!rows.length) return code;
  }
  throw new Error('দোকান কোড বানানো যায়নি — আবার চেষ্টা করুন');
}

// ---------- দোকান (একাধিক দোকান/ব্রাঞ্চ/ব্যবসা) ----------
// প্রতিটা দোকানের হিসাব, কোড, ভেরিফাইড ব্যাজ সম্পূর্ণ আলাদা।
// users.shop_name/shop_address/shop_code/is_verified হলো প্রথম
// দোকানের আয়না (mirror) — পুরনো অ্যাপ আর প্যানেল আগের মতোই
// ওগুলো পড়ে; আসল তথ্য shops টেবিলে।
async function firstShopOf(ownerId) {
  const { rows } = await pool.query(
    `SELECT * FROM shops WHERE owner_id=$1 ORDER BY created_at, id LIMIT 1`,
    [ownerId]);
  return rows[0] || null;
}

async function shopById(shopId) {
  if (!shopId) return null;
  const { rows } = await pool.query('SELECT * FROM shops WHERE id=$1', [shopId]);
  return rows[0] || null;
}

// দোকান কোড দিয়ে দোকান — কাস্টমার/কর্মচারী রেজিস্ট্রেশনে লাগে।
// shops-এ না পেলে পুরনো users.shop_code দিয়ে মালিকের প্রথম দোকান
// (মাইগ্রেশনের আগের কোডও যেন কাজ করে)।
async function shopByCode(code) {
  const { rows } = await pool.query('SELECT * FROM shops WHERE code=$1', [code]);
  if (rows.length) return rows[0];
  const { rows: owners } = await pool.query(
    `SELECT id FROM users WHERE shop_code=$1 AND role='shopkeeper'`, [code]);
  if (!owners.length) return null;
  return firstShopOf(owners[0].id);
}

// দোকানদারের চলতি দোকান ঠিক করা: shop_id দিলে সেটা তার নিজের
// দোকান কি না যাচাই হয়; না দিলে প্রথম দোকান (পুরনো অ্যাপ দোকান
// বেছে পাঠায় না — তখন প্রথম দোকানই ধরা হয়, পুরনো অ্যাপ ভাঙে না)।
// ভুল/অন্যের shop_id দিলে null ফেরত (কলার 403/400 দেবে)।
async function resolveOwnerShop(ownerId, shopIdParam) {
  if (shopIdParam) {
    const shop = await shopById(String(shopIdParam));
    if (!shop || shop.owner_id !== ownerId) return null;
    return shop;
  }
  return firstShopOf(ownerId);
}

// প্রথম দোকানের তথ্য users-এর আয়না কলামে মিলিয়ে রাখো —
// পুরনো অ্যাপ/প্যানেল যেন আগের মতোই সঠিক নাম/কোড/ব্যাজ দেখে।
async function syncShopMirror(shop) {
  if (!shop) return;
  const first = await firstShopOf(shop.owner_id);
  if (!first || first.id !== shop.id) return;
  await pool.query(
    `UPDATE users SET shop_name=$1, shop_address=$2, shop_code=$3,
       is_verified=$4, verified_at=$5, verified_source=$6
     WHERE id=$7`,
    [shop.name, shop.address, shop.code, shop.is_verified,
     shop.verified_at, shop.verified_source, shop.owner_id]);
}

async function createShop(ownerId, { name, address = null }) {
  const code = await uniqueShopCode();
  const { rows } = await pool.query(
    `INSERT INTO shops(owner_id, name, address, code)
     VALUES($1,$2,$3,$4) RETURNING *`,
    [ownerId, name, address, code]);
  return rows[0];
}

const shopJson = (s) => ({
  id: s.id, owner_id: s.owner_id, name: s.name,
  address: s.address || null, code: s.code,
  is_verified: !!s.is_verified,
  verified_at: s.verified_at instanceof Date ? s.verified_at.toISOString() : (s.verified_at || null),
  usage_streak_start: s.usage_streak_start instanceof Date ? s.usage_streak_start.toISOString() : (s.usage_streak_start || null),
  created_at: s.created_at instanceof Date ? s.created_at.toISOString() : (s.created_at || null),
  ...(s.owner_name !== undefined ? { owner_name: s.owner_name } : {}),
  ...(s.owner_phone !== undefined ? { owner_phone: s.owner_phone } : {}),
  ...(s.customers !== undefined ? { customers: s.customers } : {}),
  ...(s.employees !== undefined ? { employees: s.employees } : {}),
  ...(s.total_baki !== undefined ? { total_baki: Number(s.total_baki) } : {}),
  ...(s.total_joma !== undefined ? { total_joma: Number(s.total_joma) } : {}),
});

// একজন ইউজারের পুরো রো — কাস্টমার/কর্মচারীর ক্ষেত্রে তার দোকানের
// কোডসহ (sk_shop_code)। userJson-এ shop_code এখান থেকেই আসে।
async function loadUser(id) {
  const { rows } = await pool.query(
    `SELECT u.*, COALESCE(sh.code, s.shop_code) AS sk_shop_code FROM users u
     LEFT JOIN users s ON s.id = u.shopkeeper_id
     LEFT JOIN shops sh ON sh.id = u.shop_id WHERE u.id=$1`, [id]);
  return rows[0] || null;
}

// অটো ভেরিফাই — টানা ব্যবহারের নিয়ম, এখন দোকান-ভিত্তিক:
// প্রতিটা দোকান নিজের streak নিজে গোনে (নতুন দোকান ভেরিফাইড
// ছাড়াই শুরু হয়, নিজের সময় নিজে গুনবে)। দোকান টানা ১৮০ দিন
// (৬ মাস) থাকলে ব্যাজ পায় (নীল টিক)। মালিক ৩০ দিনের বেশি লগইন
// না করলে সব দোকানের streak ভেঙে যায় (লগইনে আর auth
// middleware-এ last_active_at আপডেটের সময়) — মালিক অ্যাপই
// ব্যবহার করেননি, কোনো দোকানই ব্যবহৃত হয়নি।
// ব্যাজ একবার পেলে পার্মানেন্ট — অটো চেক আর কিছু করে না; শুধু
// মালিক (root) ম্যানুয়ালি তুলতে পারে। ব্যাজ তুলে নিলে
// (source='revoked') অটো আর দেয় না। এক দোকানের ব্যাজ অন্য
// দোকানে কোনোভাবেই ছড়ায় না।
async function maybeAutoVerifyShops(ownerId) {
  const { rows } = await pool.query(
    `UPDATE shops SET is_verified=true, verified_at=now(), verified_source='auto'
     WHERE owner_id=$1 AND NOT is_verified
       AND usage_streak_start IS NOT NULL
       AND usage_streak_start <= now() - interval '180 days'
       AND (verified_source IS NULL OR verified_source <> 'revoked')
       AND EXISTS (SELECT 1 FROM users u WHERE u.id=$1 AND NOT u.is_blocked)
     RETURNING *`, [ownerId]);
  for (const shop of rows) await syncShopMirror(shop);
  return rows;
}

// পুরনো ডাকার জায়গার জন্য (লগইন, প্যানেলের users তালিকা) —
// দোকানদারের সব দোকানে অটো-ভেরিফাই যাচাই, তারপর আয়না থেকে
// user অবজেক্টের ব্যাজের তথ্য তাজা করা।
async function maybeAutoVerify(user) {
  if (!user || user.role !== 'shopkeeper') return user;
  await maybeAutoVerifyShops(user.id);
  const first = await firstShopOf(user.id);
  if (first) {
    user.is_verified = first.is_verified;
    user.verified_at = first.verified_at;
    user.verified_source = first.verified_source;
  }
  return user;
}

const userJson = (u) => ({
  id: u.id, name: u.name, phone: u.phone, role: u.role,
  shopkeeper_id: u.shopkeeper_id, shop_name: u.shop_name,
  // কাস্টমার/কর্মচারী কোন দোকানের; দোকানদারের ক্ষেত্রে null
  // (তার দোকানের তালিকা /api/shops থেকে আসে)।
  shop_id: u.shop_id || null,
  // কর্মচারীর অনুমোদন অবস্থা (বাকি রোলে সবসময় true)।
  is_approved: u.is_approved !== false,
  // কাস্টমার আর্কাইভ করা আছে কি না (তালিকা থেকে সরে থাকে)।
  is_archived: !!u.is_archived,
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
  customer_phone: e.customer_phone || null,
  // কাস্টমার কোন দোকানের — অ্যাপের ক্যাশ দোকান অনুযায়ী আলাদা রাখতে।
  shop_id: e.shop_id || null,
  type: e.type, amount: Number(e.amount),
  date: e.date instanceof Date ? e.date.toISOString().slice(0, 10) : e.date,
  note: e.note || '', created_by: e.created_by,
  // কে এন্ট্রি দিয়েছে (মালিক/কর্মচারী/কাস্টমার) — মালিক দেখতে পায়।
  created_by_name: e.created_by_name || null,
  payment_method: e.payment_method || null,
  trx_id: e.trx_id || null,
  has_proof: !!e.proof_image,
  // মুছে ফেলা এন্ট্রি (soft delete) — শুধু "মুছে ফেলা" তালিকাতেই আসে।
  deleted_at: e.deleted_at instanceof Date ? e.deleted_at.toISOString() : (e.deleted_at || null),
});

// জমার মাধ্যম: শুধু এই তিনটি মানই গ্রহণযোগ্য — অন্য মান এলে NULL রাখা হয়।
const PAYMENT_METHODS = ['cash', 'bkash', 'nagad'];
const validPaymentMethod = (v) =>
  PAYMENT_METHODS.includes(v) ? v : null;

const expenseJson = (e) => ({
  id: e.id, shopkeeper_id: e.shopkeeper_id, shop_id: e.shop_id || null,
  amount: Number(e.amount),
  note: e.note || '', category: e.category || '',
  date: e.date instanceof Date ? e.date.toISOString().slice(0, 10) : e.date,
  created_at: e.created_at instanceof Date ? e.created_at.toISOString() : e.created_at,
});

// নিজের নোট — শুধু মালিক নিজেই পায়।
const noteJson = (n) => ({
  id: n.id, body: n.body,
  created_at: n.created_at instanceof Date ? n.created_at.toISOString() : (n.created_at || null),
  updated_at: n.updated_at instanceof Date ? n.updated_at.toISOString() : (n.updated_at || null),
});

// কাস্টমারের জমা অনুরোধ — কাস্টমার নিজের অবস্থা দেখে, দোকানদার
// অপেক্ষমাণ তালিকা দেখে অনুমোদন/বাতিল করে।
const jomaRequestJson = (r) => ({
  id: r.id, customer_id: r.customer_id,
  customer_name: r.customer_name || null,
  customer_phone: r.customer_phone || null,
  shop_id: r.shop_id, shop_name: r.shop_name || null,
  amount: Number(r.amount), method: r.method || 'cash',
  trx_id: r.trx_id || null, note: r.note || '',
  status: r.status, has_proof: !!r.proof_image,
  ledger_entry_id: r.ledger_entry_id || null,
  created_at: r.created_at instanceof Date ? r.created_at.toISOString() : (r.created_at || null),
  decided_at: r.decided_at instanceof Date ? r.decided_at.toISOString() : (r.decided_at || null),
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
      `SELECT id, phone, role, is_blocked, is_approved, shop_id,
              shopkeeper_id, last_active_at, token_version
       FROM users WHERE id=$1`,
      [payload.id]);
    if (!rows.length) return res.status(401).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
    const dbUser = rows[0];
    // পিন রিসেটের পর পুরনো টোকেন অকার্যকর: টোকেনের tv আর
    // DB-র token_version না মিললে সেশন শেষ। পুরনো অ্যাপের
    // টোকেনে tv নেই (০ ধরা হয়) — পিন রিসেট না হওয়া পর্যন্ত
    // version ০-ই থাকে, তাই পুরনো টোকেন অকারণে মরে না।
    if ((payload.tv || 0) !== (dbUser.token_version || 0)) {
      return res.status(401).json({ error: 'সেশন শেষ — আবার লগইন করুন' });
    }
    if (dbUser.is_blocked) return res.status(403).json({ error: 'অ্যাকাউন্ট বন্ধ আছে' });
    // কর্মচারী অনুমোদন না পেলে কোনো ডাটাই পাবে না।
    if (dbUser.role === 'employee' && !dbUser.is_approved) {
      return res.status(403).json({
        error: 'দোকানদার এখনো অনুমোদন দেননি — অনুমোদন পেলে লগইন করতে পারবেন',
      });
    }
    // role/দোকান টোকেন থেকে নয়, DB থেকে — অনুমোদন/বন্ধ/দোকান বদল
    // সাথে সাথে কার্যকর হয়, পুরনো টোকেন দিয়েও ফাঁকি দেওয়া যায় না।
    req.user = {
      id: dbUser.id, phone: dbUser.phone, role: dbUser.role,
      shop_id: dbUser.shop_id, shopkeeper_id: dbUser.shopkeeper_id,
    };
    // টানা ব্যবহারের streak: ৩০ দিনের বেশি না এলে streak ভেঙে যায় —
    // তখন থেকে আবার গোনা শুরু। দোকানদারের ক্ষেত্রে তার সব দোকানের
    // streak-ও আবার শুরু হয় (মালিক অ্যাপই ব্যবহার করেননি)।
    const lastActive = dbUser.last_active_at
      ? new Date(dbUser.last_active_at).getTime() : null;
    const streakBroken = lastActive === null ||
      lastActive < Date.now() - 30 * 24 * 60 * 60 * 1000;
    pool.query(
      `UPDATE users SET last_active_at = now(),
         usage_streak_start = CASE
           WHEN last_active_at IS NULL OR last_active_at < now() - interval '30 days'
           THEN now() ELSE usage_streak_start END
       WHERE id=$1
       AND (last_active_at IS NULL OR last_active_at < now() - interval '5 minutes')`,
      [payload.id]).then(() => {
        if (streakBroken && dbUser.role === 'shopkeeper') {
          return pool.query(
            'UPDATE shops SET usage_streak_start=now() WHERE owner_id=$1',
            [payload.id]);
        }
      }).catch(() => {});
    next();
  } catch (e) {
    return res.status(500).json({ error: 'সার্ভার ত্রুটি' });
  }
}

function requireRole(...roles) {
  return (req, res, next) =>
    roles.includes(req.user.role) ? next() : res.status(403).json({ error: 'এই কাজের অধিকার নেই' });
}

// টোকেন বানানো — tv (token version) সহ। পিন রিসেট হলে DB-তে
// version বাড়ে, তখন আগের সব টোকেন অকার্যকর হয়ে যায়।
const signToken = (user) => jwt.sign(
  { id: user.id, phone: user.phone, role: user.role, tv: user.token_version || 0 },
  JWT_SECRET, { expiresIn: '30d' });

// কাস্টমারটি কি এই ব্যবহারকারীর দেখার অধিকারে পড়ে?
// দোকানদার: নিজের সব দোকানের কাস্টমার। কর্মচারী: শুধু নিজের
// দোকানের কাস্টমার। কাস্টমার: শুধু নিজে।
async function customerVisibleTo(user, customerId) {
  if (user.role === 'root') return true;
  if (user.role === 'customer') return user.id === customerId;
  if (user.role === 'employee') {
    if (!user.shop_id) return false;
    const { rows } = await pool.query(
      'SELECT 1 FROM users WHERE id=$1 AND role=$2 AND shop_id=$3',
      [customerId, 'customer', user.shop_id]);
    return rows.length > 0;
  }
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

// ---------- মেসেজ পাঠানোর সেটিংস (শুধু মালিক) ----------
// পিন রিকভারির কোড পাঠানোর credential — মালিক ওয়েবসাইটের
// প্যানেলের সেটিংসে বসান। এগুলো settings টেবিলে থাকে, শুধু
// root টোকেনে পড়া/লেখা যায়; GET /api/config-এ কখনো যায় না,
// অ্যাপে কোনো চিহ্ন নেই, কোনো দোকানদার/কাস্টমার/কর্মচারী
// দেখতে পায় না।
const MSG_SETTING_KEYS = [
  'whatsapp_api_url', 'whatsapp_api_key',
  'mram_api_url', 'mram_api_key', 'mram_sender_id',
];

async function loadMsgSettings() {
  const { rows } = await pool.query(
    'SELECT key, value FROM settings WHERE key = ANY($1)', [MSG_SETTING_KEYS]);
  const out = {};
  for (const k of MSG_SETTING_KEYS) out[k] = '';
  for (const r of rows) out[r.key] = r.value || '';
  return out;
}

app.get('/api/owner/msg-settings', auth, requireRole('root'), async (req, res) => {
  res.json({ settings: await loadMsgSettings() });
});

app.put('/api/owner/msg-settings', auth, requireRole('root'), async (req, res) => {
  const body = req.body || {};
  for (const k of MSG_SETTING_KEYS) {
    if (body[k] === undefined) continue;
    const v = String(body[k] || '').trim().slice(0, 500);
    await pool.query(
      `INSERT INTO settings(key, value) VALUES ($1, $2)
       ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value`, [k, v]);
  }
  res.json({ ok: true, settings: await loadMsgSettings() });
});

// ---------- পিন রিকভারি (পিন ভুলে গেলে) ----------
// মোবাইল নম্বর দিলে ৬ অঙ্কের কোড যায়: আগে WhatsApp-এ চেষ্টা
// (primary), না গেলে MRAM bulk SMS-এ। টেমপ্লেট ইংরেজিতে।
// নিরাপত্তা: কোড হ্যাশ করে রাখা হয়, মেয়াদ ১০ মিনিট, ভুল
// চেষ্টা সর্বোচ্চ ৫ বার, একই নম্বরে ৬০ সেকেন্ডের মধ্যে আবার
// পাঠানো যায় না, নম্বর না থাকলেও একই উত্তর (অ্যাকাউন্ট আছে
// কি না বোঝা যায় না), পিন বদলালে পুরনো টোকেন অকার্যকর হয়।
const PIN_CODE_TTL_MS = 10 * 60 * 1000;
const PIN_CODE_COOLDOWN_MS = 60 * 1000;
const PIN_CODE_MAX_ATTEMPTS = 5;

// WhatsApp API-তে পাঠানোর চেষ্টা — URL + key সেট থাকলে POST
// {to, message} (Bearer key)। to = 8801XXXXXXXXX আকারে।
// সফল (2xx) হলে true; না হলে false (তখন SMS-এ যাবে)।
async function tryWhatsApp(cfg, phone, message) {
  if (!cfg.whatsapp_api_url || !cfg.whatsapp_api_key) return false;
  try {
    const to = '880' + phone.replace(/^0/, '');
    const r = await fetch(cfg.whatsapp_api_url, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ' + cfg.whatsapp_api_key,
      },
      body: JSON.stringify({ to, message }),
      signal: AbortSignal.timeout(10000),
    });
    return r.ok;
  } catch (_) {
    return false;
  }
}

// MRAM bulk SMS — আসল API (Karvio-তে চলমান সেটিং থেকে নেওয়া,
// ২০২৬-১২-১৩): GET https://sms.mram.com.bd/smsapi?api_key=
// {api_key}&type={sms_type}&contacts={number}&senderid=
// {sender_id}&msg={message}&label=transactional
// ইংরেজি বার্তায় type=text। URL প্যানেলের সেটিংসে বসানো থাকে,
// মালিক চাইলে বদলাতে পারেন; placeholder বসিয়ে GET হয়।
async function tryMramSms(cfg, phone, message) {
  if (!cfg.mram_api_url || !cfg.mram_api_key) return false;
  const sender = cfg.mram_sender_id || '';
  const num = '880' + phone.replace(/^0/, '');
  const url = cfg.mram_api_url;
  try {
    if (/\{(api_key|sender|sender_id|sms_type|number|message)\}/.test(url)) {
      const filled = url
        .replaceAll('{api_key}', encodeURIComponent(cfg.mram_api_key))
        .replaceAll('{sender_id}', encodeURIComponent(sender))
        .replaceAll('{sender}', encodeURIComponent(sender))
        .replaceAll('{sms_type}', 'text')
        .replaceAll('{number}', encodeURIComponent(num))
        .replaceAll('{message}', encodeURIComponent(message));
      const r = await fetch(filled, { signal: AbortSignal.timeout(10000) });
      return r.ok;
    }
    const sep = url.includes('?') ? '&' : '?';
    const qs = new URLSearchParams({
      api_key: cfg.mram_api_key, sender, number: num, message,
    }).toString();
    const r = await fetch(url + sep + qs, { signal: AbortSignal.timeout(10000) });
    if (r.ok) return true;
  } catch (_) { /* GET পথে হয়নি — POST চেষ্টা হবে */ }
  try {
    const r = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        api_key: cfg.mram_api_key, sender, number: num, message,
      }),
      signal: AbortSignal.timeout(10000),
    });
    return r.ok;
  } catch (_) {
    return false;
  }
}

// কোড পাঠানো: WhatsApp primary, না গেলে MRAM SMS।
// দুটোই সেট না থাকলে/না গেলে false — কোড ফাঁস হয় না।
async function sendPinCode(phone, code) {
  const cfg = await loadMsgSettings();
  const message =
    `Hisab Ghor: Your PIN reset code is ${code}. ` +
    'It is valid for 10 minutes. Do not share this code with anyone.';
  if (await tryWhatsApp(cfg, phone, message)) return true;
  return tryMramSms(cfg, phone, message);
}

app.post('/api/auth/forgot-pin', async (req, res) => {
  const phone = String(req.body?.phone || '').trim();
  // নম্বর থাকুক বা না থাকুক, উত্তর একই — অ্যাকাউন্ট আছে কি না
  // বাইরে থেকে বোঝা যাবে না।
  const generic = {
    ok: true,
    message: 'নম্বরটি ঠিক থাকলে কোড পাঠানো হয়েছে — WhatsApp বা SMS-এ দেখুন',
  };
  if (!/^01[3-9]\d{8}$/.test(phone)) return res.json(generic);
  try {
    const { rows } = await pool.query(
      'SELECT id, is_blocked FROM users WHERE phone=$1', [phone]);
    if (!rows.length || rows[0].is_blocked) return res.json(generic);
    const userId = rows[0].id;
    // কুলডাউন: একই নম্বরে ৬০ সেকেন্ডের মধ্যে আবার কোড নয়।
    const { rows: prev } = await pool.query(
      'SELECT last_sent_at FROM pin_reset_codes WHERE user_id=$1', [userId]);
    if (prev.length &&
        Date.now() - new Date(prev[0].last_sent_at).getTime() < PIN_CODE_COOLDOWN_MS) {
      return res.json(generic);
    }
    const code = String(crypto.randomInt(100000, 1000000));
    const hash = await bcrypt.hash(code, 10);
    await pool.query(
      `INSERT INTO pin_reset_codes(user_id, code_hash, expires_at, attempts, last_sent_at)
       VALUES($1,$2,$3,0,now())
       ON CONFLICT (user_id) DO UPDATE SET code_hash=EXCLUDED.code_hash,
         expires_at=EXCLUDED.expires_at, attempts=0, last_sent_at=now()`,
      [userId, hash, new Date(Date.now() + PIN_CODE_TTL_MS)]);
    // পাঠাতে না পারলেও একই সাধারণ উত্তর — কোড কখনো উত্তরে যায় না।
    await sendPinCode(phone, code).catch(() => false);
    return res.json(generic);
  } catch (_) {
    return res.json(generic);
  }
});

app.post('/api/auth/reset-pin-with-code', async (req, res) => {
  const phone = String(req.body?.phone || '').trim();
  const code = String(req.body?.code || '').trim();
  const newPin = String(req.body?.new_pin || '');
  if (!/^01[3-9]\d{8}$/.test(phone) || !/^\d{6}$/.test(code)) {
    return res.status(400).json({ error: 'মোবাইল নম্বর ও ৬ অঙ্কের কোড দিন' });
  }
  if (!/^\d{4}$/.test(newPin)) {
    return res.status(400).json({ error: 'নতুন পিন ৪ সংখ্যার হতে হবে' });
  }
  const { rows } = await pool.query('SELECT id FROM users WHERE phone=$1', [phone]);
  // নম্বর/কোড ভুল — একই বার্তা, কোনটা ভুল বোঝা যাবে না।
  const wrong = () => res.status(400).json({
    error: 'কোডটি সঠিক নয় বা মেয়াদ শেষ — আবার কোড নিয়ে চেষ্টা করুন',
  });
  if (!rows.length) return wrong();
  const userId = rows[0].id;
  const { rows: codes } = await pool.query(
    'SELECT * FROM pin_reset_codes WHERE user_id=$1', [userId]);
  if (!codes.length) return wrong();
  const row = codes[0];
  if (new Date(row.expires_at).getTime() < Date.now() ||
      row.attempts >= PIN_CODE_MAX_ATTEMPTS) {
    await pool.query('DELETE FROM pin_reset_codes WHERE user_id=$1', [userId]);
    return wrong();
  }
  const ok = await bcrypt.compare(code, row.code_hash);
  if (!ok) {
    await pool.query(
      'UPDATE pin_reset_codes SET attempts = attempts + 1 WHERE user_id=$1',
      [userId]);
    return wrong();
  }
  // কোড ঠিক — নতুন পিন বসাও, কোড মুছে দাও, পুরনো টোকেন বাতিল করো।
  const hash = await bcrypt.hash(newPin, 10);
  await pool.query(
    `UPDATE users SET pin_hash=$1, token_version = token_version + 1
     WHERE id=$2`, [hash, userId]);
  await pool.query('DELETE FROM pin_reset_codes WHERE user_id=$1', [userId]);
  res.json({ ok: true, message: 'পিন বদলে গেছে — নতুন পিন দিয়ে লগইন করুন' });
});

app.post('/api/auth/login', async (req, res) => {
  const { phone, pin } = req.body || {};
  if (!phone || !pin) return res.status(400).json({ error: 'মোবাইল নম্বর ও পিন দিন' });
  const { rows } = await pool.query(
    `SELECT u.*, COALESCE(sh.code, s.shop_code) AS sk_shop_code FROM users u
     LEFT JOIN users s ON s.id = u.shopkeeper_id
     LEFT JOIN shops sh ON sh.id = u.shop_id WHERE u.phone=$1`, [String(phone).trim()]);
  if (!rows.length) return res.status(401).json({ error: 'মোবাইল নম্বর বা পিন ভুল' });
  const ok = await bcrypt.compare(String(pin), rows[0].pin_hash);
  if (!ok) return res.status(401).json({ error: 'মোবাইল নম্বর বা পিন ভুল' });
  const user = rows[0];
  if (user.is_blocked) return res.status(403).json({ error: 'অ্যাকাউন্ট বন্ধ আছে' });
  // কর্মচারী অনুমোদন না পেলে লগইন হবে না — পরিষ্কার বার্তা।
  if (user.role === 'employee' && !user.is_approved) {
    return res.status(403).json({
      error: 'দোকানদার এখনো অনুমোদন দেননি — অনুমোদন পেলে লগইন করতে পারবেন',
    });
  }
  // লগইন নিজেই সক্রিয়তা — last_active_at এখন করো; ৩০ দিনের বেশি
  // না এলে streak ভেঙে যায়, তখন থেকে আবার গোনা শুরু (দোকানদারের
  // সব দোকানের streak-ও)।
  const streakBroken = !user.last_active_at ||
    new Date(user.last_active_at).getTime() < Date.now() - 30 * 24 * 60 * 60 * 1000;
  const streak = await pool.query(
    `UPDATE users SET last_active_at=now(),
       usage_streak_start = CASE
         WHEN last_active_at IS NULL OR last_active_at < now() - interval '30 days'
         THEN now() ELSE usage_streak_start END
     WHERE id=$1 RETURNING usage_streak_start`,
    [user.id]);
  if (streakBroken && user.role === 'shopkeeper') {
    await pool.query(
      'UPDATE shops SET usage_streak_start=now() WHERE owner_id=$1', [user.id]);
  }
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
  const token = signToken(user);
  res.json({ token, user: userJson(user) });
});

// ---------- নিজে নিজে অ্যাকাউন্ট (পাবলিক নিবন্ধন) ----------
// দোকানদার, কাস্টমার আর কর্মচারী অ্যাপ থেকেই নিজের অ্যাকাউন্ট
// খুলতে পারে। কাস্টমার/কর্মচারী দোকান কোড (HG-XXXX) দিয়ে সেই
// দোকানে যুক্ত হয় — কোনো পাবলিক দোকান-তালিকা নেই, তাই কেউ
// দোকানগুলো দেখতে পায় না। কর্মচারীর অ্যাকাউন্ট দোকানদার
// অনুমোদন না দিলে সক্রিয় হয় না (লগইন/ডাটা পায় না)।
// দোকানদার রেজিস্টার করলেই তার প্রথম দোকান অটো তৈরি হয়।
app.post('/api/auth/register', async (req, res) => {
  const { name, phone, pin, role, shop_name, shop_code } = req.body || {};
  if (!name || !phone || !pin) return res.status(400).json({ error: 'নাম, মোবাইল নম্বর ও পিন দিন' });
  const phoneStr = String(phone).trim();
  if (!/^01[3-9]\d{8}$/.test(phoneStr)) return res.status(400).json({ error: 'সঠিক ১১ সংখ্যার মোবাইল নম্বর দিন' });
  if (!/^\d{4}$/.test(String(pin))) return res.status(400).json({ error: '৪ সংখ্যার পিন দিন' });
  if (!['shopkeeper', 'customer', 'employee'].includes(role)) return res.status(400).json({ error: 'দোকানদার, কাস্টমার বা কর্মচারী বেছে নিন' });
  let shop = null; // কাস্টমার/কর্মচারী যে দোকানে যুক্ত হবে
  let shopName = null;
  if (role === 'shopkeeper') {
    if (!shop_name || !String(shop_name).trim()) return res.status(400).json({ error: 'দোকানের নাম দিন' });
    shopName = String(shop_name).trim();
  } else {
    if (!shop_code || !String(shop_code).trim()) return res.status(400).json({ error: 'দোকান কোড দিন' });
    const code = normalizeShopCode(shop_code);
    if (!code) return res.status(400).json({ error: 'দোকান কোডটি সঠিক নয় — দোকানদারের কাছ থেকে সঠিক কোড নিয়ে আবার চেষ্টা করুন' });
    shop = await shopByCode(code);
    if (!shop) return res.status(400).json({ error: 'দোকান কোডটি সঠিক নয় — দোকানদারের কাছ থেকে সঠিক কোড নিয়ে আবার চেষ্টা করুন' });
  }
  // অফলাইন সিঙ্ক (v1.4.0): নম্বর আগে থেকে থাকলে, আর সেই
  // অ্যাকাউন্ট একই দোকানের কাস্টমার হলে, নতুন অ্যাকাউন্ট না
  // বানিয়ে সেইটাই ফেরত যায় — অফলাইন এন্ট্রিগুলো সেখানেই
  // যাবে, ডাটা হারাবে না। অন্যের নম্বর হলে 409-ই থাকে।
  if (req.body?.offline_sync === true && role === 'customer') {
    const { rows: existing } = await pool.query(
      'SELECT * FROM users WHERE phone=$1', [String(phone).trim()]);
    if (existing.length) {
      const ex = existing[0];
      const sameShop = boundShop
        ? ex.shop_id === boundShop.id
        : ex.shopkeeper_id === ownerId;
      if (ex.role === 'customer' && ex.shopkeeper_id === ownerId && sameShop) {
        return res.json({ user: userJson(await loadUser(ex.id)), existing: true });
      }
      return res.status(409).json({
        error: 'এই মোবাইল নম্বরে অন্য অ্যাকাউন্ট আছে — অফলাইন কাস্টমার সার্ভারে ওঠেনি, নম্বর যাচাই করুন',
      });
    }
  }
  const client = await pool.connect();
  try {
    const hash = await bcrypt.hash(String(pin), 10);
    await client.query('BEGIN');
    let userId;
    if (role === 'shopkeeper') {
      const shopCode = await uniqueShopCode();
      const { rows } = await client.query(
        `INSERT INTO users(name,phone,pin_hash,role,shopkeeper_id,shop_name,shop_code)
         VALUES($1,$2,$3,$4,$5,$6,$7) RETURNING id`,
        [String(name).trim(), phoneStr, hash, role, null, shopName, shopCode]);
      userId = rows[0].id;
      // প্রথম দোকান — কোড users-এর আয়নার সাথেই মিলিয়ে।
      await client.query(
        `INSERT INTO shops(owner_id, name, code) VALUES($1,$2,$3)`,
        [userId, shopName, shopCode]);
    } else {
      const { rows } = await client.query(
        `INSERT INTO users(name,phone,pin_hash,role,shopkeeper_id,shop_id,is_approved)
         VALUES($1,$2,$3,$4,$5,$6,$7) RETURNING id`,
        [String(name).trim(), phoneStr, hash, role, shop.owner_id, shop.id,
         role !== 'employee']);
      userId = rows[0].id;
    }
    await client.query('COMMIT');
    const user = await loadUser(userId);
    const appVersion = String(req.body?.app_version || '').trim().slice(0, 20) || null;
    if (appVersion) {
      pool.query('UPDATE users SET app_version=$1 WHERE id=$2', [appVersion, user.id]).catch(() => {});
    }
    // কর্মচারী অনুমোদনের অপেক্ষায় — টোকেন দেওয়া হয় না, লগইনও
    // হবে না যতক্ষণ দোকানদার অনুমোদন না দেন।
    if (role === 'employee') {
      return res.status(201).json({
        pending_approval: true,
        message: 'অ্যাকাউন্ট তৈরি হয়েছে — দোকানদার অনুমোদন দিলে লগইন করতে পারবেন',
        user: userJson(user),
      });
    }
    pool.query('INSERT INTO login_logs(user_id, app_version) VALUES($1,$2)',
      [user.id, appVersion]).catch(() => {});
    const token = signToken(user);
    res.status(201).json({ token, user: userJson(user) });
  } catch (e) {
    await client.query('ROLLBACK').catch(() => {});
    if (e.code === '23505') return res.status(409).json({ error: 'এই মোবাইল নম্বরে অ্যাকাউন্ট আছে — লগইন করুন' });
    throw e;
  } finally {
    client.release();
  }
});

app.get('/api/me', auth, async (req, res) => {
  const user = await loadUser(req.user.id);
  if (!user) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  res.json({ user: userJson(user) });
});

// নিজের দোকানের তথ্য (PDF হেডার + দোকানের অবস্থার জন্য) —
// কোনো তালিকা নয়, শুধু নিজের দোকানটাই আসে। কাস্টমার/কর্মচারী:
// যে দোকানে বাঁধা সেইটা। দোকানদার: shop_id দিলে সেই দোকান,
// না দিলে প্রথম দোকান (পুরনো অ্যাপ)। ভেরিফাইড অবস্থা দোকান-ভিত্তিক।
app.get('/api/my-shop', auth, async (req, res) => {
  let shop = null;
  if (req.user.role === 'shopkeeper') {
    shop = await resolveOwnerShop(req.user.id, req.query.shop_id);
    if (!shop && req.query.shop_id) {
      return res.status(403).json({ error: 'এই দোকান আপনার নয়' });
    }
  } else if (req.user.shop_id) {
    shop = await shopById(req.user.shop_id);
  }
  if (!shop) return res.json({ shop: null });
  const { rows: owners } = await pool.query(
    'SELECT name, phone FROM users WHERE id=$1', [shop.owner_id]);
  const owner = owners[0] || {};
  res.json({
    shop: {
      id: shop.id, shop_id: shop.id,
      name: owner.name || shop.name, phone: owner.phone || null,
      shop_name: shop.name, shop_address: shop.address || null,
      code: shop.code, is_verified: !!shop.is_verified,
      verified_at: shop.verified_at ? shop.verified_at.toISOString() : null,
    },
  });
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
// দোকানদারের দোকানের নাম/ঠিকানা এখন দোকান-ভিত্তিক: বডিতে shop_id
// দিলে সেই দোকান, না দিলে প্রথম দোকান (পুরনো অ্যাপ)। কাস্টমার/
// কর্মচারী শুধু নিজের নাম আর ঠিকানা বদলাতে পারে (দোকানের ফিল্ড
// দিলে উপেক্ষা করা হয়)।
app.put('/api/auth/profile', auth, async (req, res) => {
  const { name, shop_name, shop_address, address, shop_id } = req.body || {};
  const { rows } = await pool.query('SELECT * FROM users WHERE id=$1', [req.user.id]);
  if (!rows.length) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  const cur = rows[0];
  let newName = cur.name;
  let newAddress = cur.address;
  if (name !== undefined) {
    if (!String(name).trim()) return res.status(400).json({ error: 'নাম খালি রাখা যাবে না' });
    newName = String(name).trim();
  }
  if (address !== undefined) newAddress = String(address).trim() || null;
  await pool.query(
    `UPDATE users SET name=$1, address=$2 WHERE id=$3`,
    [newName, newAddress, req.user.id]);
  if (cur.role === 'shopkeeper' &&
      (shop_name !== undefined || shop_address !== undefined)) {
    const shop = await resolveOwnerShop(req.user.id, shop_id);
    if (!shop) return res.status(403).json({ error: 'এই দোকান আপনার নয়' });
    const upd = await pool.query(
      `UPDATE shops SET name=COALESCE($1,name), address=CASE WHEN $3 THEN $2 ELSE address END
       WHERE id=$4 RETURNING *`,
      [shop_name !== undefined ? (String(shop_name).trim() || shop.name) : null,
       shop_address !== undefined ? (String(shop_address).trim() || null) : null,
       shop_address !== undefined, shop.id]);
    await syncShopMirror(upd.rows[0]);
  }
  res.json({ user: userJson(await loadUser(req.user.id)) });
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
// ছবি), নিজের দোকানদার (কাস্টমার দোকানদারের ছবি দেখে), নিজের
// দোকানের কর্মচারী (কাস্টমারের ছবি) বা কর্মচারীর মালিক, আর root।
async function photoVisibleTo(user, target) {
  if (user.role === 'root') return true;
  if (user.id === target.id) return true;
  if (target.role === 'customer') return customerVisibleTo(user, target.id);
  if (target.role === 'shopkeeper' &&
      (user.role === 'customer' || user.role === 'employee')) {
    const { rows } = await pool.query(
      'SELECT 1 FROM users WHERE id=$1 AND shopkeeper_id=$2',
      [user.id, target.id]);
    return rows.length > 0;
  }
  // দোকানদার নিজের কর্মচারীর ছবি দেখতে পারে।
  if (target.role === 'employee' && user.role === 'shopkeeper') {
    return target.shopkeeper_id === user.id;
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
// কাস্টমার/কর্মচারীর ক্ষেত্রে তার দোকানের কোডসহ (sk_shop_code)।
const usersWithShopCode = `
  SELECT u.*, COALESCE(sh.code, s.shop_code) AS sk_shop_code FROM users u
  LEFT JOIN users s ON s.id = u.shopkeeper_id
  LEFT JOIN shops sh ON sh.id = u.shop_id`;

// দোকানদারের চলতি দোকান (query shop_id, না দিলে প্রথম দোকান)।
// ভুল/অন্যের shop_id হলে {error} — কলার 403 দেবে।
async function ownerShopFromQuery(req) {
  const shop = await resolveOwnerShop(req.user.id, req.query.shop_id);
  if (!shop && req.query.shop_id) return { error: 'এই দোকান আপনার নয়' };
  return { shop };
}

app.get('/api/users', auth, async (req, res) => {
  // আর্কাইভ কাস্টমার সাধারণ তালিকায় আসে না (পুরনো অ্যাপেও নয়);
  // archived=1 দিলে শুধু আর্কাইভরাই আসে (নতুন অ্যাপের তালিকা)।
  const archivedOnly = req.query.archived === '1';
  const archCond = archivedOnly
    ? 'AND u.is_archived = TRUE' : 'AND u.is_archived = FALSE';
  let rows;
  if (req.user.role === 'root') {
    rows = (await pool.query(`${usersWithShopCode} ORDER BY u.role, u.name`)).rows;
  } else if (req.user.role === 'shopkeeper') {
    // চলতি দোকানের কাস্টমার + নিজে (পুরনো অ্যাপ: প্রথম দোকান)।
    const { shop, error } = await ownerShopFromQuery(req);
    if (error) return res.status(403).json({ error });
    rows = shop
      ? (await pool.query(
          `${usersWithShopCode} WHERE u.id=$1 OR (u.role='customer' AND u.shop_id=$2 ${archCond})
           ORDER BY u.role, u.name`, [req.user.id, shop.id])).rows
      : (await pool.query(
          `${usersWithShopCode} WHERE u.id=$1 ORDER BY u.role, u.name`, [req.user.id])).rows;
  } else if (req.user.role === 'employee') {
    // নিজে + নিজের দোকানের কাস্টমার (অফলাইন ক্যাশের জন্য)।
    rows = (await pool.query(
      `${usersWithShopCode} WHERE u.id=$1 OR (u.role='customer' AND u.shop_id=$2 ${archCond})
       ORDER BY u.role, u.name`, [req.user.id, req.user.shop_id])).rows;
  } else {
    rows = (await pool.query(`${usersWithShopCode} WHERE u.id=$1`, [req.user.id])).rows;
  }
  res.json({ users: rows.map(userJson) });
});

app.get('/api/customers', auth, async (req, res) => {
  // আর্কাইভ কাস্টমার সাধারণ তালিকায় নয়; archived=1 দিলে শুধু তারাই।
  const archCond = req.query.archived === '1'
    ? 'AND u.is_archived = TRUE' : 'AND u.is_archived = FALSE';
  let rows;
  if (req.user.role === 'root') {
    rows = (await pool.query(`${usersWithShopCode} WHERE u.role='customer' ORDER BY u.name`)).rows;
  } else if (req.user.role === 'shopkeeper') {
    const { shop, error } = await ownerShopFromQuery(req);
    if (error) return res.status(403).json({ error });
    rows = shop
      ? (await pool.query(
          `${usersWithShopCode} WHERE u.role='customer' AND u.shop_id=$1 ${archCond} ORDER BY u.name`,
          [shop.id])).rows
      : [];
  } else if (req.user.role === 'employee') {
    rows = (await pool.query(
      `${usersWithShopCode} WHERE u.role='customer' AND u.shop_id=$1 ${archCond} ORDER BY u.name`,
      [req.user.shop_id])).rows;
  } else {
    rows = (await pool.query(`${usersWithShopCode} WHERE u.id=$1`, [req.user.id])).rows;
  }
  res.json({ customers: rows.map(userJson) });
});

// কাস্টমার আর্কাইভ/ফেরত — শুধু দোকানদার (নিজের কাস্টমার) বা root।
// আর্কাইভ হলে তালিকা থেকে সরে যায়, হিসাব/ডাটা সব থাকে; ফেরত
// আনলে আগের মতোই তালিকায় আসে। বাকি থাকলেও আর্কাইভ করা যায় —
// অ্যাপ সতর্কবার্তা দেখায়, সার্ভার বাধা দেয় না।
app.put('/api/customers/:id/archive', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const archived = req.body?.archived === true;
  const { rows: target } = await pool.query(
    `SELECT * FROM users WHERE id=$1 AND role='customer'`, [req.params.id]);
  if (!target.length) return res.status(404).json({ error: 'কাস্টমার পাওয়া যায়নি' });
  if (req.user.role !== 'root' && target[0].shopkeeper_id !== req.user.id) {
    return res.status(403).json({ error: 'এই কাস্টমার আপনার দোকানের নয়' });
  }
  await pool.query('UPDATE users SET is_archived=$1 WHERE id=$2',
    [archived, req.params.id]);
  res.json({ user: userJson(await loadUser(req.params.id)) });
});

app.post('/api/users', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const { name, phone, pin, role, shopkeeper_id, shop_name, shop_id } = req.body || {};
  if (!name || !phone || !pin) return res.status(400).json({ error: 'নাম, মোবাইল নম্বর ও পিন দিন' });
  if (req.user.role === 'shopkeeper' && role !== 'customer') {
    return res.status(403).json({ error: 'দোকানদার শুধু কাস্টমার বানাতে পারেন' });
  }
  if (!['root', 'shopkeeper', 'customer', 'employee'].includes(role)) {
    return res.status(400).json({ error: 'ভুল role' });
  }
  // কাস্টমার/কর্মচারী কোন দোকানে যাবে: shop_id দিলে যাচাই করে,
  // না দিলে মালিকের প্রথম দোকান (পুরনো অ্যাপ)।
  let ownerId = null;
  let boundShop = null;
  if (role === 'customer' || role === 'employee') {
    ownerId = req.user.role === 'shopkeeper' ? req.user.id : (shopkeeper_id || null);
    if (shop_id) {
      boundShop = await shopById(String(shop_id));
      if (!boundShop) return res.status(400).json({ error: 'দোকান খুঁজে পাওয়া যায়নি' });
      if (req.user.role === 'shopkeeper' && boundShop.owner_id !== req.user.id) {
        return res.status(403).json({ error: 'এই দোকান আপনার নয়' });
      }
      ownerId = boundShop.owner_id;
    } else if (ownerId) {
      boundShop = await firstShopOf(ownerId);
    }
  }
  // অফলাইন সিঙ্ক (v1.4.0): নম্বর আগে থেকে থাকলে, আর সেই
  // অ্যাকাউন্ট একই দোকানের কাস্টমার হলে, নতুন অ্যাকাউন্ট না
  // বানিয়ে সেইটাই ফেরত যায় — অফলাইন এন্ট্রিগুলো সেখানেই
  // যাবে, ডাটা হারাবে না। অন্যের নম্বর হলে 409-ই থাকে।
  if (req.body?.offline_sync === true && role === 'customer') {
    const { rows: existing } = await pool.query(
      'SELECT * FROM users WHERE phone=$1', [String(phone).trim()]);
    if (existing.length) {
      const ex = existing[0];
      const sameShop = boundShop
        ? ex.shop_id === boundShop.id
        : ex.shopkeeper_id === ownerId;
      if (ex.role === 'customer' && ex.shopkeeper_id === ownerId && sameShop) {
        return res.json({ user: userJson(await loadUser(ex.id)), existing: true });
      }
      return res.status(409).json({
        error: 'এই মোবাইল নম্বরে অন্য অ্যাকাউন্ট আছে — অফলাইন কাস্টমার সার্ভারে ওঠেনি, নম্বর যাচাই করুন',
      });
    }
  }
  const client = await pool.connect();
  try {
    const hash = await bcrypt.hash(String(pin), 10);
    await client.query('BEGIN');
    let newId;
    if (role === 'shopkeeper') {
      const shopCode = await uniqueShopCode();
      const sName = shop_name || name;
      const { rows } = await client.query(
        `INSERT INTO users(name,phone,pin_hash,role,shopkeeper_id,shop_name,shop_code)
         VALUES($1,$2,$3,$4,$5,$6,$7) RETURNING id`,
        [name, String(phone).trim(), hash, role, null, sName, shopCode]);
      newId = rows[0].id;
      await client.query(
        `INSERT INTO shops(owner_id, name, code) VALUES($1,$2,$3)`,
        [newId, sName, shopCode]);
    } else {
      const { rows } = await client.query(
        `INSERT INTO users(name,phone,pin_hash,role,shopkeeper_id,shop_id,shop_name,is_approved)
         VALUES($1,$2,$3,$4,$5,$6,$7,$8) RETURNING id`,
        [name, String(phone).trim(), hash, role, ownerId,
         boundShop ? boundShop.id : null, shop_name || null,
         // এখানে কর্মচারী বানালে মালিক নিজেই বানাচ্ছেন — অনুমোদিতই থাকবে।
         // নিজে রেজিস্টার করা কর্মচারীর অনুমোদন লাগে (register রুটে)।
         true]);
      newId = rows[0].id;
    }
    await client.query('COMMIT');
    res.status(201).json({ user: userJson(await loadUser(newId)) });
  } catch (e) {
    await client.query('ROLLBACK').catch(() => {});
    if (e.code === '23505') return res.status(409).json({ error: 'এই মোবাইল নম্বরে অ্যাকাউন্ট আছে' });
    throw e;
  } finally {
    client.release();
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
  const cleanPhone = phone ? String(phone).trim() : null;
  if (cleanPhone && !/^01[3-9]\d{8}$/.test(cleanPhone)) {
    return res.status(400).json({ error: 'ঠিকঠাক মোবাইল নম্বর দিন (01 দিয়ে শুরু, ১১ সংখ্যা)' });
  }
  try {
    const { rows } = await pool.query(
      `UPDATE users SET name=COALESCE($1,name), phone=COALESCE($2,phone) WHERE id=$3 RETURNING id`,
      [name || null, cleanPhone, req.params.id]);
    res.json({ user: userJson(await loadUser(rows[0].id)) });
  } catch (e) {
    if (e.code === '23505') return res.status(409).json({ error: 'এই মোবাইল নম্বরে অ্যাকাউন্ট আছে' });
    throw e;
  }
});

// কাস্টমারের নম্বর বদলানো (v1.4.0) — শুধু দোকানদার (নিজের
// কাস্টমার) বা root। পুরনো হিসাব সব নতুন নম্বরেই থাকে
// (হিসাব অ্যাকাউন্টের সাথে বাঁধা, নম্বরের সাথে নয়)।
// নতুন নম্বর অন্য কারো হলে বাধা। নম্বর বদলালে কাস্টমারের
// পুরনো টোকেন অকার্যকর — নতুন নম্বরে আবার লগইন করতে হবে।
app.put('/api/customers/:id/phone', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const phone = String(req.body?.phone || '').trim();
  if (!/^01[3-9]\d{8}$/.test(phone)) {
    return res.status(400).json({ error: 'ঠিকঠাক মোবাইল নম্বর দিন (01 দিয়ে শুরু, ১১ সংখ্যা)' });
  }
  const { rows: target } = await pool.query(
    `SELECT * FROM users WHERE id=$1 AND role='customer'`, [req.params.id]);
  if (!target.length) return res.status(404).json({ error: 'কাস্টমার পাওয়া যায়নি' });
  if (req.user.role !== 'root' && target[0].shopkeeper_id !== req.user.id) {
    return res.status(403).json({ error: 'এই কাস্টমার আপনার দোকানের নয়' });
  }
  if (target[0].phone === phone) {
    return res.json({ user: userJson(await loadUser(req.params.id)) });
  }
  try {
    await pool.query(
      'UPDATE users SET phone=$1, token_version = token_version + 1 WHERE id=$2',
      [phone, req.params.id]);
  } catch (e) {
    if (e.code === '23505') {
      return res.status(409).json({ error: 'এই মোবাইল নম্বরে অন্য অ্যাকাউন্ট আছে — নম্বর বদলানো যায়নি' });
    }
    throw e;
  }
  res.json({ user: userJson(await loadUser(req.params.id)) });
});

// ---------- আমার নোট (v1.4.0) ----------
// শুধু নিজের নোট — প্রতিটা রুটে user_id = নিজের id বাধ্যতামূলক,
// অন্যের নোট দেখা/বদলানো/মোছার কোনো পথ নেই।
app.get('/api/notes', auth, async (req, res) => {
  const { rows } = await pool.query(
    'SELECT * FROM user_notes WHERE user_id=$1 ORDER BY updated_at DESC, created_at DESC',
    [req.user.id]);
  res.json({ notes: rows.map(noteJson) });
});

app.post('/api/notes', auth, async (req, res) => {
  const body = String(req.body?.body || '').trim();
  if (!body) return res.status(400).json({ error: 'নোট লিখুন' });
  if (body.length > 5000) return res.status(400).json({ error: 'নোট অনেক বড়' });
  const { rows } = await pool.query(
    'INSERT INTO user_notes(user_id, body) VALUES($1,$2) RETURNING *',
    [req.user.id, body]);
  res.status(201).json({ note: noteJson(rows[0]) });
});

app.put('/api/notes/:id', auth, async (req, res) => {
  const body = String(req.body?.body || '').trim();
  if (!body) return res.status(400).json({ error: 'নোট লিখুন' });
  if (body.length > 5000) return res.status(400).json({ error: 'নোট অনেক বড়' });
  const { rows } = await pool.query(
    'UPDATE user_notes SET body=$1, updated_at=now() WHERE id=$2 AND user_id=$3 RETURNING *',
    [body, req.params.id, req.user.id]);
  if (!rows.length) return res.status(404).json({ error: 'নোট পাওয়া যায়নি' });
  res.json({ note: noteJson(rows[0]) });
});

app.delete('/api/notes/:id', auth, async (req, res) => {
  const r = await pool.query(
    'DELETE FROM user_notes WHERE id=$1 AND user_id=$2',
    [req.params.id, req.user.id]);
  if (!r.rowCount) return res.status(404).json({ error: 'নোট পাওয়া যায়নি' });
  res.json({ ok: true });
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
  // অন্যের পিন রিসেট — তার পুরনো টোকেনও অকার্যকর হয়ে যাবে।
  await pool.query(
    'UPDATE users SET pin_hash=$1, token_version = token_version + 1 WHERE id=$2',
    [hash, req.params.id]);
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

// লেজার সিলেক্ট — কাস্টমারের নাম, দোকান, আর কে এন্ট্রি দিয়েছে।
const ledgerSelect = `
  SELECT l.*, u.name AS customer_name, u.phone AS customer_phone,
         u.shop_id AS shop_id,
         cb.name AS created_by_name
  FROM ledger l JOIN users u ON u.id=l.customer_id
  LEFT JOIN users cb ON cb.id=l.created_by`;

// এন্ট্রি খোঁজার শর্ত (?q=) — নাম, নম্বর, অঙ্ক, নোট, তারিখ, TrxID।
// বাংলা অঙ্ক লাতিনে বদলে মেলানো হয় (৫০০ লিখলেও 500 আসবে)।
// q না থাকলে কোনো শর্ত যোগ হয় না — পুরনো অ্যাপ আগের মতোই চলে।
const BN_DIGITS = '০১২৩৪৫৬৭৮৯';
function ledgerSearchClause(rawQ, startIndex) {
  const q = String(rawQ || '')
    .replace(/[০-৯]/g, (d) => String(BN_DIGITS.indexOf(d)))
    .replace(/,/g, '')
    .trim()
    .toLowerCase();
  if (!q) return { clause: '', args: [] };
  const like = '%' + q.replace(/[%_\\]/g, '\\$&') + '%';
  const i = startIndex;
  let clause = ` AND (u.name ILIKE $${i} OR u.phone ILIKE $${i}
    OR COALESCE(l.note,'') ILIKE $${i} OR COALESCE(l.trx_id,'') ILIKE $${i}
    OR l.amount::text LIKE $${i}
    OR to_char(l.date,'YYYY-MM-DD') LIKE $${i}
    OR to_char(l.date,'DD/MM/YYYY') LIKE $${i}`;
  if (q === 'baki' || q === 'বাকি') clause += ` OR l.type='baki'`;
  if (q === 'joma' || q === 'জমা') clause += ` OR l.type='joma'`;
  clause += ')';
  return { clause, args: [like] };
}

app.get('/api/ledger', auth, async (req, res) => {
  const customerId = req.query.customer_id;
  // মুছে ফেলা এন্ট্রি (soft delete) সাধারণ তালিকায় আসে না —
  // পুরনো অ্যাপেও নয়। deleted=1 দিলে শুধু মুছে ফেলাগুলোই আসে
  // ("মুছে ফেলা এন্ট্রি" তালিকার জন্য, অধিকার আগের নিয়মেই)।
  const delCond = req.query.deleted === '1'
    ? 'l.deleted_at IS NOT NULL' : 'l.deleted_at IS NULL';
  const search = (n) => ledgerSearchClause(req.query.q, n);
  const limit = req.query.q ? ' LIMIT 200' : '';
  let rows;
  if (req.user.role === 'root') {
    if (customerId) {
      const s = search(2);
      rows = (await pool.query(
        `${ledgerSelect} WHERE l.customer_id=$1 AND ${delCond}${s.clause} ORDER BY l.date DESC, l.created_at DESC${limit}`,
        [customerId, ...s.args])).rows;
    } else {
      const s = search(1);
      rows = (await pool.query(
        `${ledgerSelect} WHERE ${delCond}${s.clause} ORDER BY l.date DESC, l.created_at DESC${limit}`,
        s.args)).rows;
    }
  } else if (req.user.role === 'shopkeeper' || req.user.role === 'employee') {
    if (customerId) {
      if (!(await customerVisibleTo(req.user, customerId))) {
        return res.status(403).json({ error: 'এই কাস্টমারের ডাটা দেখার অধিকার নেই' });
      }
      const s = search(2);
      rows = (await pool.query(
        `${ledgerSelect} WHERE l.customer_id=$1 AND ${delCond}${s.clause} ORDER BY l.date DESC${limit}`,
        [customerId, ...s.args])).rows;
    } else if (req.user.role === 'employee') {
      // কর্মচারী: শুধু নিজের দোকানের এন্ট্রি।
      const s = search(2);
      rows = (await pool.query(
        `${ledgerSelect} WHERE u.shop_id=$1 AND ${delCond}${s.clause} ORDER BY l.date DESC${limit}`,
        [req.user.shop_id, ...s.args])).rows;
    } else {
      // দোকানদার: চলতি দোকানের এন্ট্রি (পুরনো অ্যাপ: প্রথম দোকান)।
      const { shop, error } = await ownerShopFromQuery(req);
      if (error) return res.status(403).json({ error });
      const s = search(2);
      rows = shop
        ? (await pool.query(
            `${ledgerSelect} WHERE u.shop_id=$1 AND ${delCond}${s.clause} ORDER BY l.date DESC${limit}`,
            [shop.id, ...s.args])).rows
        : [];
    }
  } else {
    // কাস্টমার: অন্যের customer_id চাইলেও 403 — শুধু নিজেরটাই।
    if (customerId && customerId !== req.user.id) {
      return res.status(403).json({ error: 'এই কাস্টমারের ডাটা দেখার অধিকার নেই' });
    }
    const s = search(2);
    rows = (await pool.query(
      `${ledgerSelect} WHERE l.customer_id=$1 AND ${delCond}${s.clause} ORDER BY l.date DESC${limit}`,
      [req.user.id, ...s.args])).rows;
  }
  res.json({ entries: rows.map(entryJson) });
});

app.get('/api/ledger/totals', auth, async (req, res) => {
  const customerId = req.query.customer_id || (req.user.role === 'customer' ? req.user.id : null);
  if (customerId && !(await assertCustomerAccess(req, res, customerId))) return;
  let q, args;
  // মুছে ফেলা এন্ট্রি ব্যালেন্সে গোনা হয় না।
  if (customerId) { q = 'WHERE customer_id=$1 AND deleted_at IS NULL'; args = [customerId]; }
  else if (req.user.role === 'employee') {
    q = 'WHERE deleted_at IS NULL AND customer_id IN (SELECT id FROM users WHERE shop_id=$1)';
    args = [req.user.shop_id];
  } else if (req.user.role === 'shopkeeper') {
    const { shop, error } = await ownerShopFromQuery(req);
    if (error) return res.status(403).json({ error });
    q = 'WHERE deleted_at IS NULL AND customer_id IN (SELECT id FROM users WHERE shop_id=$1)';
    args = [shop ? shop.id : null];
  } else { q = 'WHERE deleted_at IS NULL'; args = []; }
  const { rows } = await pool.query(
    `SELECT COALESCE(SUM(CASE WHEN type='baki' THEN amount ELSE 0 END),0) AS total_baki,
            COALESCE(SUM(CASE WHEN type='joma' THEN amount ELSE 0 END),0) AS total_joma
     FROM ledger ${q}`, args);
  res.json({ total_baki: Number(rows[0].total_baki), total_joma: Number(rows[0].total_joma) });
});

app.post('/api/ledger', auth, async (req, res) => {
  const { customer_id, type, amount, date, note, payment_method, proof_image, trx_id } = req.body || {};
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
    `INSERT INTO ledger(customer_id,type,amount,date,note,created_by,payment_method,proof_image,trx_id)
     VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9) RETURNING *`,
    [customer_id, type, amt, date, note || '', req.user.id, validPaymentMethod(payment_method), proofName,
     type === 'joma' && trx_id ? String(trx_id).trim().slice(0, 64) || null : null]);
  const named = await pool.query(
    `${ledgerSelect} WHERE l.id=$1`, [rows[0].id]);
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

// ---------- এন্ট্রির ইতিহাস ----------
// এডিট/মুছলে/ফেরত আনলে একটা রো লেখা হয় — কে, কখন, আগের ও
// নতুন টাকা/ধরন/নোট/তারিখ। ইতিহাস লিখতে ব্যর্থ হলেও মূল কাজ
// আটকাবে না (catch করে চুপ থাকে)।
async function recordEntryHistory(action, entry, actor, oldVals, newVals) {
  try {
    const { rows } = await pool.query(
      'SELECT name, shop_id FROM users WHERE id=$1', [entry.customer_id]);
    const cust = rows[0] || {};
    const { rows: actors } = await pool.query(
      'SELECT name FROM users WHERE id=$1', [actor.id]);
    await pool.query(
      `INSERT INTO entry_history(entry_id, customer_id, shop_id, action,
         actor_id, actor_name,
         old_type, old_amount, old_note, old_date,
         new_type, new_amount, new_note, new_date)
       VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14)`,
      [entry.id, entry.customer_id, cust.shop_id || null, action,
       actor.id, actors[0]?.name || null,
       oldVals?.type || null,
       oldVals ? Number(oldVals.amount) : null,
       oldVals?.note ?? null,
       oldVals?.date || null,
       newVals?.type || null,
       newVals ? Number(newVals.amount) : null,
       newVals?.note ?? null,
       newVals?.date || null]);
  } catch (_) { /* ইতিহাসের জন্য মূল কাজ আটকাবে না */ }
}

const historyJson = (h) => ({
  id: h.id, entry_id: h.entry_id, customer_id: h.customer_id,
  action: h.action,
  actor_id: h.actor_id, actor_name: h.actor_name || null,
  old_type: h.old_type || null,
  old_amount: h.old_amount == null ? null : Number(h.old_amount),
  old_note: h.old_note ?? null,
  old_date: h.old_date instanceof Date ? h.old_date.toISOString().slice(0, 10) : (h.old_date || null),
  new_type: h.new_type || null,
  new_amount: h.new_amount == null ? null : Number(h.new_amount),
  new_note: h.new_note ?? null,
  new_date: h.new_date instanceof Date ? h.new_date.toISOString().slice(0, 10) : (h.new_date || null),
  created_at: h.created_at instanceof Date ? h.created_at.toISOString() : (h.created_at || null),
});

// এন্ট্রি মোছা/ফেরত/স্থায়ী মোছার অধিকার — আগের নিয়মেই:
// কর্মচারী পারে না; কাস্টমার শুধু নিজের দেওয়া; দোকানদার/মালিক সব।
// (assertCustomerAccess আগেই যাচাই করে কাস্টমার তার অধিকারে কি না।)
function entryDeleteAllowed(user, entry) {
  if (user.role === 'employee') {
    return 'কর্মচারী এন্ট্রি মুছতে পারেন না';
  }
  if (user.role === 'customer' && entry.created_by !== user.id) {
    return 'দোকানদারের দেওয়া এন্ট্রি শুধু দোকানদারই মুছতে পারেন';
  }
  return null;
}

app.put('/api/ledger/:id', auth, async (req, res) => {
  const { rows: cur } = await pool.query('SELECT * FROM ledger WHERE id=$1', [req.params.id]);
  if (!cur.length) return res.status(404).json({ error: 'এন্ট্রি পাওয়া যায়নি' });
  // মুছে ফেলা এন্ট্রি এডিট হয় না — আগে ফেরত আনতে হবে।
  if (cur[0].deleted_at) {
    return res.status(400).json({ error: 'এন্ট্রিটি মুছে ফেলা আছে — আগে ফেরত আনুন' });
  }
  if (!(await assertCustomerAccess(req, res, cur[0].customer_id))) return;
  // কাস্টমার শুধু নিজের দেওয়া এন্ট্রি এডিট করতে পারে; দোকানদারের
  // দেওয়া এন্ট্রি শুধু দোকানদার (বা মালিক) বদলাতে পারে।
  // দোকানদার কাস্টমারের ভুল এন্ট্রিও এডিট করে সঠিক করতে পারে।
  // কর্মচারী শুধু নিজের দেওয়া এন্ট্রি এডিট করতে পারে — অন্যের নয়।
  if (req.user.role === 'customer' && cur[0].created_by !== req.user.id) {
    return res.status(403).json({ error: 'দোকানদারের দেওয়া এন্ট্রি শুধু দোকানদারই এডিট করতে পারেন' });
  }
  if (req.user.role === 'employee' && cur[0].created_by !== req.user.id) {
    return res.status(403).json({ error: 'কর্মচারী শুধু নিজের দেওয়া এন্ট্রি এডিট করতে পারেন' });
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
  // ইতিহাস: আগের মান → নতুন মান (কে বদলালসহ)।
  await recordEntryHistory('edit', rows[0], req.user, cur[0], rows[0]);
  const named = await pool.query(
    `${ledgerSelect} WHERE l.id=$1`, [rows[0].id]);
  res.json({ entry: entryJson(named.rows[0]) });
});

// এন্ট্রি মোছা = soft delete: সরাসরি ডিলিট নয়, "মুছে ফেলা"
// তালিকায় যায় (deleted_at বসে)। ব্যালেন্স/রিপোর্টে গোনা হয়
// না, পুরনো অ্যাপেও দেখা যায় না। ফেরত আনা যায়, আবার
// স্থায়ীভাবেও মোছা যায় (নিচের দুই endpoint)।
app.delete('/api/ledger/:id', auth, async (req, res) => {
  const { rows: cur } = await pool.query('SELECT * FROM ledger WHERE id=$1', [req.params.id]);
  if (!cur.length) return res.status(404).json({ error: 'এন্ট্রি পাওয়া যায়নি' });
  if (!(await assertCustomerAccess(req, res, cur[0].customer_id))) return;
  const denied = entryDeleteAllowed(req.user, cur[0]);
  if (denied) return res.status(403).json({ error: denied });
  if (!cur[0].deleted_at) {
    await pool.query(
      'UPDATE ledger SET deleted_at=now(), deleted_by=$1, updated_at=now() WHERE id=$2',
      [req.user.id, req.params.id]);
    await recordEntryHistory('delete', cur[0], req.user, cur[0], null);
  }
  res.json({ ok: true });
});

// মুছে ফেলা এন্ট্রি ফেরত আনা — অধিকার মোছার নিয়মেই
// (যে মুছতে পারত, সে-ই ফেরত আনতে পারবে)।
app.put('/api/ledger/:id/restore', auth, async (req, res) => {
  const { rows: cur } = await pool.query('SELECT * FROM ledger WHERE id=$1', [req.params.id]);
  if (!cur.length) return res.status(404).json({ error: 'এন্ট্রি পাওয়া যায়নি' });
  if (!(await assertCustomerAccess(req, res, cur[0].customer_id))) return;
  const denied = entryDeleteAllowed(req.user, cur[0]);
  if (denied) return res.status(403).json({ error: denied });
  if (cur[0].deleted_at) {
    await pool.query(
      'UPDATE ledger SET deleted_at=NULL, deleted_by=NULL, updated_at=now() WHERE id=$1',
      [req.params.id]);
    await recordEntryHistory('restore', cur[0], req.user, null, cur[0]);
  }
  const named = await pool.query(`${ledgerSelect} WHERE l.id=$1`, [req.params.id]);
  res.json({ ok: true, entry: entryJson(named.rows[0]) });
});

// স্থায়ীভাবে মোছা — শুধু মুছে ফেলা তালিকায় থাকা এন্ট্রি।
// প্রমাণের ছবি থাকলে ফাইলটাও মুছে যায় (অনুমোদিত জমা অনুরোধ
// একই ফাইল ব্যবহার করলে মুছবে না)। ইতিহাস থেকে যায়।
app.delete('/api/ledger/:id/permanent', auth, async (req, res) => {
  const { rows: cur } = await pool.query('SELECT * FROM ledger WHERE id=$1', [req.params.id]);
  if (!cur.length) return res.status(404).json({ error: 'এন্ট্রি পাওয়া যায়নি' });
  if (!(await assertCustomerAccess(req, res, cur[0].customer_id))) return;
  const denied = entryDeleteAllowed(req.user, cur[0]);
  if (denied) return res.status(403).json({ error: denied });
  if (!cur[0].deleted_at) {
    return res.status(400).json({ error: 'আগে এন্ট্রিটি মুছুন, তারপর স্থায়ীভাবে মোছা যাবে' });
  }
  await pool.query('DELETE FROM ledger WHERE id=$1', [req.params.id]);
  if (cur[0].proof_image) {
    const shared = await pool.query(
      'SELECT 1 FROM joma_requests WHERE proof_image=$1 LIMIT 1',
      [cur[0].proof_image]).catch(() => ({ rows: [] }));
    if (!shared.rows.length) {
      try { fs.unlinkSync(path.join(UPLOAD_DIR, cur[0].proof_image)); } catch (_) {}
    }
  }
  res.json({ ok: true });
});

// এন্ট্রির ইতিহাস — দোকানদার/কর্মচারী নিজের দোকানের, কাস্টমার
// নিজের এন্ট্রির। এন্ট্রি স্থায়ীভাবে মুছে গেলেও ইতিহাস দেখা
// যায় (customer_id ইতিহাসেই থাকে)।
app.get('/api/ledger/:id/history', auth, async (req, res) => {
  const { rows } = await pool.query(
    'SELECT * FROM entry_history WHERE entry_id=$1 ORDER BY created_at DESC, id DESC',
    [req.params.id]);
  if (!rows.length) {
    // ইতিহাস নেই — এন্ট্রি থাকলে অধিকার যাচাই করে খালি তালিকা।
    const { rows: entry } = await pool.query(
      'SELECT customer_id FROM ledger WHERE id=$1', [req.params.id]);
    if (!entry.length) return res.status(404).json({ error: 'এন্ট্রি পাওয়া যায়নি' });
    if (!(await assertCustomerAccess(req, res, entry[0].customer_id))) return;
    return res.json({ history: [] });
  }
  if (!(await assertCustomerAccess(req, res, rows[0].customer_id))) return;
  res.json({ history: rows.map(historyJson) });
});

// ---------- খরচের খাতা (দোকানের নিজের খরচ) ----------
// শুধু দোকানদার (নিজের চলতি দোকানেরটা) আর মালিক (সবারটা) দেখতে/
// বানাতে পারে; কাস্টমার/কর্মচারীর এখানে কোনো কাজ নেই। খরচ
// দোকান-ভিত্তিক — shop_id না দিলে প্রথম দোকান (পুরনো অ্যাপ)।
app.get('/api/expenses', auth, async (req, res) => {
  if (req.user.role === 'customer' || req.user.role === 'employee') {
    return res.status(403).json({ error: 'খরচের খাতা শুধু দোকানদারের জন্য' });
  }
  let rows;
  if (req.user.role === 'root') {
    rows = req.query.shop_id
      ? (await pool.query(
          `SELECT * FROM expenses WHERE shop_id=$1 ORDER BY date DESC, created_at DESC`,
          [req.query.shop_id])).rows
      : (await pool.query(
          `SELECT * FROM expenses ORDER BY date DESC, created_at DESC`)).rows;
  } else {
    const { shop, error } = await ownerShopFromQuery(req);
    if (error) return res.status(403).json({ error });
    rows = shop
      ? (await pool.query(
          `SELECT * FROM expenses WHERE shop_id=$1 ORDER BY date DESC, created_at DESC`,
          [shop.id])).rows
      : [];
  }
  res.json({ expenses: rows.map(expenseJson) });
});

app.post('/api/expenses', auth, async (req, res) => {
  if (req.user.role === 'customer' || req.user.role === 'employee') {
    return res.status(403).json({ error: 'খরচের খাতা শুধু দোকানদারের জন্য' });
  }
  const { amount, note, category, date, shopkeeper_id, shop_id } = req.body || {};
  const amt = Number(amount);
  if (!amt || amt <= 0) return res.status(400).json({ error: 'সঠিক টাকার পরিমাণ দিন' });
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(date || ''))) return res.status(400).json({ error: 'তারিখ YYYY-MM-DD হতে হবে' });
  // দোকানদারের খরচ তার চলতি দোকানে; মালিক চাইলে অন্য দোকানদারের
  // নামে খরচ লিখতে পারে (বডিতে shopkeeper_id/ shop_id দিলে)।
  let ownerId = req.user.id;
  let shop = null;
  if (shop_id) {
    shop = await shopById(String(shop_id));
    if (!shop) return res.status(400).json({ error: 'দোকান খুঁজে পাওয়া যায়নি' });
    if (req.user.role === 'shopkeeper' && shop.owner_id !== req.user.id) {
      return res.status(403).json({ error: 'এই দোকান আপনার নয়' });
    }
    ownerId = shop.owner_id;
  } else {
    if (req.user.role === 'root' && shopkeeper_id) {
      const { rows: target } = await pool.query('SELECT id FROM users WHERE id=$1', [shopkeeper_id]);
      if (!target.length) return res.status(400).json({ error: 'দোকানদার খুঁজে পাওয়া যায়নি — সঠিক দোকানদার দিন' });
      ownerId = target[0].id;
    }
    shop = await firstShopOf(ownerId);
  }
  const { rows } = await pool.query(
    `INSERT INTO expenses(shopkeeper_id,shop_id,amount,note,category,date)
     VALUES($1,$2,$3,$4,$5,$6) RETURNING *`,
    [ownerId, shop ? shop.id : null, amt, note || '', category || '', date]);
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

// ---------- দোকানসমূহ (একাধিক দোকান/ব্রাঞ্চ/ব্যবসা) ----------
// দোকানদার: নিজের সব দোকান। কর্মচারী/কাস্টমার: শুধু নিজের দোকান।
// মালিক (root): সব দোকান (প্যানেলের জন্য মালিকের তথ্যসহ)।
app.get('/api/shops', auth, async (req, res) => {
  let rows;
  if (req.user.role === 'root') {
    rows = (await pool.query(
      `SELECT s.*, u.name AS owner_name, u.phone AS owner_phone,
              (SELECT COUNT(*)::int FROM users c WHERE c.role='customer' AND c.shop_id=s.id) AS customers,
              (SELECT COUNT(*)::int FROM users e WHERE e.role='employee' AND e.shop_id=s.id) AS employees
       FROM shops s JOIN users u ON u.id=s.owner_id
       ORDER BY u.name, s.created_at`)).rows;
  } else if (req.user.role === 'shopkeeper') {
    // নিজের দোকানগুলোতে অটো-ভেরিফাই যাচাই করে তাজা অবস্থা দাও।
    await maybeAutoVerifyShops(req.user.id);
    rows = (await pool.query(
      `SELECT s.*,
              (SELECT COUNT(*)::int FROM users c WHERE c.role='customer' AND c.shop_id=s.id) AS customers,
              (SELECT COUNT(*)::int FROM users e WHERE e.role='employee' AND e.shop_id=s.id) AS employees
       FROM shops s WHERE s.owner_id=$1 ORDER BY s.created_at, s.id`,
      [req.user.id])).rows;
  } else if (req.user.shop_id) {
    rows = (await pool.query('SELECT * FROM shops WHERE id=$1', [req.user.shop_id])).rows;
  } else {
    rows = [];
  }
  res.json({ shops: rows.map(shopJson) });
});

// নতুন দোকান যোগ — নাম দিলেই নতুন কোড অটো; ভেরিফাইড ছাড়াই শুরু,
// নিজের streak নিজে গুনবে। মালিক (root) অন্য দোকানদারের জন্যও পারে।
app.post('/api/shops', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const name = String(req.body?.name || '').trim();
  if (!name) return res.status(400).json({ error: 'দোকানের নাম দিন' });
  const address = String(req.body?.address || '').trim() || null;
  let ownerId = req.user.id;
  if (req.user.role === 'root' && req.body?.shopkeeper_id) {
    const { rows } = await pool.query(
      `SELECT id FROM users WHERE id=$1 AND role='shopkeeper'`,
      [req.body.shopkeeper_id]);
    if (!rows.length) return res.status(400).json({ error: 'দোকানদার খুঁজে পাওয়া যায়নি' });
    ownerId = rows[0].id;
  }
  const shop = await createShop(ownerId, { name, address });
  res.status(201).json({ shop: shopJson(shop) });
});

// দোকানের নাম/ঠিকানা বদলানো — শুধু মালিক (দোকানদার) বা root।
app.put('/api/shops/:id', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const shop = await shopById(req.params.id);
  if (!shop) return res.status(404).json({ error: 'দোকান পাওয়া যায়নি' });
  if (req.user.role === 'shopkeeper' && shop.owner_id !== req.user.id) {
    return res.status(403).json({ error: 'এই দোকান আপনার নয়' });
  }
  const { name, address } = req.body || {};
  const { rows } = await pool.query(
    `UPDATE shops SET
       name=CASE WHEN $2 THEN $1 ELSE name END,
       address=CASE WHEN $4 THEN $3 ELSE address END
     WHERE id=$5 RETURNING *`,
    [name !== undefined ? (String(name).trim() || shop.name) : null,
     name !== undefined,
     address !== undefined ? (String(address).trim() || null) : null,
     address !== undefined, shop.id]);
  await syncShopMirror(rows[0]);
  res.json({ shop: shopJson(rows[0]) });
});

// ---------- কর্মচারী ব্যবস্থাপনা (দোকানদার) ----------
// কর্মচারী নিজে রেজিস্টার করে (দোকান কোড দিয়ে); দোকানদার এখান
// থেকে তালিকা দেখে অনুমোদন/বন্ধ/সরাতে পারেন।
app.get('/api/employees', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const args = [];
  let where;
  if (req.user.role === 'root') {
    where = `WHERE u.role='employee'`;
    if (req.query.shop_id) { args.push(req.query.shop_id); where += ` AND u.shop_id=$${args.length}`; }
  } else {
    args.push(req.user.id);
    where = `WHERE u.role='employee' AND u.shopkeeper_id=$1`;
    if (req.query.shop_id) { args.push(req.query.shop_id); where += ` AND u.shop_id=$${args.length}`; }
  }
  const { rows } = await pool.query(
    `SELECT u.*, sh.code AS sk_shop_code, sh.name AS shop_name_of
     FROM users u LEFT JOIN shops sh ON sh.id=u.shop_id
     ${where} ORDER BY u.is_approved ASC, u.name`, args);
  res.json({
    employees: rows.map(u => ({
      ...userJson(u), shop_name: u.shop_name_of || null,
    })),
  });
});

// কর্মচারী অনুমোদন/অনুমোদন তুলে নেওয়া — শুধু তার দোকানের মালিক।
async function loadOwnEmployee(req, res) {
  const { rows } = await pool.query(
    `SELECT * FROM users WHERE id=$1 AND role='employee'`, [req.params.id]);
  if (!rows.length) {
    res.status(404).json({ error: 'কর্মচারী পাওয়া যায়নি' });
    return null;
  }
  const emp = rows[0];
  if (req.user.role !== 'root' && emp.shopkeeper_id !== req.user.id) {
    res.status(403).json({ error: 'এই কর্মচারী আপনার দোকানের নয়' });
    return null;
  }
  return emp;
}

app.put('/api/employees/:id/approve', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const emp = await loadOwnEmployee(req, res);
  if (!emp) return;
  const approved = req.body?.approved === true;
  await pool.query('UPDATE users SET is_approved=$1 WHERE id=$2', [approved, emp.id]);
  res.json({ user: userJson(await loadUser(emp.id)) });
});

// কর্মচারী বন্ধ/চালু (অনুমোদন থাকলেও বন্ধ থাকলে লগইন হবে না)।
app.put('/api/employees/:id/block', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const emp = await loadOwnEmployee(req, res);
  if (!emp) return;
  const blocked = req.body?.blocked === true;
  await pool.query('UPDATE users SET is_blocked=$1 WHERE id=$2', [blocked, emp.id]);
  res.json({ user: userJson(await loadUser(emp.id)) });
});

// কর্মচারী সরানো — অ্যাকাউন্ট মুছে যায়; তার দেওয়া এন্ট্রি থেকে যায়
// (created_by NULL হয়ে যায়)।
app.delete('/api/employees/:id', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const emp = await loadOwnEmployee(req, res);
  if (!emp) return;
  if (emp.photo_path) deleteProfilePhotoFile(emp.photo_path);
  await pool.query('DELETE FROM users WHERE id=$1', [emp.id]);
  res.json({ ok: true });
});

// ---------- কাস্টমারের জমা অনুরোধ ----------
// কাস্টমার "জমা দিলাম" অনুরোধ পাঠায় (পরিমাণ, মাধ্যম, TrxID,
// নোট, বিকাশ/নগদে ঐচ্ছিক প্রমাণের ছবি; ক্যাশে ছবি লাগে না)।
// দোকানদার অনুমোদন করলেই একই ট্রানজ্যাকশনে জমা এন্ট্রি তৈরি হয়।
app.post('/api/joma-requests', auth, requireRole('customer'), async (req, res) => {
  const { amount, method, trx_id, note, proof_image } = req.body || {};
  const amt = Number(amount);
  if (!amt || amt <= 0) return res.status(400).json({ error: 'সঠিক টাকার পরিমাণ দিন' });
  const m = validPaymentMethod(method) || 'cash';
  if (!req.user.shop_id) return res.status(400).json({ error: 'আপনি কোনো দোকানে যুক্ত নেই' });
  let proofName = null;
  if (proof_image != null && String(proof_image).trim() !== '') {
    if (!['bkash', 'nagad'].includes(m)) {
      return res.status(400).json({ error: 'পেমেন্টের ছবি শুধু বিকাশ/নগদ জমার সাথে দেওয়া যায়' });
    }
    try {
      proofName = saveProofImage(proof_image);
    } catch (e) {
      return res.status(400).json({ error: e.message || 'ছবি সংরক্ষণ করা যায়নি' });
    }
  }
  const { rows } = await pool.query(
    `INSERT INTO joma_requests(customer_id, shop_id, amount, method, trx_id, proof_image, note)
     VALUES($1,$2,$3,$4,$5,$6,$7) RETURNING *`,
    [req.user.id, req.user.shop_id, amt, m,
     m === 'cash' ? null : (String(trx_id || '').trim().slice(0, 64) || null),
     proofName, String(note || '').trim()]);
  const named = await pool.query(
    `SELECT r.*, c.name AS customer_name, c.phone AS customer_phone,
            s.name AS shop_name
     FROM joma_requests r JOIN users c ON c.id=r.customer_id
     JOIN shops s ON s.id=r.shop_id WHERE r.id=$1`, [rows[0].id]);
  res.status(201).json({ request: jomaRequestJson(named.rows[0]) });
});

// তালিকা: কাস্টমার নিজের সব অনুরোধ (অবস্থাসহ); দোকানদার নিজের
// দোকানের অনুরোধ (ডিফল্ট অপেক্ষমাণ; status=all দিলে সব;
// all_shops=1 দিলে সব দোকানের — নোটিফিকেশন/হোম কার্ডের জন্য)।
app.get('/api/joma-requests', auth, requireRole('root', 'shopkeeper', 'customer'), async (req, res) => {
  const base = `
    SELECT r.*, c.name AS customer_name, c.phone AS customer_phone,
           s.name AS shop_name
    FROM joma_requests r JOIN users c ON c.id=r.customer_id
    JOIN shops s ON s.id=r.shop_id`;
  let rows;
  if (req.user.role === 'customer') {
    rows = (await pool.query(
      `${base} WHERE r.customer_id=$1 ORDER BY r.created_at DESC LIMIT 100`,
      [req.user.id])).rows;
  } else if (req.user.role === 'root') {
    rows = (await pool.query(
      `${base} ORDER BY r.created_at DESC LIMIT 500`)).rows;
  } else {
    const status = String(req.query.status || 'pending');
    const conds = ['s.owner_id=$1'];
    const args = [req.user.id];
    if (req.query.all_shops !== '1') {
      const { shop, error } = await ownerShopFromQuery(req);
      if (error) return res.status(403).json({ error });
      if (!shop) return res.json({ requests: [] });
      args.push(shop.id);
      conds.push(`r.shop_id=$${args.length}`);
    }
    if (status !== 'all') {
      args.push(['pending', 'approved', 'rejected'].includes(status) ? status : 'pending');
      conds.push(`r.status=$${args.length}`);
    }
    rows = (await pool.query(
      `${base} WHERE ${conds.join(' AND ')} ORDER BY r.created_at DESC LIMIT 200`,
      args)).rows;
  }
  res.json({ requests: rows.map(jomaRequestJson) });
});

// অনুরোধের প্রমাণের ছবি — কাস্টমার নিজে বা দোকানের মালিক।
app.get('/api/joma-requests/:id/proof', auth, async (req, res) => {
  const { rows } = await pool.query(
    `SELECT r.*, s.owner_id FROM joma_requests r
     JOIN shops s ON s.id=r.shop_id WHERE r.id=$1`, [req.params.id]);
  if (!rows.length) return res.status(404).json({ error: 'অনুরোধ পাওয়া যায়নি' });
  const r = rows[0];
  const allowed = req.user.role === 'root' ||
    r.customer_id === req.user.id || r.owner_id === req.user.id;
  if (!allowed) return res.status(403).json({ error: 'এই ছবি দেখার অধিকার নেই' });
  if (!r.proof_image) return res.status(404).json({ error: 'এই অনুরোধে ছবি নেই' });
  if (!/^[0-9a-f-]+\.(jpg|png)$/i.test(r.proof_image)) {
    return res.status(404).json({ error: 'ছবি পাওয়া যায়নি' });
  }
  const file = path.resolve(UPLOAD_DIR, r.proof_image);
  if (!file.startsWith(path.resolve(UPLOAD_DIR) + path.sep)) {
    return res.status(404).json({ error: 'ছবি পাওয়া যায়নি' });
  }
  res.sendFile(file, (err) => {
    if (err && !res.headersSent) res.status(404).json({ error: 'ছবি পাওয়া যায়নি' });
  });
});

// অনুমোদন — একই ট্রানজ্যাকশনে জমা এন্ট্রি তৈরি + অনুরোধের অবস্থা
// বদল। দুবার অনুমোদনে দুটো এন্ট্রি হবে না (আগে অনুমোদিত থাকলে
// আগের ফলই ফেরত আসে)।
app.put('/api/joma-requests/:id/approve', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const { rows } = await client.query(
      `SELECT r.*, s.owner_id FROM joma_requests r
       JOIN shops s ON s.id=r.shop_id WHERE r.id=$1 FOR UPDATE OF r`,
      [req.params.id]);
    if (!rows.length) {
      await client.query('ROLLBACK');
      return res.status(404).json({ error: 'অনুরোধ পাওয়া যায়নি' });
    }
    const r = rows[0];
    if (req.user.role !== 'root' && r.owner_id !== req.user.id) {
      await client.query('ROLLBACK');
      return res.status(403).json({ error: 'এই অনুরোধ আপনার দোকানের নয়' });
    }
    if (r.status === 'approved') {
      await client.query('COMMIT');
      const named = await pool.query(
        `SELECT r.*, c.name AS customer_name, c.phone AS customer_phone,
                s.name AS shop_name
         FROM joma_requests r JOIN users c ON c.id=r.customer_id
         JOIN shops s ON s.id=r.shop_id WHERE r.id=$1`, [r.id]);
      return res.json({ request: jomaRequestJson(named.rows[0]), already: true });
    }
    if (r.status === 'rejected') {
      await client.query('ROLLBACK');
      return res.status(400).json({ error: 'অনুরোধটি আগেই বাতিল করা হয়েছে' });
    }
    // এন্ট্রির তারিখ: কাস্টমার যেদিন টাকা পাঠিয়েছে (অনুরোধের দিন, ঢাকার তারিখ)।
    // to_char দিয়ে সরাসরি yyyy-MM-dd — JS Date হয়ে দিন সরে যাবে না।
    const dateRow = await client.query(
      `SELECT to_char($1::timestamptz AT TIME ZONE 'Asia/Dhaka', 'YYYY-MM-DD') AS d`,
      [r.created_at]);
    const entryDate = String(dateRow.rows[0].d).slice(0, 10);
    const { rows: entryRows } = await client.query(
      `INSERT INTO ledger(customer_id,type,amount,date,note,created_by,payment_method,proof_image,trx_id)
       VALUES($1,'joma',$2,$3,$4,$5,$6,$7,$8) RETURNING id`,
      [r.customer_id, r.amount, entryDate, r.note || '', req.user.id,
       r.method, r.proof_image, r.trx_id]);
    await client.query(
      `UPDATE joma_requests SET status='approved', decided_at=now(),
         decided_by=$1, ledger_entry_id=$2 WHERE id=$3`,
      [req.user.id, entryRows[0].id, r.id]);
    await client.query('COMMIT');
    const named = await pool.query(
      `SELECT r.*, c.name AS customer_name, c.phone AS customer_phone,
              s.name AS shop_name
       FROM joma_requests r JOIN users c ON c.id=r.customer_id
       JOIN shops s ON s.id=r.shop_id WHERE r.id=$1`, [r.id]);
    const entry = await pool.query(`${ledgerSelect} WHERE l.id=$1`, [entryRows[0].id]);
    res.json({
      request: jomaRequestJson(named.rows[0]),
      entry: entryJson(entry.rows[0]),
    });
  } catch (e) {
    await client.query('ROLLBACK').catch(() => {});
    throw e;
  } finally {
    client.release();
  }
});

// বাতিল — কোনো এন্ট্রি হবে না; প্রমাণের ছবি থাকলে ফাইল মুছে যায়।
// আগেই বাতিল থাকলে একই ফল (idempotent); অনুমোদিত হলে বাতিল নয়।
// অনুমোদনের সাথে একই মুহূর্তে বাতিল চাপলেও যেন অনুমোদিত অনুরোধ
// বাতিল হয়ে না যায় — তাই অনুমোদনের মতোই FOR UPDATE লক ধরে
// ট্রানজ্যাকশনে অবস্থা বদল হয়।
app.put('/api/joma-requests/:id/reject', auth, requireRole('root', 'shopkeeper'), async (req, res) => {
  const client = await pool.connect();
  let proofToDelete = null;
  try {
    await client.query('BEGIN');
    const { rows } = await client.query(
      `SELECT r.*, s.owner_id FROM joma_requests r
       JOIN shops s ON s.id=r.shop_id WHERE r.id=$1 FOR UPDATE OF r`,
      [req.params.id]);
    if (!rows.length) {
      await client.query('ROLLBACK');
      return res.status(404).json({ error: 'অনুরোধ পাওয়া যায়নি' });
    }
    const r = rows[0];
    if (req.user.role !== 'root' && r.owner_id !== req.user.id) {
      await client.query('ROLLBACK');
      return res.status(403).json({ error: 'এই অনুরোধ আপনার দোকানের নয়' });
    }
    if (r.status === 'approved') {
      await client.query('ROLLBACK');
      return res.status(400).json({ error: 'অনুরোধটি আগেই অনুমোদন করা হয়েছে' });
    }
    if (r.status === 'pending') {
      await client.query(
        `UPDATE joma_requests SET status='rejected', decided_at=now(),
           decided_by=$1, proof_image=NULL WHERE id=$2`, [req.user.id, r.id]);
      proofToDelete = r.proof_image;
    }
    await client.query('COMMIT');
  } catch (e) {
    await client.query('ROLLBACK').catch(() => {});
    throw e;
  } finally {
    client.release();
  }
  if (proofToDelete) {
    try { fs.unlinkSync(path.join(UPLOAD_DIR, proofToDelete)); } catch (_) {}
  }
  const named = await pool.query(
    `SELECT r.*, c.name AS customer_name, c.phone AS customer_phone,
            s.name AS shop_name
     FROM joma_requests r JOIN users c ON c.id=r.customer_id
     JOIN shops s ON s.id=r.shop_id WHERE r.id=$1`, [req.params.id]);
  res.json({ request: jomaRequestJson(named.rows[0]) });
});

// ---------- মালিক প্যানেল (root-only) ----------
// আজকের তারিখ Asia/Dhaka অনুযায়ী — সার্ভার UTC-তে চললেও "আজ" মানে ঢাকার আজ।
const dhakaToday = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Dhaka' });

app.get('/api/owner/stats', auth, requireRole('root'), async (req, res) => {
  const today = dhakaToday();
  const [shops, customers, employees, shopCount, totals, todayTotals, perShop] = await Promise.all([
    pool.query(`SELECT COUNT(*)::int AS n FROM users WHERE role='shopkeeper'`),
    pool.query(`SELECT COUNT(*)::int AS n FROM users WHERE role='customer'`),
    // কর্মচারী আলাদা গোনা — দোকানদার/কাস্টমারের সাথে মেশে না।
    pool.query(`SELECT COUNT(*)::int AS n FROM users WHERE role='employee'`),
    pool.query(`SELECT COUNT(*)::int AS n FROM shops`),
    pool.query(
      `SELECT COALESCE(SUM(CASE WHEN type='baki' THEN amount ELSE 0 END),0) AS b,
              COALESCE(SUM(CASE WHEN type='joma' THEN amount ELSE 0 END),0) AS j
       FROM ledger WHERE deleted_at IS NULL`),
    pool.query(
      `SELECT COALESCE(SUM(CASE WHEN type='baki' THEN amount ELSE 0 END),0) AS b,
              COALESCE(SUM(CASE WHEN type='joma' THEN amount ELSE 0 END),0) AS j,
              COUNT(*)::int AS c FROM ledger WHERE date=$1 AND deleted_at IS NULL`, [today]),
    pool.query(
      `SELECT u.id AS shopkeeper_id, u.name AS shopkeeper_name, u.shop_name,
              COUNT(DISTINCT c.id)::int AS customers,
              COALESCE(SUM(CASE WHEN l.type='baki' THEN l.amount ELSE 0 END),0) AS total_baki,
              COALESCE(SUM(CASE WHEN l.type='joma' THEN l.amount ELSE 0 END),0) AS total_joma
       FROM users u
       LEFT JOIN users c ON c.role='customer' AND c.shopkeeper_id=u.id
       LEFT JOIN ledger l ON l.customer_id=c.id AND l.deleted_at IS NULL
       WHERE u.role='shopkeeper'
       GROUP BY u.id, u.name, u.shop_name
       ORDER BY u.shop_name NULLS LAST, u.name`),
  ]);
  res.json({
    shopkeepers: shops.rows[0].n,
    customers: customers.rows[0].n,
    employees: employees.rows[0].n,
    shop_count: shopCount.rows[0].n,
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
            u.shop_code, COALESCE(sh.code, s.shop_code) AS sk_shop_code,
            u.is_verified, u.verified_at,
            u.shop_id, u.is_approved, sh.name AS bound_shop_name,
            s.name AS owner_name,
            (SELECT MAX(l.created_at) FROM ledger l WHERE l.customer_id = u.id AND l.deleted_at IS NULL) AS last_entry_cust,
            (SELECT MAX(l.created_at) FROM ledger l JOIN users c ON c.id = l.customer_id WHERE c.shopkeeper_id = u.id AND l.deleted_at IS NULL) AS last_entry_shop,
            (SELECT COUNT(*)::int FROM ledger l WHERE l.customer_id = u.id AND l.deleted_at IS NULL) AS entries_count,
            (SELECT COALESCE(SUM(CASE WHEN l.type='baki' THEN l.amount ELSE 0 END),0)
                    - COALESCE(SUM(CASE WHEN l.type='joma' THEN l.amount ELSE 0 END),0)
             FROM ledger l WHERE l.customer_id = u.id AND l.deleted_at IS NULL) AS balance
     FROM users u
     LEFT JOIN users s ON s.id = u.shopkeeper_id
     LEFT JOIN shops sh ON sh.id = u.shop_id ${where} ORDER BY u.role, u.name`,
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
      // কর্মচারী/কাস্টমার কোন দোকানের, কার অধীনে, অনুমোদন পেয়েছে কি না।
      shop_id: r.shop_id || null,
      bound_shop_name: r.bound_shop_name || null,
      owner_name: r.owner_name || null,
      is_approved: r.is_approved !== false,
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
  const { shopkeeper_id, shop_id, from, to, q } = req.query;
  // মুছে ফেলা এন্ট্রি প্যানেলের লেনদেন তালিকায় আসে না।
  const conds = ['l.deleted_at IS NULL'];
  const args = [];
  if (shopkeeper_id) { args.push(shopkeeper_id); conds.push(`c.shopkeeper_id = $${args.length}`); }
  if (shop_id) { args.push(shop_id); conds.push(`c.shop_id = $${args.length}`); }
  if (/^\d{4}-\d{2}-\d{2}$/.test(String(from || ''))) { args.push(from); conds.push(`l.date >= $${args.length}`); }
  if (/^\d{4}-\d{2}-\d{2}$/.test(String(to || ''))) { args.push(to); conds.push(`l.date <= $${args.length}`); }
  if (q && String(q).trim()) { args.push('%' + String(q).trim() + '%'); conds.push(`(c.name ILIKE $${args.length} OR c.phone ILIKE $${args.length})`); }
  const where = conds.length ? 'WHERE ' + conds.join(' AND ') : '';
  const { rows } = await pool.query(
    `SELECT l.id, l.type, l.amount, l.date, l.note, l.payment_method, l.created_at,
            c.name AS customer_name, c.phone AS customer_phone,
            s.name AS shopkeeper_name, COALESCE(sh.name, s.shop_name) AS shop_name,
            c.shop_id, cb.name AS created_by_name
     FROM ledger l
     JOIN users c ON c.id = l.customer_id
     LEFT JOIN users s ON s.id = c.shopkeeper_id
     LEFT JOIN shops sh ON sh.id = c.shop_id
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
    shop_id: r.shop_id || null, created_by_name: r.created_by_name,
  })) });
});

// বকেয়া বেশি কাস্টমার: বাকি > ০, বেশি প্রথমে, সর্বোচ্চ ৫০ জন।
app.get('/api/owner/defaulters', auth, requireRole('root'), async (req, res) => {
  const { rows } = await pool.query(
    `SELECT u.id, u.name, u.phone, COALESCE(sh.name, s.shop_name) AS shop_name,
            COALESCE(SUM(CASE WHEN l.type='baki' THEN l.amount ELSE 0 END),0)
            - COALESCE(SUM(CASE WHEN l.type='joma' THEN l.amount ELSE 0 END),0) AS balance,
            MAX(l.created_at) AS last_entry_at
     FROM users u
     JOIN ledger l ON l.customer_id = u.id AND l.deleted_at IS NULL
     LEFT JOIN users s ON s.id = u.shopkeeper_id
     LEFT JOIN shops sh ON sh.id = u.shop_id
     WHERE u.role='customer'
     GROUP BY u.id, u.name, u.phone, sh.name, s.shop_name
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

// ভেরিফাইড ব্যাজ দেওয়া/তোলা (মালিকের সিদ্ধান্তই চূড়ান্ত) —
// এখন দোকান-ভিত্তিক: প্রতি দোকানের ব্যাজ আলাদা, একটাকে দিলে
// বাকিগুলো ভেরিফাইড হয় না। দিলে source='manual', তুলে নিলে
// source='revoked' — তখন ওই দোকানে অটোও আর ব্যাজ দেয় না।
app.put('/api/owner/shops/:id/verify', auth, requireRole('root'), async (req, res) => {
  const verified = req.body?.verified === true;
  const shop = await shopById(req.params.id);
  if (!shop) return res.status(404).json({ error: 'দোকান পাওয়া যায়নি' });
  const upd = await pool.query(
    verified
      ? `UPDATE shops SET is_verified=true, verified_at=now(), verified_source='manual' WHERE id=$1 RETURNING *`
      : `UPDATE shops SET is_verified=false, verified_at=NULL, verified_source='revoked' WHERE id=$1 RETURNING *`,
    [shop.id]);
  await syncShopMirror(upd.rows[0]);
  res.json({ shop: shopJson(upd.rows[0]) });
});

// সব দোকানের তালিকা (প্যানেলের জন্য): দোকানের নাম, মালিকের
// নাম/নম্বর, কোড, ভেরিফাইড অবস্থা, গ্রাহক/কর্মচারী সংখ্যা।
app.get('/api/owner/shops', auth, requireRole('root'), async (req, res) => {
  const { rows } = await pool.query(
    `SELECT s.*, u.name AS owner_name, u.phone AS owner_phone,
            (SELECT COUNT(*)::int FROM users c WHERE c.role='customer' AND c.shop_id=s.id) AS customers,
            (SELECT COUNT(*)::int FROM users e WHERE e.role='employee' AND e.shop_id=s.id) AS employees,
            (SELECT COALESCE(SUM(l.amount),0) FROM ledger l JOIN users c ON c.id=l.customer_id
              WHERE c.shop_id=s.id AND l.type='baki' AND l.deleted_at IS NULL) AS total_baki,
            (SELECT COALESCE(SUM(l.amount),0) FROM ledger l JOIN users c ON c.id=l.customer_id
              WHERE c.shop_id=s.id AND l.type='joma' AND l.deleted_at IS NULL) AS total_joma
     FROM shops s JOIN users u ON u.id=s.owner_id
     ORDER BY u.name, s.created_at`);
  // তালিকা খুললেই অটো ভেরিফাই যাচাই — যোগ্য দোকান ব্যাজ পায়।
  const owners = [...new Set(rows.map(r => r.owner_id))];
  for (const ownerId of owners) await maybeAutoVerifyShops(ownerId);
  const fresh = (await pool.query(
    `SELECT s.*, u.name AS owner_name, u.phone AS owner_phone,
            (SELECT COUNT(*)::int FROM users c WHERE c.role='customer' AND c.shop_id=s.id) AS customers,
            (SELECT COUNT(*)::int FROM users e WHERE e.role='employee' AND e.shop_id=s.id) AS employees,
            (SELECT COALESCE(SUM(l.amount),0) FROM ledger l JOIN users c ON c.id=l.customer_id
              WHERE c.shop_id=s.id AND l.type='baki' AND l.deleted_at IS NULL) AS total_baki,
            (SELECT COALESCE(SUM(l.amount),0) FROM ledger l JOIN users c ON c.id=l.customer_id
              WHERE c.shop_id=s.id AND l.type='joma' AND l.deleted_at IS NULL) AS total_joma
     FROM shops s JOIN users u ON u.id=s.owner_id
     ORDER BY u.name, s.created_at`)).rows;
  res.json({ shops: fresh.map(shopJson) });
});

// পুরনো প্যানেলের ব্যবহারকারী-ভিত্তিক ব্যাজ — এখন দোকানদারের
// প্রথম দোকানে প্রয়োগ হয় (প্যানেল আপডেট হলে দোকান-ভিত্তিকটা চলবে)।
app.put('/api/owner/users/:id/verify', auth, requireRole('root'), async (req, res) => {
  const verified = req.body?.verified === true;
  const { rows } = await pool.query('SELECT * FROM users WHERE id=$1', [req.params.id]);
  if (!rows.length) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  if (rows[0].role !== 'shopkeeper') return res.status(400).json({ error: 'শুধু দোকানদারকে ভেরিফাই করা যায়' });
  const shop = await firstShopOf(req.params.id);
  if (!shop) return res.status(400).json({ error: 'এই দোকানদারের কোনো দোকান নেই' });
  const upd = await pool.query(
    verified
      ? `UPDATE shops SET is_verified=true, verified_at=now(), verified_source='manual' WHERE id=$1 RETURNING *`
      : `UPDATE shops SET is_verified=false, verified_at=NULL, verified_source='revoked' WHERE id=$1 RETURNING *`,
    [shop.id]);
  await syncShopMirror(upd.rows[0]);
  res.json({ user: userJson(await loadUser(req.params.id)), shop: shopJson(upd.rows[0]) });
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
            COUNT(*)::int AS c FROM ledger WHERE date >= $1 AND date < $2 AND deleted_at IS NULL`, [from, to]);
  // দোকানভিত্তিক ভাগ — প্রতিটা দোকান/ব্রাঞ্চ আলাদা সারি।
  const perShop = await pool.query(
    `SELECT sh.id AS shop_id, s.id AS shopkeeper_id, s.name AS shopkeeper_name,
            COALESCE(sh.name, s.shop_name) AS shop_name,
            COALESCE(SUM(CASE WHEN l.type='baki' THEN l.amount ELSE 0 END),0) AS baki,
            COALESCE(SUM(CASE WHEN l.type='joma' THEN l.amount ELSE 0 END),0) AS joma,
            COUNT(l.id)::int AS count
     FROM ledger l JOIN users c ON c.id = l.customer_id
     LEFT JOIN users s ON s.id = c.shopkeeper_id
     LEFT JOIN shops sh ON sh.id = c.shop_id
     WHERE l.date >= $1 AND l.date < $2 AND l.deleted_at IS NULL
     GROUP BY sh.id, sh.name, s.id, s.name, s.shop_name
     ORDER BY baki DESC`, [from, to]);
  res.json({
    month: m,
    total_baki: Number(totals.rows[0].b),
    total_joma: Number(totals.rows[0].j),
    net: Number(totals.rows[0].b) - Number(totals.rows[0].j),
    count: totals.rows[0].c,
    shops: perShop.rows.map(r => ({
      shop_id: r.shop_id || null, shopkeeper_id: r.shopkeeper_id, shopkeeper_name: r.shopkeeper_name, shop_name: r.shop_name,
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
            COALESCE(sh.name, s.shop_name) AS shop_name
     FROM ledger l
     JOIN users c ON c.id = l.customer_id
     LEFT JOIN users s ON s.id = c.shopkeeper_id
     LEFT JOIN shops sh ON sh.id = c.shop_id
     WHERE l.deleted_at IS NULL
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
    `SELECT u.*, COALESCE(sh.code, s.shop_code) AS sk_shop_code FROM users u
     LEFT JOIN users s ON s.id = u.shopkeeper_id
     LEFT JOIN shops sh ON sh.id = u.shop_id ORDER BY u.role, u.name`)).rows;
  const entries = (await pool.query(
    `${ledgerSelect} WHERE l.deleted_at IS NULL ORDER BY l.date DESC, l.created_at DESC`)).rows;
  const expenses = (await pool.query(
    `SELECT * FROM expenses ORDER BY date DESC, created_at DESC`)).rows;
  const shops = (await pool.query(
    `SELECT s.*, u.name AS owner_name, u.phone AS owner_phone
     FROM shops s JOIN users u ON u.id=s.owner_id ORDER BY u.name, s.created_at`)).rows;
  const jomaRequests = (await pool.query(
    `SELECT r.*, c.name AS customer_name, c.phone AS customer_phone,
            s.name AS shop_name
     FROM joma_requests r JOIN users c ON c.id=r.customer_id
     JOIN shops s ON s.id=r.shop_id ORDER BY r.created_at DESC`)).rows;
  const announcements = (await pool.query(
    `SELECT a.*, u.name AS created_by_name FROM announcements a LEFT JOIN users u ON u.id=a.created_by ORDER BY a.created_at DESC`)).rows;
  const data = {
    app: 'hisab-ghor',
    exported_at: new Date().toISOString(),
    users: users.map(userJson),
    shops: shops.map(shopJson),
    entries: entries.map(entryJson),
    expenses: expenses.map(expenseJson),
    joma_requests: jomaRequests.map(jomaRequestJson),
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
            COALESCE(sh.name, u.shop_name, s.shop_name) AS shop_name
     FROM login_logs ll
     JOIN users u ON u.id = ll.user_id
     LEFT JOIN users s ON s.id = u.shopkeeper_id
     LEFT JOIN shops sh ON sh.id = u.shop_id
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
  const e = await pool.query(`SELECT COUNT(*)::int AS n FROM users WHERE role='employee'`);
  const sh = await pool.query(`SELECT COUNT(*)::int AS n FROM shops`);
  const t = await pool.query(
    `SELECT COALESCE(SUM(CASE WHEN type='baki' THEN amount ELSE 0 END),0) AS b,
            COALESCE(SUM(CASE WHEN type='joma' THEN amount ELSE 0 END),0) AS j
     FROM ledger WHERE deleted_at IS NULL`);
  res.json({
    total_customers: c.rows[0].n, total_shopkeepers: s.rows[0].n,
    total_employees: e.rows[0].n, total_shops: sh.rows[0].n,
    total_baki: Number(t.rows[0].b), total_joma: Number(t.rows[0].j),
  });
});

// নিজের দেখার অধিকারের ডাটা এক্সপোর্ট — Drive ব্যাকআপের সার্ভার-উৎস।
// দোকানদার: সব দোকানের হিসাব একসাথে। কর্মচারীর এক্সপোর্ট নেই।
app.get('/api/backup/export', auth, async (req, res) => {
  if (req.user.role === 'employee') {
    return res.status(403).json({ error: 'কর্মচারীর জন্য ব্যাকআপ এক্সপোর্ট নেই' });
  }
  let users, entries, shops = [];
  if (req.user.role === 'root') {
    users = (await pool.query('SELECT * FROM users ORDER BY role, name')).rows;
    entries = (await pool.query(
      `${ledgerSelect} WHERE l.deleted_at IS NULL ORDER BY l.date DESC`)).rows;
    shops = (await pool.query('SELECT * FROM shops ORDER BY created_at')).rows;
  } else if (req.user.role === 'shopkeeper') {
    users = (await pool.query(
      `SELECT * FROM users WHERE id=$1 OR shopkeeper_id=$1 ORDER BY role, name`, [req.user.id])).rows;
    entries = (await pool.query(
      `${ledgerSelect} WHERE u.shopkeeper_id=$1 AND l.deleted_at IS NULL ORDER BY l.date DESC`, [req.user.id])).rows;
    shops = (await pool.query(
      'SELECT * FROM shops WHERE owner_id=$1 ORDER BY created_at', [req.user.id])).rows;
  } else {
    users = (await pool.query('SELECT * FROM users WHERE id=$1', [req.user.id])).rows;
    entries = (await pool.query(
      `${ledgerSelect} WHERE l.customer_id=$1 AND l.deleted_at IS NULL ORDER BY l.date DESC`, [req.user.id])).rows;
    if (req.user.shop_id) {
      shops = (await pool.query('SELECT * FROM shops WHERE id=$1', [req.user.shop_id])).rows;
    }
  }
  // নিজের নোটও নিজের ব্যাকআপে যায় (শুধু নিজেরগুলোই)।
  const notes = (await pool.query(
    'SELECT * FROM user_notes WHERE user_id=$1 ORDER BY updated_at DESC',
    [req.user.id])).rows;
  res.json({
    app: 'hisab-ghor', owner_phone: req.user.phone, owner_role: req.user.role,
    created_at: new Date().toISOString(),
    users: users.map(userJson), shops: shops.map(shopJson),
    entries: entries.map(entryJson),
    notes: notes.map(noteJson),
  });
});

app.post('/api/backup/import', auth, async (req, res) => {
  if (req.user.role === 'employee') {
    return res.status(403).json({ error: 'কর্মচারীর জন্য ব্যাকআপ ইমপোর্ট নেই' });
  }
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
  // নিজের নোট রিস্টোর — একই লেখা আগে থেকে থাকলে আবার নয়।
  const notes = Array.isArray(req.body?.notes) ? req.body.notes : [];
  for (const n of notes) {
    const body = String(n?.body || '').trim();
    if (!body || body.length > 5000) continue;
    const { rows: dup } = await pool.query(
      'SELECT 1 FROM user_notes WHERE user_id=$1 AND body=$2',
      [req.user.id, body]);
    if (dup.length) continue;
    await pool.query(
      'INSERT INTO user_notes(user_id, body) VALUES($1,$2)',
      [req.user.id, body]);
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
