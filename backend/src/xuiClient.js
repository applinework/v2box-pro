const https = require('https');
const axios = require('axios');
const { v4: uuidv4 } = require('uuid');

function normalizeBaseUrl(panelConfig) {
  let url = (panelConfig.baseUrl || '').trim();
  while (url.endsWith('/')) url = url.slice(0, -1);

  let basePath = (panelConfig.webBasePath || '').trim();
  if (basePath) {
    if (!basePath.startsWith('/')) basePath = `/${basePath}`;
    while (basePath.endsWith('/')) basePath = basePath.slice(0, -1);
    if (!url.endsWith(basePath)) {
      return `${url}${basePath}`;
    }
  }
  return url;
}

function getServerHost(panelConfig) {
  try {
    return new URL((panelConfig.baseUrl || '').trim()).hostname;
  } catch {
    return '';
  }
}

function createHttpClient(panelConfig) {
  const httpsAgent = new https.Agent({
    rejectUnauthorized: !panelConfig.allowSelfSignedCert,
    family: 4,
  });

  return axios.create({
    baseURL: normalizeBaseUrl(panelConfig),
    timeout: 25000,
    httpsAgent,
    validateStatus: (status) => status < 500,
  });
}

function buildPanelHeaders(panelConfig, cookieHeader = '') {
  const baseUrl = normalizeBaseUrl(panelConfig);
  let origin = baseUrl;
  try {
    origin = new URL(baseUrl).origin;
  } catch {
    // keep baseUrl
  }
  const headers = {
    Origin: origin,
    Referer: `${baseUrl}/`,
    'X-Requested-With': 'XMLHttpRequest',
    'Sec-Fetch-Site': 'same-origin',
    'Sec-Fetch-Mode': 'cors',
    'Sec-Fetch-Dest': 'empty',
    'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
  };
  if (cookieHeader) headers.Cookie = cookieHeader;
  return headers;
}

async function loginToPanel(panelConfig) {
  const baseUrl = normalizeBaseUrl(panelConfig);
  const client = createHttpClient(panelConfig);

  // Warm up GET / to capture any pre-login/CSRF cookies if panel issues them
  let preCookies = '';
  try {
    const pre = await client.get('/', {
      headers: buildPanelHeaders(panelConfig),
    });
    const rawPre = pre.headers['set-cookie'] || [];
    preCookies = rawPre.map((c) => c.split(';')[0]).join('; ');
  } catch {
    // ignore pre-login fetch failure
  }

  const body = new URLSearchParams({
    username: (panelConfig.username || '').trim(),
    password: panelConfig.password || '',
  });

  const res = await client.post('/login', body.toString(), {
    headers: {
      ...buildPanelHeaders(panelConfig, preCookies),
      'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
    },
  });

  if (res.status !== 200 || !res.data || res.data.success !== true) {
    const preview =
      typeof res.data === 'object'
        ? JSON.stringify(res.data)
        : String(res.data || '').slice(0, 180);
    console.error(`[3x-ui login failed] url=${baseUrl}/login status=${res.status} body=${preview}`);
    throw new Error(
      res.data?.msg ||
        `خطای ورود به پنل (HTTP ${res.status} - ${baseUrl}/login): ${preview || 'دسترسی رد شد (403)'}`
    );
  }

  const rawCookies = res.headers['set-cookie'] || [];
  const cookieHeader = rawCookies.map((c) => c.split(';')[0]).join('; ') || preCookies;
  if (!cookieHeader) {
    throw new Error('کوکی احراز هویت از پنل 3x-ui دریافت نشد.');
  }
  return { client, cookieHeader };
}

function parseInbound(raw) {
  const safeParse = (v) => {
    if (v && typeof v === 'object') return v;
    if (typeof v === 'string' && v.trim()) {
      try {
        return JSON.parse(v);
      } catch {
        return {};
      }
    }
    return {};
  };

  const settings = safeParse(raw.settings);
  const streamSettings = safeParse(raw.streamSettings);
  const protocol = String(raw.protocol || 'vless').toLowerCase();

  return {
    id: Number(raw.id || 0),
    up: Number(raw.up || 0),
    down: Number(raw.down || 0),
    total: Number(raw.total || 0),
    remark: raw.remark || `Inbound #${raw.id}`,
    enable: Boolean(raw.enable),
    expiryTime: Number(raw.expiryTime || 0),
    listen: raw.listen || '',
    port: Number(raw.port || 443),
    protocol,
    tag: raw.tag || '',
    settings,
    streamSettings,
    clientStats: Array.isArray(raw.clientStats) ? raw.clientStats : [],
  };
}

