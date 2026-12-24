import SwiftUI
import UIKit
import CoreText

// MARK: - 多语言（简体中文 / English / ئۇيغۇرچە）

enum AppLanguage: String, CaseIterable, Identifiable {
    case zh
    case en
    case ug

    var id: String { rawValue }

    var title: String {
        switch self {
        case .zh: return "简体中文"
        case .en: return "English"
        case .ug: return "ئۇيغۇرچە"
        }
    }

    var layoutDirection: LayoutDirection {
        self == .ug ? .rightToLeft : .leftToRight
    }
}

enum LangStore {
    static let key = "anime.lang"

    static var current: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: key) ?? "zh") ?? .zh
    }

    static var isUg: Bool { current == .ug }

    static func set(_ lang: AppLanguage) {
        UserDefaults.standard.set(lang.rawValue, forKey: key)
        AnimeFont.refreshGlobalAppearance()
    }
}

func L(_ zh: String) -> String {
    switch LangStore.current {
    case .zh: return zh
    case .en: return zhEn[zh] ?? zh
    case .ug: return zhUg[zh] ?? zh
    }
}

let zhEn: [String: String] = [
    "首页": "Home", "直播": "Live", "历史": "History", "设置": "Settings", "我的": "Me",
    "发现": "Discover", "观看": "Watch", "配音": "Dubbed",
    "正在加载详情…": "Loading details…", "播放线路": "Sources", "正在探测画质…": "Detecting quality…",
    "暂无可用线路": "No sources available", "选集": "Episodes", "正在准备剧集…": "Preparing episodes…",
    "剧情简介": "Synopsis", "日漫 · 国漫 · 剧场版 · 在线高清播放": "Anime · Movies · HD streaming",
    "综合": "All", "最新": "Newest", "最热": "Hottest", "评分": "Rating", "全部": "All",
    "正在加载…": "Loading…", "这个分类暂时没有内容": "No content in this category",
    "搜索": "Search", "正在搜索…": "Searching…", "没有找到相关动漫": "No results found",
    "搜索历史": "Search history", "清除": "Clear", "删除": "Delete",
    "输入片名开始搜索，比如「进击的巨人」": "Type a title to search",
    "海量动漫 · 高清在线观看": "Thousands of anime · HD streaming",
    "海量影视 · 高清在线播放": "Movies · Anime · Live TV · Music",
    "用户协议与隐私政策": "Terms of Service & Privacy Policy",
    "请仔细阅读以下条款，同意后方可进入Greasy TV": "Please read and accept the terms to continue to Greasy TV",
    "条款版本 v1.1 · 更新日期 2026-12-18": "Terms v1.1 · Updated 2026-12-18",
    "同意并进入": "Agree & Continue", "不同意": "Decline",
    "需要同意协议才能进入": "Agreement required", "重新阅读": "Read again",
    "使用Greasy TV需要先阅读并同意《用户协议》和《隐私政策》。如果你不同意，请退出应用。": "You must read and accept the Terms and Privacy Policy to use Greasy TV. If you disagree, please exit the app.",
    "我的收藏": "My Favorites", "还没有收藏": "No favorites yet",
    "在动漫详情页点「收藏」即可加入": "Tap Favorite on a detail page to add it here",
    "取消收藏": "Remove favorite", "播放历史": "History", "还没有播放记录": "No watch history",
    "随便点开一集动画，这里就会记住进度": "Play any episode and your progress will appear here",
    "清空播放历史？": "Clear watch history?", "取消": "Cancel", "清空": "Clear",
    "清空后无法恢复，收藏不受影响。": "This cannot be undone. Favorites are not affected.",
    "继续观看": "Continue", "收藏记录": "Favorites", "外观": "Appearance",
    "正在解析播放地址…": "Resolving stream…", "重试": "Retry", "关闭": "Close",
    "赞赏码会保存到相册，用微信或支付宝扫一扫即可": "The QR code will be saved to Photos. Scan it with WeChat or Alipay.",
    "为爱发电 · 你的支持是更新的动力": "Your support keeps updates coming",
    "知道了": "Got it", "赞赏开发者": "Support Developer", "赞赏 Greasy TV": "Support Greasy TV",
    "如果这个 App 对你有用，欢迎扫码支持": "If this app helps you, feel free to scan to support",
    "支": "A",
    "立即播放": "Play now", "收藏": "Favorite", "已收藏": "Favorited",
    "订阅管理": "Subscriptions", "添加订阅": "Add subscription", "订阅": "Subscription",
    "内置": "Built-in", "解析结果": "Parsed result", "源": "Source", "直播源": "Live sources",
    "频道": "Channels", "暂无直播源": "No live sources", "搜索频道": "Search channels",
    "语言": "Language", "简体中文": "简体中文", "跟随系统": "System", "浅色": "Light", "深色": "Dark",
    "开发者": "Developer", "为爱发电": "For love", "清除封面缓存": "Clear image cache",
    "清空播放历史": "Clear history", "播放": "Play", "刷新": "Refresh", "删除订阅": "Delete subscription",
    "添加": "Add", "切换语言": "Change Language", "切换": "Switch",
    "确定要把界面语言切换为简体中文吗？切换后界面会重新加载。": "Switch the interface language to Simplified Chinese? The app will reload.",
    "确定要把界面语言切换为 English 吗？切换后界面会重新加载。": "Switch the interface language to English? The app will reload.",
    "确定要把界面语言切换为 ئۇيغۇرچە 吗？切换后界面会重新加载。": "Switch the interface language to ئۇيغۇرچە? The app will reload.",
    "正在播放": "Now Playing", "倍速": "Speed", "比例": "Aspect", "适应": "Fit", "填充": "Fill",
    "锁定屏幕": "Lock", "已锁定，点击解锁": "Locked, tap to unlock", "投屏": "AirPlay", "全屏": "Fullscreen",
    "软件介绍": "About", "直播订阅": "Live subscriptions", "添加直播订阅": "Add live subscription", "直播源说明": "Live source info",
    "记录": "History",
    "音乐播放记录": "Music History",
    "礼品卡兑换": "Gift Card",
    "兑换 VIP 会员": "Redeem VIP",
    "个": "",
    "今日": "Today",
    "昨日": "Yesterday",
    "普通用户": "Regular User",
    "VIP 会员": "VIP Member",
    "到期": "Expires",
    "当前是 VIP 会员": "Current: VIP Member",
    "当前是普通用户": "Current: Regular User",
    "会员到期时间：": "VIP expires: ",
    "立即兑换": "Redeem Now",
    "恭喜您成为尊贵的 VIP 会员": "Congratulations, you are now a VIP member",
    "本次会员时长": "Membership Duration",
    "天": "days",
    "会员到期时间": "VIP Expiration",
    "当前会员状态": "Current Status",
    "确认": "Confirm",
    "编辑": "Edit",
    "更换头像": "Change Avatar",
    "点击左侧头像选择图片": "Tap the avatar to choose a photo",
    "头像上传中…": "Uploading avatar…",
    "编辑个人资料": "Edit Profile",
    "头像、昵称、简介会同步到管理端": "Avatar, nickname and bio will sync to admin",
    "用户昵称": "Nickname",
    "请输入昵称（最多 30 字）": "Enter nickname (max 30 chars)",
    "用户简介": "Bio",
    "保存资料": "Save Profile",
    "头像已更新": "Avatar updated",
    "头像上传失败": "Avatar upload failed",
    "资料已保存": "Profile saved",
    "保存失败": "Save failed",
    "暂无记录": "No records",
    "条": "items",
    "封面缓存已清除": "Image cache cleared",
    "请输入礼品卡卡密": "Enter gift card code",
    "礼品卡不存在或已失效": "Gift card not found or invalid",
    "这张礼品卡已经兑换过了": "This gift card has already been redeemed",
    "这张礼品卡已过期": "This gift card has expired",
    "兑换成功，VIP 有效期至 ": "Redeemed. VIP valid until ",
    "管理员账号": "Admin Account",
    "密码": "Password",
    "请输入账号": "Enter username",
    "请输入密码": "Enter password",
    "登录": "Login",
    "保存密码，下次自动登录": "Save password for next login",
    "账号或密码错误": "Wrong username or password",
    "无法连接后台服务器，请检查网络或服务器状态": "Cannot reach server. Check network or server status.",
    "Greasy TV 用户": "Greasy TV User",
    "这个人很懒，什么都没写~": "This user left no bio",
    "暂无通知": "No notices",
    "右滑通知可删除": "Swipe to delete",
    "来自官方通知": "Official Notice",
    "官方": "Official",
    "通知消息": "Notices",
    "导入": "Import",
    "导出": "Export",
    "联系客服": "Contact Support",
    "客服": "Support",
    "有问题可以直接留言，客服会在这里回复": "Leave a message and support will reply here",
    "暂无消息，有问题可以留言给客服": "No messages yet. Leave a message for support.",
    "请输入消息内容": "Type a message",
    "发送": "Send",
    "发送失败": "Send failed",
    "网络错误，请稍后重试": "Network error, please try again",
    "服务器地址无效": "Invalid server address",
    "兑换失败": "Redeem failed",
    "服务器无响应": "Server not responding",
    "撤回": "Recall",
    "已撤回一条消息": "Message recalled",
    "撤回失败": "Recall failed",
    "删除失败": "Delete failed",
]

