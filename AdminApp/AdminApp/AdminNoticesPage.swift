import SwiftUI

struct AdminNoticesPage: View {
    @EnvironmentObject private var store: AdminStore
    @State private var title = ""
    @State private var content = ""
    @State private var sending = false
    @State private var isOfficial = false
    @State private var updateURL = ""
    @State private var updateVersion = ""
    @State private var forceUpdate = false
    @State private var popupNotice = false
    @State private var popupStyle = "classic"
    @State private var popupIcon = ""
    @State private var cancelable = true
    @State private var showCancel = true
    @State private var confirmText = "确定"
    @State private var confirmAction = "none"
    @State private var confirmValue = ""
    @State private var cancelText = "取消"
    @State private var cancelAction = "none"
    @State private var cancelValue = ""
    @State private var popupFrequency = "always"
    @State private var popupPeriod = "all"
    @State private var morningStart = "06:00"
    @State private var morningEnd = "12:00"
    @State private var eveningStart = "18:00"
    @State private var eveningEnd = "23:59"
    @State private var deleteTarget: AdminNotice?
    @State private var editingNotice: AdminNotice?
    @State private var noticeKind = "notice"

    var body: some View {
        let notices = store.state?.notices ?? []
        let activeCount = notices.filter { $0.active }.count
        VStack(alignment: .leading, spacing: 14) {
            AdminPageHeader(title: "通知管理", subtitle: "远程发送通知到前端 App", icon: "bell.fill")

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(editingNotice == nil ? "发送新通知" : "编辑通知").font(.system(size: 15, weight: .bold)).foregroundStyle(AdminTheme.text)
                    Spacer()
                    if editingNotice != nil {
                        Button("取消编辑") { resetForm() }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AdminTheme.accent2)
                            .buttonStyle(.plain)
                    } else {
                        Text("发布后前端 App 自动拉取")
                            .font(.system(size: 11.5))
                            .foregroundStyle(AdminTheme.muted)
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("通知标题").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                    TextField("例如：版本更新通知", text: $title)
                        .adminField()
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("用途").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                    Picker("用途", selection: $noticeKind) {
                        Text("普通通知").tag("notice")
                        Text("开屏图片").tag("splash_image")
                        Text("开屏 HTML").tag("splash_html")
                    }
                    .pickerStyle(.segmented)
                    Text(noticeKind == "splash_image"
                         ? "前端冷启动时全屏展示自定义图片，右上角显示 3 秒倒计时，可点跳过进入主页"
                         : (noticeKind == "splash_html"
                            ? "前端冷启动时全屏展示自定义 HTML 页面，右上角显示 3 秒倒计时，可点跳过进入主页"
                            : "在消息中心 / 弹窗中展示的普通通知"))
                        .font(.system(size: 11))
                        .foregroundStyle(AdminTheme.muted)
                }

                if noticeKind == "splash_image" {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("开屏图片 URL（必填）").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("https://example.com/splash.jpg", text: $popupIcon)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .adminField()
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("点击图片跳转链接（可选）").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("https://example.com", text: $updateURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .adminField()
                    }
                } else if noticeKind == "splash_html" {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("HTML 源码（必填，支持 HTML / CSS / JS）").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        ZStack(alignment: .topLeading) {
                            if content.isEmpty {
                                Text("<!DOCTYPE html>\n<html>…</html>")
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundStyle(AdminTheme.muted.opacity(0.7))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 12)
                            }
                            TextEditor(text: $content)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(.white)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .scrollContentBackground(.hidden)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .frame(minHeight: 220)
                        }
                        .background(AdminTheme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
                        )
                    }
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("通知内容").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        ZStack(alignment: .topLeading) {
                            if content.isEmpty {
                                Text("输入要发送给用户的详细通知内容…")
                                    .font(.system(size: 14))
                                    .foregroundStyle(AdminTheme.muted.opacity(0.7))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 12)
                            }
                            TextEditor(text: $content)
                                .font(.system(size: 14))
                                .foregroundStyle(.white)
                                .scrollContentBackground(.hidden)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .frame(minHeight: 120)
                        }
                        .background(AdminTheme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
                        )
                    }
                }

                if noticeKind == "notice" {
                VStack(alignment: .leading, spacing: 5) {
                    Text("通知类型").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                    Picker("通知类型", selection: $isOfficial) {
                        Text("普通通知").tag(false)
                        Text("官方通知").tag(true)
                    }
                    .pickerStyle(.segmented)
                    Text(isOfficial ? "前端会显示「官方」徽标与「来自官方通知」" : "前端按普通通知显示，不显示官方标识")
                        .font(.system(size: 11))
                        .foregroundStyle(AdminTheme.muted)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("更新链接（可选，前端通知详情显示「立即更新」按钮）").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                    TextField("https://example.com/app.ipa", text: $updateURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .adminField()
                }

                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("新版本号（可选）").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                        TextField("例如：1.8.50", text: $updateVersion)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .adminField()
                    }
                    Toggle("强制更新", isOn: $forceUpdate)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AdminTheme.text)
                        .tint(AdminTheme.accent)
                }

                Toggle("启动时弹窗展示公告", isOn: $popupNotice)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AdminTheme.text)
                    .tint(AdminTheme.accent)

                if popupNotice {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("弹窗样式").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            Picker("弹窗样式", selection: $popupStyle) {
                                Text("经典居中弹窗").tag("classic")
                                Text("玻璃模糊弹窗").tag("glass")
                                Text("顶部横幅弹窗（点击跳转客服）").tag("banner")
                                Text("版本更新弹窗").tag("update")
                            }
                            .pickerStyle(.menu)
                            .tint(AdminTheme.accent2)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text("弹窗图标（图片 URL 或 SF Symbol 名称，可选）").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            TextField("https://example.com/icon.png 或 megaphone.fill", text: $popupIcon)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .adminField()
                        }
                        Toggle("可点击空白处关闭（关闭后点击空白不消失）", isOn: $cancelable)
                            .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(AdminTheme.text).tint(AdminTheme.accent)
                        Toggle("显示取消按钮", isOn: $showCancel)
                            .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(AdminTheme.text).tint(AdminTheme.accent)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("弹窗展示频率").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            Picker("弹窗展示频率", selection: $popupFrequency) {
                                Text("一直展示（每次打开/回前台）").tag("always")
                                Text("只展示一遍").tag("once")
                                Text("每天展示一次").tag("daily")
                                Text("有新内容才展示").tag("content")
                            }
                            .pickerStyle(.menu).tint(AdminTheme.accent2)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text("展示时段").font(.system(size: 12)).foregroundStyle(AdminTheme.muted)
                            Picker("展示时段", selection: $popupPeriod) {
                                Text("一直展示（全天）").tag("all")
                                Text("仅早上").tag("morning")
                                Text("仅晚上").tag("evening")
                                Text("早上 + 晚上").tag("morning_evening")
                            }
                            .pickerStyle(.menu).tint(AdminTheme.accent2)
                        }
                        if popupPeriod == "morning" || popupPeriod == "morning_evening" || popupPeriod == "all" {
                            HStack(spacing: 8) {
                                TextField("早上开始 HH:mm", text: $morningStart).adminField()
                                TextField("早上结束 HH:mm", text: $morningEnd).adminField()
                            }
                        }
                        if popupPeriod == "evening" || popupPeriod == "morning_evening" || popupPeriod == "all" {
                            HStack(spacing: 8) {
                                TextField("晚上开始 HH:mm", text: $eveningStart).adminField()
                                TextField("晚上结束 HH:mm", text: $eveningEnd).adminField()
                            }
                        }
                        HStack(spacing: 8) {
                            TextField("确认按钮文字", text: $confirmText).adminField()
                            actionPicker($confirmAction)
                        }
                        TextField("确认按钮参数（网址 / QQ群号或链接，可选）", text: $confirmValue)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().adminField()
                        if showCancel {
                            HStack(spacing: 8) {
                                TextField("取消按钮文字", text: $cancelText).adminField()
                                actionPicker($cancelAction)
                            }
                            TextField("取消按钮参数（网址 / QQ群号或链接，可选）", text: $cancelValue)
                                .textInputAutocapitalization(.never).autocorrectionDisabled().adminField()
                        }
                    }
                }
                }

                Button {
                    send()
                } label: {
                    HStack(spacing: 6) {
                        if sending { ProgressView().tint(.white) }
                        Text(editingNotice == nil ? "发送通知" : "保存修改")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(AdminPrimaryButtonStyle())
                .disabled(sending || !formCanSubmit)

                if let err = store.errorText, !err.isEmpty {
                    Text(err).font(.system(size: 12)).foregroundStyle(AdminTheme.danger)
                }
            }
            .adminCard()

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("已发送通知").font(.system(size: 15, weight: .bold)).foregroundStyle(AdminTheme.text)
                    Spacer()
                    Text("生效 \(activeCount) / 共 \(notices.count) 条")
                        .font(.system(size: 12))
                        .foregroundStyle(AdminTheme.muted)
                }

                if notices.isEmpty {
                    Text("还没有发送过通知。")
                        .font(.system(size: 12.5))
                        .foregroundStyle(AdminTheme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(18)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(AdminTheme.line, style: StrokeStyle(lineWidth: 1, dash: [4])))
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(notices) { notice in
                            noticeCard(notice)
                        }
                    }
                }
            }
            .adminCard()
        }
        .alert(item: $deleteTarget) { notice in
            Alert(title: Text("删除通知？"),
                  message: Text("确定删除「\(notice.title)」吗？"),
                  primaryButton: .destructive(Text("删除")) {
                      Task { _ = await store.deleteNotice(id: notice.id) }
                  },
                  secondaryButton: .cancel(Text("取消")))
        }
    }

    private func noticeCard(_ notice: AdminNotice) -> some View {
        let style = notice.style ?? ""
        let isSplashImage = style == "splash_image"
        let isSplashHTML = style == "splash_html"
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text(notice.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(AdminTheme.text)
                    .lineLimit(2)
                AdminBadge(text: notice.active ? "生效中" : "已停用", style: notice.active ? .normal : .off)
                if isSplashImage {
                    AdminBadge(text: "开屏图片", style: .warn)
                } else if isSplashHTML {
                    AdminBadge(text: "开屏 HTML", style: .warn)
                } else {
                    AdminBadge(text: notice.isOfficialNotice ? "官方通知" : "普通通知", style: notice.isOfficialNotice ? .warn : .off)
                }
                if let v = notice.version, !v.isEmpty { AdminBadge(text: "版本 \(v)", style: .warn) }
                if notice.force == true { AdminBadge(text: "强制更新", style: .danger) }
                if notice.popup == true && !isSplashImage && !isSplashHTML { AdminBadge(text: "启动弹窗", style: .warn) }
                if notice.popup == true && !isSplashImage && !isSplashHTML {
                    AdminBadge(text: notice.popupFrequency == "once" ? "仅一次" : (notice.popupFrequency == "daily" ? "每日一次" : (notice.popupFrequency == "content" ? "新内容展示" : "一直展示")), style: .off)
                }
                Spacer(minLength: 0)
            }
            if let created = notice.createdAt, !created.isEmpty {
                Text(formatTime(created))
                    .font(.system(size: 11))
                    .foregroundStyle(AdminTheme.muted.opacity(0.8))
            }
            if isSplashHTML {
                Text("自定义 HTML 开屏页（\(decodeSplashHTML(notice.content).count) 字符）")
                    .font(.system(size: 12.5))
                    .foregroundStyle(AdminTheme.text.opacity(0.86))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if !notice.content.isEmpty {
                Text(notice.content)
                    .font(.system(size: 12.5))
                    .foregroundStyle(AdminTheme.text.opacity(0.86))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if isSplashImage, let icon = notice.icon, !icon.isEmpty {
                Text("图片：\(icon)").font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted).lineLimit(1)
            }
            if let url = notice.url, !url.isEmpty {
                Text(url).font(.system(size: 10.5)).foregroundStyle(AdminTheme.muted).lineLimit(1)
            }
            HStack(spacing: 8) {
                Button {
                    beginEdit(notice)
                } label: {
                    Text("编辑")
                }
                .buttonStyle(AdminSmallButtonStyle())

                Button {
                    Task { _ = await store.toggleNotice(id: notice.id) }
                } label: {
                    Text(notice.active ? "停用" : "启用")
                }
                .buttonStyle(AdminSmallButtonStyle(
                    color: notice.active ? Color.white.opacity(0.1) : AdminTheme.accent.opacity(0.18),
                    textColor: notice.active ? AdminTheme.text : AdminTheme.accent2
                ))

                Button {
                    deleteTarget = notice
                } label: {
                    Text("删除")
                }
                .buttonStyle(AdminSmallButtonStyle(color: AdminTheme.danger, textColor: .white))
                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func formatTime(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "T", with: " ").replacingOccurrences(of: "Z", with: "")
        if text.count >= 16 { text = String(text.prefix(16)) }
        return text
    }

    private func actionPicker(_ selection: Binding<String>) -> some View {
        Picker("事件", selection: selection) {
            Text("不执行").tag("none")
            Text("打开网页").tag("url")
            Text("打开QQ群").tag("qq")
            Text("打开微信").tag("wechat")
            Text("打开客服").tag("support")
            Text("退出软件").tag("exit")
        }
        .pickerStyle(.menu)
        .tint(AdminTheme.accent2)
    }

    private func beginEdit(_ notice: AdminNotice) {
        editingNotice = notice
        title = notice.title
        let style = notice.style ?? ""
        if style == "splash_image" || style == "splash_html" {
            noticeKind = style
            content = style == "splash_html" ? decodeSplashHTML(notice.content) : notice.content
            popupNotice = false
            popupStyle = "classic"
        } else {
            noticeKind = "notice"
            content = notice.content
            popupNotice = notice.popup == true
            popupStyle = notice.style ?? "classic"
        }
        isOfficial = notice.isOfficialNotice
        updateURL = notice.url ?? ""
        updateVersion = notice.version ?? ""
        forceUpdate = notice.force == true
        popupIcon = notice.icon ?? ""
        cancelable = notice.cancelable ?? true
        showCancel = notice.showCancel ?? true
        confirmText = notice.confirmText ?? "确定"
        confirmAction = notice.confirmAction ?? "none"
        confirmValue = notice.confirmValue ?? ""
        cancelText = notice.cancelText ?? "取消"
        cancelAction = notice.cancelAction ?? "none"
        cancelValue = notice.cancelValue ?? ""
        popupFrequency = notice.popupFrequency ?? "always"
        popupPeriod = notice.popupPeriod ?? "all"
        morningStart = notice.morningStart ?? "06:00"
        morningEnd = notice.morningEnd ?? "12:00"
        eveningStart = notice.eveningStart ?? "18:00"
        eveningEnd = notice.eveningEnd ?? "23:59"
    }

    private func resetForm() {
        editingNotice = nil
        noticeKind = "notice"
        title = ""
        content = ""
        isOfficial = false
        updateURL = ""
        updateVersion = ""
        forceUpdate = false
        popupNotice = false
        popupStyle = "classic"
        popupIcon = ""
        cancelable = true
        showCancel = true
        confirmText = "确定"
        confirmAction = "none"
        confirmValue = ""
        cancelText = "取消"
        cancelAction = "none"
        cancelValue = ""
        popupFrequency = "always"
        popupPeriod = "all"
        morningStart = "06:00"
        morningEnd = "12:00"
        eveningStart = "18:00"
        eveningEnd = "23:59"
    }

    private func send() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard formCanSubmit else { return }
        sending = true
        Task {
            let link = updateURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let ver = updateVersion.trimmingCharacters(in: .whitespacesAndNewlines)
            let icon = popupIcon.trimmingCharacters(in: .whitespacesAndNewlines)
            let finalStyle: String
            let finalTitle: String
            let finalContent: String
            let finalIcon: String
            let finalOfficial: Bool
            let finalPopup: Bool
            let finalVersion: String
            let finalForce: Bool
            switch noticeKind {
            case "splash_image":
                finalStyle = "splash_image"
                finalTitle = t.isEmpty ? "开屏图片" : t
                finalContent = c.isEmpty ? "开屏图片" : c
                finalIcon = icon
                finalOfficial = false
                finalPopup = false
                finalVersion = ""
                finalForce = false
            case "splash_html":
                finalStyle = "splash_html"
                finalTitle = t.isEmpty ? "开屏HTML" : t
                finalContent = encodeSplashHTML(c)
                finalIcon = ""
                finalOfficial = false
                finalPopup = false
                finalVersion = ""
                finalForce = false
            default:
                finalStyle = popupStyle
                finalTitle = t.isEmpty ? "通知" : t
                finalContent = c
                finalIcon = icon
                finalOfficial = isOfficial
                finalPopup = popupNotice
                finalVersion = ver
                finalForce = forceUpdate
            }
            let ok = await store.addNotice(id: editingNotice?.id, title: finalTitle, content: finalContent, official: finalOfficial,
                                           url: link, version: finalVersion, force: finalForce,
                                           popup: finalPopup, style: finalStyle, icon: finalIcon,
                                           cancelable: cancelable, showCancel: showCancel,
                                           confirmText: confirmText, confirmAction: confirmAction, confirmValue: confirmValue,
                                           cancelText: cancelText, cancelAction: cancelAction, cancelValue: cancelValue,
                                           popupFrequency: popupFrequency, popupPeriod: popupPeriod,
                                           morningStart: morningStart, morningEnd: morningEnd,
                                           eveningStart: eveningStart, eveningEnd: eveningEnd)
            await MainActor.run {
                sending = false
                if ok {
                    resetForm()
                }
            }
        }
    }

    private static let splashHTMLMarker = "@@SPLASH_HTML_B64@@"

    private func encodeSplashHTML(_ html: String) -> String {
        Self.splashHTMLMarker + Data(html.utf8).base64EncodedString()
    }

    private func decodeSplashHTML(_ content: String) -> String {
        let raw = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.hasPrefix(Self.splashHTMLMarker) else { return raw }
        let b64 = String(raw.dropFirst(Self.splashHTMLMarker.count))
        guard let data = Data(base64Encoded: b64), let text = String(data: data, encoding: .utf8) else { return raw }
        return text
    }

    private var formCanSubmit: Bool {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = content.trimmingCharacters(in: .whitespacesAndNewlines)
        switch noticeKind {
        case "splash_image":
            return !popupIcon.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case "splash_html":
            return !c.isEmpty
        default:
            return !t.isEmpty || !c.isEmpty
        }
    }
}
