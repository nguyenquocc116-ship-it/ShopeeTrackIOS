import SwiftUI

@main
struct ShopeeTrackApp: App {
    @StateObject private var store = OrderStore()

    var body: some Scene {
        WindowGroup {
            RootAdaptiveView()
                .environmentObject(store)
                .tint(Color(red: 0.93, green: 0.30, blue: 0.18))
                .onOpenURL { url in
                    // Hỗ trợ deep-link: shopeetrack://track?code=SPXVN05...&title=...
                    guard url.scheme?.lowercased() == "shopeetrack",
                          let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
                    let items = comps.queryItems ?? []
                    if let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty {
                        let title = items.first(where: { $0.name == "title" })?.value ?? ""
                        let phone = items.first(where: { $0.name == "phone" })?.value ?? ""
                        store.addOrUpdateOrder(trackingCode: code, title: title, receiverPhoneLast4: phone)
                    }
                }
        }
    }
}
