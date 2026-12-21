# ShopeeTrack — App Quản Lý & Xem Toàn Bộ Lộ Trình Đơn Shopee Đa ĐVVC (iPhone & iPad `.ipa`)

Ứng dụng Universal iOS/iPadOS (`TARGETED_DEVICE_FAMILY = "1,2"`, tối thiểu iOS 16.0+) quản lý đơn hàng Shopee bằng **Mã vận đơn / Mã đơn** và theo dõi **toàn bộ lộ trình từng kho / trạm / bưu cục** của tất cả đơn vị vận chuyển tại Việt Nam.

---

## 1. Các đơn vị vận chuyển hỗ trợ & Cơ chế lấy lộ trình

Tự động nhận diện (`CarrierDetector.swift` / `carriers.mjs`) **11 nhóm mã vận đơn**:
1. **SPX Express (Shopee Express)** (`SPXVN...`, `VN...`) — Gọi trực tiếp cổng `spx.vn` với chữ ký thời gian `SHA-256` không cần API Key.
2. **Ninja Van Shopee** (`SPEVN...`, `NVVN...`, `NJV...`) — Gọi trực tiếp API công khai `api.ninjavan.co` không cần API Key.
3. **Giao Hàng Nhanh (GHN)** (`GHN...`, `GY...`, `GA...`, mã 8 ký tự chữ+số) — Hỗ trợ GHN Shiip OpenAPI Token, Aggregator API và cổng `WKWebView` trực tiếp `donhang.ghn.vn`.
4. **Giao Hàng Tiết Kiệm (GHTK)** (`S12345.MN1...`, `GHTK...`) — Hỗ trợ GHTK OpenAPI Token, Aggregator API và cổng trực tiếp `i.ghtk.vn`.
5. **J&T Express** (`84...`, `85...` 12 số) — Hỗ trợ trường **4 số cuối SĐT người nhận**, Aggregator API và tự động điền mã + SĐT vào cổng `jtexpress.vn`.
6. **Viettel Post** (`VTP...`, mã 11–13 số) — Hỗ trợ Aggregator API + tự động điền mã vào cổng `viettelpost.com.vn`.
7. **VNPost / EMS** (`E...VN`, `C...VN`, `R...VN`) — Hỗ trợ Aggregator API + cổng `vnpost.vn`.
8. **BEST Express** (`84...`, `66...` 14 số) — Hỗ trợ Aggregator API + cổng `best-inc.vn`.
9. **Shopee Quốc Tế (SLS / LEX)** (`SLS...`, `CN...`, `MY...`, `TW...`).
10. **Ahamove** & **GrabExpress** (Đơn Hỏa tốc Shopee).
11. **Mã Đơn Shopee (`Order SN`, VD: `261221ABC123XY`)** — Tích hợp **Shopee Open Platform v2** (`HMAC-SHA256` `/api/v2/logistics/get_tracking_number` & `get_tracking_info`) tự động ánh xạ sang mã vận đơn & lộ trình cho Chủ Shop.

> **Mẹo mở khóa đồng bộ ngầm 100% JSON cho mọi hãng có CAPTCHA (GHN, J&T, ViettelPost, VNPost, GHTK):**
> Trong màn hình **Thống kê & Cấu hình API** của App, chỉ cần dán **1 API Key miễn phí/trả phí của `TrackingMore v4`** (hoặc `17TRACK v2.2` / `AfterShip v4`), App sẽ tự động kéo full JSON timeline cho tất cả 11 hãng mà không bao giờ vướng CAPTCHA web. Khi chưa điền key, nút **"Mở cổng ĐVVC"** trong App nhúng `WKWebView` tự động điền sẵn mã đơn & 4 số cuối SĐT để xem ngay trong 1 chạm.

---

## 2. Cách xuất file `.ipa` cài lên iPhone & iPad từ Windows (Không cần máy Mac, không cần tài khoản Apple Developer 99$)

Vì Windows không có Apple iOS SDK để biên dịch trực tiếp nhị phân ARM64 Mach-O, dự án đã tích hợp sẵn **GitHub Actions Cloud macOS Xcode Builder** (`.github/workflows/build-ipa.yml`):

### Bước 1: Đẩy thư mục dự án lên GitHub (Repo Public hoặc Private đều được)
```powershell
cd C:\Users\ncuong06\.gemini\antigravity\scratch\ShopeeTrackIOS
git init
git add .
git commit -m "Initial ShopeeTrack Universal iOS/iPadOS"
git branch -M main
git remote add origin https://github.com/<TEN_GITHUB_CUA_ANH>/ShopeeTrackIOS.git
git push -u origin main
```

### Bước 2: Tải 2 file `.ipa` được build tự động
Vào tab **Actions** (hoặc mục **Releases**) trên repo GitHub sau ~2 phút, tải gói `ShopeeTrack-iOS-iPadOS-IPA` gồm 2 bản:
- **`ShopeeTrack-Universal-TrollStore.ipa`** (đã ký `ldid` kèm entitlements): Mở trực tiếp bằng **TrollStore** trên iPhone/iPad để cài vĩnh viễn không hết hạn 7 ngày.
- **`ShopeeTrack-Universal-Unsigned.ipa`**: Cài từ máy tính Windows sang iPhone/iPad bằng **Sideloadly** hoặc **AltStore / SideStore** (dùng Apple ID miễn phí), hoặc ký trực tiếp trên máy bằng chứng chỉ cá nhân qua **ESign / Feather / Scarlet**.

---

## 3. Cài đặt & Dùng NGAY LẬP TỨC trên iPhone / iPad qua Wi-Fi (Apple `.mobileconfig` WebClip + Companion Server)

Nếu anh muốn dùng ngay lập tức trên iPhone/iPad trong mạng Wi-Fi mà không cần chờ đẩy GitHub Actions:

```powershell
cd C:\Users\ncuong06\.gemini\antigravity\scratch\ShopeeTrackIOS
python scripts/generate_icons.py
cd server
node index.mjs
```

1. Server sẽ in ra địa chỉ Wi-Fi (ví dụ `http://192.168.1.15:8787`).
2. Mở **Safari** trên iPhone hoặc iPad, truy cập:
   `http://<IP-MAY-TINH>:8787/api/install.mobileconfig`
3. Bấm **Cho phép (Allow)** tải Hồ sơ cấu hình → Mở **Cài đặt (Settings) → Đã tải về hồ sơ (Profile Downloaded) → Cài đặt (Install)**.
4. Biểu tượng **ShopeeTrack** xuất hiện ngay ngoài màn hình chính iPhone/iPad ở chế độ **Full-Screen Native WebClip** (tự chia đôi màn hình Split-View trên iPad và giao diện 1 tay trên iPhone).
