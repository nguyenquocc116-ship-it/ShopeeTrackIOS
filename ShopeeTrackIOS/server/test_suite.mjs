import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { detectCarrier, inferStage, buildSPXSignedParam, resolveTracking } from './carriers.mjs';
import { createAppServer, buildIOSMobileConfig } from './index.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, '..');

async function runTests() {
  console.log('=== [1/5] Carrier Auto-Detection Known-Answer Vectors ===');
  const vectors = [
    ['SPXVN068294105231', 'spx'],
    ['VN24918273645A', 'spx'],
    ['SPEVN0912345678', 'ninjavan'],
    ['NVVN123456789', 'ninjavan'],
    ['S21405.MN1.A12.987654321', 'ghtk'],
    ['EB123456789VN', 'vnpost'],
    ['GY8M4K2P', 'ghn'],
    ['5F9NL3RH', 'ghn'],
    ['841905827364', 'jnt'],
    ['850123456789', 'jnt'],
    ['84123456789012', 'best'],
    ['VTP998877665', 'viettelpost'],
    ['178293049581', 'viettelpost'],
    ['SLS1234567890', 'sls'],
    ['261221ABC123XY', 'shopee_order']
  ];
  for (const [code, expected] of vectors) {
    const actual = detectCarrier(code);
    assert.equal(actual, expected, `Failed carrier detect for ${code}: expected ${expected}, got ${actual}`);
  }
  console.log(`PASS: All ${vectors.length} carrier formats detected accurately.`);

  console.log('=== [2/5] Stage Inference & SPX Signature Deterministic Check ===');
  assert.equal(inferStage('Bưu tá đang giao hàng đến bạn'), 'out_for_delivery');
  assert.equal(inferStage('Đã giao hàng thành công cho người nhận'), 'delivered');
  assert.equal(inferStage('Đơn hàng đã đến kho phân loại Củ Chi SOC'), 'in_transit');
  assert.equal(inferStage('Giao không thành công - Chờ hoàn hàng'), 'exception');

  const signed = buildSPXSignedParam('SPXVN050000000001', 1700000000);
  assert.ok(signed.startsWith('SPXVN050000000001|1700000000'));
  assert.equal(signed.split('|')[1].length, 10 + 64, 'Timestamp (10) + SHA256 hex (64)');
  console.log('PASS: Stage inference & SPX SHA-256 signature verified.');

  console.log('=== [3/5] Xcode Universal Project & Swift Source Integrity ===');
  const pbxPath = path.join(ROOT, 'ios', 'ShopeeTrack.xcodeproj', 'project.pbxproj');
  const pbx = fs.readFileSync(pbxPath, 'utf8');
  assert.ok(pbx.includes('TARGETED_DEVICE_FAMILY = "1,2";'), 'Must target both iPhone (1) and iPad (2)');
  const swiftFiles = [
    'ShopeeTrackApp.swift',
    'Models/Carrier.swift',
    'Models/TrackingModels.swift',
    'Models/AppVersion.swift',
    'Services/CryptoHelper.swift',
    'Services/TrackingEngine.swift',
    'Services/OrderStore.swift',
    'Services/UpdateService.swift',
    'Views/RootAdaptiveView.swift',
    'Views/OrderListView.swift',
    'Views/OrderDetailView.swift',
    'Views/AddOrderSheet.swift',
    'Views/BarcodeScannerView.swift',
    'Views/CarrierPortalSheet.swift',
    'Views/SettingsAndStatsView.swift',
    'Views/UpdateInstallerSheet.swift'
  ];
  for (const rel of swiftFiles) {
    const full = path.join(ROOT, 'ios', 'ShopeeTrack', rel);
    assert.ok(fs.existsSync(full), `Missing Swift file: ${rel}`);
    const base = path.basename(rel);
    assert.ok(pbx.includes(base), `project.pbxproj missing reference to ${base}`);
  }
  const icon1024 = path.join(ROOT, 'ios', 'ShopeeTrack', 'Assets.xcassets', 'AppIcon.appiconset', 'AppIcon-1024.png');
  assert.ok(fs.existsSync(icon1024) && fs.statSync(icon1024).size > 1000, '1024x1024 iOS AppIcon PNG must exist');
  const plistText = fs.readFileSync(path.join(ROOT, 'ios', 'ShopeeTrack', 'Info.plist'), 'utf8');
  assert.ok(plistText.includes('apple-magnifier'), 'Info.plist must declare TrollStore scheme');
  assert.ok(fs.existsSync(path.join(ROOT, 'version.json')), 'version.json must exist');
  console.log(`PASS: All ${swiftFiles.length} Swift files, Universal TARGETED_DEVICE_FAMILY="1,2", OTA schemes, and 1024px AppIcon verified.`);

  console.log('=== [4/5] Apple iOS WebClip (.mobileconfig) & HTTP API Integration Test ===');
  const xml = buildIOSMobileConfig('http://192.168.1.10:8787/');
  assert.ok(xml.includes('com.apple.webClip.managed'));
  assert.ok(xml.includes('<key>Icon</key>'), 'WebClip profile must embed generated PNG icon');

  const srv = createAppServer();
  await new Promise((r) => srv.listen(0, '127.0.0.1', r));
  const port = srv.address().port;
  try {
    const mcResp = await fetch(`http://127.0.0.1:${port}/api/install.mobileconfig`);
    assert.equal(mcResp.status, 200);
    assert.ok(mcResp.headers.get('content-type').includes('application/x-apple-aspen-config'));

    const updResp = await fetch(`http://127.0.0.1:${port}/api/app-update.json`);
    assert.equal(updResp.status, 200);
    const updJson = await updResp.json();
    assert.ok(updJson.build >= 1 && updJson.version, 'app-update.json must include version and build');

    const postResp = await fetch(`http://127.0.0.1:${port}/api/orders`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ trackingCode: 'SPXVN050000000001', title: 'Test Order SPX' })
    });
    const postJson = await postResp.json();
    assert.equal(postJson.ok, true);
    assert.equal(postJson.order.carrier, 'spx');

    const delResp = await fetch(`http://127.0.0.1:${port}/api/orders/${postJson.order.id}`, { method: 'DELETE' });
    assert.equal(delResp.status, 200);
  } finally {
    srv.close();
  }
  console.log('PASS: Live Companion Server REST API & .mobileconfig endpoint verified.');

  console.log('=== [5/5] Live Upstream Carrier Gateway Connectivity Check ===');
  const liveSpx = await resolveTracking('SPXVN050000000001');
  assert.equal(liveSpx.ok, true);
  assert.equal(liveSpx.carrier, 'spx');
  console.log('PASS: Upstream SPX gateway handshake succeeded without error.');
  console.log('\nALL TESTS PASSED.');
}

runTests().catch((err) => {
  console.error('TEST FAILURE:', err);
  process.exit(1);
});
