import SwiftUI
import UIKit

struct AdminNeteaseCookiePage: View {
    @EnvironmentObject private var store: AdminStore

    @State private var showFull = false
    @State private var editing = false
    @State private var draft = ""
    @State private var confirmDelete = false

    private var cookie: String {
        (store.state?.neteaseCookie ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AdminPageHeader(title: "网易云 Cookie", subtitle: "音乐页登录态统一配置", icon: "music.note")

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: cookie.isEmpty ? "key.slash" : "key.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(cookie.isEmpty ? AdminTheme.muted : AdminTheme.success)
                    Text(cookie.isEmpty ? "未配置" : "已配置")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AdminTheme.text)
                    Spacer()
                    if store.isLoading { ProgressView().scaleEffect(0.8) }
                }

                if editing {
                    Text("编辑 Cookie（至少包含 MUSIC_U=...，可附带 __csrf=...）")
                        .font(.system(size: 11))
                        .foregroundStyle(AdminTheme.muted)
                    TextEditor(text: $draft)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(AdminTheme.text)
                        .frame(height: 160)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
                    HStack(spacing: 10) {
                        Button("取消") {
                            draft = cookie
                            editing = false
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AdminTheme.text)
                        .padding(.horizontal, 16)
                        .frame(height: 34)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .buttonStyle(.plain)
                        Spacer()
                        Button("保存") {
                            Task {
                                if await store.saveNeteaseCookie(draft.trimmingCharacters(in: .whitespacesAndNewlines)) {
                                    editing = false
                                    showFull = false
                                }
                            }
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 34)
                        .background(AdminTheme.accent, in: Capsule())
                        .buttonStyle(.plain)
                        .disabled(store.isLoading)
                    }
                } else if cookie.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("尚未配置网易云 Cookie")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AdminTheme.text)
                        Text("前端音乐页已移除登录入口，请在这里粘贴从网页版 music.163.com 获取的 MUSIC_U=...。保存后会在 App 刷新远程配置时自动生效。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(AdminTheme.muted)
                            .lineSpacing(3)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Button {
                        draft = ""
                        editing = true
                    } label: {
                        Label("添加 Cookie", systemImage: "plus")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .frame(height: 36)
                            .background(AdminTheme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(showFull ? "完整 Cookie" : "Cookie 已隐藏")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(AdminTheme.muted)
                            Spacer()
                            Text("\(cookie.count) 字符")
                                .font(.system(size: 10.5))
                                .foregroundStyle(AdminTheme.muted.opacity(0.75))
                        }
                        if showFull {
                            ScrollView(.vertical, showsIndicators: true) {
                                Text(cookie)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(AdminTheme.text)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                            }
                            .frame(maxHeight: 170)
                            .background(Color.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
                        } else {
                            Text(maskedCookie)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(AdminTheme.muted)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
                        }
                    }

                    HStack(spacing: 8) {
                        Button {
                            showFull.toggle()
                        } label: {
                            Label(showFull ? "收起完整 Cookie" : "展开完整 Cookie", systemImage: showFull ? "eye.slash" : "eye")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AdminTheme.text)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(Color.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            UIPasteboard.general.string = cookie
                            store.showToast("已复制 Cookie")
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AdminTheme.text)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(Color.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        Button {
                            draft = cookie
                            editing = true
                        } label: {
                            Label("编辑 Cookie", systemImage: "pencil")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .frame(height: 34)
                                .background(AdminTheme.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            confirmDelete = true
                        } label: {
                            Label("删除 Cookie", systemImage: "trash")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AdminTheme.danger)
                                .padding(.horizontal, 14)
                                .frame(height: 34)
                                .background(AdminTheme.danger.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8))

            VStack(alignment: .leading, spacing: 6) {
                Label("说明", systemImage: "info.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AdminTheme.text)
                Text("Cookie 默认以圆点隐藏，点击“展开完整 Cookie”查看；可编辑或删除。保存后 App 会在下一次读取远程配置时应用该 Cookie，并在本机缓存。请勿把包含 MUSIC_U 的完整 Cookie 分享给他人。")
                    .font(.system(size: 11))
                    .foregroundStyle(AdminTheme.muted)
                    .lineSpacing(3)
            }
            .padding(12)
        }
        .confirmationDialog("删除网易云 Cookie？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除 Cookie", role: .destructive) {
                Task { _ = await store.saveNeteaseCookie("") }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后前端音乐页会显示未配置 Cookie，播放、评论等功能可能不可用。")
        }
        .onAppear {
            if !editing { draft = cookie }
        }
        .onChange(of: cookie) { newValue in
            if !editing { draft = newValue }
        }
    }

    private var maskedCookie: String {
        guard !cookie.isEmpty else { return "" }
        let hidden = String(repeating: "•", count: min(32, max(12, cookie.count)))
        return hidden
    }
}
