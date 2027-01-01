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

/// 分类名本地化：优先精确匹配词条，未收录时按常见中文分类关键词做部分替换。
func LCategory(_ zh: String) -> String {
    let direct = L(zh)
    if direct != zh || LangStore.current == .zh { return direct }
    let partials: [(String, String)]
    switch LangStore.current {
    case .en:
        partials = [
            ("电视剧", "TV Series"), ("连续剧", "TV Series"), ("动画片", "Animation"),
            ("纪录片", "Documentary"), ("动作片", "Action"), ("喜剧片", "Comedy"),
            ("爱情片", "Romance"), ("科幻片", "Sci-Fi"), ("恐怖片", "Horror"),
            ("剧情片", "Drama"), ("战争片", "War"),
            ("韩国", "Korean "), ("日本", "Japanese "), ("美国", "American "), ("英国", "British "),
            ("中国", "Chinese "), ("香港", "Hong Kong "), ("台湾", "Taiwan "), ("内地", "Mainland "),
            ("港台", "HK/TW "), ("欧美", "Western "), ("海外", "Overseas "), ("国产", "Chinese "),
            ("日韩", "Japanese/Korean "),
            ("电影", "Movies"), ("动漫", "Anime"), ("卡通", "Cartoons"), ("综艺", "Variety"),
            ("节目", "Shows"), ("剧集", "Series"), ("短剧", "Short Drama"), ("韩剧", "Korean Drama"),
            ("剧", "Drama"),
            ("真人秀", "Reality"), ("脱口秀", "Talk Show"), ("音乐", "Music"), ("明星", "Stars"),
            ("最新", "Latest"), ("更新", "Updates"), ("排行", "Rankings"), ("榜", "List"),
            ("动作", "Action"), ("喜剧", "Comedy"), ("爱情", "Romance"), ("科幻", "Sci-Fi"),
            ("恐怖", "Horror"), ("剧情", "Drama"), ("战争", "War"), ("悬疑", "Mystery"),
            ("犯罪", "Crime"), ("冒险", "Adventure"), ("奇幻", "Fantasy"), ("武侠", "Wuxia"),
            ("古装", "Costume"), ("家庭", "Family"), ("历史", "History"), ("纪录", "Documentary")
        ]
    case .ug:
        partials = [
            ("电视剧", "تېلېۋىزىيە تىياتىرى"), ("连续剧", "تېلېۋىزىيە تىياتىرى"),
            ("动画片", "ئانىمې فىلىمى"), ("纪录片", "ھۆججەتلىك فىلىم"),
            ("动作片", "ھەرىكەتلىك فىلىم"), ("喜剧片", "كومېدىيە فىلىمى"),
            ("爱情片", "مۇھەببەت فىلىمى"), ("科幻片", "ئىلمىي فانتازىيە فىلىمى"),
            ("恐怖片", "قورقۇنچلۇق فىلىم"), ("剧情片", "دراما فىلىمى"), ("战争片", "ئۇرۇش فىلىمى"),
            ("韩国", "كورېيە"), ("日本", "ياپونىيە"), ("美国", "ئامېرىكا"), ("英国", "ئەنگلىيە"),
            ("中国", "جۇڭگو"), ("香港", "شياڭگاڭ"), ("台湾", "تەيۋەن"), ("内地", "ئىچكىرىكى رايون"),
            ("港台", "شياڭگاڭ-تەيۋەن"), ("欧美", "ياۋروپا-ئامېرىكا"), ("海外", "چەتئەل"),
            ("国产", "دۆلەت ئىچى"), ("日韩", "ياپونىيە-كورېيە"),
            ("电影", "كىنو"), ("动漫", "ئانىمې"), ("卡通", "كارتون"),
            ("综艺", "كۆڭۈل ئېچىش پروگراممىسى"), ("节目", "پروگرامما"), ("剧集", "تىياتىر"),
            ("短剧", "قىسقا تىياتىر"), ("韩剧", "كورېيە تىياتىرى"), ("剧", "تىياتىر"),
            ("真人秀", "رېئال شو"), ("脱口秀", "توك شو"), ("音乐", "مۇزىكا"), ("明星", "چولپانلار"),
            ("最新", "ئەڭ يېڭى"), ("更新", "يېڭىلانغان"), ("排行", "رەت تەرتىپ"), ("榜", "تىزىملىك"),
            ("动作", "ھەرىكەت"), ("喜剧", "كومېدىيە"), ("爱情", "مۇھەببەت"),
            ("科幻", "ئىلمىي فانتازىيە"), ("恐怖", "قورقۇنچ"), ("剧情", "دراما"), ("战争", "ئۇرۇش"),
            ("悬疑", "سىرلىق"), ("犯罪", "جىنايەت"), ("冒险", "تەۋەككۈل"), ("奇幻", "فانتازىيە"),
            ("武侠", "ۋۇشيا"), ("古装", "قەدىمىي كىيىم"), ("家庭", "ئائىلە"), ("历史", "تارىخ"),
            ("纪录", "ھۆججەتلىك")
        ]
    case .zh:
        return zh
    }
    var out = zh
    for (key, value) in partials.sorted(by: { $0.0.count > $1.0.count }) where out.contains(key) {
        out = out.replacingOccurrences(of: key, with: value)
    }
    return out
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
    "继续观看": "Continue", "看到第 %d 集": "Watched Ep %d", "收藏记录": "Favorites", "外观": "Appearance",
    "批量复制": "Batch Copy", "批量选择复制": "Select & Copy", "全选": "Select All", "取消全选": "Deselect All",
    "已选 %d / %d 集": "Selected %d / %d", "复制选中剧集直链（%d）": "Copy %d Episode Links",
    "正在解析播放直链…": "Resolving direct links…", "正在加载播放线路，请稍后再试": "Loading sources, please try again later",
    "请先选择要复制的剧集": "Select episodes to copy first", "播放直链解析失败，请稍后重试": "Failed to resolve direct links, try again later",
    "已复制 %d 集播放直链，%d 集解析失败": "Copied %d episode links, %d failed", "已复制 %d 集播放直链": "Copied %d episode links",
    "默认横屏播放": "Default Landscape", "开启后进入播放器默认横屏，关闭后默认竖屏": "On: open the player in landscape. Off: open in portrait.", "横屏": "Landscape", "竖屏": "Portrait",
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
    "电影": "Movies", "电视剧": "TV Series", "综艺": "Variety", "节目": "Shows",
    "动漫": "Anime", "卡通": "Cartoons", "剧集": "Series", "连续剧": "TV Series",
    "国产剧": "Chinese Drama", "港台剧": "HK/TW Drama", "日韩剧": "Japanese/Korean Drama",
    "欧美剧": "Western Drama", "海外剧": "Overseas Drama", "短剧": "Short Drama",
    "韩剧": "Korean Drama", "韩国电影": "Korean Movies", "韩国综艺": "Korean Variety",
    "最新更新": "Latest Updates", "排行榜": "Rankings", "明星": "Stars",
    "纪录片": "Documentary", "动作片": "Action", "喜剧片": "Comedy", "爱情片": "Romance",
    "科幻片": "Sci-Fi", "恐怖片": "Horror", "剧情片": "Drama", "战争片": "War",
    "详细": "Details", "详情": "Details", "已取消收藏": "Removed from favorites",
    "已加入收藏": "Added to favorites", "切换源": "Switch source",
    "类型": "Genre", "地区": "Region", "年份": "Year",
    "播放器设置": "Player Settings", "播放器界面": "Player Interface",
    "以下设置会即时应用到视频播放器与音乐播放器": "These settings apply immediately to video and music players",
    "显示视频分辨率": "Show Video Resolution",
    "进度条右上方显示 4K / 1080P / 720P 等分辨率角标": "Show resolution badge above the right side of the progress bar",
    "自动播放下一集": "Auto Play Next Episode",
    "当前影片播放结束后自动连播下一集": "Automatically play the next episode when the current one ends",
    "记忆播放进度": "Remember Playback Position",
    "再次播放同一影片时自动续播上次的位置": "Resume from the last position when replaying the same title",
    "提示：分辨率角标会按当前线路名称与播放地址自动识别，并显示在进度条右上方。": "Tip: the resolution badge is detected from the source name and stream URL and shown above the right side of the progress bar.",
    "完成": "Done", "分辨率 / 连播 / 进度": "Resolution / Autoplay / Progress",
    "音乐": "Music",
    "网易云音乐": "Netease Cloud Music",
    "已登录": "Signed in",
    "网易云音乐 · 在线搜索试听": "Netease Cloud Music · Search & Listen",
    "刷新我的歌单": "Refresh My Playlists", "最近收藏": "Recently Favorited", "你的最爱": "Your Favorites", "还没有收藏的音乐": "No favorited songs yet",
    "已退出网易云账号": "Signed out of Netease",
    "退出登录": "Sign out",
    "搜索歌曲 / 歌手 / 专辑": "Search songs / artists / albums",
    "我的歌单": "My Playlists",
    "%d 首": "%d songs",
    "正在加载歌曲…": "Loading songs…",
    "返回推荐": "Back to recommendations",
    "加载更多": "Load more",
    "共 %d 首": "%d songs in total",
    "正在加载热门推荐…": "Loading popular picks…",
    "重新加载": "Reload",
    "输入歌名或歌手开始搜索": "Type a song or artist to search",
    "支持在线试听、查看歌曲评论、登录后浏览我的歌单": "Stream online, read comments, and sign in to browse your playlists",
    "热门推荐": "Popular Picks",
    "查看评论": "View comments",
    "未知歌手": "Unknown artist",
    "歌曲评论": "Song Comments",
    "暂无评论": "No comments yet",
    "热门评论 %d · 最新评论 %d": "Top %d · Latest %d",
    "热门": "Hot",
    "登录方式": "Sign-in method",
    "验证码": "Code",
    "扫码": "QR Code",
    "当前网络触发网易云安全验证，可在官方页面完成验证后返回重试": "Netease security verification is required. Complete it on the official page, then come back and retry.",
    "打开安全验证页面": "Open verification page",
    "我已完成验证，重试登录": "I've verified · Retry sign-in",
    "登录网易云音乐": "Sign in to Netease Cloud Music",
    "手机号": "Phone number",
    "短信验证码": "SMS code",
    "发送中…": "Sending…",
    "%ds 后重发": "Resend in %ds",
    "获取验证码": "Get code",
    "正在登录…": "Signing in…",
    "验证码登录": "Sign in with code",
    "验证码将发送到上方手机号，仅用于网易云音乐登录；若提示安全验证请稍后重试或切换网络。": "The code will be sent to the phone number above and used only for Netease sign-in. If security verification appears, retry later or switch networks.",
    "账号密码仅用于向网易云音乐接口登录，Cookie 只保存在本机；若触发安全验证请改用扫码登录。": "Credentials are used only for Netease sign-in; cookies stay on this device. If verification appears, try QR sign-in.",
    "打开网易云音乐 App → 扫一扫 → 确认登录": "Open the Netease app → Scan → Confirm",
    "刷新二维码": "Refresh QR code",
    "请输入手机号": "Enter phone number",
    "验证码已发送至": "Code sent to",
    "正在生成二维码…": "Generating QR code…",
    "等待扫码…": "Waiting for scan…",
    "二维码生成失败": "Failed to generate QR code",
    "二维码已过期，请点击刷新": "QR code expired, tap to refresh",
    "已扫码，请在手机上确认登录": "Scanned. Confirm sign-in on your phone",
    "登录成功": "Signed in",
    "网易云要求安全验证，请切换到「验证码」登录": "Netease requires verification. Switch to Code sign-in.",
    "当前网络触发网易云安全验证，请改用验证码登录": "This network triggered Netease verification. Use code sign-in.",
    "二维码已失效，请刷新": "QR code expired, refresh",
    "请输入短信验证码": "Enter SMS code",
    "请输入手机号和密码": "Enter phone and password",
    "验证码发送失败": "Failed to send code",
    "验证码登录失败": "Code sign-in failed",
    "登录失败": "Sign-in failed",
    "网易云触发安全验证，请改用验证码登录或稍后重试": "Netease requires verification. Try code sign-in or retry later.",
    "网易云触发安全验证，请稍后重试或更换网络": "Netease requires verification. Retry later or switch networks.",
    "网易云需要登录账号": "Netease sign-in required",
    "该歌曲需要网易云会员或已下架，可登录会员账号后重试": "This song needs a Netease VIP account or is unavailable.",
    "该歌曲暂无版权或需要登录网易云账号": "This song is unavailable or requires a Netease account.",
    "获取评论失败": "Failed to load comments",
    "获取歌词失败": "Failed to load lyrics",
    "获取播放地址失败": "Failed to load stream URL",
    "获取歌单失败": "Failed to load playlists",
    "获取歌单详情失败": "Failed to load playlist",
    "获取推荐失败": "Failed to load recommendations",
    "搜索失败": "Search failed",
    "网易云未返回播放地址": "Netease returned no stream URL",
    "登录成功但未收到 MUSIC_U Cookie，请尝试扫码登录": "Signed in without MUSIC_U cookie. Try QR sign-in.",
    "获取登录二维码失败": "Failed to create QR login code",
    "未获取到二维码 key": "No QR key received",
    "网易云用户": "Netease user",
    "自建 API 地址（可选，如 http://192.168.1.10:3000）": "Self-hosted API URL (optional, e.g. http://192.168.1.10:3000)",
    "应用": "Apply",
    "已恢复内置直连": "Built-in direct mode restored",
    "已切换到自建 API": "Switched to self-hosted API",
    "继续播放": "Resume",
    "搜索音乐": "Search Music",
    "Cookie": "Cookie",
    "Cookie 登录": "Cookie Sign-in",
    "粘贴剪贴板": "Paste",
    "在浏览器登录 music.163.com 后，复制 Cookie 中的 MUSIC_U=...（可附带 __csrf、NMTID）粘贴到下方": "Sign in at music.163.com in a browser, copy MUSIC_U=... from the Cookie (optionally with __csrf, NMTID) and paste below",
    "Cookie 中缺少 MUSIC_U": "MUSIC_U is missing from the cookie",
    "Cookie 无效或已过期，请重新获取 MUSIC_U": "Cookie is invalid or expired. Get a new MUSIC_U.",
    "支持在线试听与查看歌曲评论": "Stream online and read song comments",
    "没有找到相关歌曲": "No matching songs",
    "暂无推荐歌曲": "No recommendations",
    "暂无歌曲": "No songs",
    "后台未配置 Cookie": "No Cookie configured",
    "播放全部": "Play All",
    "推荐歌单": "Recommended Playlists",
    "换一批": "Refresh",
    "暂无推荐歌单": "No recommended playlists",
    "回复": "Reply",
    "写评论...": "Write a comment...",
    "评论内容不能为空": "Comment cannot be empty",
    "请先在后台配置网易云 Cookie": "Configure the NetEase Cookie in the admin panel first",
    "评论发送失败": "Failed to send comment",
    "获取推荐歌单失败": "Failed to load playlists",
    "点击歌单查看完整列表并播放全部": "Open a playlist to view all songs",
    "我喜欢的音乐": "Liked Songs",
    "次播放": "plays",
    "分享": "Share",
    "评论": "Comments",
    "刷新歌单": "Refresh playlist",
    "分享歌单": "Share playlist",
    "首歌曲": "songs",
    "全部歌曲": "All songs",
    "仅免费歌曲": "Free only",
    "暂无时长": "No duration",
    "歌手": "Artists", "歌曲": "Songs", "粉丝": "Fans", "在线收听": "Listening now",
    "关注": "Follow", "已关注": "Following", "已取消关注": "Unfollowed", "支持": "Support",
    "感谢支持": "Thanks for your support",
    "已收藏 %d 首歌曲": "%d songs saved", "已取消收藏全部歌曲": "Removed all saved songs",
    "播放热门歌曲": "Play Popular Songs", "专辑": "Albums", "活动": "Events", "乐迷": "Fans", "周边": "Merch",
    "暂无内容": "No content yet", "正在加载歌手…": "Loading artists…", "没有找到相关歌手": "No matching artists",
    "共 %d 位歌手": "%d artists in total", "获取歌手详情失败": "Failed to load artist details",
    "获取歌手歌曲失败": "Failed to load artist songs", "小时": "h", "分钟": "min",
    "私信": "Message", "输入私信内容…": "Type a message…", "还没有私信记录": "No messages yet",
    "歌单": "Playlists", "MV": "MV", "正在加载歌单…": "Loading playlists…", "没有找到相关歌单": "No matching playlists",
    "共 %d 个歌单": "%d playlists in total", "正在加载专辑…": "Loading albums…", "没有找到相关专辑": "No matching albums",
    "共 %d 张专辑": "%d albums in total", "正在加载 MV…": "Loading MVs…", "没有找到相关 MV": "No matching MVs", "共 %d 个 MV": "%d MVs in total",
    "正在加载专辑详情…": "Loading album…", "获取专辑详情失败": "Failed to load album", "提示": "Notice", "继续观看按钮": "Continue", "上次观看": "Recently Watched",
    "视频详情显示": "Video Info Display", "视频播放器左上角悬浮显示分辨率、大小、格式、编码、帧率等详细信息": "Show resolution, size, format, codec, frame rate and more at the top-left of the video player",
    "提示：分辨率角标会按当前线路名称与播放地址自动识别，并显示在进度条右上方；视频详情显示开启后会在播放器左上角悬浮显示实时技术参数。": "Tip: the resolution badge is detected from the source name and stream URL and shown above the right side of the progress bar; when Video Info Display is enabled, live technical details appear at the top-left of the player.",
    "视频详情": "Video Info", "分辨率": "Resolution", "大小": "Size", "格式": "Format", "编码": "Codec", "帧率": "Frame rate", "码率": "Bitrate", "音轨": "Audio", "像素格式": "Pixel format",
]

