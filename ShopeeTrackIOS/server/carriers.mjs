import crypto from 'node:crypto';

export const CARRIERS = {
  spx: {
    code: 'spx',
    name: 'SPX Express',
    badge: 'SPX',
    color: '#EE4D2D',
    trackingMoreSlug: 'spx-vn',
    track17Id: 100456,
    afterShipSlug: 'spx-vn',
    portalUrl: (c) => `https://spx.vn/m/tracking-detail/${encodeURIComponent(c)}`
  },
  ghn: {
    code: 'ghn',
    name: 'Giao Hàng Nhanh (GHN)',
    badge: 'GHN',
    color: '#F27022',
    trackingMoreSlug: 'ghn',
    track17Id: 100253,
    afterShipSlug: 'ghn',
    portalUrl: (c) => `https://donhang.ghn.vn/?order_code=${encodeURIComponent(c)}`
  },
  ghtk: {
    code: 'ghtk',
    name: 'Giao Hàng Tiết Kiệm (GHTK)',
    badge: 'GHTK',
    color: '#06954F',
    trackingMoreSlug: 'ghtk',
    track17Id: null,
    afterShipSlug: 'ghtk',
    portalUrl: (c) => `https://i.ghtk.vn/${encodeURIComponent(c)}`
  },
  jnt: {
    code: 'jnt',
    name: 'J&T Express',
    badge: 'J&T',
    color: '#D61726',
    trackingMoreSlug: 'jt-express-vn',
    track17Id: 100279,
    afterShipSlug: 'jtexpress-vn',
    portalUrl: (c, phone = '') =>
      `https://jtexpress.vn/vi/tracking?type=track&billcode=${encodeURIComponent(c)}${phone ? `&cellphone=${encodeURIComponent(phone)}` : ''}`
  },
  viettelpost: {
    code: 'viettelpost',
    name: 'Viettel Post',
    badge: 'VTP',
    color: '#E31C38',
    trackingMoreSlug: 'viettelpost',
    track17Id: 100181,
    afterShipSlug: 'viettelpost',
    portalUrl: () => 'https://viettelpost.com.vn/tra-cuu-hanh-trinh-don/'
  },
  vnpost: {
    code: 'vnpost',
    name: 'VNPost / EMS',
    badge: 'VNPOST',
    color: '#EDA00A',
    trackingMoreSlug: 'vietnam-post',
    track17Id: 22041,
    afterShipSlug: 'vnpost-ems',
    portalUrl: (c) => `https://vnpost.vn/vi-vn/dinh-vi/buu-pham?key=${encodeURIComponent(c)}`
  },
  ninjavan: {
    code: 'ninjavan',
    name: 'Ninja Van',
    badge: 'NINJA',
    color: '#C21820',
    trackingMoreSlug: 'ninjavan-vn',
    track17Id: 100148,
    afterShipSlug: 'ninjavan-vn',
    portalUrl: (c) => `https://www.ninjavan.co/vi-vn/tracking?id=${encodeURIComponent(c)}`
  },
  best: {
    code: 'best',
    name: 'BEST Express',
    badge: 'BEST',
    color: '#1C5EC7',
    trackingMoreSlug: 'best-vn',
    track17Id: 100350,
    afterShipSlug: null,
    portalUrl: (c) => `https://www.best-inc.vn/track?bills=${encodeURIComponent(c)}`
  },
  sls: {
    code: 'sls',
    name: 'Shopee Quốc Tế (SLS / LEX)',
    badge: 'SLS',
    color: '#733DC7',
    trackingMoreSlug: 'spx-vn',
    track17Id: 100456,
    afterShipSlug: 'spx-vn',
    portalUrl: (c) => `https://spx.vn/m/tracking-detail/${encodeURIComponent(c)}`
  },
  ahamove: {
    code: 'ahamove',
    name: 'Ahamove (Hỏa Tốc)',
    badge: 'AHA',
    color: '#F57D14',
    trackingMoreSlug: 'ahamove',
    track17Id: null,
    afterShipSlug: null,
    portalUrl: () => 'https://www.ahamove.com/'
  },
  grab: {
    code: 'grab',
    name: 'GrabExpress (Hỏa Tốc)',
    badge: 'GRAB',
    color: '#00B14F',
    trackingMoreSlug: 'grabexpress',
    track17Id: null,
    afterShipSlug: null,
    portalUrl: () => 'https://express.grab.com/'
  },
  shopee_order: {
    code: 'shopee_order',
    name: 'Mã Đơn Shopee (Order SN)',
    badge: 'SHOPEE',
    color: '#EE4D2D',
    trackingMoreSlug: 'auto',
    track17Id: null,
    afterShipSlug: null,
    portalUrl: () => 'https://shopee.vn/user/purchase/'
  },
  unknown: {
    code: 'unknown',
    name: 'Tự động / Khác',
    badge: 'AUTO',
    color: '#6B7280',
    trackingMoreSlug: 'auto',
    track17Id: null,
    afterShipSlug: null,
    portalUrl: (c) => `https://m.17track.net/vi/track-details?nums=${encodeURIComponent(c)}`
  }
};

