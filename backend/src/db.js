const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const DATA_DIR = path.join(__dirname, '..', 'data');
const DB_FILE = path.join(DATA_DIR, 'db.json');

function hashPassword(raw) {
  return crypto.createHash('sha256').update(`v2box_srv_salt::${raw}`).digest('hex');
}

function defaultState() {
  return {
    admin: {
      username: process.env.DEFAULT_ADMIN_USER || 'admin',
      passwordHash: hashPassword(process.env.DEFAULT_ADMIN_PASS || 'admin123'),
    },
    panelConfig: {
      baseUrl: '',
      webBasePath: '',
      username: '',
      password: '',
      allowSelfSignedCert: true,
      selectedInboundIds: [],
      defaultTrafficGb: 50,
      defaultExpiryDays: 30,
      defaultLimitIp: 2,
      isConnected: false,
    },
    users: [],
  };
}

function loadDb() {
  if (!fs.existsSync(DATA_DIR)) {
    fs.mkdirSync(DATA_DIR, { recursive: true });
  }
  if (!fs.existsSync(DB_FILE)) {
    const initial = defaultState();
    saveDb(initial);
    return initial;
  }
  try {
    const raw = fs.readFileSync(DB_FILE, 'utf8');
    return JSON.parse(raw);
  } catch {
    const initial = defaultState();
    saveDb(initial);
    return initial;
  }
}

function saveDb(state) {
  if (!fs.existsSync(DATA_DIR)) {
    fs.mkdirSync(DATA_DIR, { recursive: true });
  }
  const tmpFile = `${DB_FILE}.tmp`;
  fs.writeFileSync(tmpFile, JSON.stringify(state, null, 2), 'utf8');
  fs.renameSync(tmpFile, DB_FILE);
}

module.exports = {
  loadDb,
  saveDb,
  hashPassword,
};
