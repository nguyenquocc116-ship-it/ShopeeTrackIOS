import SwiftUI
import UIKit

struct UpdateInstallerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let manifest: UpdateManifest

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin bản cập nhật") {
                    LabeledContent("Phiên bản mới", value: "v\(manifest.version) (Build \(manifest.build))")
                    LabeledContent("Bản đang cài", value: "v\(AppVersion.version) (Build \(AppVersion.build))")
                    LabeledContent("Nguồn", value: manifest.sourceLabel)
                    if !manifest.publishedAt.isEmpty {
                        LabeledContent("Thời gian", value: manifest.publishedAt)
                    }
                }

                Section("Nội dung thay đổi") {
                    Text(manifest.notes)
                        .font(.callout)
                }

                Section("Chọn phương thức cài đặt đè (giữ nguyên dữ liệu đơn hàng)") {
                    if let trollIpa = manifest.trollStoreIpaURL ?? manifest.preferredIpaURL,
                       let trollDeepLink = UpdateService.trollStoreInstallURL(ipaURL: trollIpa) {
                        Button {
                            openURL(trollDeepLink)
                        } label: {
                            Label("Cài tự động qua TrollStore (1 chạm)", systemImage: "bolt.shield.fill")
                                .bold()
                        }
                    }

                    if let unsignedIpa = manifest.unsignedIpaURL ?? manifest.preferredIpaURL,
                       let altURL = UpdateService.altStoreInstallURL(ipaURL: unsignedIpa) {
                        Button {
                            openURL(altURL)
                        } label: {
                            Label("Cài qua AltStore", systemImage: "square.and.arrow.down.on.square")
                        }
                    }

                    if let unsignedIpa = manifest.unsignedIpaURL ?? manifest.preferredIpaURL,
                       let sideURL = UpdateService.sideStoreInstallURL(ipaURL: unsignedIpa) {
                        Button {
                            openURL(sideURL)
                        } label: {
                            Label("Cài qua SideStore", systemImage: "arrow.down.circle")
                        }
                    }

                    if let directStr = manifest.preferredIpaURL,
                       let directURL = URL(string: directStr) {
                        Button {
                            openURL(directURL)
                        } label: {
                            Label("Tải file .ipa trực tiếp (ESign / Feather / Sideloadly)", systemImage: "safari.fill")
                        }
                    } else if let relStr = manifest.releasePageURL,
                              let relURL = URL(string: relStr) {
                        Button {
                            openURL(relURL)
                        } label: {
                            Label("Mở trang tải bản mới", systemImage: "safari.fill")
                        }
                    }
                }
            }
            .navigationTitle("Cập nhật ShopeeTrack")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Để sau") { dismiss() }
                }
            }
        }
    }
}