export function normalizeCode(raw) {
  return String(raw || '').trim().replace(/\s+/g, '').toUpperCase();
}

export function detectCarrier(rawCode) {
  const code = normalizeCode(rawCode);
  if (!code) return 'unknown';

  if (code.startsWith('SPXVN') || code.startsWith('SPX') || /^VN\d{9,15}[A-Z0-9]?$/.test(code)) return 'spx';
  if (code.startsWith('SPEVN') || code.startsWith('NVVN') || code.startsWith('NJV') || code.startsWith('NVSG')) return 'ninjavan';
  if ((code.includes('.') && /^(S\d+\.|[A-Z0-9]+\.[A-Z0-9]+\.\d+)/.test(code)) || code.startsWith('GHTK')) return 'ghtk';
  if (/^[ECRBL][A-Z]\d{9}VN$/.test(code)) return 'vnpost';
  if (code.startsWith('GHN') || code.startsWith('GY') || code.startsWith('GA') || code.startsWith('G8') || code.startsWith('LB')) return 'ghn';
  if (/^[A-Z0-9]{8}$/.test(code) && /[A-Z]/.test(code) && /\d/.test(code)) return 'ghn';
  if (/^(84|85)\d{10}$/.test(code)) return 'jnt';
  if (/^(84|66)\d{12}$/.test(code)) return 'best';
  if (code.startsWith('VTP') || code.startsWith('VT') || /^\d{11,13}$/.test(code)) return 'viettelpost';
  if (code.startsWith('SLS') || /^(MY|CN|TW|KR|TH|ID)\d{9,15}[A-Z0-9]*$/.test(code)) return 'sls';
  if (code.startsWith('AHA') || code.startsWith('25-')) return 'ahamove';
  if (code.startsWith('GRAB') || code.startsWith('GE-')) return 'grab';
  if (/^2[3-9](0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])[A-Z0-9]{8}$/.test(code)) return 'shopee_order';

  return 'unknown';
}

export function inferStage(text, rawCode = '') {
  const lower = `${text || ''} ${rawCode || ''}`.toLowerCase();
  if (/giao hàng thành công|đã giao|delivered|completed|nhận hàng thành công/.test(lower)) return 'delivered';
  if (/hoàn|hủy|không thành công|thất bại|return|cancel|exception|failed/.test(lower)) return 'exception';
  if (/đang giao|bưu tá|tài xế đang|out for delivery|delivering|sắp giao/.test(lower)) return 'out_for_delivery';
  if (/đã đến|rời khỏi|trung chuyển|kho|bưu cục|hub|soc|in transit|sorting|luân chuyển/.test(lower)) return 'in_transit';
  if (/đã lấy hàng|lấy hàng thành công|picked up|received by carrier/.test(lower)) return 'picked_up';
  return 'pending';
}

export function buildSPXSignedParam(code, ts = Math.floor(Date.now() / 1000)) {
  const salt = 'MGViZmZmZTYzZDJhNDgxY2E1N2ZlN2Q1ZjNiYzlmZDY=';
  const sig = crypto.createHash('sha256').update(`${code}${ts}${salt}`).digest('hex');
  return `${code}|${ts}${sig}`;
}