let zhUg: [String: String] = [
    "首页": "باشبەت", "直播": "بىۋاسىتە", "历史": "تارىخ", "设置": "تەڭشەك", "我的": "مېنىڭ",
    "发现": "بايقاش", "观看": "كۆرۈش", "配音": "ئاۋازلىق",
    "正在加载详情…": "تەپسىلات يۈكلىنىۋاتىدۇ…", "播放线路": "قويۇش لىنىيەسى",
    "正在探测画质…": "سۈپەت ئېنىقلىنىۋاتىدۇ…", "暂无可用线路": "ئىشلەيدىغان لىنىيە يوق",
    "选集": "بۆلۈم تاللاش", "正在准备剧集…": "بۆلۈملەر تەييارلىنىۋاتىدۇ…",
    "剧情简介": "قىسقىچە مەزمۇن", "日漫 · 国漫 · 剧场版 · 在线高清播放": "ئانىمې · كىنو · يۇقىرى سۈپەتلىك قويۇش",
    "综合": "ئومۇمىي", "最新": "ئەڭ يېڭى", "最热": "ئەڭ قىزىق", "评分": "باھا", "全部": "ھەممىسى",
    "正在加载…": "يۈكلىنىۋاتىدۇ…", "这个分类暂时没有内容": "بۇ تۈردە مەزمۇن يوق",
    "搜索": "ئىزدەش", "正在搜索…": "ئىزدەۋاتىدۇ…", "没有找到相关动漫": "مۇناسىۋەتلىك ئانىمې تېپىلمىدى",
    "搜索历史": "ئىزدەش تارىخى", "清除": "تازىلاش", "删除": "ئۆچۈرۈش",
    "输入片名开始搜索，比如「进击的巨人」": "ئىزدەش ئۈچۈن ئىسىم كىرگۈزۈڭ",
    "海量动漫 · 高清在线观看": "نۇرغۇن ئانىمې · يۇقىرى سۈپەتتە كۆرۈش",
    "海量影视 · 高清在线播放": "كىنو · ئانىمې · بىۋاسىتە · مۇزىكا",
    "用户协议与隐私政策": "ئىشلەتكۈچى كېلىشىمى ۋە مەخپىيەتلىك سىياسىتى",
    "请仔细阅读以下条款，同意后方可进入Greasy TV": "تۆۋەندىكى شەرتلەرنى ئوقۇپ قوبۇل قىلغاندىن كېيىن Greasy TV غا كىرىڭ",
    "条款版本 v1.1 · 更新日期 2026-12-18": "نەشرى v1.1 · يېڭىلاندى 2026-12-18",
    "同意并进入": "قوشۇلۇش ۋە كىرىش", "不同意": "قوشۇلماسلىق",
    "需要同意协议才能进入": "كېلىشىمگە قوشۇلۇش كېرەك", "重新阅读": "قايتا ئوقۇش",
    "使用Greasy TV需要先阅读并同意《用户协议》和《隐私政策》。如果你不同意，请退出应用。": "Greasy TV نى ئىشلىتىش ئۈچۈن ئىشلەتكۈچى كېلىشىمى ۋە مەخپىيەتلىك سىياسىتىگە قوشۇلۇش كېرەك. قوشۇلمىسىڭىز ئەپتىن چېكىنىڭ.",
    "我的收藏": "ياقتۇرغانلىرىم", "还没有收藏": "تېخى ياقتۇرغان يوق",
    "在动漫详情页点「收藏」即可加入": "تەپسىلات بېتىدە «ياقتۇرۇش» نى بېسىڭ",
    "取消收藏": "ياقتۇرۇشتىن ۋاز كېچىش", "播放历史": "قويۇش تارىخى", "还没有播放记录": "قويۇش خاتىرىسى يوق",
    "随便点开一集动画，这里就会记住进度": "ھەرقانداق بىر بۆلۈمنى قويۇڭ، ئىلگىرىلەش ساقلىنىدۇ",
    "清空播放历史؟": "قويۇش تارىخى تازىلانسۇنمۇ؟", "取消": "بىكار قىلىش", "清空": "تازىلاش",
    "清空后无法恢复，收藏不受影响。": "تازىلانغاندىن كېيىن ئەسلىگە كەلمەيدۇ، ياقتۇرۇشلارغا تەسىر يوق.",
    "继续观看": "داۋاملاشتۇرۇش", "收藏记录": "ياقتۇرۇش خاتىرىسى", "外观": "كۆرۈنۈش",
    "正在解析播放地址…": "قويۇش ئادرېسى ئېنىقلىنىۋاتىدۇ…", "重试": "قايتا سىناش", "关闭": "تاقاش",
    "赞赏码会保存到相册，用微信或支付宝扫一扫即可": "كود ئالبومغا ساقلىنىدۇ، ئۈندىدار ياكى ئالپاي بىلەن سىكاننېرلىڭ",
    "为爱发电 · 你的支持是更新的动力": "قوللىشىڭىز يېڭىلاش كۈچى",
    "知道了": "چۈشەندىم", "赞赏开发者": "ئىشلەپچىقارغۇچىنى قوللاش", "赞赏 Greasy TV": "Greasy TV نى قوللاش",
    "如果这个 App 对你有用，欢迎扫码支持": "بۇ ئەپ پايدىلىق بولسا قوللىسىڭىز بولىدۇ",
    "支": "ئ",
    "立即播放": "ھازىر قويۇش", "收藏": "ياقتۇرۇش", "已收藏": "ياقتۇرۇلدى",
    "订阅管理": "مۇشتەرىيەت باشقۇرۇش", "添加订阅": "مۇشتەرىيەت قوشۇش", "订阅": "مۇشتەرىيەت",
    "内置": "ئىچكى", "解析结果": "ئانالىز نەتىجىسى", "源": "مەنبە", "直播源": "بىۋاسىتە مەنبە",
    "频道": "قانال", "暂无直播源": "بىۋاسىتە مەنبە يوق", "搜索频道": "قانال ئىزدەش",
    "语言": "تىل", "简体中文": "ئاددىيلاشتۇرۇلغان خەنزۇچە", "跟随系统": "سىستېمىغا ئەگىشىش",
    "浅色": "يورۇق", "深色": "قاراڭغۇ", "开发者": "ئىشلەپچىقارغۇچى", "为爱发电": "مۇھەببەت ئۈچۈن",
    "清除封面缓存": "رەسىم كەشىنى تازىلاش", "清空播放历史": "تارىخنى تازىلاش", "播放": "قويۇش",
    "刷新": "يېڭىلاش", "删除订阅": "مۇشتەرىيەتنى ئۆچۈرۈش", "添加": "قوشۇش",
    "切换语言": "تىل ئالماشتۇرۇش", "切换": "ئالماشتۇرۇش",
    "确定要把界面语言切换为简体中文吗？切换后界面会重新加载。": "كۆرۈنۈش تىلىنى ئاددىيلاشتۇرۇلغان خەنزۇچىگە ئالماشتۇرامسىز؟ ئەپ قايتا يۈكلىنىدۇ.",
    "确定要把界面语言切换为 English 吗？切换后界面会重新加载。": "كۆرۈنۈش تىلىنى English غا ئالماشتۇرامسىز؟ ئەپ قايتا يۈكلىنىدۇ.",
    "确定要把界面语言切换为 ئۇيغۇرچە 吗？切换后界面会重新加载。": "كۆرۈنۈش تىلىنى ئۇيغۇرچىگە ئالماشتۇرامسىز؟ ئەپ قايتا يۈكلىنىدۇ.",
    "正在播放": "قويۇلۇۋاتىدۇ", "倍速": "سۈرئەت", "比例": "نىسبەت", "适应": "ماسلىشىش", "填充": "تولتۇرۇش",
    "锁定屏幕": "ئېكران قۇلۇپلاش", "已锁定，点击解锁": "قۇلۇپلاندى، ئېچىش ئۈچۈن چېكىڭ", "投屏": "تارقىتىش", "全屏": "پۈتۈن ئېكران",
    "软件介绍": "ئەپ توغرىسىدا", "直播订阅": "بىۋاسىتە مۇشتەرىيىتى", "添加直播订阅": "بىۋاسىتە مۇشتەرىيەت قوشۇش", "直播源说明": "بىۋاسىتە مەنبە چۈشەندۈرۈشى",
    "记录": "خاتىرە",
    "音乐播放记录": "مۇزىكا قويۇش خاتىرىسى",
    "礼品卡兑换": "سوۋغا كارتا ئالماشتۇرۇش",
    "兑换 VIP 会员": "VIP ئەزالىققا ئالماشتۇرۇش",
    "个": "دانە",
    "今日": "بۈگۈن",
    "昨日": "تۈنۈگۈن",
    "普通用户": "ئادەتتىكى ئىشلەتكۈچى",
    "VIP 会员": "VIP ئەزا",
    "到期": "ۋاقتى",
    "当前是 VIP 会员": "ھازىر VIP ئەزا",
    "当前是普通用户": "ھازىر ئادەتتىكى ئىشلەتكۈچى",
    "会员到期时间：": "ئەزالىق ۋاقتى: ",
    "立即兑换": "ھازىر ئالماشتۇرۇش",
    "恭喜您成为尊贵的 VIP 会员": "مۇبارەك بولسۇن، سىز ھۆرمەتلىك VIP ئەزا بولدىڭىز",
    "本次会员时长": "بۇ قېتىملىق ئەزالىق ۋاقتى",
    "天": "كۈن",
    "会员到期时间": "ئەزالىق ۋاقتى",
    "当前会员状态": "ھازىرقى ئەزالىق ھالىتى",
    "确认": "جەزملەش",
    "编辑": "تەھرىرلەش",
    "更换头像": "باش سۈرەت ئالماشتۇرۇش",
    "点击左侧头像选择图片": "سول تەردىكى باش سۈرەتنى چېكىپ رەسىم تاللاڭ",
    "头像上传中…": "باش سۈرەت يۈكلىنىۋاتىدۇ…",
    "编辑个人资料": "شەخسىي ئۇچۇرلارنى تەھرىرلەش",
    "头像、昵称、简介会同步到管理端": "باش سۈرەت، لەقەم ۋە تونۇشتۇرۇش باشقۇرۇش ئۇچىغا ماسقوچۇرۇلىدۇ",
    "用户昵称": "ئىشلەتكۈچى لەقىمى",
    "请输入昵称（最多 30 字）": "لەقەم كىرگۈزۈڭ (ئەڭ كۆپ 30 ھەرپ)",
    "用户简介": "ئىشلەتكۈچى تونۇشتۇرۇشى",
    "保存资料": "ئۇچۇرنى ساقلاش",
    "头像已更新": "باش سۈرەت يېڭىلاندى",
    "头像上传失败": "باش سۈرەت يۈكلەش مەغلۇپ بولدى",
    "资料已保存": "ئۇچۇر ساقلاندى",
    "保存失败": "ساقلاش مەغلۇپ بولدى",
    "暂无记录": "خاتىرە يوق",
    "条": "خاتىرە",
    "封面缓存已清除": "مۇقاۋا كەشى تازىلاندى",
    "请输入礼品卡卡密": "سوۋغا كارتا پارولىنى كىرگۈزۈڭ",
    "礼品卡不存在或已失效": "سوۋغا كارتا مەۋجۇت ئەمەس ياكى ئىناۋەتسىز",
    "这张礼品卡已经兑换过了": "بۇ سوۋغا كارتا ئاللىبۇرۇن ئالماشتۇرۇلغان",
    "这张礼品卡已过期": "بۇ سوۋغا كارتا ۋاقتى ئۆتكەن",
    "兑换成功，VIP 有效期至 ": "ئالماشتۇرۇش مۇۋەپپەقىيەتلىك، VIP ۋاقتى ",
    "管理员账号": "باشقۇرغۇچى ھېساباتى",
    "密码": "پارول",
    "请输入账号": "ھېسابات كىرگۈزۈڭ",
    "请输入密码": "پارول كىرگۈزۈڭ",
    "登录": "كىرىش",
    "保存密码，下次自动登录": "پارولنى ساقلاش، كېيىنكى قېتىم ئاپتوماتىك كىرىش",
    "账号或密码错误": "ھېسابات ياكى پارول خاتا",
    "无法连接后台服务器，请检查网络或服务器状态": "ئارقا سۇپا مۇلازىمېتىرىگە ئۇلانالمىدى، تور ياكى مۇلازىمېتىر ھالىتىنى تەكشۈرۈڭ",
    "Greasy TV 用户": "Greasy TV ئىشلەتكۈچىسى",
    "这个人很懒，什么都没写~": "بۇ ئىشلەتكۈچى ھېچنېمە يازماپتۇ~",
    "暂无通知": "ئۇقتۇرۇش يوق",
    "右滑通知可删除": "ئۇقتۇرۇشنى ئۆچۈرۈش ئۈچۈن سولغا سۈرۈڭ",
    "来自官方通知": "رەسمىي ئۇقتۇرۇش",
    "官方": "رەسمىي",
    "通知消息": "ئۇقتۇرۇشلار",
    "导入": "ئىمپورت",
    "导出": "ئېكسپورت",
    "联系客服": "مۇلازىمەت بىلەن ئالاقىلىشىش",
    "客服": "مۇلازىمەت",
    "有问题可以直接留言，客服会在这里回复": "مەسىلە بولسا ئۇچۇر قالدۇرۇڭ، مۇلازىمەت بۇ يەردە جاۋاب بېرىدۇ",
    "暂无消息，有问题可以留言给客服": "تېخى ئۇچۇر يوق، مەسىلە بولسا مۇلازىمەتكە ئۇچۇر قالدۇرۇڭ",
    "请输入消息内容": "ئۇچۇر مەزمۇنىنى كىرگۈزۈڭ",
    "发送": "ئەۋەتىش",
    "发送失败": "ئەۋەتىش مەغلۇپ بولدى",
    "网络错误，请稍后重试": "تور خاتالىقى، كېيىن قايتا سىناڭ",
    "服务器地址无效": "مۇلازىمېتىر ئادرېسى ئىناۋەتسىز",
    "兑换失败": "ئالماشتۇرۇش مەغلۇپ بولدى",
    "服务器无响应": "مۇلازىمېتىر جاۋاب بەرمىدى",
    "撤回": "ياندۇرۇۋېلىش",
    "已撤回一条消息": "بىر ئۇچۇر ياندۇرۇۋېلىندى",
    "撤回失败": "ياندۇرۇۋېلىش مەغلۇپ بولدى",
    "删除失败": "ئۆچۈرۈش مەغلۇپ بولدى",
]

