require('dotenv').config();
const express = require('express');
const cors = require('cors');
const jwt = require('jsonwebtoken');
const { v4: uuidv4 } = require('uuid');

const { loadDb, saveDb, hashPassword } = require('./db');
const xui = require('./xuiClient');

const app = express();
app.use(cors());
app.use(express.json());

const PORT = Number(process.env.PORT || 3000);
const JWT_SECRET = process.env.JWT_SECRET || 'v2box_pro_default_secret_change_me';

function signToken(payload) {
  return jwt.sign(payload, JWT_SECRET, { expiresIn: '30d' });
}

function requireRole(expectedRole) {
  return (req, res, next) => {
    const auth = req.headers.authorization || '';
    const token = auth.startsWith('Bearer ') ? auth.slice(7) : '';
    if (!token) {
      return res.status(401).json({ error: 'توکن احراز هویت ارسال نشده است.' });
    }
    try {
      const decoded = jwt.verify(token, JWT_SECRET);
      if (decoded.role !== expectedRole) {
        return res.status(403).json({ error: 'دسترسی غیرمجاز.' });
      }
      req.auth = decoded;
      next();
    } catch {
      return res.status(401).json({ error: 'توکن نامعتبر یا منقضی شده است.' });
    }
  };
}

function sanitizeUser(user) {
  const { passwordHash, ...rest } = user;
  return { ...rest, passwordHash: '' };
}

function sanitizePanelConfig(panelConfig) {
  return {
    baseUrl: panelConfig.baseUrl || '',
    webBasePath: panelConfig.webBasePath || '',
    username: panelConfig.username || '',
    allowSelfSignedCert: Boolean(panelConfig.allowSelfSignedCert),
    selectedInboundIds: panelConfig.selectedInboundIds || [],
    defaultTrafficGb: panelConfig.defaultTrafficGb ?? 50,
    defaultExpiryDays: panelConfig.defaultExpiryDays ?? 30,
    defaultLimitIp: panelConfig.defaultLimitIp ?? 2,
    isConnected: Boolean(panelConfig.isConnected),
  };
}

// Health check
app.get('/health', (_req, res) => {
  res.json({ ok: true, service: 'v2box-pro-backend', time: new Date().toISOString() });
});

// ==================== USER AUTH ====================

app.post('/api/auth/register', (req, res) => {
  const { username = '', emailOrPhone = '', password = '' } = req.body || {};
  const cleanUser = String(username).trim();
  if (cleanUser.length < 3) {
    return res.status(400).json({ error: 'نام کاربری باید حداقل ۳ کاراکتر باشد.' });
  }
  if (String(password).length < 4) {
    return res.status(400).json({ error: 'رمز عبور باید حداقل ۴ کاراکتر باشد.' });
  }

  const db = loadDb();
  const exists = db.users.some(
    (u) => u.username.toLowerCase() === cleanUser.toLowerCase()
  );
  if (exists) {
    return res.status(409).json({ error: 'این نام کاربری قبلاً ثبت شده است.' });
  }

  const newUser = {
    id: uuidv4(),
    username: cleanUser,
    emailOrPhone: String(emailOrPhone).trim(),
    passwordHash: hashPassword(String(password)),
    status: 'pending',
    createdAt: new Date().toISOString(),
    approvedAt: null,
    subId: uuidv4().replace(/-/g, '').slice(0, 12),
    trafficLimitGb: db.panelConfig.defaultTrafficGb ?? 50,
    expiryTimestampMs: 0,
    configs: [],
  };

  db.users.unshift(newUser);
  saveDb(db);
  res.status(201).json({ ok: true, user: sanitizeUser(newUser) });
});

app.post('/api/auth/login', (req, res) => {
  const { username = '', password = '' } = req.body || {};
  const cleanUser = String(username).trim().toLowerCase();
  const passHash = hashPassword(String(password));

  const db = loadDb();
  const user = db.users.find(
    (u) => u.username.toLowerCase() === cleanUser && u.passwordHash === passHash
  );

  if (!user) {
    return res.status(401).json({ error: 'نام کاربری یا رمز عبور اشتباه است.' });
  }
  if (user.status === 'pending') {
    return res.status(403).json({ error: 'حساب شما ثبت شده و در انتظار تایید ادمین است.' });
  }
  if (user.status === 'rejected') {
    return res.status(403).json({ error: 'درخواست عضویت شما توسط ادمین رد شده است.' });
  }
  if (user.status === 'disabled') {
    return res.status(403).json({ error: 'حساب کاربری شما غیرفعال شده است.' });
  }

  const token = signToken({ role: 'user', userId: user.id });
  res.json({ token, user: sanitizeUser(user) });
});

