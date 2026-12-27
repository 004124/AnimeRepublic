# Greasy TV

一款用 **SwiftUI** 写的 iOS 动漫 App：分类浏览、搜索、多线路画质、在线播放、收藏、播放历史（断点续播）。

- 当前版本：**v1.8.62 (131)**
- 最低系统：iOS 26.0（使用 iOS 26+ 原生 SwiftUI Liquid Glass）
- Bundle ID：`com.dsh.anime`
- 接口来源：由 [`Comic City.py`](#接口) 移植为 Swift 原生实现（漫国动漫 / AnimeGHG，TVBox 源）
- 安装包：Releases 里的 `AnimeRepublic-unsigned.ipa`（未签名，需自签）

---

## 功能

### 首页

- 8 个频道（日漫 / 国漫 / 剧场 / 美漫 / 特摄 / 少儿 / 动态漫 / 猜你想看），数据来自 `/pc/channel`
- 频道内筛选：**类型 / 地区 / 年份 / 排序（综合、最新、最热、评分）**，点选即刷新
- 卡片网格：封面（自动 3:4 裁切、内存缓存）、集数角标、片名、年份·地区
- 下拉刷新、滚动到底自动加载下一页、到底提示「共 N 部」

### 搜索

- 顶部搜索入口，关键词搜索（`/pc/video/search`），卡片网格展示，支持继续加载更多

### 详情

- 头部：封面、片名、年份 / 地区 / 集数标签、导演、声优
- 收藏 / 取消收藏（❤️）；有历史记录时显示「继续观看 第X集 · 01:23」，否则「立即播放」
- **多线路 + 画质拆分**：自动探测每条线路的画质（4K / 1080P / 720P…，采样首集与末集，合并去重，缓存 30 分钟），按画质拆成独立线路（如「共和国 · 4K」「日语 · 1080P」），H265 会标注
- 选集网格：当前观看集高亮并带进度条
- 剧情简介（默认 4 行，可展开 / 收起）

### 播放器（全屏）

- 自绘控制层：
  - 顶部：收起返回、片名、当前集、画质角标
  - 中间：大播放 / 暂停按钮
  - 底部：可拖动进度条（拖动时放大滑块）、已播 / 总时长、上一集 / 播放暂停 / 下一集、倍速菜单（0.5x / 0.75x / 1x / 1.25x / 1.5x / 2x）、选集面板
  - 播放中 3.5 秒无操作自动隐藏控制层，点屏幕切换显示
- 自动连播下一集，播完自动记录完成进度
- 解析中 / 出错（含重试）状态覆盖层
- 选集面板：底部弹出网格，当前集高亮
- 支持横屏播放（Info.plist 含 Portrait + LandscapeLeft/Right）
- 播放地址由三级签名接口现取：`/pc/video/play` → 播放令牌 → Goepp 三头签名接口 → AES 解密得到 m3u8 直链

### 收藏

- 收藏列表（卡片网格 + 角标删除 + 长按菜单取消收藏），点击进入详情

### 播放历史

- 自动记录：动漫、看到第几集、播放线路 / 画质、已播时长 / 总时长、更新时间
- 列表展示封面、片名、「看到 第X集 · 00:12 / 24:00」、进度条、线路标签
- 点击 **直接进入详情并自动断点续播**（`autoResume`）
- 单条删除 / 一键清空（带确认弹窗）
- 播放中每 5 秒保存一次进度，退出播放器时再存一次

### 设置

- 关于 / 功能说明 / 版本
- 清空播放历史
- 清除封面缓存
- 免责声明

### 内置源

- 内置 8 个源：Greasy TV 动漫 / Baxlan / Zoklan / Basbas / 酷我音乐 / 旺旺影视 / Koznak / **Sinzar 维语影视**
- Sinzar 源内置打包 `Resources/sinzar.js` drpy 规则（由 `sinzar.php` / `sinzar.js` 转换）：动态筛选、搜索（含演员关联影片展开）、详情 / 合集、播放签名 `getUrlV2`（4K → 1080P → 720P → 480P 自动回退；自动跳过非 VIP 画质返回的 5 分钟 /clip.mp4 试看片段，改播可完整播放的 /video.mp4）
- 播放时默认自动选择最高画质线路（不高于所选档的最高档，默认最高档）

### 管理端（AdminApp）

- 内置源开关 / 显示名称 / drpy JS 规则代码 / CMS API 覆盖
- 自定义源管理：新增 / 编辑 / 删除 / 有效期
- 自定义源选择「drpy JS 规则」后支持两种方式：
  - **完整 JS 规则代码**：直接粘贴 `var rule = { ... }`（也兼容 `let` / `const rule`），`api` 自动使用内置引擎占位地址 `https://drpy.local/rule.js`，`ext` 保存完整代码，App 拉取配置后由内置 drpy 引擎直接执行
  - **规则链接**：填写 JS 引擎地址与 `.js` 规则地址
- App 侧兼容后台下发 `api` 为空的 drpy 自定义源（自动补占位地址）

---

## UI 风格

与 Greasy Tool 同款设计语言：系统色 + 蓝色径向渐变背景（`AnimeBackground`）、圆角玻璃卡片（`.animeCard()`）、胶囊选中芯片、底部 `regularMaterial` 胶囊 TabBar（首页 / 收藏 / 历史 / 设置）、中文界面。

---

## 接口（由 `Comic City.py` 移植）

| 项目 | 值 |
| --- | --- |
| API 基址 | `https://bkbfdm.cenmo.fun` |
| appid / x-version | `4150439554430627` / `2024-09-24` |
| 请求头 `authentication` | AES-256-CBC(`0.1.0-<ms ts>-3-1.0.0-win32` 的 base64)，PKCS7 |
| 响应外层 | `"RSA.AES"`：RSA-2048 裸模幂（c^D mod N）解出 16 字节会话 key，AES-128-CBC（iv = key 反转）解正文，`code == 20000` |
| 播放接口 | `http://jxbfdm.cenmo.fun/?md5=`，`X-Goepp-Client-Auth / Proof / Probe / Check` 三头链式签名（MD5 + 时间戳 + nonce） |
| 播放地址 | `playAddr[].addr` / `m3u8FileDomain` 用 AES-128-CBC（key = `J5jQnzGVRfCe4CUk`，iv = `UY9kxQEtk8Dn08Kr`）解密后拼接，替换 `play.ddmm` / `new.ddmm` 域名为 `m3bkbfdm.hzhcbkj.cn` |

Swift 侧实现要点：

- `AnimeCrypto.swift`：2048 位定长大数 + Montgomery CIOS 乘法实现快速 `modPow`；CommonCrypto 的 AES-CBC 与 MD5
- `AnimeAPI.swift`：接口客户端、画质探测与缓存、`buildSources` / `resolvePlayURL`
- `AnimeSessionDelegate`：目标站点证书域名不匹配，等价 `requests verify=False` 放行

### 已还原接口

```
GET /pc/channel?top-level=true        分类列表（含 types / areas / years）
GET /pc/video/list                    列表（channel / page / limit / type / area / year / sort）
GET /pc/video/search                  搜索（key / page / limit）
GET /pc/video/detail?id=              详情（parts: play / play_zh / part[]）
GET /pc/video/play?id=&play=&part=    单集播放令牌
GET jxbfdm.cenmo.fun/?md5=            播放地址列表（含 desc / vcodec / format）
```

---

## 项目结构

```
AnimeRepublic/
├── AnimeRepublic.xcodeproj/
├── AnimeRepublic/
│   ├── AnimeRepublicApp.swift     入口
│   ├── AnimeRootView.swift        四个 Tab + 底部胶囊 TabBar
│   ├── AnimeHomeView.swift        首页（频道 / 筛选 / 网格） + 搜索页 + 卡片
│   ├── AnimeDetailView.swift      详情（线路 / 画质 / 选集 / 简介 / 收藏）
│   ├── AnimePlayerView.swift      播放器页面 + 视图模型 + 可拖动进度条
│   ├── AnimeLibraryViews.swift    收藏 / 历史 / 设置
│   ├── AnimeStore.swift           收藏与历史持久化（UserDefaults + Codable）
│   ├── AnimeTheme.swift           配色、背景、卡片、按钮、图片缓存、Toast
│   ├── AnimeAPI.swift             接口协议、模型、缓存、播放地址解析
│   ├── AnimeCrypto.swift          Big2048 + Montgomery powMod + AES/MD5
│   ├── Info.plist                 显示名、ATS、横竖屏
│   └── Assets.xcassets            1024 图标（RGB 无 alpha）、强调色
├── tools/
│   ├── gen_pbxproj.js             扫描 .swift 生成工程
│   ├── make_icon.js               生成 1024 图标
│   ├── dsh_iterate.js             推 GitHub 并轮询构建
│   ├── dsh_fetch_ipa.js           下载 CI 产物
│   └── pack_kit.js                打快照 zip
├── build.sh                       一条命令出未签名 IPA
└── .github/workflows/build-anime.yml
```

---

## 构建

### 本地（macOS + Xcode 15/16）

```bash
chmod +x build.sh
./build.sh
# 产物：AnimeRepublic-unsigned.ipa
```

### GitHub Actions（无需 Mac）

push 到 main 或手动触发 `build-anime` workflow → Artifacts 下载 `AnimeRepublic-unsigned-ipa`。

### 安装未签名 IPA

Sideloadly（Win/Mac）/ AltStore / SideStore 输入自己的 Apple ID 签名后安装（免费账号 7 天有效，重签保留 App 内收藏与历史）。

---

## 免责声明

本应用为第三方开源客户端，所有影片信息、播放地址均由第三方接口提供，本应用不存储、不分发任何视频内容。影片版权归原作者及版权方所有，仅供个人学习与交流使用，请勿用于任何商业用途。

## License

MIT
