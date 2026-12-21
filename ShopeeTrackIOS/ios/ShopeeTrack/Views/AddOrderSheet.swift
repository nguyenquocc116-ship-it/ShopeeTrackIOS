import SwiftUI
import UIKit

struct AddOrderSheet: View {
    @EnvironmentObject private var store: OrderStore
    @Environment(\.dismiss) private var dismiss

    @State private var isBulkMode = false
    @State private var trackingCode = ""
    @State private var shopeeOrderSN = ""
    @State private var selectedCarrier: CarrierCode = .unknown
    @State private var autoDetectedCarrier: CarrierCode = .unknown
    @State private var title = ""
    @State private var shopName = ""
    @State private var phoneLast4 = ""
    @State private var codText = ""
    @State private var isSellerOrder = false
    @State private var bulkText = ""

    private var effectiveCarrier: CarrierCode {
        selectedCarrier == .unknown ? autoDetectedCarrier : selectedCarrier
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Chế độ thêm", selection: $isBulkMode) {
                        Text("Thêm từng đơn").tag(false)
                        Text("Nhập hàng loạt").tag(true)
                    }
                    .pickerStyle(.segmented)
                }

                if isBulkMode {
                    Section {
                        TextEditor(text: $bulkText)
                            .font(.callout.monospaced())
                            .frame(minHeight: 160)
                        Button {
                            if let clip = UIPasteboard.general.string {
                                bulkText = bulkText.isEmpty ? clip : (bulkText + "\n" + clip)
                            }
                        } label: {
                            Label("Dán danh sách mã từ Clipboard", systemImage: "doc.on.clipboard")
                        }
                    } header: {
                        Text("Danh sách mã vận đơn (mỗi dòng 1 mã)")
                    } footer: {
                        Text("App tự động nhận diện SPX, GHN, GHTK, J&T, ViettelPost, VNPost, NinjaVan, BEST, SLS cho từng mã.")
                    }

                    Section("Tùy chọn chung (Tùy chọn)") {
                        TextField("4 số cuối SĐT nhận hàng (nếu có đơn J&T/GHTK)", text: $phoneLast4)
                            .keyboardType(.numberPad)
                        Toggle("Đánh dấu là Đơn Bán (Chủ shop)", isOn: $isSellerOrder)
                    }
                } else {
                    Section {
                        HStack {
                            TextField("Mã vận đơn (VD: SPXVN06..., GY8..., 8419...)", text: $trackingCode)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .font(.body.monospaced())
                                .onChange(of: trackingCode) { newVal in
                                    autoDetectedCarrier = CarrierDetector.detect(rawCode: newVal)
                                }

                            Button {
                                if let str = UIPasteboard.general.string {
                                    trackingCode = CarrierDetector.normalize(str)
                                    autoDetectedCarrier = CarrierDetector.detect(rawCode: trackingCode)
                                }
                            } label: {
                                Image(systemName: "doc.on.clipboard")
                            }
                            .buttonStyle(.borderless)
                        }

                        Picker("Đơn vị vận chuyển", selection: $selectedCarrier) {
                            Text("Tự nhận diện (\(autoDetectedCarrier.shortBadge))").tag(CarrierCode.unknown)
                            ForEach(CarrierCode.allCases.filter { $0 != .unknown }) { c in
                                Text(c.displayName).tag(c)
                            }
                        }

                        if effectiveCarrier.needsReceiverPhoneLast4 {
                            TextField("4 số cuối SĐT người nhận (khuyên nhập cho \(effectiveCarrier.shortBadge))", text: $phoneLast4)
                                .keyboardType(.numberPad)
                        }
                    } header: {
                        Text("Mã vận đơn / Mã đơn Shopee")
                    } footer: {
                        if effectiveCarrier == .shopeeOrder {
                            Text("Bạn đang nhập Mã đơn Shopee (Order SN). Nếu không dùng Shopee Seller OpenAPI, hãy copy Mã vận đơn (SPXVN..., GHN...) trong mục Thông tin vận chuyển của Shopee để xem chi tiết từng trạm.")
                        } else {
                            Text("Nhận diện hiện tại: \(effectiveCarrier.displayName)")
                        }
                    }

                    Section("Ghi chú quản lý (Tùy chọn)") {
                        TextField("Tên sản phẩm (VD: Tai nghe, Áo khoác...)", text: $title)
                        TextField("Tên Shop trên Shopee", text: $shopName)
                        TextField("Mã đơn Shopee (Order SN đính kèm)", text: $shopeeOrderSN)
                            .textInputAutocapitalization(.characters)
                        TextField("Số tiền COD cần thanh toán (VNĐ)", text: $codText)
                            .keyboardType(.numberPad)
                        if !effectiveCarrier.needsReceiverPhoneLast4 {
                            TextField("4 số cuối SĐT người nhận (tùy chọn)", text: $phoneLast4)
                                .keyboardType(.numberPad)
                        }
                        Toggle("Đơn khách mua của Shop tôi (Đơn Bán)", isOn: $isSellerOrder)
                    }
                }
            }
            .navigationTitle(isBulkMode ? "Nhập hàng loạt mã" : "Thêm đơn Shopee")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tra lộ trình") {
                        submit()
                    }
                    .bold()
                    .disabled(isBulkMode ? bulkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : CarrierDetector.normalize(trackingCode).count < 5)
                }
            }
        }
    }

    private func submit() {
        if isBulkMode {
            _ = store.bulkImport(
                rawText: bulkText,
                defaultPhoneLast4: String(phoneLast4.prefix(4)),
                isSeller: isSellerOrder
            )
        } else {
            store.addOrUpdateOrder(
                trackingCode: trackingCode,
                shopeeOrderSN: shopeeOrderSN,
                carrier: selectedCarrier == .unknown ? nil : selectedCarrier,
                title: title,
                shopName: shopName,
                receiverPhoneLast4: String(phoneLast4.prefix(4)),
                codAmountVND: Double(codText) ?? 0,
                isSellerOrder: isSellerOrder
            )
        }
        dismiss()
    }
}
