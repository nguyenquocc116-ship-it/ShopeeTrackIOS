import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { CARRIERS, normalizeCode, detectCarrier, resolveTracking } from './carriers.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DATA_DIR = path.join(__dirname, 'data');
const PUBLIC_DIR = path.join(__dirname, 'public');
const ORDERS_FILE = path.join(DATA_DIR, 'orders.json');
const CONFIG_FILE = path.join(DATA_DIR, 'config.json');

fs.mkdirSync(DATA_DIR, { recursive: true });

function readJSON(file, fallback) {
  try {
    if (fs.existsSync(file)) return JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (_) {}
  return fallback;
}

function writeJSON(file, obj) {
  fs.writeFileSync(file, JSON.stringify(obj, null, 2), 'utf8');
}

let orders = readJSON(ORDERS_FILE, []);
let apiConfig = readJSON(CONFIG_FILE, {
  trackingMoreKey: process.env.TRACKINGMORE_API_KEY || '',
  track17Key: process.env.TRACK17_API_KEY || '',
  ghnToken: process.env.GHN_TOKEN || '',
  ghtkToken: process.env.GHTK_TOKEN || ''
});

function getLanIPv4() {
  const nets = os.networkInterfaces();
  for (const list of Object.values(nets)) {
    for (const ni of list || []) {
      if (ni.family === 'IPv4' && !ni.internal) return ni.address;
    }
  }
  return '127.0.0.1';
}

export function buildIOSMobileConfig(appUrl) {
  const iconPath = path.join(PUBLIC_DIR, 'icons', 'icon-180.png');
  let iconBase64 = '';
  if (fs.existsSync(iconPath)) {
    iconBase64 = fs.readFileSync(iconPath).toString('base64');
  }
  const iconBlock = iconBase64
    ? `\n\t\t\t<key>Icon</key>\n\t\t\t<data>${iconBase64}</data>`
    : '';

  return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>PayloadContent</key>
\t<array>
\t\t<dict>
\t\t\t<key>FullScreen</key>
\t\t\t<true/>${iconBlock}
\t\t\t<key>IgnoreManifestScope</key>
\t\t\t<true/>
\t\t\t<key>IsRemovable</key>
\t\t\t<true/>
\t\t\t<key>Label</key>
\t\t\t<string>ShopeeTrack</string>
\t\t\t<key>PayloadDescription</key>
\t\t\t<string>Cài đặt ứng dụng ShopeeTrack toàn màn hình lên iPhone / iPad</string>
\t\t\t<key>PayloadDisplayName</key>
\t\t\t<string>ShopeeTrack WebApp</string>
\t\t\t<key>PayloadIdentifier</key>
\t\t\t<string>com.azmedia.shopeetrack.webclip</string>
\t\t\t<key>PayloadType</key>
\t\t\t<string>com.apple.webClip.managed</string>
\t\t\t<key>PayloadUUID</key>
\t\t\t<string>8B2D4E91-5A12-4F8C-9C77-1E3A9F002468</string>
\t\t\t<key>PayloadVersion</key>
\t\t\t<integer>1</integer>
\t\t\t<key>Precomposed</key>
\t\t\t<true/>
\t\t\t<key>URL</key>
\t\t\t<string>${appUrl}</string>
\t\t</dict>
\t</array>
\t<key>PayloadDescription</key>
\t<string>Ứng dụng quản lý &amp; theo dõi toàn bộ lộ trình đơn hàng Shopee đa đơn vị vận chuyển cho iPhone và iPad.</string>
\t<key>PayloadDisplayName</key>
\t<string>ShopeeTrack (iPhone &amp; iPad)</string>
\t<key>PayloadIdentifier</key>
\t<string>com.azmedia.shopeetrack.profile</string>
\t<key>PayloadOrganization</key>
\t<string>AZMEDIA Engineering</string>
\t<key>PayloadRemovalDisallowed</key>
\t<false/>
\t<key>PayloadType</key>
\t<string>Configuration</string>
\t<key>PayloadUUID</key>
\t<string>1F9A7C32-4E8B-49D1-A531-9B7C2D113579</string>
\t<key>PayloadVersion</key>
\t<integer>1</integer>
</dict>
</plist>`;
}

function sendJSON(res, status, payload) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET,POST,PUT,DELETE,OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type'
  });
  res.end(JSON.stringify(payload));
}

async function readBody(req) {
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const raw = Buffer.concat(chunks).toString('utf8');
  return raw ? JSON.parse(raw) : {};
}

export function createAppServer() {
  return http.createServer(async (req, res) => {
    if (req.method === 'OPTIONS') {
      res.writeHead(204, {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Methods': 'GET,POST,PUT,DELETE,OPTIONS',
        'Access-Control-Allow-Headers': 'Content-Type'
      });
      return res.end();
    }

    const host = req.headers.host || `${getLanIPv4()}:8787`;
    const url = new URL(req.url || '/', `http://${host}`);

    // 1. Endpoint tải cấu hình cài đặt nhanh lên màn hình chính iPhone/iPad (.mobileconfig)
    if (req.method === 'GET' && url.pathname === '/api/install.mobileconfig') {
      const targetAppUrl = url.searchParams.get('url') || `http://${host}/`;
      const xml = buildIOSMobileConfig(targetAppUrl);
      res.writeHead(200, {
        'Content-Type': 'application/x-apple-aspen-config; charset=utf-8',
        'Content-Disposition': 'attachment; filename="ShopeeTrack-iOS.mobileconfig"'
      });
      return res.end(xml);
    }

    // 1b. Endpoint manifest tự động cập nhật (cho cả Native iOS App & WebClip)
    if (req.method === 'GET' && url.pathname === '/api/app-update.json') {
      const rootDir = path.resolve(__dirname, '..');
      const vFile = path.join(rootDir, 'version.json');
      const distDir = path.join(rootDir, 'dist');
      const manifest = readJSON(vFile, { version: '1.0.0', build: 1, updatedAt: '', notes: '' });
      const proto = req.headers['x-forwarded-proto'] || 'http';
      const baseOrigin = `${proto}://${host}`;
      const trollPath = path.join(distDir, 'ShopeeTrack-Universal-TrollStore.ipa');
      const unsignedPath = path.join(distDir, 'ShopeeTrack-Universal-Unsigned.ipa');
      if (fs.existsSync(trollPath)) {
        manifest.trollStoreIpaURL = `${baseOrigin}/dist/ShopeeTrack-Universal-TrollStore.ipa`;
      }
      if (fs.existsSync(unsignedPath)) {
        manifest.unsignedIpaURL = `${baseOrigin}/dist/ShopeeTrack-Universal-Unsigned.ipa`;
      }
      res.writeHead(200, {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store, no-cache, must-revalidate',
        'Access-Control-Allow-Origin': '*'
      });
      return res.end(JSON.stringify(manifest));
    }

    // 1c. Phục vụ file .ipa cục bộ nếu có trong thư mục dist/
    if (req.method === 'GET' && url.pathname.startsWith('/dist/') && url.pathname.endsWith('.ipa')) {
      const distDir = path.resolve(__dirname, '..', 'dist');
      const ipaFile = path.join(distDir, path.basename(url.pathname));
      if (fs.existsSync(ipaFile)) {
        res.writeHead(200, {
          'Content-Type': 'application/octet-stream',
          'Content-Disposition': `attachment; filename="${path.basename(ipaFile)}"`,
          'Content-Length': fs.statSync(ipaFile).size
        });
        return fs.createReadStream(ipaFile).pipe(res);
      }
    }

    // 2. Endpoint tra cứu trực tiếp 1 mã vận đơn (cho cả Native SwiftUI App lẫn WebApp)
    if (req.method === 'GET' && url.pathname === '/api/track') {
      const code = url.searchParams.get('code') || '';
      const carrier = url.searchParams.get('carrier') || 'unknown';
      const phone = url.searchParams.get('phone') || '';
      if (!code.trim()) return sendJSON(res, 400, { ok: false, error: 'Thiếu mã vận đơn' });
      const result = await resolveTracking(code, carrier, phone, apiConfig);
      return sendJSON(res, 200, result);
    }

    // 3. Danh sách ĐVVC hỗ trợ
    if (req.method === 'GET' && url.pathname === '/api/carriers') {
      return sendJSON(res, 200, { ok: true, carriers: Object.values(CARRIERS).map(({ portalUrl, ...rest }) => rest) });
    }

    // 4. CRUD danh sách đơn lưu trên Server
    if (req.method === 'GET' && url.pathname === '/api/orders') {
      return sendJSON(res, 200, { ok: true, orders });
    }

    if (req.method === 'POST' && url.pathname === '/api/orders') {
      const body = await readBody(req);
      const code = normalizeCode(body.trackingCode);
      if (!code) return sendJSON(res, 400, { ok: false, error: 'Mã vận đơn rỗng' });

      const carrier = body.carrier && body.carrier !== 'unknown' ? body.carrier : detectCarrier(code);
      const tracked = await resolveTracking(code, carrier, body.receiverPhoneLast4 || '', apiConfig);

      const idx = orders.findIndex((o) => o.trackingCode === code);
      const entry = {
        id: idx >= 0 ? orders[idx].id : crypto.randomUUID(),
        trackingCode: tracked.trackingCode || code,
        shopeeOrderSN: normalizeCode(body.shopeeOrderSN || (idx >= 0 ? orders[idx].shopeeOrderSN : '')),
        carrier: tracked.carrier || carrier,
        title: body.title || (idx >= 0 ? orders[idx].title : `Đơn ${(CARRIERS[carrier] || CARRIERS.unknown).badge} • ${code.slice(-6)}`),
        shopName: body.shopName ?? (idx >= 0 ? orders[idx].shopName : ''),
        receiverPhoneLast4: body.receiverPhoneLast4 ?? (idx >= 0 ? orders[idx].receiverPhoneLast4 : ''),
        codAmountVND: Number(body.codAmountVND ?? (idx >= 0 ? orders[idx].codAmountVND : 0)),
        isSellerOrder: Boolean(body.isSellerOrder ?? (idx >= 0 ? orders[idx].isSellerOrder : false)),
        stage: tracked.checkpoints.length ? tracked.stage : (idx >= 0 ? orders[idx].stage : tracked.stage),
        latestSummary: tracked.summary,
        checkpoints: tracked.checkpoints.length ? tracked.checkpoints : (idx >= 0 ? orders[idx].checkpoints : []),
        dataSourceLabel: tracked.source,
        requiresPortalVerification: tracked.requiresPortal,
        portalUrl: tracked.portalUrl,
        lastSyncedAt: Math.floor(Date.now() / 1000)
      };

      if (idx >= 0) orders[idx] = entry;
      else orders.unshift(entry);
      writeJSON(ORDERS_FILE, orders);
      return sendJSON(res, 200, { ok: true, order: entry });
    }

    if (req.method === 'POST' && url.pathname === '/api/orders/refresh-all') {
      for (let i = 0; i < orders.length; i++) {
        if (orders[i].stage === 'delivered') continue;
        const tracked = await resolveTracking(orders[i].trackingCode, orders[i].carrier, orders[i].receiverPhoneLast4, apiConfig);
        orders[i].stage = tracked.checkpoints.length ? tracked.stage : orders[i].stage;
        orders[i].latestSummary = tracked.summary;
        if (tracked.checkpoints.length) orders[i].checkpoints = tracked.checkpoints;
        orders[i].dataSourceLabel = tracked.source;
        orders[i].requiresPortalVerification = tracked.requiresPortal;
        orders[i].portalUrl = tracked.portalUrl;
        orders[i].lastSyncedAt = Math.floor(Date.now() / 1000);
      }
      writeJSON(ORDERS_FILE, orders);
      return sendJSON(res, 200, { ok: true, orders });
    }

    if (req.method === 'DELETE' && url.pathname.startsWith('/api/orders/')) {
      const id = decodeURIComponent(url.pathname.slice('/api/orders/'.length));
      orders = orders.filter((o) => o.id !== id && o.trackingCode !== id);
      writeJSON(ORDERS_FILE, orders);
      return sendJSON(res, 200, { ok: true });
    }

    if (url.pathname === '/api/config') {
      if (req.method === 'GET') {
        return sendJSON(res, 200, {
          ok: true,
          hasTrackingMore: Boolean(apiConfig.trackingMoreKey),
          hasTrack17: Boolean(apiConfig.track17Key),
          hasGhnToken: Boolean(apiConfig.ghnToken),
          hasGhtkToken: Boolean(apiConfig.ghtkToken)
        });
      }
      if (req.method === 'POST') {
        const body = await readBody(req);
        apiConfig = { ...apiConfig, ...body };
        writeJSON(CONFIG_FILE, apiConfig);
        return sendJSON(res, 200, { ok: true });
      }
    }

    // 5. Static WebApp / Manifest / Icons cho iPhone & iPad
    let filePath = path.join(PUBLIC_DIR, url.pathname === '/' ? 'index.html' : url.pathname);
    if (!filePath.startsWith(PUBLIC_DIR) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
      filePath = path.join(PUBLIC_DIR, 'index.html');
    }
    const ext = path.extname(filePath).toLowerCase();
    const mime = {
      '.html': 'text/html; charset=utf-8',
      '.json': 'application/json; charset=utf-8',
      '.png': 'image/png',
      '.js': 'application/javascript; charset=utf-8',
      '.css': 'text/css; charset=utf-8'
    }[ext] || 'application/octet-stream';

    const headers = { 'Content-Type': mime };
    if (ext !== '.png') {
      headers['Cache-Control'] = 'no-store, no-cache, must-revalidate';
    }
    res.writeHead(200, headers);
    fs.createReadStream(filePath).pipe(res);
  });
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const PORT = Number(process.env.PORT || 8787);
  const srv = createAppServer();
  srv.listen(PORT, '0.0.0.0', () => {
    const lan = getLanIPv4();
    console.log(`[ShopeeTrack Server] Listening on:`);
    console.log(`  Local   : http://127.0.0.1:${PORT}`);
    console.log(`  Wi-Fi   : http://${lan}:${PORT}`);
    console.log(`  iOS App : Mở Safari trên iPhone/iPad -> http://${lan}:${PORT}/api/install.mobileconfig`);
  });
}