let zhUg: [String: String] = [
    "首页": "باش بەت", "直播": "بىۋاسىتە", "历史": "تارىخ", "设置": "تەڭشەك", "我的": "مېنىڭ",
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
    "继续观看": "ئالدىنقى قېتىم كۆرگەنلىرىڭىز", "看到第 %d 集": "كۆرۈلگەن %d-بۆلۈم", "收藏记录": "ياقتۇرۇش خاتىرىسى", "外观": "كۆرۈنۈش",
    "批量复制": "توپ كۆچۈرۈش", "批量选择复制": "تاللاپ توپ كۆچۈرۈش", "全选": "ھەممىنى تاللاش", "取消全选": "تاللاشنى بىكار قىلىش",
    "已选 %d / %d 集": "%d / %d بۆلۈم تاللاندى", "复制选中剧集直链（%d）": "تاللانغان %d بۆلۈم ئۇلىنىشىنى كۆچۈرۈش",
    "正在解析播放直链…": "قويۇش ئۇلىنىشى ئېنىقلىنىۋاتىدۇ…", "正在加载播放线路，请稍后再试": "قويۇش لىنىيەسى يۈكلىنىۋاتىدۇ، سەل تۇرۇپ قايتا سىناڭ",
    "请先选择要复制的剧集": "ئاۋۋال كۆچۈرىدىغان بۆلۈمنى تاللاڭ", "播放直链解析失败，请稍后重试": "قويۇش ئۇلىنىشىنى ئېنىقلىيالمىدى، سەل تۇرۇپ قايتا سىناڭ",
    "已复制 %d 集播放直链，%d 集解析失败": "%d بۆلۈم ئۇلىنىشى كۆچۈرۈلدى، %d بۆلۈم مەغلۇپ بولدى", "已复制 %d 集播放直链": "%d بۆلۈم ئۇلىنىشى كۆچۈرۈلدى",
    "默认横屏播放": "سۈكۈتتىكى توغرىسىغا قويۇش", "开启后进入播放器默认横屏，关闭后默认竖屏": "ئېچىلسا قويغۇچ توغرىسىغا، ئېتىلسە تىك ھالەتتە ئېچىلىدۇ", "横屏": "توغرىسىغا", "竖屏": "تىك",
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
    "电影": "كىنو", "电视剧": "تېلېۋىزىيە تىياتىرى", "综艺": "كۆڭۈل ئېچىش پروگراممىسى",
    "节目": "پروگرامما", "动漫": "ئانىمې", "卡通": "كارتون", "剧集": "تىياتىر",
    "连续剧": "تېلېۋىزىيە تىياتىرى", "国产剧": "دۆلەت ئىچى تىياتىرى",
    "港台剧": "شياڭگاڭ-تەيۋەن تىياتىرى", "日韩剧": "ياپونىيە-كورېيە تىياتىرى",
    "欧美剧": "ياۋروپا-ئامېرىكا تىياتىرى", "海外剧": "چەتئەل تىياتىرى",
    "短剧": "قىسقا تىياتىر", "韩剧": "كورېيە تىياتىرى", "韩国电影": "كورېيە كىنوسى",
    "韩国综艺": "كورېيە كۆڭۈل ئېچىش پروگراممىسى", "最新更新": "ئەڭ يېڭى يېڭىلانغان",
    "排行榜": "رەت تەرتىپ", "明星": "چولپانلار", "纪录片": "ھۆججەتلىك كىنو",
    "动作片": "ھەرىكەتلىك فىلىم", "喜剧片": "كومېدىيە فىلىمى", "爱情片": "مۇھەببەت فىلىمى",
    "科幻片": "ئىلمىي فانتازىيە فىلىمى", "恐怖片": "قورقۇنچلۇق فىلىم",
    "剧情片": "دراما فىلىمى", "战争片": "ئۇرۇش فىلىمى",
    "详细": "تەپسىلات", "详情": "تەپسىلات", "已取消收藏": "ياقتۇرۇشتىن ۋاز كېچىلدى",
    "已加入收藏": "ياقتۇرۇلغانلارغا قوشۇلدى", "切换源": "مەنبە ئالماشتۇرۇش",
    "类型": "تۈر", "地区": "رايون", "年份": "يىل",
    "播放器设置": "قويغۇچ تەڭشىكى", "播放器界面": "قويغۇچ كۆرۈنۈشى",
    "以下设置会即时应用到视频播放器与音乐播放器": "تۆۋەندىكى تەڭشەكلەر видеو ۋە مۇزىكا قويغۇچقا دەرھال قوللىنىلىدۇ",
    "显示视频分辨率": "سىن ئېنىقلىقىنى كۆرسىتىش",
    "进度条右上方显示 4K / 1080P / 720P 等分辨率角标": "ئىلگىرىلەش بالداقىنىڭ ئوڭ ئۈستىدە 4K / 1080P / 720P قاتارلىق ئېنىقلىق بەلگىسىنى كۆرسىتىش",
    "自动播放下一集": "كېيىنكى بۆلۈمنى ئاپتوماتىك قويۇش",
    "当前影片播放结束后自动连播下一集": "ھازىرقى فىلىم تۈگىگەندىن كېيىن كېيىنكى بۆلۈمنى ئاپتوماتىك قويۇش",
    "记忆播放进度": "قويۇش ئىلگىرىلەشىنى ئەسلىش",
    "再次播放同一影片时自动续播上次的位置": "ئوخشاش فىلىمنى قايتا قويغاندا ئالدىنقى ئورۇندىن داۋاملاشتۇرۇش",
    "提示：分辨率角标会按当前线路名称与播放地址自动识别，并显示在进度条右上方。": "ئەسكەرتىش: ئېنىقلىق بەلگىسى ھازىرقى لىنىيە ئىسمى ۋە قويۇش ئادرېسىدىن ئاپتوماتىك ئېنىقلىنىپ، ئىلگىرىلەش بالداقىنىڭ ئوڭ ئۈستىدە كۆرسىتىلىدۇ.",
    "完成": "تامام", "分辨率 / 连播 / 进度": "ئېنىقلىق / ئاپتوماتىك قويۇش / ئىلگىرىلەش",
    "音乐": "مۇزىكا",
    "网易云音乐": "Netease مۇزىكىسى",
    "已登录": "كىرگەن",
    "网易云音乐 · 在线搜索试听": "Netease مۇزىكىسى · ئۇلىنىش ئارقىلىق ئىزدەش ۋە ئاڭلاش",
    "刷新我的歌单": "مېنىڭ ناخشا تىزىملىكىمنى يېڭىلاش",
    "已退出网易云账号": "Netease ھېساباتىدىن چىقتى",
    "退出登录": "چېكىنىش",
    "搜索歌曲 / 歌手 / 专辑": "ناخشا / ناخشىچى / ئالبوم ئىزدەش",
    "我的歌单": "مېنىڭ ناخشا تىزىملىكىم",
    "%d 首": "%d ناخشا",
    "正在加载歌曲…": "ناخشىلار يۈكلىنىۋاتىدۇ…",
    "返回推荐": "تەۋسىيەگە قايتىش",
    "加载更多": "تېخىمۇ كۆپ يۈكلەش",
    "共 %d 首": "جەمئىي %d ناخشا",
    "正在加载热门推荐…": "قىزغىن تەۋسىيەلەر يۈكلىنىۋاتىدۇ…",
    "重新加载": "قايتا يۈكلەش",
    "输入歌名或歌手开始搜索": "ناخشا ئىسمى ياكى ناخشىچى ئىسمىنى كىرگۈزۈپ ئىزدەشنى باشلاڭ",
    "支持在线试听、查看歌曲评论、登录后浏览我的歌单": "ئۇلىنىش ئارقىلىق ئاڭلاش، ناخشا ئوبزورلىرىنى كۆرۈش، كىرگەندىن كېيىن ناخشا تىزىملىكىمنى كۆرۈش قوللىنىلىدۇ",
    "热门推荐": "قىزغىن تەۋسىيە",
    "查看评论": "ئوبزورلارنى كۆرۈش",
    "未知歌手": "نامەلۇم ناخشىچى",
    "歌曲评论": "ناخشا ئوبزورلىرى",
    "暂无评论": "تېخى ئوبزور يوق",
    "热门评论 %d · 最新评论 %d": "قىزغىن ئوبزور %d · ئەڭ يېڭى ئوبزور %d",
    "热门": "قىزغىن",
    "登录方式": "كىرىش ئۇسۇلى",
    "验证码": "تەستىق كودى",
    "扫码": "كود سىكانىرلاش",
    "当前网络触发网易云安全验证，可在官方页面完成验证后返回重试": "ھازىرقى تور Netease بىخەتەرلىك تەكشۈرۈشىنى قوزغىدى، رەسمىي بەتتە تەستىقلاپ قايتىپ قايتا سىناڭ",
    "打开安全验证页面": "بىخەتەرلىك تەستىق بېتىنى ئېچىش",
    "我已完成验证，重试登录": "تەستىقلىدىم، قايتا كىرىشنى سىناش",
    "登录网易云音乐": "Netease مۇزىكىسىغا كىرىش",
    "手机号": "تېلېفون نومۇرى",
    "短信验证码": "ئۇچۇر تەستىق كودى",
    "发送中…": "ئەۋەتىلىۋاتىدۇ…",
    "%ds 后重发": "%ds كېيىن قايتا ئەۋەتىش",
    "获取验证码": "تەستىق كودى ئېلىش",
    "正在登录…": "كىرىۋاتىدۇ…",
    "验证码登录": "تەستىق كودى بىلەن كىرىش",
    "验证码将发送到上方手机号，仅用于网易云音乐登录；若提示安全验证请稍后重试或切换网络。": "تەستىق كودى يۇقىرىدىكى تېلېفون نومۇرىغا ئەۋەتىلىدۇ، پەقەت Netease مۇزىكىسىغا كىرىش ئۈچۈن ئىشلىتىلىدۇ؛ بىخەتەرلىك تەستىقى چىقسا كېيىن قايتا سىناڭ ياكى تورنى ئالماشتۇرۇڭ.",
    "账号密码仅用于向网易云音乐接口登录，Cookie 只保存在本机；若触发安全验证请改用扫码登录。": "ھېسابات پارولى پەقەت Netease مۇزىكىسى ئارقىلىق كىرىش ئۈچۈن، Cookie پەقەت يەرلىك ساقلىنىدۇ؛ بىخەتەرلىك تەستىقى چىقسا كود سىكانىرلاپ كىرىڭ.",
    "打开网易云音乐 App → 扫一扫 → 确认登录": "Netease مۇزىكىسى App نى ئېچىپ → سىكانىرلاش → كىرىشنى جەزملەشتۈرۈڭ",
    "刷新二维码": "كودنى يېڭىلاش",
    "请输入手机号": "تېلېفون نومۇرىنى كىرگۈزۈڭ",
    "验证码已发送至": "تەستىق كودى ئەۋەتىلدى:",
    "正在生成二维码…": "كود ھاسىل قىلىنىۋاتىدۇ…",
    "等待扫码…": "سىكانىرلاش كۈتۈلۈۋاتىدۇ…",
    "二维码生成失败": "كود ھاسىل قىلىش مەغلۇپ بولدى",
    "二维码已过期，请点击刷新": "كود ۋاقتى ئۆتتى، يېڭىلاشنى بېسىڭ",
    "已扫码，请在手机上确认登录": "سىكانىرلاندى، تېلېفوندىن كىرىشنى جەزملەشتۈرۈڭ",
    "登录成功": "كىرىش مۇۋەپپەقىيەتلىك",
    "网易云要求安全验证，请切换到「验证码」登录": "Netease بىخەتەرلىك تەستىقىنى تەلەپ قىلىدۇ، «تەستىق كودى» غا ئالماشتۇرۇپ كىرىڭ",
    "当前网络触发网易云安全验证，请改用验证码登录": "ھازىرقى تور Netease بىخەتەرلىك تەستىقىنى قوزغىدى، تەستىق كودى بىلەن كىرىڭ",
    "二维码已失效，请刷新": "كود ئىناۋەتسىز بولدى، يېڭىلاڭ",
    "请输入短信验证码": "ئۇچۇر تەستىق كودىنى كىرگۈزۈڭ",
    "请输入手机号和密码": "تېلېفون ۋە پارولنى كىرگۈزۈڭ",
    "验证码发送失败": "تەستىق كودى ئەۋەتىش مەغلۇپ بولدى",
    "验证码登录失败": "تەستىق كودى بىلەن كىرىش مەغلۇپ بولدى",
    "登录失败": "كىرىش مەغلۇپ بولدى",
    "网易云触发安全验证，请改用验证码登录或稍后重试": "Netease بىخەتەرلىك تەستىقىنى قوزغىدى، تەستىق كودى بىلەن كىرىڭ ياكى كېيىن قايتا سىناڭ",
    "网易云触发安全验证，请稍后重试或更换网络": "Netease بىخەتەرلىك تەستىقىنى قوزغىدى، كېيىن قايتا سىناڭ ياكى تورنى ئالماشتۇرۇڭ",
    "网易云需要登录账号": "Netease ھېساباتىغا كىرىش كېرەك",
    "该歌曲需要网易云会员或已下架，可登录会员账号后重试": "بۇ ناخشا Netease ئەزالىق ھېساباتىنى تەلەپ قىلىدۇ ياكى ئېلىنغان",
    "该歌曲暂无版权或需要登录网易云账号": "بۇ ناخشىنىڭ ھوقۇقى يوق ياكى Netease ھېساباتىغا كىرىش كېرەك",
    "获取评论失败": "ئوبزورلارنى ئېلىش مەغلۇپ بولدى",
    "获取歌词失败": "ئىرېنلارنى ئېلىش مەغلۇپ بولدى",
    "获取播放地址失败": "قويۇش ئادرېسىنى ئېلىش مەغلۇپ بولدى",
    "获取歌单失败": "ناخشا تىزىملىكىنى ئېلىش مەغلۇپ بولدى",
    "获取歌单详情失败": "ناخشا تىزىملىكى تەپسىلاتىنى ئېلىش مەغلۇپ بولدى",
    "获取推荐失败": "تەۋسىيەلەرنى ئېلىش مەغلۇپ بولدى",
    "搜索失败": "ئىزدەش مەغلۇپ بولدى",
    "网易云未返回播放地址": "Netease قويۇش ئادرېسىنى قايتۇرمىدى",
    "登录成功但未收到 MUSIC_U Cookie，请尝试扫码登录": "كىرىش مۇۋەپپەقىيەتلىك بولدى، ئەمما MUSIC_U Cookie كەلمىدى، كود سىكانىرلاپ سىناڭ",
    "获取登录二维码失败": "كىرىش كودىنى ھاسىل قىلىش مەغلۇپ بولدى",
    "未获取到二维码 key": "كود ئاچقۇچى ئېلىنمىدى",
    "网易云用户": "Netease ئىشلەتكۈچىسى",
    "自建 API 地址（可选，如 http://192.168.1.10:3000）": "ئۆزىڭىز قۇرغان API ئادرېسى (ئىختىيارىي، مەسىلەن http://192.168.1.10:3000)",
    "应用": "قوللىنىش",
    "已恢复内置直连": "ئىچكى بىۋاسىتە ئۇلىنىش ھالىتىگە قايتۇرۇلدى",
    "已切换到自建 API": "ئۆزىڭىز قۇرغان API غا ئالماشتۇرۇلدى",
    "继续播放": "داۋاملىق كۆرۈش",
    "搜索音乐": "مۇزىكا ئىزدەش",
    "Cookie": "Cookie",
    "Cookie 登录": "Cookie بىلەن كىرىش",
    "粘贴剪贴板": "چاپلاش",
    "在浏览器登录 music.163.com 后，复制 Cookie 中的 MUSIC_U=...（可附带 __csrf、NMTID）粘贴到下方": "توركۆرگۈدە music.163.com غا كىرىپ، Cookie دىكى MUSIC_U=... نى كۆچۈرۈپ تۆۋەنگە چاپلاڭ (__csrf، NMTID نى قوشسىمۇ بولىدۇ)",
    "Cookie 中缺少 MUSIC_U": "Cookie دا MUSIC_U يوق",
    "Cookie 无效或已过期，请重新获取 MUSIC_U": "Cookie ئىناۋەتسىز ياكى ۋاقتى ئۆتكەن، MUSIC_U نى قايتا ئېلىڭ",
    "支持在线试听与查看歌曲评论": "ئۇلىنىش ئارقىلىق ئاڭلاش ۋە ناخشا ئوبزورلىرىنى كۆرۈش",
    "没有找到相关歌曲": "مۇناسىپ ناخشا تېپىلمىدى",
    "暂无推荐歌曲": "تەۋسىيە ناخشا يوق",
    "暂无歌曲": "ناخشا يوق",
    "后台未配置 Cookie": "تەمىنلەش ئارقا سۇپىدا Cookie سەپلەنمىگەن",
    "播放全部": "ھەممىنى قويۇش",
    "推荐歌单": "تەۋسىيە قويۇق تىزىملىكى",
    "换一批": "يېڭىلاش",
    "暂无推荐歌单": "تەۋسىيە قويۇق تىزىملىكى يوق",
    "回复": "جاۋاب",
    "写评论...": "ئوبزور يېزىڭ...",
    "评论内容不能为空": "ئوبزور مەزمۇنى بوش بولمايدۇ",
    "请先在后台配置网易云 Cookie": "ئالدى بىلەن ئارقا سۇپىدا NetEase Cookie سەپلەڭ",
    "评论发送失败": "ئوبزور ئەۋەتىش مەغلۇپ بولدى",
    "获取推荐歌单失败": "تەۋسىيە قويۇق تىزىملىكىنى ئېلىش مەغلۇپ بولدى",
    "点击歌单查看完整列表并播放全部": "قويۇق تىزىملىكىنى ئېچىپ ھەممە ناخشىنى كۆرۈڭ",
    "我喜欢的音乐": "ياقتۇرىدىغان مۇزىكا",
    "次播放": "قېتىم قويۇلغان",
    "分享": "ھەمبەھىرلەش",
    "评论": "ئوبزورلار",
    "刷新歌单": "قويۇق تىزىملىكىنى يېڭىلاش",
    "分享歌单": "قويۇق تىزىملىكىنى ھەمبەھىرلەش",
    "首歌曲": "ناخشا",
    "全部歌曲": "بارلىق ناخشىلار",
    "仅免费歌曲": "پەقەت ھەقسىزلىرى",
    "暂无时长": "ۋاقىت يوق",
    "歌手": "ناخشىچىلار", "歌曲": "ناخشىلار", "粉丝": "مەستانىلەر", "在线收听": "ئۇلىنىش ئارقىلىق ئاڭلاۋاتىدۇ",
    "关注": "كۆزىتىش", "已关注": "كۆزىتىلدى", "已取消关注": "كۆزىتىش بىكار قىلىندى", "支持": "قوللاش",
    "感谢支持": "قوللىشىڭىزغا رەھمەت",
    "已收藏 %d 首歌曲": "%d ناخشا ساقلاندى", "已取消收藏全部歌曲": "بارلىق ساقلانغان ناخشىلار ئۆچۈرۈلدى",
    "播放热门歌曲": "قىزغىن ناخشىلارنى قويۇش", "专辑": "ئالبوم", "活动": "پائالىيەت", "乐迷": "مەستانىلەر", "周边": "قوشۇمچە مەھسۇلات",
    "暂无内容": "تېخى مەزمۇن يوق", "正在加载歌手…": "ناخشىچىلار يۈكلىنىۋاتىدۇ…", "没有找到相关歌手": "مۇناسىۋەتلىك ناخشىچى تېپىلمىدى",
    "共 %d 位歌手": "جەمئىي %d ناخشىچى", "获取歌手详情失败": "ناخشىچى تەپسىلاتىنى ئېلىش مەغلۇپ بولدى",
    "获取歌手歌曲失败": "ناخشىچى ناخشىلىرىنى ئېلىش مەغلۇپ بولدى", "小时": "سائەت", "分钟": "مىنۇت",
    "私信": "شەخسىي خەت", "输入私信内容…": "شەخسىي خەت مەزمۇنىنى كىرگۈزۈڭ…", "还没有私信记录": "تېخى شەخسىي خەت يوق",
    "歌单": "قويۇق تىزىملىك", "MV": "MV", "正在加载歌单…": "قويۇق تىزىملىكلەر يۈكلىنىۋاتىدۇ…", "没有找到相关歌单": "مۇناسىۋەتلىك قويۇق تىزىملىك تېپىلمىدى",
    "共 %d 个歌单": "جەمئىي %d قويۇق تىزىملىك", "正在加载专辑…": "ئالبوملار يۈكلىنىۋاتىدۇ…", "没有找到相关专辑": "مۇناسىۋەتلىك ئالبوم تېپىلمىدى",
    "共 %d 张专辑": "جەمئىي %d ئالبوم", "正在加载 MV…": "MV لار يۈكلىنىۋاتىدۇ…", "没有找到相关 MV": "مۇناسىۋەتلىك MV تېپىلمىدى", "共 %d 个 MV": "جەمئىي %d MV",
    "正在加载专辑详情…": "ئالبوم تەپسىلاتى يۈكلىنىۋاتىدۇ…", "获取专辑详情失败": "ئالبوم تەپسىلاتىنى ئېلىش مەغلۇپ بولدى", "提示": "ئەسكەرتىش", "继续观看按钮": "داۋاملىق كۆرۈش", "上次观看": "ئالدىنقى قېتىم كۆرگەنلىرىڭىز",
    "视频详情显示": "سىن تەپسىلاتىنى كۆرسىتىش", "视频播放器左上角悬浮显示分辨率、大小、格式、编码、帧率等详细信息": "سىن قويغۇچنىڭ سول ئۈستى بۇلۇڭىدا ئېنىقلىق، چوڭلۇقى، فورماتى، كودلاش ۋە كادىر تېزلىكى قاتارلىق تەپسىلاتلارنى كۆرسىتىدۇ",
    "提示：分辨率角标会按当前线路名称与播放地址自动识别，并显示在进度条右上方；视频详情显示开启后会在播放器左上角悬浮显示实时技术参数。": "ئەسكەرتىش: ئېنىقلىق بەلگىسى ھازىرقى مەنبە ئىسمى ۋە قويۇش ئادرېسىغا ئاساسەن تونۇلىدۇ ھەمدە ئىلگىرىلەش سىزىقىنىڭ ئوڭ ئۈستى تەرىپىدە كۆرسىتىلىدۇ؛ سىن تەپسىلاتىنى كۆرسىتىش ئېچىلغاندا ئويغۇچنىڭ سول ئۈستى بۇلۇڭىدا ئەمەلىي تېخنىكىلىق پارامېتىرلار لەيلىپ كۆرسىتىلىدۇ.",
    "视频详情": "سىن تەپسىلاتى", "分辨率": "ئېنىقلىق", "大小": "چوڭلۇقى", "格式": "فورماتى", "编码": "كودلاش", "帧率": "كادىر تېزلىكى", "码率": "بىت تېزلىكى", "音轨": "ئاۋاز يولى", "像素格式": "پىكسېل فورماتى",
]