async function getInbounds(panelConfig) {
  const { client, cookieHeader } = await loginToPanel(panelConfig);
  const res = await client.get('/panel/api/inbounds/list', {
    headers: buildPanelHeaders(panelConfig, cookieHeader),
  });

  if (!res.data || res.data.success !== true) {
    throw new Error(res.data?.msg || 'خطا در دریافت لیست اینباندها');
  }
  const obj = Array.isArray(res.data.obj) ? res.data.obj : [];
  return obj.map(parseInbound);
}

function buildClientPayload({
  inbound,
  clientUuid,
  email,
  subId,
  totalBytes,
  expiryTimestampMs,
  limitIp,
}) {
  const proto = inbound.protocol;
  const network = inbound.streamSettings?.network || 'tcp';
  const security = inbound.streamSettings?.security || 'none';

  if (proto === 'vless') {
    const isVision =
      (network === 'tcp' || network === 'raw') &&
      (security === 'reality' || security === 'tls');
    return {
      id: clientUuid,
      flow: isVision ? 'xtls-rprx-vision' : '',
      email,
      limitIp,
      totalGB: totalBytes,
      expiryTime: expiryTimestampMs,
      enable: true,
      tgId: '',
      subId,
      reset: 0,
    };
  }
  if (proto === 'vmess') {
    return {
      id: clientUuid,
      email,
      limitIp,
      totalGB: totalBytes,
      expiryTime: expiryTimestampMs,
      enable: true,
      tgId: '',
      subId,
      reset: 0,
    };
  }
  if (proto === 'trojan') {
    const password = clientUuid.replace(/-/g, '').slice(0, 16);
    return {
      password,
      email,
      limitIp,
      totalGB: totalBytes,
      expiryTime: expiryTimestampMs,
      enable: true,
      tgId: '',
      subId,
      reset: 0,
    };
  }
  // shadowsocks
  const password = Buffer.from(clientUuid.slice(0, 16)).toString('base64');
  return {
    method: '',
    password,
    email,
    limitIp,
    totalGB: totalBytes,
    expiryTime: expiryTimestampMs,
    enable: true,
    tgId: '',
    subId,
    reset: 0,
  };
}

function buildConfigLink({ inbound, serverHost, clientSecret, flow, remark }) {
  const host =
    inbound.listen && inbound.listen !== '0.0.0.0' ? inbound.listen : serverHost;
  const port = inbound.port;
  const stream = inbound.streamSettings || {};
  const network = stream.network || 'tcp';
  const security = stream.security || 'none';
  const encodedRemark = encodeURIComponent(remark);

  if (inbound.protocol === 'vmess') {
    let wsPath = '';
    let wsHost = '';
    if (network === 'ws' && stream.wsSettings) {
      wsPath = stream.wsSettings.path || '/';
      wsHost = stream.wsSettings.headers?.Host || stream.wsSettings.host || '';
    }
    const sni =
      security === 'tls' && stream.tlsSettings
        ? stream.tlsSettings.serverName || ''
        : '';
    const vmessObj = {
      v: '2',
      ps: remark,
      add: host,
      port: String(port),
      id: clientSecret,
      aid: '0',
      scy: 'auto',
      net: network,
      type: 'none',
      host: wsHost,
      path: wsPath,
      tls: security === 'tls' ? 'tls' : '',
      sni,
    };
    return `vmess://${Buffer.from(JSON.stringify(vmessObj)).toString('base64')}`;
  }

  if (inbound.protocol === 'shadowsocks') {
    const method = inbound.settings?.method || 'aes-256-gcm';
    const serverPassword = inbound.settings?.password || '';
    const fullPass = serverPassword ? `${serverPassword}:${clientSecret}` : clientSecret;
    const userInfo = Buffer.from(`${method}:${fullPass}`).toString('base64');
    return `ss://${userInfo}@${host}:${port}#${encodedRemark}`;
  }

  const params = new URLSearchParams({
    type: network,
    security,
  });

  if (inbound.protocol === 'vless') {
    params.set('encryption', 'none');
    if (flow) params.set('flow', flow);
  }

  if (network === 'ws' && stream.wsSettings) {
    if (stream.wsSettings.path) params.set('path', stream.wsSettings.path);
    const h = stream.wsSettings.host || stream.wsSettings.headers?.Host;
    if (h) params.set('host', h);
  } else if (network === 'grpc' && stream.grpcSettings?.serviceName) {
    params.set('serviceName', stream.grpcSettings.serviceName);
  } else if (network === 'httpupgrade' && stream.httpupgradeSettings) {
    if (stream.httpupgradeSettings.path) params.set('path', stream.httpupgradeSettings.path);
    if (stream.httpupgradeSettings.host) params.set('host', stream.httpupgradeSettings.host);
  } else if (network === 'xhttp' && stream.xhttpSettings) {
    if (stream.xhttpSettings.path) params.set('path', stream.xhttpSettings.path);
    if (stream.xhttpSettings.host) params.set('host', stream.xhttpSettings.host);
    if (stream.xhttpSettings.mode) params.set('mode', stream.xhttpSettings.mode);
  }

  if (security === 'tls' && stream.tlsSettings) {
    if (stream.tlsSettings.serverName) params.set('sni', stream.tlsSettings.serverName);
    if (stream.tlsSettings.settings?.fingerprint) {
      params.set('fp', stream.tlsSettings.settings.fingerprint);
    }
  } else if (security === 'reality' && stream.realitySettings) {
    const rs = stream.realitySettings;
    if (Array.isArray(rs.serverNames) && rs.serverNames.length > 0) {
      params.set('sni', rs.serverNames[0]);
    }
    if (Array.isArray(rs.shortIds) && rs.shortIds.length > 0) {
      params.set('sid', rs.shortIds[0]);
    }
    if (rs.settings?.publicKey) params.set('pbk', rs.settings.publicKey);
    params.set('fp', rs.settings?.fingerprint || 'chrome');
    if (rs.settings?.spiderX) params.set('spx', rs.settings.spiderX);
  }

  const scheme = inbound.protocol === 'trojan' ? 'trojan' : 'vless';
  return `${scheme}://${clientSecret}@${host}:${port}?${params.toString()}#${encodedRemark}`;
}

