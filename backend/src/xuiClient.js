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

function mergeCookies(existing, setCookieHeaders) {
  const map = new Map();
  if (existing) {
    for (const part of existing.split(';')) {
      const idx = part.indexOf('=');
      if (idx > 0) {
        map.set(part.slice(0, idx).trim(), part.slice(idx + 1).trim());
      }
    }
  }
  for (const raw of setCookieHeaders || []) {
    const first = String(raw).split(';')[0];
    const idx = first.indexOf('=');
    if (idx > 0) {
      map.set(first.slice(0, idx).trim(), first.slice(idx + 1).trim());
    }
  }
  return Array.from(map.entries())
    .map(([k, v]) => `${k}=${v}`)
    .join('; ');
}

function buildPanelHeaders(panelConfig, { cookieHeader = '', csrfToken = '', bearerToken = '' } = {}) {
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
    Accept: 'application/json, text/plain, */*',
    'X-Requested-With': 'XMLHttpRequest',
    'Sec-Fetch-Site': 'same-origin',
    'Sec-Fetch-Mode': 'cors',
    'Sec-Fetch-Dest': 'empty',
    'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
  };
  if (bearerToken) {
    headers.Authorization = `Bearer ${bearerToken}`;
  } else {
    if (cookieHeader) headers.Cookie = cookieHeader;
    if (csrfToken) headers['X-CSRF-Token'] = csrfToken;
  }
  return headers;
}