async function fetchSPXDirect(code) {
  const signed = buildSPXSignedParam(code);
  const url = `https://spx.vn/api/v2/fleet_order/tracking/search?sls_tracking_number=${encodeURIComponent(signed)}`;
  const r = await fetch(url, {
    headers: {
      'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15',
      'Accept': 'application/json',
      'Referer': 'https://spx.vn/'
    },
    signal: AbortSignal.timeout(12000)
  });
  if (!r.ok) return null;
  const json = await r.json();
  if (json.retcode !== 0 || !json.data) return null;

  const info = json.data.sls_tracking_info || json.data;
  const records = info.records || json.data.tracking_list || [];
  if (!Array.isArray(records) || records.length === 0) return null;

  const checkpoints = records
    .filter((rec) => rec.display_flag !== 0)
    .map((rec) => {
      const rawTs = Number(rec.actual_time || rec.timestamp || Date.now() / 1000);
      const timestamp = rawTs > 9_999_999_999 ? Math.floor(rawTs / 1000) : rawTs;
      const milestone = rec.milestone_name || rec.tracking_name || '';
      const detail = rec.buyer_description || rec.description || milestone;
      const locParts = [];
      if (rec.current_location?.location_name) locParts.push(rec.current_location.location_name);
      else if (rec.location) locParts.push(rec.location);
      if (rec.next_location?.location_name) locParts.push(`→ ${rec.next_location.location_name}`);
      const title = milestone || detail;
      return {
        timestamp,
        title,
        detail,
        location: locParts.join(' '),
        stage: inferStage(`${title} ${detail}`, rec.tracking_code || '')
      };
    })
    .sort((a, b) => b.timestamp - a.timestamp);

  if (checkpoints.length === 0) return null;
  return {
    ok: true,
    carrier: 'spx',
    trackingCode: info.sls_tn || code,
    stage: checkpoints[0].stage,
    summary: checkpoints[0].detail,
    checkpoints,
    source: 'SPX Express Direct',
    requiresPortal: false
  };
}

async function fetchNinjaVanDirect(code) {
  const url = `https://api.ninjavan.co/vn/dash/1.2/public/orders?tracking_id=${encodeURIComponent(code)}`;
  const r = await fetch(url, {
    headers: { Accept: 'application/json', Referer: 'https://www.ninjavan.co/' },
    signal: AbortSignal.timeout(12000)
  });
  if (!r.ok) return null;
  const json = await r.json();
  if (!Array.isArray(json.events) || json.events.length === 0) return null;

  const checkpoints = json.events
    .map((ev) => {
      const parsedMs = Date.parse(ev.time);
      const timestamp = Number.isFinite(parsedMs) ? Math.floor(parsedMs / 1000) : Math.floor(Date.now() / 1000);
      const title = String(ev.type || ev.status || 'Cập nhật').replace(/_/g, ' ');
      const detail = ev.description || title;
      const location = ev.data?.hub_name || ev.data?.city || '';
      return {
        timestamp,
        title,
        detail,
        location,
        stage: inferStage(`${title} ${detail}`)
      };
    })
    .sort((a, b) => b.timestamp - a.timestamp);

  return {
    ok: true,
    carrier: 'ninjavan',
    trackingCode: code,
    stage: checkpoints[0].stage,
    summary: checkpoints[0].detail,
    checkpoints,
    source: 'Ninja Van Direct',
    requiresPortal: false
  };
}