// MARK: - 全局字体（维吾尔语使用内置 Uyfonts11.ttf，其余系统字体）

enum AnimeFont {
    private static var cgFont: CGFont?
    private static var chCGFont: CGFont?
    private static var uyCGFont: CGFont?
    private static var ch2277CGFont: CGFont?
    private static var uy2288CGFont: CGFont?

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
        if let url = Bundle.main.url(forResource: "2277", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if let provider = CGDataProvider(url: url as CFURL), let font = CGFont(provider) {
                ch2277CGFont = font
            }
        }
        if let url = Bundle.main.url(forResource: "2288", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if let provider = CGDataProvider(url: url as CFURL), let font = CGFont(provider) {
                uy2288CGFont = font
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
        // 系统 TabView / UITabBarController 的底部标题同样使用全局自定义字体
        let tabFont = tabBarUIFont(size: 10.5)
        let tabItemAppearance = UITabBarItemAppearance()
        tabItemAppearance.normal.titleTextAttributes = [.font: tabFont]
        tabItemAppearance.selected.titleTextAttributes = [.font: tabFont]
        tabItemAppearance.disabled.titleTextAttributes = [.font: tabFont]
        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithDefaultBackground()
        tabAppearance.stackedLayoutAppearance = tabItemAppearance
        tabAppearance.inlineLayoutAppearance = tabItemAppearance
        tabAppearance.compactInlineLayoutAppearance = tabItemAppearance
        let tabBar = UITabBar.appearance()
        tabBar.standardAppearance = tabAppearance
        tabBar.scrollEdgeAppearance = tabAppearance
        UITabBarItem.appearance().setTitleTextAttributes([.font: tabFont], for: .normal)
        UITabBarItem.appearance().setTitleTextAttributes([.font: tabFont], for: .selected)
    }

    static func tabBarUIFont(size: CGFloat = 10.5) -> UIFont {
        if LangStore.current != .en, let font = customUIFont(size: size) {
            return font
        }
        return UIFont.systemFont(ofSize: size, weight: .medium)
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

    private static func ch2277UIFont(size: CGFloat) -> UIFont? {
        uiFont(from: ch2277CGFont, size: size)
    }

    private static func uy2288UIFont(size: CGFloat) -> UIFont? {
        uiFont(from: uy2288CGFont, size: size)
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

    static func containsHangul(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) || (0x3130...0x318F).contains(v) {
                return true
            }
        }
        return false
    }

    /// 播放器进度条上方的影片标题：中文用 2277.ttf，维吾尔语用 2288.ttf，
    /// 韩语沿用影片详情页标题字体（movieTitle 逻辑：ch.ttf），其余回退详情页标题字体。
    static func playerTitle(_ text: String, size: CGFloat) -> Font {
        if containsArabicScript(text) {
            if let f = uy2288UIFont(size: size) { return Font(f) }
            return uy(size: size)
        }
        if containsHangul(text) {
            return movieTitle(text, size: size)
        }
        if containsChinese(text) {
            if let f = ch2277UIFont(size: size) { return Font(f) }
            return ch(size: size)
        }
        return movieTitle(text, size: size)
    }

    /// 音乐/播放器界面强制使用内置 Uyfonts11 字体（不受语言切换影响）
    static func fixed(size: CGFloat) -> Font {
        if let f = customUIFont(size: size) { return Font(f) }
        return .system(size: size)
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
