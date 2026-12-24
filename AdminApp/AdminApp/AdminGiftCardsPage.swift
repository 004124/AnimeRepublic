import SwiftUI
import UIKit

struct AdminGiftCardsPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var cards: [AdminGiftCard] = []
    @State private var days = 30
    @State private var count = 1
    @State private var note = ""
    @State private var useExpiry = false
    @State private var expiryDate = Date().addingTimeInterval(90 * 24 * 3600)
    @State private var saving = false
    @State private var deleteTarget: AdminGiftCard?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AdminPageHeader(title: "礼品卡管理", subtitle: "生成礼品卡，前端输入卡密兑换 VIP 会员", icon: "gift.fill")

            VStack(alignment: .leading, spacing: 12) {
                Text("生成礼品卡").font(.system(size: 15, weight: .bold)).foregroundStyle(AdminTheme.text)

                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("会员天数").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("30", value: $days, format: .number)
                            .keyboardType(.numberPad)
                            .adminField()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("生成数量").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("1", value: $count, format: .number)
                            .keyboardType(.numberPad)
                            .adminField()
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("备注").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                    TextField("例如：活动赠送 / 客户补偿", text: $note).adminField()
                }

                Toggle(isOn: $useExpiry) {
                    Text("设置礼品卡有效期").font(.system(size: 13, weight: .semibold)).foregroundStyle(AdminTheme.text)
                }
                .tint(AdminTheme.accent)
                if useExpiry {
                    DatePicker("礼品卡到期时间", selection: $expiryDate, displayedComponents: [.date, .hourAndMinute])
                        .font(.system(size: 13))
                        .foregroundStyle(AdminTheme.text)
                }

                Button {
                    generate()
                } label: {
                    HStack {
                        if saving { ProgressView().tint(.white) }
                        Text("生成礼品卡")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(AdminPrimaryButtonStyle())
                .disabled(saving || days <= 0 || count <= 0)

                Text("生成后会同步到远程配置；前端「我的 → 礼品卡兑换」输入卡密即可增加 VIP 到期时间。")
                    .font(.system(size: 11))
                    .foregroundStyle(AdminTheme.muted)
            }
            .adminCard()

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("已生成礼品卡").font(.system(size: 15, weight: .bold)).foregroundStyle(AdminTheme.text)
                    Spacer()
                    Text("共 \(cards.count) 张").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                }

                if cards.isEmpty {
                    Text("还没有生成礼品卡。")
                        .font(.system(size: 12.5))
                        .foregroundStyle(AdminTheme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(18)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(AdminTheme.line, style: StrokeStyle(lineWidth: 1, dash: [4])))
                } else {
                    ForEach(cards) { card in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(card.code)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(AdminTheme.text)
                                Text("\(card.days) 天" + (card.note?.isEmpty == false ? " · \(card.note ?? "")" : ""))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(AdminTheme.muted)
                                if let exp = card.expiresAt, !exp.isEmpty {
                                    Text("有效期至 \(exp.replacingOccurrences(of: "T", with: " ").replacingOccurrences(of: "Z", with: ""))")
                                        .font(.system(size: 11))
                                        .foregroundStyle(AdminTheme.muted)
                                }
                            }
                            Spacer(minLength: 0)
                            Button {
                                UIPasteboard.general.string = card.code
                                store.showToast("已复制卡密")
                            } label: {
                                Text("复制")
                            }
                            .buttonStyle(AdminSmallButtonStyle())
                            Button {
                                deleteTarget = card
                            } label: {
                                Text("删除")
                            }
                            .buttonStyle(AdminSmallButtonStyle(color: AdminTheme.danger.opacity(0.85), textColor: .white))
                        }
                        .padding(12)
                        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                    }
                }
            }
            .adminCard()

            if let err = store.errorText, !err.isEmpty {
                Text(err).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
            }
        }
        .alert(item: $deleteTarget) { card in
            Alert(title: Text("删除礼品卡？"),
                  message: Text("删除已兑换礼品卡可能影响用户会员到期时间及 VIP 权限"),
                  primaryButton: .destructive(Text("删除")) {
                      cards.removeAll { $0.code == card.code }
                      Task { _ = await store.saveGiftCards(cards) }
                  },
                  secondaryButton: .cancel(Text("取消")))
        }
        .onAppear { cards = store.loadGiftCards() }
        .onChange(of: store.state?.updatedAt) { _ in cards = store.loadGiftCards() }
    }

    private func generate() {
        let d = max(1, min(days, 36500))
        let n = max(1, min(count, 100))
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let exp = useExpiry ? iso.string(from: expiryDate) : nil
        var newCards: [AdminGiftCard] = []
        for _ in 0..<n {
            let raw = UUID().uuidString.replacingOccurrences(of: "-", with: "").uppercased()
            let p1 = String(raw.prefix(4))
            let p2 = String(raw.dropFirst(4).prefix(4))
            let p3 = String(raw.dropFirst(8).prefix(4))
            let code = "GT-\(p1)-\(p2)-\(p3)"
            newCards.append(AdminGiftCard(code: code, days: d, expiresAt: exp, note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        cards.insert(contentsOf: newCards, at: 0)
        saving = true
        Task {
            let ok = await store.saveGiftCards(cards)
            await MainActor.run {
                saving = false
                if ok { store.showToast("已生成 \(n) 张礼品卡") }
            }
        }
    }
}