// MARK: - 全局字体（维吾尔语使用内置 Uyfonts11.ttf，其余系统字体）

enum AnimeFont {
    private static var cgFont: CGFont?
    private static var chCGFont: CGFont?
    private static var uyCGFont: CGFont?

    static func registerFonts() {
        if let url = Bundle.main.url(forResource: "Uyfonts11", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if let provider = CGDataProvider(url: url as CFURL), let font = CGFont(provider) {
                cgFont = font
            }
        }
        for (name, isUy) in [("ch", false), ("uy", true)] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if let provider = CGDataProvider(url: url as CFURL), let font = CGFont(provider) {
                if isUy { uyCGFont = font } else { chCGFont = font }
            }
        }
        applyGlobalAppearance()
    }

    static func refreshGlobalAppearance() {
        applyGlobalAppearance()
    }

    /// 系统导航栏 / 返回按钮 / 大标题也统一使用 Uyfonts11，覆盖 SwiftUI navigationTitle。
    private static func applyGlobalAppearance() {
        // 英文模式改用系统字体：Uyfonts11 的拉丁字形在部分 iOS 版本上会触发 CoreText 崩溃
        let useCustom = LangStore.current != .en
        let titleFont = (useCustom ? customUIFont(size: 17) : nil) ?? UIFont.systemFont(ofSize: 17, weight: .semibold)
        let largeFont = (useCustom ? customUIFont(size: 34) : nil) ?? UIFont.systemFont(ofSize: 34, weight: .bold)
        let buttonFont = (useCustom ? customUIFont(size: 15) : nil) ?? UIFont.systemFont(ofSize: 15, weight: .semibold)
        let appearance = UINavigationBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.titleTextAttributes = [.font: titleFont]
        appearance.largeTitleTextAttributes = [.font: largeFont]
        let nav = UINavigationBar.appearance()
        nav.standardAppearance = appearance
        nav.scrollEdgeAppearance = appearance
        nav.compactAppearance = appearance
        UIBarButtonItem.appearance().setTitleTextAttributes([.font: buttonFont], for: .normal)
        UIBarButtonItem.appearance().setTitleTextAttributes([.font: buttonFont], for: .highlighted)
    }

    private static func uiFont(from cg: CGFont?, size: CGFloat) -> UIFont? {
        guard let cg else { return nil }
        let ctFont = CTFontCreateWithGraphicsFont(cg, size, nil, nil)
        return unsafeBitCast(ctFont, to: UIFont.self)
    }

    private static func customUIFont(size: CGFloat) -> UIFont? {
        uiFont(from: cgFont, size: size)
    }

    private static func chUIFont(size: CGFloat) -> UIFont? {
        uiFont(from: chCGFont, size: size)
    }

    private static func uyUIFont(size: CGFloat) -> UIFont? {
        uiFont(from: uyCGFont, size: size)
    }

    static func containsChinese(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            if (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
                || (0xF900...0xFAFF).contains(scalar.value) {
                return true
            }
        }
        return false
    }

    static func ch(size: CGFloat) -> Font {
        if let f = chUIFont(size: size) { return Font(f) }
        if LangStore.current != .en, let f = customUIFont(size: size) { return Font(f) }
        return .system(size: size)
    }

    static func uy(size: CGFloat) -> Font {
        if let f = uyUIFont(size: size) { return Font(f) }
        if LangStore.current != .en, let f = customUIFont(size: size) { return Font(f) }
        return .system(size: size)
    }

    /// 影片详情页播放按钮上方的标题：按标题内容选字体，与界面语言无关
    /// 维吾尔语/阿拉伯文标题用 uy.ttf；中文、英文、韩文及其他标题统一用 ch.ttf
    static func movieTitle(_ text: String, size: CGFloat) -> Font {
        if containsArabicScript(text) { return uy(size: size) }
        return ch(size: size)
    }

    static func containsArabicScript(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x0600...0x06FF).contains(v) || (0x0750...0x077F).contains(v)
                || (0x08A0...0x08FF).contains(v) || (0xFB50...0xFDFF).contains(v)
                || (0xFE70...0xFEFF).contains(v) {
                return true
            }
        }
        return false
    }

    static func s(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        // 全局中文 / 维吾尔语统一沿用 Uyfonts11；English 使用系统字体
        if LangStore.current != .en, let uiFont = customUIFont(size: size) {
            return Font(uiFont)
        }
        return .system(size: size, weight: weight, design: design)
    }

    static func text(_ string: String, size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        // 全局中文 / 维吾尔语统一沿用 Uyfonts11；English 使用系统字体
        if LangStore.current != .en, let uiFont = customUIFont(size: size) {
            return Font(uiFont)
        }
        return .system(size: size, weight: weight, design: design)
    }
}