async function fetchGHNOfficial(code, token) {
  const r = await fetch('https://online-gateway.ghn.vn/shiip/public-api/v2/shipping-order/detail', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Token: token },
    body: JSON.stringify({ order_code: code }),
    signal: AbortSignal.timeout(12000)
  });
  if (!r.ok) return null;
  const json = await r.json();
  if (!json?.data) return null;
  const logs = Array.isArray(json.data.log) ? json.data.log : [];
  const checkpoints = (logs.length ? logs : [{ status: json.data.status, updated_date: new Date().toISOString() }])
    .map((l) => {
      const ts = Math.floor((Date.parse(l.updated_date) || Date.now()) / 1000);
      const st = l.status || json.data.status || 'in_transit';
      return {
        timestamp: ts,
        title: `GHN: ${st}`,
        detail: `Trạng thái GHN: ${st}`,
        location: 'Hệ thống GHN',
        stage: inferStage(st)
      };
    })
    .sort((a, b) => b.timestamp - a.timestamp);

  return {
    ok: true,
    carrier: 'ghn',
    trackingCode: code,
    stage: checkpoints[0].stage,
    summary: checkpoints[0].detail,
    checkpoints,
    source: 'GHN OpenAPI',
    requiresPortal: false
  };
}

async function fetchGHTKOfficial(code, token) {
  const r = await fetch(`https://services.giaohangtietkiem.vn/services/shipment/v2/${encodeURIComponent(code)}`, {
    headers: { Token: token },
    signal: AbortSignal.timeout(12000)
  });
  if (!r.ok) return null;
  const json = await r.json();
  if (!json?.success || !json?.order) return null;
  const o = json.order;
  const ts = Math.floor((Date.parse(o.modified) || Date.now()) / 1000);
  const stg = inferStage(o.status_text || '');
  return {
    ok: true,
    carrier: 'ghtk',
    trackingCode: o.label_id || code,
    stage: stg,
    summary: o.status_text || 'Đã đồng bộ GHTK',
    checkpoints: [
      {
        timestamp: ts,
        title: o.status_text || 'Cập nhật GHTK',
        detail: `${o.status_text || ''} (${o.label_id || code})`,
        location: o.address || '',
        stage: stg
      }
    ],
    source: 'GHTK OpenAPI',
    requiresPortal: false
  };
}

async function fetchTrackingMore(code, carrier, apiKey) {
  const slug = CARRIERS[carrier]?.trackingMoreSlug;
  await fetch('https://api.trackingmore.com/v4/trackings/create', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'Tracking-Api-Key': apiKey },
    body: JSON.stringify(slug && slug !== 'auto' ? { tracking_number: code, courier_code: slug } : { tracking_number: code }),
    signal: AbortSignal.timeout(12000)
  }).catch(() => {});

  const r = await fetch(`https://api.trackingmore.com/v4/trackings/get?tracking_numbers=${encodeURIComponent(code)}`, {
    headers: { 'Content-Type': 'application/json', 'Tracking-Api-Key': apiKey },
    signal: AbortSignal.timeout(12000)
  });
  if (!r.ok) return null;
  const json = await r.json();
  const item = json?.data?.[0];
  if (!item) return null;

  const rawList = [
    ...(item.origin_info?.trackinfo || []),
    ...(item.destination_info?.trackinfo || [])
  ];
  if (!rawList.length) return null;

  const checkpoints = rawList
    .map((cp) => {
      const ts = Math.floor((Date.parse(cp.checkpoint_date) || Date.now()) / 1000);
      const title = cp.checkpoint_delivery_status || 'Cập nhật trạm';
      const detail = cp.tracking_detail || title;
      return {
        timestamp: ts,
        title,
        detail,
        location: cp.location || '',
        stage: inferStage(`${title} ${detail}`)
      };
    })
    .sort((a, b) => b.timestamp - a.timestamp);

  return {
    ok: true,
    carrier,
    trackingCode: code,
    stage: checkpoints[0].stage,
    summary: checkpoints[0].detail,
    checkpoints,
    source: 'TrackingMore Multi-Carrier',
    requiresPortal: false
  };
}