async function provisionUserOnInbounds({
  panelConfig,
  selectedInbounds,
  username,
  subId,
  trafficLimitGb,
  expiryTimestampMs,
}) {
  const { client, cookieHeader } = await loginToPanel(panelConfig);
  const totalBytes = trafficLimitGb > 0 ? trafficLimitGb * 1024 * 1024 * 1024 : 0;
  const host = getServerHost(panelConfig);
  const createdConfigs = [];

  for (const inbound of selectedInbounds) {
    if (!inbound.enable) continue;
    if (!['vless', 'vmess', 'trojan', 'shadowsocks'].includes(inbound.protocol)) continue;

    const clientUuid = uuidv4();
    const sanitized = username.replace(/[^a-zA-Z0-9_-]/g, '');
    const uniqueEmail = `${sanitized}_in${inbound.id}_${subId.slice(0, 4)}`;

    const payload = buildClientPayload({
      inbound,
      clientUuid,
      email: uniqueEmail,
      subId,
      totalBytes,
      expiryTimestampMs,
      limitIp: panelConfig.defaultLimitIp || 2,
    });

    const form = new URLSearchParams({
      id: String(inbound.id),
      settings: JSON.stringify({ clients: [payload] }),
    });

    const res = await client.post('/panel/api/inbounds/addClient', form.toString(), {
      headers: {
        ...buildPanelHeaders(panelConfig, cookieHeader),
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
      },
    });

    if (!res.data || res.data.success !== true) {
      throw new Error(
        `خطا در ساخت کلاینت روی اینباند ${inbound.remark}: ${res.data?.msg || 'نامشخص'}`
      );
    }

    const clientSecret =
      inbound.protocol === 'trojan' || inbound.protocol === 'shadowsocks'
        ? payload.password
        : clientUuid;

    const shareLink = buildConfigLink({
      inbound,
      serverHost: host,
      clientSecret,
      flow: payload.flow || '',
      remark: `${inbound.remark} (${username})`,
    });

    createdConfigs.push({
      id: uuidv4(),
      inboundId: inbound.id,
      clientId: clientSecret,
      clientEmail: uniqueEmail,
      remark: inbound.remark,
      protocol: inbound.protocol,
      address: host,
      port: inbound.port,
      shareLink,
      isManual: false,
    });
  }

  return createdConfigs;
}

async function revokeUserFromPanel(panelConfig, userConfigs) {
  const { client, cookieHeader } = await loginToPanel(panelConfig);
  for (const item of userConfigs) {
    if (item.isManual || !item.inboundId) continue;
    const identifier =
      item.protocol === 'vless' || item.protocol === 'vmess'
        ? item.clientId
        : item.clientEmail;
    try {
      await client.post(
        `/panel/api/inbounds/${item.inboundId}/delClient/${encodeURIComponent(identifier)}`,
        null,
        { headers: buildPanelHeaders(panelConfig, cookieHeader) }
      );
    } catch {
      // ignore if already deleted
    }
  }
}

async function getUserTraffics(panelConfig, clientEmails) {
  if (!clientEmails.length) return [];
  const { client, cookieHeader } = await loginToPanel(panelConfig);
  const results = [];
  for (const email of clientEmails) {
    try {
      const res = await client.get(
        `/panel/api/inbounds/getClientTraffics/${encodeURIComponent(email)}`,
        { headers: buildPanelHeaders(panelConfig, cookieHeader) }
      );
      if (res.data?.success && res.data.obj) {
        results.push(res.data.obj);
      }
    } catch {
      // ignore individual failures
    }
  }
  return results;
}

module.exports = {
  loginToPanel,
  getInbounds,
  provisionUserOnInbounds,
  revokeUserFromPanel,
  getUserTraffics,
};