app.get('/api/user/me', requireRole('user'), async (req, res) => {
  const db = loadDb();
  const user = db.users.find((u) => u.id === req.auth.userId);
  if (!user) {
    return res.status(404).json({ error: 'کاربر پیدا نشد.' });
  }
  if (user.status !== 'approved') {
    return res.status(403).json({ error: 'حساب کاربری شما دیگر فعال نیست.' });
  }

  let traffics = [];
  if (db.panelConfig.isConnected && db.panelConfig.baseUrl) {
    const emails = (user.configs || [])
      .filter((c) => !c.isManual && c.clientEmail)
      .map((c) => c.clientEmail);
    try {
      traffics = await xui.getUserTraffics(db.panelConfig, emails);
    } catch {
      traffics = [];
    }
  }

  res.json({ user: sanitizeUser(user), traffics });
});

// ==================== ADMIN AUTH & PANEL ====================

app.post('/api/admin/login', (req, res) => {
  const { username = '', password = '' } = req.body || {};
  const db = loadDb();
  const valid =
    String(username).trim().toLowerCase() === db.admin.username.toLowerCase() &&
    hashPassword(String(password)) === db.admin.passwordHash;

  if (!valid) {
    return res.status(401).json({ error: 'نام کاربری یا رمز عبور ادمین اشتباه است.' });
  }

  const token = signToken({ role: 'admin', username: db.admin.username });
  res.json({
    token,
    panelConfig: sanitizePanelConfig(db.panelConfig),
  });
});

app.put('/api/admin/credentials', requireRole('admin'), (req, res) => {
  const { username = '', password = '' } = req.body || {};
  if (!String(username).trim() || String(password).length < 4) {
    return res.status(400).json({ error: 'نام کاربری معتبر و رمز عبور حداقل ۴ کاراکتری وارد کنید.' });
  }
  const db = loadDb();
  db.admin.username = String(username).trim();
  db.admin.passwordHash = hashPassword(String(password));
  saveDb(db);
  res.json({ ok: true });
});

app.get('/api/admin/panel', requireRole('admin'), (_req, res) => {
  const db = loadDb();
  res.json({ panelConfig: sanitizePanelConfig(db.panelConfig) });
});

app.post('/api/admin/panel/connect', requireRole('admin'), async (req, res) => {
  const db = loadDb();
  const body = req.body || {};
  const candidate = {
    baseUrl: body.baseUrl ?? db.panelConfig.baseUrl,
    webBasePath: body.webBasePath ?? db.panelConfig.webBasePath,
    username: body.username ?? db.panelConfig.username,
    password: body.password ? String(body.password) : db.panelConfig.password,
    allowSelfSignedCert:
      body.allowSelfSignedCert !== undefined
        ? Boolean(body.allowSelfSignedCert)
        : db.panelConfig.allowSelfSignedCert,
    defaultTrafficGb: Number(body.defaultTrafficGb ?? db.panelConfig.defaultTrafficGb ?? 50),
    defaultExpiryDays: Number(body.defaultExpiryDays ?? db.panelConfig.defaultExpiryDays ?? 30),
    defaultLimitIp: Number(body.defaultLimitIp ?? db.panelConfig.defaultLimitIp ?? 2),
    selectedInboundIds: db.panelConfig.selectedInboundIds || [],
    isConnected: false,
  };

  try {
    const inbounds = await xui.getInbounds(candidate);
    const supportedIds = inbounds
      .filter((i) => i.enable && ['vless', 'vmess', 'trojan', 'shadowsocks'].includes(i.protocol))
      .map((i) => i.id);

    const selected =
      candidate.selectedInboundIds.length > 0
        ? candidate.selectedInboundIds.filter((id) => supportedIds.includes(id))
        : supportedIds;

    candidate.selectedInboundIds = selected;
    candidate.isConnected = true;

    db.panelConfig = candidate;
    saveDb(db);

    res.json({
      panelConfig: sanitizePanelConfig(db.panelConfig),
      inbounds,
    });
  } catch (err) {
    res.status(400).json({ error: err.message || 'خطا در اتصال به پنل 3x-ui' });
  }
});