async function fetch17Track(code, carrier, apiKey) {
  const entry = { number: code };
  if (CARRIERS[carrier]?.track17Id) entry.carrier = CARRIERS[carrier].track17Id;

  await fetch('https://api.17track.net/track/v2.2/register', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', '17token': apiKey },
    body: JSON.stringify([entry]),
    signal: AbortSignal.timeout(12000)
  }).catch(() => {});

  const r = await fetch('https://api.17track.net/track/v2.2/gettrackinfo', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', '17token': apiKey },
    body: JSON.stringify([entry]),
    signal: AbortSignal.timeout(12000)
  });
  if (!r.ok) return null;
  const json = await r.json();
  const providers = json?.data?.accepted?.[0]?.track_info?.tracking?.providers || [];
  const checkpoints = [];
  for (const p of providers) {
    for (const ev of p.events || []) {
      const ts = Math.floor((Date.parse(ev.time_iso) || Date.now()) / 1000);
      checkpoints.push({
        timestamp: ts,
        title: ev.stage || 'Cập nhật trạm',
        detail: ev.description || '',
        location: ev.location || '',
        stage: inferStage(`${ev.stage || ''} ${ev.description || ''}`)
      });
    }
  }
  if (!checkpoints.length) return null;
  checkpoints.sort((a, b) => b.timestamp - a.timestamp);
  return {
    ok: true,
    carrier,
    trackingCode: code,
    stage: checkpoints[0].stage,
    summary: checkpoints[0].detail,
    checkpoints,
    source: '17TRACK Multi-Carrier',
    requiresPortal: false
  };
}

export async function resolveTracking(rawCode, requestedCarrier = 'unknown', phoneLast4 = '', config = {}) {
  const code = normalizeCode(rawCode);
  const carrier = (!requestedCarrier || requestedCarrier === 'unknown') ? detectCarrier(code) : requestedCarrier;
  const meta = CARRIERS[carrier] || CARRIERS.unknown;

  try {
    if (carrier === 'spx' || carrier === 'sls') {
      const spx = await fetchSPXDirect(code).catch(() => null);
      if (spx) return { ...spx, portalUrl: meta.portalUrl(code, phoneLast4) };
    }
    if (carrier === 'ninjavan') {
      const nv = await fetchNinjaVanDirect(code).catch(() => null);
      if (nv) return { ...nv, portalUrl: meta.portalUrl(code, phoneLast4) };
    }
    if (carrier === 'ghn' && config.ghnToken) {
      const ghn = await fetchGHNOfficial(code, config.ghnToken).catch(() => null);
      if (ghn) return { ...ghn, portalUrl: meta.portalUrl(code, phoneLast4) };
    }
    if (carrier === 'ghtk' && config.ghtkToken) {
      const ghtk = await fetchGHTKOfficial(code, config.ghtkToken).catch(() => null);
      if (ghtk) return { ...ghtk, portalUrl: meta.portalUrl(code, phoneLast4) };
    }
    if (config.trackingMoreKey) {
      const tm = await fetchTrackingMore(code, carrier, config.trackingMoreKey).catch(() => null);
      if (tm) return { ...tm, portalUrl: meta.portalUrl(code, phoneLast4) };
    }
    if (config.track17Key) {
      const t17 = await fetch17Track(code, carrier, config.track17Key).catch(() => null);
      if (t17) return { ...t17, portalUrl: meta.portalUrl(code, phoneLast4) };
    }
    if (carrier === 'unknown') {
      const spx = await fetchSPXDirect(code).catch(() => null);
      if (spx) return { ...spx, portalUrl: CARRIERS.spx.portalUrl(code) };
      const nv = await fetchNinjaVanDirect(code).catch(() => null);
      if (nv) return { ...nv, portalUrl: CARRIERS.ninjavan.portalUrl(code) };
    }
  } catch (_) {}

  const portalUrl = meta.portalUrl(code, phoneLast4);
  const summary =
    carrier === 'spx' || carrier === 'ninjavan'
      ? `Chưa có bản ghi JSON công khai cho mã ${code} trên ${meta.name} (mã mới tạo hoặc không tồn tại). Bấm 'Mở cổng ĐVVC' để đối chiếu trực tiếp.`
      : `Cổng công khai ${meta.name} bật xác thực chống bot / yêu cầu API Key (TrackingMore/17TRACK) hoặc SĐT nhận hàng. Bấm 'Mở cổng ĐVVC' để xem lộ trình trực tiếp.`;

  return {
    ok: true,
    carrier,
    trackingCode: code,
    stage: 'pending',
    summary,
    checkpoints: [],
    source: `Cổng ${meta.badge}`,
    requiresPortal: true,
    portalUrl
  };
}