async function fetchCsrfToken(client, panelConfig, initialCookies = '') {
  let cookies = initialCookies;
  let csrfToken = '';

  // 1) Try 3x-ui v3 /csrf-token endpoint
  try {
    const r = await client.get('/csrf-token', {
      headers: buildPanelHeaders(panelConfig, { cookieHeader: cookies }),
    });
    cookies = mergeCookies(cookies, r.headers['set-cookie']);
    if (r.status === 200 && r.data) {
      if (typeof r.data === 'string') {
        csrfToken = r.data.trim();
      } else if (typeof r.data === 'object') {
        csrfToken =
          r.data.token ||
          r.data.csrfToken ||
          r.data.csrf_token ||
          r.data.obj?.token ||
          r.data.obj ||
          '';
        if (typeof csrfToken !== 'string') csrfToken = '';
      }
    }
    if (!csrfToken && r.headers['x-csrf-token']) {
      csrfToken = String(r.headers['x-csrf-token']);
    }
  } catch {
    // fallback below
  }

  // 2) Fallback: scrape <meta name="csrf-token"> or cookie from GET /
  if (!csrfToken) {
    try {
      const r = await client.get('/', {
        headers: buildPanelHeaders(panelConfig, { cookieHeader: cookies }),
      });
      cookies = mergeCookies(cookies, r.headers['set-cookie']);
      if (r.headers['x-csrf-token']) {
        csrfToken = String(r.headers['x-csrf-token']);
      } else if (typeof r.data === 'string') {
        const m = r.data.match(/<meta\s+name=["']csrf-token["']\s+content=["']([^"']+)["']/i);
        if (m) csrfToken = m[1];
      }
    } catch {
      // ignore
    }
  }

  // 3) Check cookie names like csrf_token / _csrf / XSRF-TOKEN
  if (!csrfToken && cookies) {
    for (const part of cookies.split(';')) {
      const [k, v] = part.split('=').map((s) => (s || '').trim());
      if (k && /csrf|xsrf/i.test(k) && v) {
        csrfToken = decodeURIComponent(v);
        break;
      }
    }
  }

  return { cookies, csrfToken };
}

async function loginToPanel(panelConfig) {
  const baseUrl = normalizeBaseUrl(panelConfig);
  const client = createHttpClient(panelConfig);
  const username = (panelConfig.username || '').trim();
  const password = (panelConfig.password || '').trim();

  // Mode 1: Direct 3x-ui v3 API Bearer Token
  // Triggered if username is "token"/"api"/"bearer" or empty, OR password starts with "Bearer "
  if (
    password.toLowerCase().startsWith('bearer ') ||
    ['token', 'api', 'bearer', ''].includes(username.toLowerCase())
  ) {
    const bearerToken = password.replace(/^bearer\s+/i, '').trim();
    if (!bearerToken) {
      throw new Error('توکن API پنل 3x-ui خالی است.');
    }
    return { client, auth: { bearerToken } };
  }

  // Mode 2: Standard username + password login with 3x-ui v3 CSRF handshake
  let { cookies, csrfToken } = await fetchCsrfToken(client, panelConfig);

  // Try JSON body first (3x-ui v3), then fallback to form-urlencoded (3x-ui v2)
  let res = await client.post(
    '/login',
    { username, password },
    {
      headers: {
        ...buildPanelHeaders(panelConfig, { cookieHeader: cookies, csrfToken }),
        'Content-Type': 'application/json',
      },
    }
  );

  if (res.status !== 200 || !res.data || res.data.success !== true) {
    // Fallback to form-urlencoded
    const form = new URLSearchParams({ username, password });
    const formRes = await client.post('/login', form.toString(), {
      headers: {
        ...buildPanelHeaders(panelConfig, { cookieHeader: cookies, csrfToken }),
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
      },
    });
    if (formRes.status === 200 && formRes.data?.success === true) {
      res = formRes;
    } else if (res.status === 403 && formRes.status !== 403) {
      res = formRes;
    }
  }

  if (res.status !== 200 || !res.data || res.data.success !== true) {
    const preview =
      typeof res.data === 'object'
        ? JSON.stringify(res.data)
        : String(res.data || '').slice(0, 180);
    console.error(
      `[3x-ui login failed] url=${baseUrl}/login status=${res.status} csrf=${csrfToken ? 'yes' : 'no'} body=${preview}`
    );
    throw new Error(
      res.data?.msg ||
        `خطای ورود به پنل (HTTP ${res.status}): ${preview || 'دسترسی رد شد (می‌توانید از API Token پنل استفاده کنید)'}`
    );
  }

  cookies = mergeCookies(cookies, res.headers['set-cookie']);
  // Refresh CSRF token after login if needed for subsequent POST requests
  const postCsrf = await fetchCsrfToken(client, panelConfig, cookies);
  cookies = postCsrf.cookies || cookies;
  csrfToken = postCsrf.csrfToken || csrfToken;

  if (!cookies) {
    throw new Error('کوکی احراز هویت از پنل 3x-ui دریافت نشد.');
  }
  return { client, auth: { cookieHeader: cookies, csrfToken } };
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
  const { client, auth } = await loginToPanel(panelConfig);
  const res = await client.get('/panel/api/inbounds/list', {
    headers: buildPanelHeaders(panelConfig, auth),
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
  const { client, auth } = await loginToPanel(panelConfig);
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

    const jsonHeaders = {
      ...buildPanelHeaders(panelConfig, auth),
      'Content-Type': 'application/json',
    };

    // 1) Standard 3x-ui JSON payload: { id, settings: JSON.stringify({ clients: [payload] }) }
    let res = await client.post(
      '/panel/api/inbounds/addClient',
      {
        id: inbound.id,
        settings: JSON.stringify({ clients: [payload] }),
      },
      { headers: jsonHeaders }
    );

    // 2) Fallback for 3x-ui v3 alternate schema: { id, client: payload }
    if (!res.data || res.data.success !== true) {
      const altRes = await client.post(
        '/panel/api/inbounds/addClient',
        {
          id: inbound.id,
          client: payload,
        },
        { headers: jsonHeaders }
      );
      if (altRes.data?.success === true) {
        res = altRes;
      }
    }

    // 3) Fallback for legacy 3x-ui v2 form-urlencoded
    if (!res.data || res.data.success !== true) {
      const form = new URLSearchParams({
        id: String(inbound.id),
        settings: JSON.stringify({ clients: [payload] }),
      });
      const formRes = await client.post('/panel/api/inbounds/addClient', form.toString(), {
        headers: {
          ...buildPanelHeaders(panelConfig, auth),
          'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        },
      });
      if (formRes.data?.success === true) {
        res = formRes;
      }
    }

    if (!res.data || res.data.success !== true) {
      const detail =
        typeof res.data === 'object'
          ? res.data?.msg || JSON.stringify(res.data)
          : String(res.data || '').slice(0, 160);
      console.error(
        `[3x-ui addClient failed] inbound=${inbound.id} (${inbound.remark}) status=${res.status} detail=${detail}`
      );
      throw new Error(
        `خطا در ساخت کلاینت روی اینباند ${inbound.remark} (HTTP ${res.status}): ${detail || 'نامشخص'}`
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
  const { client, auth } = await loginToPanel(panelConfig);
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
        { headers: buildPanelHeaders(panelConfig, auth) }
      );
    } catch {
      // ignore if already deleted
    }
  }
}

async function getUserTraffics(panelConfig, clientEmails) {
  if (!clientEmails.length) return [];
  const { client, auth } = await loginToPanel(panelConfig);
  const results = [];
  for (const email of clientEmails) {
    try {
      const res = await client.get(
        `/panel/api/inbounds/getClientTraffics/${encodeURIComponent(email)}`,
        { headers: buildPanelHeaders(panelConfig, auth) }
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
