// হিসাব ঘর — সার্ভার (Node.js + Express + PostgreSQL)
// সার্ভারই সত্যের উৎস। সব role/ownership যাচাই সার্ভারে হয় —
// অ্যাপের ফিল্টার শুধু UI সুবিধা, নিরাপত্তা নয়।
require('dotenv').config();
const express = require('express');
const cors = require('cors');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { Pool } = require('pg');

const PORT = process.env.PORT || 3000;
const JWT_SECRET = process.env.JWT_SECRET || 'dev-only-change-me';
const pool = new Pool({
  connectionString: process.env.DATABASE_URL ||
    'postgres://hisabghor:change-me@localhost:5432/hisabghor',
});

const app = express();
app.use(cors());
app.use(express.json({ limit: '5mb' }));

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
}

const userJson = (u) => ({
  id: u.id, name: u.name, phone: u.phone, role: u.role,
  shopkeeper_id: u.shopkeeper_id, shop_name: u.shop_name,
  shop_address: u.shop_address || null,
  address: u.address || null,
  created_at: u.created_at instanceof Date ? u.created_at.toISOString() : (u.created_at || null),
});

const entryJson = (e) => ({
  id: e.id, customer_id: e.customer_id, customer_name: e.customer_name,
  type: e.type, amount: Number(e.amount),
  date: e.date instanceof Date ? e.date.toISOString().slice(0, 10) : e.date,
  note: e.note || '', created_by: e.created_by,
  payment_method: e.payment_method || null,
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
function auth(req, res, next) {
  const h = req.headers.authorization || '';
  const token = h.startsWith('Bearer ') ? h.slice(7) : null;
  if (!token) return res.status(401).json({ error: 'লগইন প্রয়োজন' });
  try {
    req.user = jwt.verify(token, JWT_SECRET);
    next();
  } catch {
    return res.status(401).json({ error: 'সেশন শেষ — আবার লগইন করুন' });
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

// ---------- সেটিংস (মালিকের দেওয়া) ----------
// Google OAuth Client ID একবার মালিক প্যানেলে দিলে সব অ্যাপ সেখান
// থেকে নেয় — প্রত্যেকে নিজের ফোনের জিমেইল বেছে ব্যাকআপ চালু করে।
// Client ID গোপন কিছু নয় (অ্যাপে এমবেড থাকে), তাই GET পাবলিক।
app.get('/api/config', async (req, res) => {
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
  const { rows } = await pool.query('SELECT * FROM users WHERE phone=$1', [String(phone).trim()]);
  if (!rows.length) return res.status(401).json({ error: 'মোবাইল নম্বর বা পিন ভুল' });
  const ok = await bcrypt.compare(String(pin), rows[0].pin_hash);
  if (!ok) return res.status(401).json({ error: 'মোবাইল নম্বর বা পিন ভুল' });
  const user = rows[0];
  const token = jwt.sign({ id: user.id, phone: user.phone, role: user.role }, JWT_SECRET, { expiresIn: '30d' });
  res.json({ token, user: userJson(user) });
});

// ---------- নিজে নিজে অ্যাকাউন্ট (পাবলিক নিবন্ধন) ----------
// দোকানদার ও কাস্টমার অ্যাপ থেকেই নিজের অ্যাকাউন্ট খুলতে পারে।
// কাস্টমারকে অবশ্যই একটি দোকান বেছে নিতে হয় (shopkeeper_id)।
app.get('/api/shops', async (req, res) => {
  const { rows } = await pool.query(
    `SELECT id, name, phone, shop_name, shop_address FROM users WHERE role='shopkeeper' ORDER BY shop_name NULLS LAST, name`);
  res.json({ shops: rows });
});

app.post('/api/auth/register', async (req, res) => {
  const { name, phone, pin, role, shop_name, shopkeeper_id } = req.body || {};
  if (!name || !phone || !pin) return res.status(400).json({ error: 'নাম, মোবাইল নম্বর ও পিন দিন' });
  const phoneStr = String(phone).trim();
  if (!/^01[3-9]\d{8}$/.test(phoneStr)) return res.status(400).json({ error: 'সঠিক ১১ সংখ্যার মোবাইল নম্বর দিন' });
  if (!/^\d{4}$/.test(String(pin))) return res.status(400).json({ error: '৪ সংখ্যার পিন দিন' });
  if (!['shopkeeper', 'customer'].includes(role)) return res.status(400).json({ error: 'দোকানদার বা কাস্টমার বেছে নিন' });
  let shopId = null;
  let shopName = null;
  if (role === 'shopkeeper') {
    if (!shop_name || !String(shop_name).trim()) return res.status(400).json({ error: 'দোকানের নাম দিন' });
    shopName = String(shop_name).trim();
  } else {
    if (!shopkeeper_id) return res.status(400).json({ error: 'দোকান বেছে নিন' });
    const { rows } = await pool.query(`SELECT id FROM users WHERE id=$1 AND role='shopkeeper'`, [shopkeeper_id]);
    if (!rows.length) return res.status(400).json({ error: 'দোকান খুঁজে পাওয়া যায়নি — সঠিক দোকান বেছে নিন' });
    shopId = rows[0].id;
  }
  try {
    const hash = await bcrypt.hash(String(pin), 10);
    const { rows } = await pool.query(
      `INSERT INTO users(name,phone,pin_hash,role,shopkeeper_id,shop_name)
       VALUES($1,$2,$3,$4,$5,$6) RETURNING *`,
      [String(name).trim(), phoneStr, hash, role, shopId, shopName]);
    const user = rows[0];
    const token = jwt.sign({ id: user.id, phone: user.phone, role: user.role }, JWT_SECRET, { expiresIn: '30d' });
    res.status(201).json({ token, user: userJson(user) });
  } catch (e) {
    if (e.code === '23505') return res.status(409).json({ error: 'এই মোবাইল নম্বরে অ্যাকাউন্ট আছে — লগইন করুন' });
    throw e;
  }
});

app.get('/api/me', auth, async (req, res) => {
  const { rows } = await pool.query('SELECT * FROM users WHERE id=$1', [req.user.id]);
  if (!rows.length) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
  res.json({ user: userJson(rows[0]) });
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
    `UPDATE users SET name=$1, shop_name=$2, shop_address=$3, address=$4 WHERE id=$5 RETURNING *`,
    [newName, newShopName, newShopAddress, newAddress, req.user.id]);
  res.json({ user: userJson(upd[0]) });
});

// ---------- Users ----------
app.get('/api/users', auth, async (req, res) => {
  let rows;
  if (req.user.role === 'root') {
    rows = (await pool.query('SELECT * FROM users ORDER BY role, name')).rows;
  } else if (req.user.role === 'shopkeeper') {
    rows = (await pool.query(
      `SELECT * FROM users WHERE id=$1 OR shopkeeper_id=$1 ORDER BY role, name`, [req.user.id])).rows;
  } else {
    rows = (await pool.query('SELECT * FROM users WHERE id=$1', [req.user.id])).rows;
  }
  res.json({ users: rows.map(userJson) });
});

app.get('/api/customers', auth, async (req, res) => {
  let rows;
  if (req.user.role === 'root') {
    rows = (await pool.query(`SELECT * FROM users WHERE role='customer' ORDER BY name`)).rows;
  } else if (req.user.role === 'shopkeeper') {
    rows = (await pool.query(
      `SELECT * FROM users WHERE role='customer' AND shopkeeper_id=$1 ORDER BY name`, [req.user.id])).rows;
  } else {
    rows = (await pool.query(`SELECT * FROM users WHERE id=$1`, [req.user.id])).rows;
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
       VALUES($1,$2,$3,$4,$5,$6) RETURNING *`,
      [name, String(phone).trim(), hash, role, shopId, shop_name || null]);
    res.status(201).json({ user: userJson(rows[0]) });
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
    `UPDATE users SET name=COALESCE($1,name), phone=COALESCE($2,phone) WHERE id=$3 RETURNING *`,
    [name || null, phone ? String(phone).trim() : null, req.params.id]);
  res.json({ user: userJson(rows[0]) });
});

app.delete('/api/users/:id', auth, requireRole('root'), async (req, res) => {
  if (req.params.id === req.user.id) return res.status(400).json({ error: 'নিজের অ্যাকাউন্ট মোছা যায় না' });
  const r = await pool.query('DELETE FROM users WHERE id=$1', [req.params.id]);
  if (!r.rowCount) return res.status(404).json({ error: 'ব্যবহারকারী পাওয়া যায়নি' });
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
  const { customer_id, type, amount, date, note, payment_method } = req.body || {};
  if (!(await assertCustomerAccess(req, res, customer_id))) return;
  if (!['baki', 'joma'].includes(type)) return res.status(400).json({ error: 'type বাকি বা জমা হতে হবে' });
  const amt = Number(amount);
  if (!amt || amt <= 0) return res.status(400).json({ error: 'সঠিক টাকার পরিমাণ দিন' });
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(date || ''))) return res.status(400).json({ error: 'তারিখ YYYY-MM-DD হতে হবে' });
  const { rows } = await pool.query(
    `INSERT INTO ledger(customer_id,type,amount,date,note,created_by,payment_method)
     VALUES($1,$2,$3,$4,$5,$6,$7) RETURNING *`,
    [customer_id, type, amt, date, note || '', req.user.id, validPaymentMethod(payment_method)]);
  const named = await pool.query(
    `SELECT l.*, u.name AS customer_name FROM ledger l JOIN users u ON u.id=l.customer_id WHERE l.id=$1`,
    [rows[0].id]);
  res.status(201).json({ entry: entryJson(named.rows[0]) });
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
