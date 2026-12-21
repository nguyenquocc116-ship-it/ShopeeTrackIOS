import Foundation

/// Engine tra cứu lộ trình đa đơn vị vận chuyển 4 tầng:
/// Tầng 0: Companion Multi-Carrier Proxy Server (nếu anh bật server Node.js đi kèm).
/// Tầng 1: Direct Public Carrier API (SPX Express SHA-256 signed API, Ninja Van VN Public API).
/// Tầng 2: Official Carrier / Shopee Open Platform API (Shopee OrderSN -> Tracking Info, GHN Shiip v2, GHTK v2).
/// Tầng 3: Multi-Carrier Aggregator API (TrackingMore v4, 17TRACK v2.2, AfterShip v4 — 1 key mở toàn bộ 11 ĐVVC).
/// Tầng 4: Fallback trả trạng thái hướng dẫn mở WKWebView Cổng chính thức (tự điền mã đơn + 4 số cuối SĐT).
actor TrackingEngine {
    static let shared = TrackingEngine()

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 14
        cfg.timeoutIntervalForResource = 20
        return URLSession(configuration: cfg)
    }()

    func fetchRoute(for order: TrackedOrder, config: TrackingAPIConfig) async -> TrackingFetchResult {
        var code = CarrierDetector.normalize(order.trackingCode)
        var carrier = order.carrier == .unknown ? CarrierDetector.detect(rawCode: code) : order.carrier

        // Tầng 0: Companion Proxy Server (nếu đã cấu hình URL)
        let trimmedServer = config.companionServerURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedServer.isEmpty,
           let proxyResult = await fetchViaCompanionServer(
               baseURL: trimmedServer,
               code: code,
               carrier: carrier,
               phoneLast4: order.receiverPhoneLast4
           ) {
            return proxyResult
        }

        // Nếu người dùng nhập Mã đơn Shopee (Order SN) hoặc có cấu hình Shopee Open Platform:
        if (carrier == .shopeeOrder || !order.shopeeOrderSN.isEmpty),
           !config.shopeePartnerId.isEmpty,
           !config.shopeePartnerKey.isEmpty,
           !config.shopeeAccessToken.isEmpty,
           !config.shopeeShopId.isEmpty {
            let orderSN = carrier == .shopeeOrder ? code : order.shopeeOrderSN
            if let shopeeResult = await fetchShopeeOpenPlatform(orderSN: orderSN, config: config) {
                if let mappedCode = shopeeResult.resolvedTrackingCode, !mappedCode.isEmpty {
                    code = mappedCode
                    carrier = CarrierDetector.detect(rawCode: mappedCode)
                }
                if !shopeeResult.checkpoints.isEmpty {
                    return shopeeResult
                }
            }
        }

        // Tầng 1: Direct Public Carrier API không cần API Key
        switch carrier {
        case .spx, .sls:
            if let res = await fetchSPXDirect(code: code) {
                return res
            }
        case .ninjavan:
            if let res = await fetchNinjaVanDirect(code: code) {
                return res
            }
        case .ghn:
            if !config.ghnToken.isEmpty, let res = await fetchGHNOfficial(code: code, token: config.ghnToken) {
                return res
            }
        case .ghtk:
            if !config.ghtkToken.isEmpty, let res = await fetchGHTKOfficial(code: code, token: config.ghtkToken) {
                return res
            }
        default:
            break
        }

        // Tầng 3: Multi-Carrier Aggregators (TrackingMore v4 -> 17TRACK v2.2 -> AfterShip v4)
        if !config.trackingMoreKey.isEmpty,
           let res = await fetchTrackingMore(code: code, carrier: carrier, apiKey: config.trackingMoreKey) {
            return res
        }

        if !config.track17Key.isEmpty,
           let res = await fetch17Track(code: code, carrier: carrier, apiKey: config.track17Key) {
            return res
        }

        if !config.afterShipKey.isEmpty,
           let res = await fetchAfterShip(code: code, carrier: carrier, apiKey: config.afterShipKey) {
            return res
        }

        // Nếu mã chưa rõ hãng, thử quét nhanh SPX và NinjaVan public trước khi chuyển sang Portal
        if carrier == .unknown {
            if let spxTry = await fetchSPXDirect(code: code), !spxTry.checkpoints.isEmpty {
                return spxTry
            }
            if let nvTry = await fetchNinjaVanDirect(code: code), !nvTry.checkpoints.isEmpty {
                return nvTry
            }
        }

        // Tầng 4: Cổng tra cứu có bảo vệ CAPTCHA hoặc chưa tìm thấy bản ghi JSON công khai
        let guidance: String
        switch carrier {
        case .shopeeOrder:
            guidance = "Đây là Mã đơn Shopee (Order SN). Hãy nhập Mã vận đơn (SPXVN..., GHN..., 84...) trong chi tiết đơn hàng trên Shopee, hoặc điền Shopee OpenAPI trong mục Cấu hình để tự động ánh xạ sang lộ trình."
        case .jnt:
            guidance = "Cổng J&T Express VN yêu cầu 4 số cuối SĐT người nhận hoặc API Key (TrackingMore/17TRACK). Bấm 'Mở cổng ĐVVC trực tiếp' bên dưới để xem toàn bộ lộ trình đã điền sẵn mã & SĐT."
        case .ghn:
            guidance = "Cổng web công khai GHN bật xác thực chống bot. Thêm GHN Token / TrackingMore Key trong Cấu hình để tải JSON tự động, hoặc bấm 'Mở cổng ĐVVC trực tiếp' để xem ngay trong app."
        case .spx, .ninjavan:
            guidance = "Chưa ghi nhận mốc lộ trình trên hệ thống \(carrier.displayName) (mã mới tạo hoặc sai mã vận đơn). Bạn có thể kiểm tra lại trên cổng chính thức."
        default:
            guidance = "Đơn vị \(carrier.displayName) cần khóa API đa hãng (TrackingMore / 17TRACK / AfterShip) để đồng bộ ngầm, hoặc bấm 'Mở cổng ĐVVC trực tiếp' để tra lộ trình ngay trong app."
        }

        return TrackingFetchResult(
            resolvedCarrier: carrier,
            resolvedTrackingCode: code,
            stage: order.checkpoints.first?.stage ?? order.stage,
            latestSummary: guidance,
            checkpoints: order.checkpoints,
            sourceLabel: "Cổng trực tiếp (\(carrier.shortBadge))",
            requiresPortalVerification: true
        )
    }

    // MARK: - 0. Companion Node.js Server
    private func fetchViaCompanionServer(baseURL: String, code: String, carrier: CarrierCode, phoneLast4: String) async -> TrackingFetchResult? {
        let cleanBase = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        var comps = URLComponents(string: "\(cleanBase)/api/track")
        comps?.queryItems = [
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "carrier", value: carrier.rawValue),
            URLQueryItem(name: "phone", value: phoneLast4)
        ]
        guard let url = comps?.url else { return nil }
        do {
            let (data, resp) = try await session.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let ok = root["ok"] as? Bool, ok else { return nil }

            let carrierStr = root["carrier"] as? String ?? carrier.rawValue
            let resolvedCarrier = CarrierCode(rawValue: carrierStr) ?? carrier
            let source = root["source"] as? String ?? "Companion Server"
            let requiresPortal = root["requiresPortal"] as? Bool ?? false
            let rawItems = root["checkpoints"] as? [[String: Any]] ?? []

            let checkpoints: [TrackingCheckpoint] = rawItems.compactMap { item in
                let detail = (item["detail"] as? String) ?? ""
                let title = (item["title"] as? String) ?? detail
                let loc = (item["location"] as? String) ?? ""
                let tsSec = (item["timestamp"] as? Double) ?? Date().timeIntervalSince1970
                let date = Date(timeIntervalSince1970: tsSec)
                let stg = ShipmentStage(rawValue: (item["stage"] as? String) ?? "") ?? ShipmentStage.infer(from: "\(title) \(detail)")
                return TrackingCheckpoint(timestamp: date, statusTitle: title, detail: detail, location: loc, stage: stg)
            }.sorted(by: { $0.timestamp > $1.timestamp })

            guard !checkpoints.isEmpty || !requiresPortal else { return nil }
            let topStage = checkpoints.first?.stage ?? .pending
            let summary = (root["summary"] as? String) ?? checkpoints.first?.detail ?? "Đã đồng bộ qua Companion Server"
            return TrackingFetchResult(
                resolvedCarrier: resolvedCarrier,
                resolvedTrackingCode: code,
                stage: topStage,
                latestSummary: summary,
                checkpoints: checkpoints,
                sourceLabel: source,
                requiresPortalVerification: requiresPortal && checkpoints.isEmpty
            )
        } catch {
            return nil
        }
    }

    // MARK: - 1. SPX Express Direct (`spx.vn` SHA-256 Signed Endpoint)
    private func fetchSPXDirect(code: String) async -> TrackingFetchResult? {
        let signedParam = CryptoHelper.buildSPXSignedQueryParam(trackingCode: code)
        var comps = URLComponents(string: "https://spx.vn/api/v2/fleet_order/tracking/search")
        comps?.queryItems = [URLQueryItem(name: "sls_tracking_number", value: signedParam)]
        guard let url = comps?.url else { return nil }

        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("https://spx.vn/", forHTTPHeaderField: "Referer")

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let retcode = json["retcode"] as? Int, retcode == 0,
                  let dataObj = json["data"] as? [String: Any] else { return nil }

            let infoObj = (dataObj["sls_tracking_info"] as? [String: Any]) ?? dataObj
            let records = (infoObj["records"] as? [[String: Any]])
                ?? (dataObj["tracking_list"] as? [[String: Any]])
                ?? []

            guard !records.isEmpty else { return nil }

            var checkpoints: [TrackingCheckpoint] = []
            for rec in records {
                if let displayFlag = rec["display_flag"] as? Int, displayFlag == 0 {
                    continue
                }
                let ts = (rec["actual_time"] as? Double)
                    ?? Double(rec["actual_time"] as? Int ?? 0)
                    ?? (rec["timestamp"] as? Double)
                    ?? Date().timeIntervalSince1970
                let date = Date(timeIntervalSince1970: ts > 9_999_999_999 ? ts / 1000.0 : ts)

                let milestone = (rec["milestone_name"] as? String)
                    ?? (rec["tracking_name"] as? String)
                    ?? ""
                let desc = (rec["buyer_description"] as? String)
                    ?? (rec["description"] as? String)
                    ?? milestone

                var locationParts: [String] = []
                if let curLoc = rec["current_location"] as? [String: Any],
                   let locName = curLoc["location_name"] as? String, !locName.isEmpty {
                    locationParts.append(locName)
                } else if let locStr = rec["location"] as? String, !locStr.isEmpty {
                    locationParts.append(locStr)
                }
                if let nextLoc = rec["next_location"] as? [String: Any],
                   let nextName = nextLoc["location_name"] as? String, !nextName.isEmpty {
                    locationParts.append("→ \(nextName)")
                }

                let title = milestone.isEmpty ? desc : milestone
                let stage = ShipmentStage.infer(from: "\(title) \(desc)", rawCode: (rec["tracking_code"] as? String) ?? "")
                checkpoints.append(
                    TrackingCheckpoint(
                        timestamp: date,
                        statusTitle: title,
                        detail: desc,
                        location: locationParts.joined(separator: " "),
                        stage: stage
                    )
                )
            }

            checkpoints.sort(by: { $0.timestamp > $1.timestamp })
            guard let latest = checkpoints.first else { return nil }
            return TrackingFetchResult(
                resolvedCarrier: .spx,
                resolvedTrackingCode: (infoObj["sls_tn"] as? String) ?? code,
                stage: latest.stage,
                latestSummary: latest.detail,
                checkpoints: checkpoints,
                sourceLabel: "SPX Express Direct",
                requiresPortalVerification: false
            )
        } catch {
            return nil
        }
    }

    // MARK: - 2. Ninja Van Vietnam Public Endpoint (`api.ninjavan.co`)
    private func fetchNinjaVanDirect(code: String) async -> TrackingFetchResult? {
        var comps = URLComponents(string: "https://api.ninjavan.co/vn/dash/1.2/public/orders")
        comps?.queryItems = [URLQueryItem(name: "tracking_id", value: code)]
        guard let url = comps?.url else { return nil }

        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("https://www.ninjavan.co/", forHTTPHeaderField: "Referer")

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

            let events = (json["events"] as? [[String: Any]]) ?? []
            guard !events.isEmpty else { return nil }

            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let isoFallback = ISO8601DateFormatter()

            var checkpoints: [TrackingCheckpoint] = []
            for ev in events {
                let rawTime = (ev["time"] as? String) ?? ""
                let date: Date
                if let d = iso.date(from: rawTime) ?? isoFallback.date(from: rawTime) {
                    date = d
                } else if let ms = ev["time"] as? Double {
                    date = Date(timeIntervalSince1970: ms > 9_999_999_999 ? ms / 1000.0 : ms)
                } else {
                    date = Date()
                }

                let typeStr = (ev["type"] as? String) ?? (ev["status"] as? String) ?? "Cập nhật"
                let desc = (ev["description"] as? String) ?? humanizeNinjaEvent(typeStr)
                var hub = ""
                if let dataDict = ev["data"] as? [String: Any] {
                    hub = (dataDict["hub_name"] as? String) ?? (dataDict["city"] as? String) ?? ""
                }
                let stage = ShipmentStage.infer(from: "\(typeStr) \(desc)")
                checkpoints.append(
                    TrackingCheckpoint(
                        timestamp: date,
                        statusTitle: humanizeNinjaEvent(typeStr),
                        detail: desc,
                        location: hub,
                        stage: stage
                    )
                )
            }

            checkpoints.sort(by: { $0.timestamp > $1.timestamp })
            let overallStatus = (json["granular_status"] as? String) ?? (json["status"] as? String) ?? ""
            let topStage = checkpoints.first?.stage ?? ShipmentStage.infer(from: overallStatus)
            return TrackingFetchResult(
                resolvedCarrier: .ninjavan,
                resolvedTrackingCode: code,
                stage: topStage,
                latestSummary: checkpoints.first?.detail ?? overallStatus,
                checkpoints: checkpoints,
                sourceLabel: "Ninja Van Direct",
                requiresPortalVerification: false
            )
        } catch {
            return nil
        }
    }

    private func humanizeNinjaEvent(_ raw: String) -> String {
        switch raw.uppercased() {
        case "DRIVER_PICKUP_SCAN": return "Tài xế đã lấy hàng"
        case "ARRIVED_AT_ORIGIN_HUB": return "Đã đến kho phân loại gốc"
        case "ARRIVED_AT_TRANSIT_HUB": return "Đang trung chuyển tại Hub"
        case "ARRIVED_AT_DESTINATION_HUB": return "Đã đến بưu cục phát"
        case "ON_VEHICLE_FOR_DELIVERY": return "Tài xế đang giao hàng"
        case "SUCCESSFUL_DELIVERY", "COMPLETED": return "Giao hàng thành công"
        case "RETURNED_TO_SENDER": return "Đã hoàn trả người gửi"
        default: return raw.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    // MARK: - 3. Official GHN Shiip API v2
    private func fetchGHNOfficial(code: String, token: String) async -> TrackingFetchResult? {
        guard let url = URL(string: "https://online-gateway.ghn.vn/shiip/public-api/v2/shipping-order/detail") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(token, forHTTPHeaderField: "Token")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["order_code": code])

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let dataObj = json["data"] as? [String: Any] else { return nil }

            let status = (dataObj["status"] as? String) ?? "ready_to_pick"
            let logs = (dataObj["log"] as? [[String: Any]]) ?? []
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let isoBasic = ISO8601DateFormatter()

            var checkpoints: [TrackingCheckpoint] = logs.map { item in
                let st = (item["status"] as? String) ?? status
                let updated = (item["updated_date"] as? String) ?? ""
                let dt = iso.date(from: updated) ?? isoBasic.date(from: updated) ?? Date()
                let viTitle = humanizeGHNStatus(st)
                return TrackingCheckpoint(
                    timestamp: dt,
                    statusTitle: viTitle,
                    detail: viTitle,
                    location: "Hệ thống GHN",
                    stage: ShipmentStage.infer(from: "\(st) \(viTitle)")
                )
            }
            if checkpoints.isEmpty {
                let vi = humanizeGHNStatus(status)
                checkpoints.append(TrackingCheckpoint(timestamp: Date(), statusTitle: vi, detail: vi, location: "GHN", stage: ShipmentStage.infer(from: vi)))
            }
            checkpoints.sort(by: { $0.timestamp > $1.timestamp })
            return TrackingFetchResult(
                resolvedCarrier: .ghn,
                resolvedTrackingCode: code,
                stage: checkpoints.first?.stage ?? .inTransit,
                latestSummary: checkpoints.first?.detail ?? status,
                checkpoints: checkpoints,
                sourceLabel: "GHN OpenAPI",
                requiresPortalVerification: false
            )
        } catch {
            return nil
        }
    }

    private func humanizeGHNStatus(_ st: String) -> String {
        switch st.lowercased() {
        case "ready_to_pick": return "Mới tạo đơn — Chờ lấy hàng"
        case "picking": return "Nhân viên GHN đang đi lấy hàng"
        case "picked": return "GHN đã lấy hàng thành công"
        case "storing": return "Hàng đang lưu kho GHN"
        case "transporting": return "Đang luân chuyển giữa các kho GHN"
        case "sorting": return "Đang phân loại tại kho trung chuyển"
        case "delivering": return "Nhân viên GHN đang giao hàng cho người nhận"
        case "delivered": return "Đã giao hàng thành công"
        case "delivery_fail": return "Giao hàng chưa thành công — Chờ phát lại"
        case "waiting_to_return", "return", "return_transporting": return "Đang làm thủ tục hoàn hàng"
        case "returned": return "Đã hoàn hàng về người gửi"
        case "cancel": return "Đơn hàng đã hủy"
        default: return "Trạng thái GHN: \(st)"
        }
    }

    // MARK: - 4. Official GHTK OpenAPI v2
    private func fetchGHTKOfficial(code: String, token: String) async -> TrackingFetchResult? {
        let encoded = code.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? code
        guard let url = URL(string: "https://services.giaohangtietkiem.vn/services/shipment/v2/\(encoded)") else { return nil }
        var req = URLRequest(url: url)
        req.setValue(token, forHTTPHeaderField: "Token")

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let success = json["success"] as? Bool, success,
                  let orderObj = json["order"] as? [String: Any] else { return nil }

            let statusText = (orderObj["status_text"] as? String) ?? "Đang xử lý"
            let modified = (orderObj["modified"] as? String) ?? ""
            let address = (orderObj["address"] as? String) ?? ""
            let stg = ShipmentStage.infer(from: statusText)
            let cp = TrackingCheckpoint(
                timestamp: parseFlexibleDate(modified) ?? Date(),
                statusTitle: statusText,
                detail: "\(statusText) (Mã GHTK: \((orderObj["label_id"] as? String) ?? code))",
                location: address,
                stage: stg
            )
            return TrackingFetchResult(
                resolvedCarrier: .ghtk,
                resolvedTrackingCode: (orderObj["label_id"] as? String) ?? code,
                stage: stg,
                latestSummary: statusText,
                checkpoints: [cp],
                sourceLabel: "GHTK OpenAPI",
                requiresPortalVerification: false
            )
        } catch {
            return nil
        }
    }

    // MARK: - 5. Shopee Open Platform v2 (`/api/v2/logistics/get_tracking_info` & `get_tracking_number`)
    private func fetchShopeeOpenPlatform(orderSN: String, config: TrackingAPIConfig) async -> TrackingFetchResult? {
        guard let partnerId = Int(config.shopeePartnerId),
              let shopId = Int(config.shopeeShopId) else { return nil }
        let ts = Int(Date().timeIntervalSince1970)

        // Step A: get_tracking_number
        let pathNum = "/api/v2/logistics/get_tracking_number"
        let signNum = CryptoHelper.hmacSHA256Hex(
            message: "\(partnerId)\(pathNum)\(ts)\(config.shopeeAccessToken)\(shopId)",
            secret: config.shopeePartnerKey
        )
        var resolvedWaybill: String?
        if let urlNum = URL(string: "https://partner.shopeemobile.com\(pathNum)?partner_id=\(partnerId)&timestamp=\(ts)&access_token=\(config.shopeeAccessToken)&shop_id=\(shopId)&sign=\(signNum)&order_sn=\(orderSN)") {
            if let (d, _) = try? await session.data(from: urlNum),
               let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
               let resp = obj["response"] as? [String: Any],
               let tn = resp["tracking_number"] as? String, !tn.isEmpty {
                resolvedWaybill = tn
            }
        }

        // Step B: get_tracking_info
        let pathInfo = "/api/v2/logistics/get_tracking_info"
        let signInfo = CryptoHelper.hmacSHA256Hex(
            message: "\(partnerId)\(pathInfo)\(ts)\(config.shopeeAccessToken)\(shopId)",
            secret: config.shopeePartnerKey
        )
        guard let urlInfo = URL(string: "https://partner.shopeemobile.com\(pathInfo)?partner_id=\(partnerId)&timestamp=\(ts)&access_token=\(config.shopeeAccessToken)&shop_id=\(shopId)&sign=\(signInfo)&order_sn=\(orderSN)") else {
            return nil
        }

        do {
            let (data, _) = try await session.data(from: urlInfo)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let response = json["response"] as? [String: Any],
                  let list = response["tracking_info"] as? [[String: Any]], !list.isEmpty else {
                return nil
            }

            let checkpoints: [TrackingCheckpoint] = list.map { item in
                let updateTime = Double((item["update_time"] as? Int) ?? Int(Date().timeIntervalSince1970))
                let desc = (item["description"] as? String) ?? ""
                let logStatus = (item["logistics_status"] as? String) ?? ""
                let stg = ShipmentStage.infer(from: "\(logStatus) \(desc)")
                return TrackingCheckpoint(
                    timestamp: Date(timeIntervalSince1970: updateTime),
                    statusTitle: logStatus.isEmpty ? "Cập nhật Shopee" : logStatus,
                    detail: desc,
                    location: "Shopee Logistics",
                    stage: stg
                )
            }.sorted(by: { $0.timestamp > $1.timestamp })

            return TrackingFetchResult(
                resolvedCarrier: resolvedWaybill.map { CarrierDetector.detect(rawCode: $0) } ?? .shopeeOrder,
                resolvedTrackingCode: resolvedWaybill,
                stage: checkpoints.first?.stage ?? .inTransit,
                latestSummary: checkpoints.first?.detail ?? "Đã đồng bộ từ Shopee Open Platform",
                checkpoints: checkpoints,
                sourceLabel: "Shopee OpenAPI v2",
                requiresPortalVerification: false
            )
        } catch {
            return nil
        }
    }

    // MARK: - 6. Multi-Carrier Aggregator: TrackingMore v4 (All 11 Carriers)
    private func fetchTrackingMore(code: String, carrier: CarrierCode, apiKey: String) async -> TrackingFetchResult? {
        // Ensure tracking exists on TrackingMore (idempotent create)
        if let createURL = URL(string: "https://api.trackingmore.com/v4/trackings/create") {
            var createReq = URLRequest(url: createURL)
            createReq.httpMethod = "POST"
            createReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            createReq.setValue(apiKey, forHTTPHeaderField: "Tracking-Api-Key")
            var body: [String: Any] = ["tracking_number": code]
            if carrier != .unknown && carrier != .shopeeOrder {
                body["courier_code"] = carrier.trackingMoreSlug
            }
            createReq.httpBody = try? JSONSerialization.data(withJSONObject: body)
            _ = try? await session.data(for: createReq)
        }

        var comps = URLComponents(string: "https://api.trackingmore.com/v4/trackings/get")
        comps?.queryItems = [URLQueryItem(name: "tracking_numbers", value: code)]
        guard let getURL = comps?.url else { return nil }

        var req = URLRequest(url: getURL)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "Tracking-Api-Key")

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["data"] as? [[String: Any]],
                  let first = items.first else { return nil }

            let originInfo = (first["origin_info"] as? [String: Any]) ?? [:]
            let destInfo = (first["destination_info"] as? [String: Any]) ?? [:]
            let trackInfo = ((originInfo["trackinfo"] as? [[String: Any]]) ?? [])
                + ((destInfo["trackinfo"] as? [[String: Any]]) ?? [])

            guard !trackInfo.isEmpty else { return nil }

            let checkpoints: [TrackingCheckpoint] = trackInfo.map { item in
                let dateStr = (item["checkpoint_date"] as? String) ?? ""
                let detail = (item["tracking_detail"] as? String) ?? ""
                let substatus = (item["checkpoint_delivery_status"] as? String) ?? ""
                let loc = (item["location"] as? String) ?? ""
                let stg = ShipmentStage.infer(from: "\(substatus) \(detail)")
                return TrackingCheckpoint(
                    timestamp: parseFlexibleDate(dateStr) ?? Date(),
                    statusTitle: substatus.isEmpty ? "Cập nhật hành trình" : substatus.capitalized,
                    detail: detail,
                    location: loc,
                    stage: stg
                )
            }.sorted(by: { $0.timestamp > $1.timestamp })

            let deliveryStatus = (first["delivery_status"] as? String) ?? ""
            let topStage = checkpoints.first?.stage ?? ShipmentStage.infer(from: deliveryStatus)
            return TrackingFetchResult(
                resolvedCarrier: carrier,
                resolvedTrackingCode: code,
                stage: topStage,
                latestSummary: checkpoints.first?.detail ?? deliveryStatus,
                checkpoints: checkpoints,
                sourceLabel: "TrackingMore Multi-Carrier",
                requiresPortalVerification: false
            )
        } catch {
            return nil
        }
    }

    // MARK: - 7. Multi-Carrier Aggregator: 17TRACK v2.2
    private func fetch17Track(code: String, carrier: CarrierCode, apiKey: String) async -> TrackingFetchResult? {
        var entry: [String: Any] = ["number": code]
        if let cid = carrier.track17CarrierId {
            entry["carrier"] = cid
        }
        let payload = [entry]

        if let regURL = URL(string: "https://api.17track.net/track/v2.2/register") {
            var regReq = URLRequest(url: regURL)
            regReq.httpMethod = "POST"
            regReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            regReq.setValue(apiKey, forHTTPHeaderField: "17token")
            regReq.httpBody = try? JSONSerialization.data(withJSONObject: payload)
            _ = try? await session.data(for: regReq)
        }

        guard let infoURL = URL(string: "https://api.17track.net/track/v2.2/gettrackinfo") else { return nil }
        var req = URLRequest(url: infoURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "17token")
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let dataObj = json["data"] as? [String: Any],
                  let accepted = dataObj["accepted"] as? [[String: Any]],
                  let first = accepted.first,
                  let trackInfo = first["track_info"] as? [String: Any],
                  let tracking = trackInfo["tracking"] as? [String: Any],
                  let providers = tracking["providers"] as? [[String: Any]] else { return nil }

            var checkpoints: [TrackingCheckpoint] = []
            for prov in providers {
                let events = (prov["events"] as? [[String: Any]]) ?? []
                for ev in events {
                    let timeIso = (ev["time_iso"] as? String) ?? ""
                    let desc = (ev["description"] as? String) ?? ""
                    let loc = (ev["location"] as? String) ?? ""
                    let stageStr = (ev["stage"] as? String) ?? ""
                    let stg = ShipmentStage.infer(from: "\(stageStr) \(desc)")
                    checkpoints.append(
                        TrackingCheckpoint(
                            timestamp: parseFlexibleDate(timeIso) ?? Date(),
                            statusTitle: stageStr.isEmpty ? "Cập nhật trạm" : stageStr,
                            detail: desc,
                            location: loc,
                            stage: stg
                        )
                    )
                }
            }

            guard !checkpoints.isEmpty else { return nil }
            checkpoints.sort(by: { $0.timestamp > $1.timestamp })
            return TrackingFetchResult(
                resolvedCarrier: carrier,
                resolvedTrackingCode: code,
                stage: checkpoints.first?.stage ?? .inTransit,
                latestSummary: checkpoints.first?.detail ?? "Đã đồng bộ 17TRACK",
                checkpoints: checkpoints,
                sourceLabel: "17TRACK Multi-Carrier",
                requiresPortalVerification: false
            )
        } catch {
            return nil
        }
    }

    // MARK: - 8. Multi-Carrier Aggregator: AfterShip v4
    private func fetchAfterShip(code: String, carrier: CarrierCode, apiKey: String) async -> TrackingFetchResult? {
        guard let slug = carrier.afterShipSlug else { return nil }
        if let createURL = URL(string: "https://api.aftership.com/v4/trackings") {
            var createReq = URLRequest(url: createURL)
            createReq.httpMethod = "POST"
            createReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            createReq.setValue(apiKey, forHTTPHeaderField: "as-api-key")
            createReq.httpBody = try? JSONSerialization.data(withJSONObject: [
                "tracking": ["slug": slug, "tracking_number": code]
            ])
            _ = try? await session.data(for: createReq)
        }

        guard let getURL = URL(string: "https://api.aftership.com/v4/trackings/\(slug)/\(code)") else { return nil }
        var req = URLRequest(url: getURL)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(apiKey, forHTTPHeaderField: "as-api-key")

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let dataObj = json["data"] as? [String: Any],
                  let tracking = dataObj["tracking"] as? [String: Any],
                  let rawCPs = tracking["checkpoints"] as? [[String: Any]], !rawCPs.isEmpty else { return nil }

            let checkpoints: [TrackingCheckpoint] = rawCPs.map { cp in
                let timeStr = (cp["checkpoint_time"] as? String) ?? ""
                let msg = (cp["message"] as? String) ?? ""
                let tag = (cp["tag"] as? String) ?? ""
                let loc = (cp["location"] as? String) ?? (cp["city"] as? String) ?? ""
                let stg = ShipmentStage.infer(from: "\(tag) \(msg)")
                return TrackingCheckpoint(
                    timestamp: parseFlexibleDate(timeStr) ?? Date(),
                    statusTitle: tag.isEmpty ? "Cập nhật" : tag,
                    detail: msg,
                    location: loc,
                    stage: stg
                )
            }.sorted(by: { $0.timestamp > $1.timestamp })

            return TrackingFetchResult(
                resolvedCarrier: carrier,
                resolvedTrackingCode: code,
                stage: checkpoints.first?.stage ?? .inTransit,
                latestSummary: checkpoints.first?.detail ?? "Đã đồng bộ AfterShip",
                checkpoints: checkpoints,
                sourceLabel: "AfterShip Multi-Carrier",
                requiresPortalVerification: false
            )
        } catch {
            return nil
        }
    }

    private func parseFlexibleDate(_ raw: String) -> Date? {
        guard !raw.isEmpty else { return nil }
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoFrac.date(from: raw) { return d }

        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: raw) { return d }

        let fmts = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "dd/MM/yyyy HH:mm:ss", "yyyy-MM-dd HH:mm"]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
        for f in fmts {
            df.dateFormat = f
            if let d = df.date(from: raw) { return d }
        }
        return nil
    }
}
