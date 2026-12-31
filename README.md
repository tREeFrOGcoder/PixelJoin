# PixelJoin · 原像拼图

iPhone 上的本地拼图工具。选照片、挑布局、长按拖换，导出无损 PNG 或更小的 JPEG。无需账户，无水印。

A native SwiftUI collage editor for iPhone. Match widths or heights automatically, keep original pixel sizes, or preview 11 creative layouts. Drag photos to swap positions. Export a lossless PNG or choose a smaller JPEG. Processing stays on device. The interface is in Simplified Chinese.

<p align="center">
  <img src="docs/edit.png" alt="网格编辑与导出尺寸" width="30%">
  <img src="docs/templates.png" alt="多张主图模板预览" width="30%">
  <img src="docs/settings.png" alt="画质及默认布局设置" width="30%">
</p>

## 选一种拼法

| 模式 | 适用场景 | 排版规则 |
| --- | --- | --- |
| 高清对齐（默认） | 分辨率不同的照片、长截图 | 竖拼等宽，横拼等高。网格统一格子，保持比例，完整放入。 |
| 原尺寸 | 逐像素比对、截图、像素画 | 每张图按自身像素尺寸排版。不同大小可留白并调整对齐方向。 |
| 双翼、双封 | 两张主图 | 前两张放在左右或上下，中间穿插小图。 |
| 三联、对角 | 多个视觉重点 | 三联突出前三张，对角把大图放在斜对角。 |
| 阶梯、拼墙 | 多张系列照片 | 阶梯依次错位，拼墙用不同行宽组合排满画布。 |
| 主次、画报 | 一张主图配几张细节 | 第一张作为主图，其他图排在侧边或下方。 |
| 错落、胶片、相纸 | 旅行组图、系列照片 | 自动分组，分别使用错位双栏、胶片齿孔和宽底白边。 |

两张竖图分别为 1512 × 2016 和 3024 × 4032 时，零间距竖拼的高清对齐结果是 **3024 × 8064**。原尺寸模式输出 **3024 × 6048**，窄图两侧可以留白。放大小图只能插值，无法恢复拍摄时未记录的细节。

- 点「试试示例」可以先用内置插画体验。在画布或放大预览中长按图片，拖到高亮目标上松手即可交换，拖出画布取消。点缩略图仍可按序号排序或移除。
- 内间距和外边距都按最终导出像素计算，点数值可选常用值。「等距」会同步两者，「独立」可单独调整。模板不叠加隐藏间距。胶片齿孔和相纸白边是图框装饰，间距以框边为准。错位、居中或不同宽高比产生的留白属于构图。
- 点「模板」直接比较当前照片的排版。自动底色会跟随模板变化，也可手动选透明、白、黑、暖沙或薄荷。
- 导出后选择「保存到相册」「存到文件」或分享。某些相册或聊天软件会限制超长图片或转码，建议用「存到文件」保留 PNG。关闭结果页前请先保存。

## 画质和体积

点齿轮或编辑页的格式按钮。画质、吸附和默认排版只保存在本机。新排版可以直接套用，也可以等下次选图再用。导出前显示最终尺寸，生成后显示实际文件大小。

| 档位 | 格式 | 质量 | 最长边 |
| --- | --- | --- | --- |
| 原质（默认） | PNG | 无损编码 | 131,072 px |
| 均衡 | JPEG | 92% | 8,192 px |
| 小文件 | JPEG | 78% | 4,096 px |
| 自定义 | JPEG | 45% 至 100% | 1,024 至 16,384 px 可选 |

JPEG 会将透明区域合成到白色背景，另选实色时使用所选底色。JPEG 的总像素上限为 4,800 万，超过限制会尝试等比缩小并提示，包括选择原尺寸排版时。文件体积取决于照片内容。质量设为 100% 的 JPEG 仍采用有损编码。

## 清晰度与限制

预览使用缩略图。导出从系统交付的图像文件重新解码，处理八种 EXIF 方向，并按整数像素排版。需要缩放时直接从原图进行一次高质量绘制。每行拼图分批暂存，输出用系统 zlib 逐扫描行写入 PNG，不需要创建一整张超大画布。

PNG 无损编码保存的是合成后的 **8 位 SDR** 像素。检测到 P3 描述文件时输出 Display P3，否则使用 sRGB。缩放、混合色域、位深转换、透明度取整和实色底合成都可能改变色值。使用静态画面，不保留实况视频、动画、RAW 原始数据、HDR 增益图、GPS 或相机元数据。

一次最多 30 张，单张输入和单个渲染区域各限 6,400 万像素、单边 65,535 px。PNG 画布上限为 2.56 亿像素、单边 131,072 px。高清对齐与模板超过上限会尝试缩小并提示。原尺寸 PNG 超限时停止导出。大图需要临时磁盘空间，实际能处理的尺寸受设备内存、剩余空间和解码器限制。

## 隐私

- 使用 [Apple 系统照片选择器](https://developer.apple.com/documentation/photokit/selecting-photos-and-videos-in-ios) 或「文件」导入。只在点保存到相册时请求 [仅添加权限](https://developer.apple.com/documentation/photos/phaccesslevel/addonly)。
- 没有服务器、广告、统计 SDK、第三方软件包或应用内上传逻辑。系统可能为所选内容下载 iCloud 文件。系统照片同步、文件提供商与分享目标由用户和系统控制。
- 只处理应用临时目录里的副本。移除、清空或下次启动会清理临时输入。拼图不自动保存草稿，升级或退出前请导出。源文件不会被编辑或删除。

## 从源码安装

需要 Mac、Xcode 16 或更新版本以及 iOS 17 或更新版本。Xcode 还需支持手机当前的 iOS 版本。

1. 打开 `PixelJoin.xcodeproj`，选择 `PixelJoin` scheme。在 Xcode 的 Apple Accounts 中登录自己的 Apple 账户。
2. 在应用 target 的 Signing & Capabilities 中选择自己的 Team，启用自动签名，将 Bundle Identifier 改成自己的唯一标识。
3. 连接已配对的 iPhone，按系统提示启用开发者模式，选择手机并运行。也可以直接选择模拟器体验。

已在本机配置开发证书后，可在仓库根目录运行安装脚本。其他开发者请把示例标识改成自己的，并在之后的安装中继续使用同一个标识。

```sh
PIXELJOIN_BUNDLE_ID=io.example.yourname.PixelJoin ./install.sh
```

脚本只构建、校验签名并安装到一台已配对的设备。可指定 `DEVELOPMENT_TEAM`、`DEVICE_ID`，加 `--build-only` 只构建。它不注册定时任务，不删除其他描述文件。使用 [Apple Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account/) 时，描述文件有效期为 7 天。Xcode 可能复用仍有效的描述文件，到期后重新构建安装，核对脚本打印的新到期时间。

## 验证与开发

```sh
# 在 macOS 上运行合成图测试，包含双 8064 × 6048 的大图用例
PIXELJOIN_LARGE=1 swift test -c release

# 在已安装的 iPhone 模拟器上运行 UI 测试，按需更换设备名
xcodebuild test -project PixelJoin.xcodeproj -scheme PixelJoin \
  -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO
```

`App/Engine` 包含排版、图像解码和 PNG 写入代码。`Tests` 检查像素、色彩、方向、布局、拖动定位、实测内外间距、编码格式、容量上限及失败后的清理。`UITests` 仅在模拟器上使用内置示例。图标与示例插画由 `swift Tools/Artwork.swift` 绘制。

[MIT License](LICENSE)