app.get('/api/admin/inbounds', requireRole('admin'), async (_req, res) => {
  const db = loadDb();
  if (!db.panelConfig.baseUrl) {
    return res.status(400).json({ error: 'ابتدا پنل 3x-ui را متصل کنید.' });
  }
  try {
    const inbounds = await xui.getInbounds(db.panelConfig);
    res.json({
      inbounds,
      selectedInboundIds: db.panelConfig.selectedInboundIds || [],
    });
  } catch (err) {
    res.status(400).json({ error: err.message || 'خطا در دریافت اینباندها' });
  }
});

app.put('/api/admin/inbounds/selection', requireRole('admin'), (req, res) => {
  const ids = Array.isArray(req.body?.selectedInboundIds)
    ? req.body.selectedInboundIds.map(Number)
    : [];
  const db = loadDb();
  db.panelConfig.selectedInboundIds = ids;
  saveDb(db);
  res.json({ panelConfig: sanitizePanelConfig(db.panelConfig) });
});

app.get('/api/admin/users', requireRole('admin'), (_req, res) => {
  const db = loadDb();
  res.json({ users: db.users.map(sanitizeUser) });
});

app.post('/api/admin/users/:id/approve', requireRole('admin'), async (req, res) => {
  const db = loadDb();
  if (!db.panelConfig.isConnected || !db.panelConfig.baseUrl) {
    return res.status(400).json({ error: 'ابتدا پنل 3x-ui را متصل کنید.' });
  }

  const idx = db.users.findIndex((u) => u.id === req.params.id);
  if (idx === -1) {
    return res.status(404).json({ error: 'کاربر پیدا نشد.' });
  }

  const trafficGb = Number(req.body?.trafficGb ?? db.panelConfig.defaultTrafficGb ?? 50);
  const expiryDays = Number(req.body?.expiryDays ?? db.panelConfig.defaultExpiryDays ?? 30);

  try {
    const allInbounds = await xui.getInbounds(db.panelConfig);
    const selectedIds = db.panelConfig.selectedInboundIds || [];
    const selectedInbounds = allInbounds.filter(
      (i) =>
        selectedIds.includes(i.id) &&
        i.enable &&
        ['vless', 'vmess', 'trojan', 'shadowsocks'].includes(i.protocol)
    );

    if (selectedInbounds.length === 0) {
      return res.status(400).json({ error: 'حداقل یک اینباند فعال در تب «اینباندها» انتخاب کنید.' });
    }

    const user = db.users[idx];
    const expiryTimestampMs =
      expiryDays > 0 ? Date.now() + expiryDays * 24 * 60 * 60 * 1000 : 0;

    const configs = await xui.provisionUserOnInbounds({
      panelConfig: db.panelConfig,
      selectedInbounds,
      username: user.username,
      subId: user.subId,
      trafficLimitGb: trafficGb,
      expiryTimestampMs,
    });

    db.users[idx] = {
      ...user,
      status: 'approved',
      approvedAt: new Date().toISOString(),
      trafficLimitGb: trafficGb,
      expiryTimestampMs,
      configs,
    };
    saveDb(db);

    res.json({ user: sanitizeUser(db.users[idx]) });
  } catch (err) {
    res.status(400).json({ error: err.message || 'خطا در ساخت کاربر روی 3x-ui' });
  }
});

app.post('/api/admin/users/:id/reject', requireRole('admin'), (req, res) => {
  const db = loadDb();
  const idx = db.users.findIndex((u) => u.id === req.params.id);
  if (idx === -1) return res.status(404).json({ error: 'کاربر پیدا نشد.' });

  db.users[idx].status = 'rejected';
  saveDb(db);
  res.json({ user: sanitizeUser(db.users[idx]) });
});

app.post('/api/admin/users/:id/revoke', requireRole('admin'), async (req, res) => {
  const db = loadDb();
  const idx = db.users.findIndex((u) => u.id === req.params.id);
  if (idx === -1) return res.status(404).json({ error: 'کاربر پیدا نشد.' });

  const user = db.users[idx];
  if (db.panelConfig.isConnected && Array.isArray(user.configs) && user.configs.length > 0) {
    try {
      await xui.revokeUserFromPanel(db.panelConfig, user.configs);
    } catch {
      // still disable locally
    }
  }

  db.users[idx] = {
    ...user,
    status: 'disabled',
    configs: [],
  };
  saveDb(db);
  res.json({ user: sanitizeUser(db.users[idx]) });
});

app.listen(PORT, '0.0.0.0', () => {
  console.log(`V2Box Pro Backend running on http://0.0.0.0:${PORT}`);
});
