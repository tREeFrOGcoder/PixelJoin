# PixelJoin · 原像拼图

iPhone 上的本地拼图工具。选照片、挑布局、长按拖换，选择 PNG、HEIC 或 JPEG，比较成片的真实体积与像素细节。无需账户，无水印。

A native SwiftUI collage editor for iPhone. Match widths or heights automatically, keep original pixel sizes, or choose from 19 creative layouts. Drag photos to swap positions. Compare the actual PNG, HEIC and JPEG files at 100% to 400% magnification. Processing stays on device. The interface is in Simplified Chinese.

<p align="center">
  <img src="docs/templates.png" alt="新设计款实时预览" width="30%">
  <img src="docs/comparison.png" alt="三种文件的实际大小和原像素对照" width="30%">
  <img src="docs/settings.png" alt="画质及默认布局设置" width="30%">
</p>

## 设计款

![七张内置示例图的八种构图](docs/designs.png)

上排从左至右是杂志封面、蓝调手账、海岛邮局、宽银幕。下排是星轨、日光拱廊、斜切、剪纸花园。示例用四幅内置插画重复排成七张。

- 选择「模板 → 设计款」。切换 4∶5、1∶1 和 9∶16 时会重新排版。长按大图、圆形和倾斜的相纸都能换位。
- 「铺满裁切」以照片中心取景。「整图」完整放入照片，同时取消异形裁切和旋转。可单独开关文字和更换底色。
- 标题、纸边、胶带、邮戳、星轨等由程序绘制。画幅内的装帧使用独立设计，常规内间距在这里不生效。外框按像素加在画幅以外，可设为 0。为控制图形绘制的内存开销，设计款总面积最多 3,600 万像素。

## 全图布局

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
- 导出后选择「保存到相册」「存到文件」或分享。某些相册或聊天软件会限制超长图片或转码，建议用「存到文件」保留原导出文件。关闭结果页前请先保存。

## 画质和体积

点齿轮或编辑页的格式按钮。画质、吸附和默认排版只保存在本机。新排版可以直接套用，也可以等下次选图再用。导出前显示最终尺寸。导出后点击另一种格式，即可从同一组输入重新生成，并查看实际文件大小、是否缩图与体积差异。点图在该处放大，拖动可检查其他区域。100% 对应一个输出像素占一个屏幕物理像素。切换格式时保留取景位置。

| 档位 | 格式 | 质量 | 最长边 |
| --- | --- | --- | --- |
| 原质（默认） | PNG | 无损编码 | 131,072 px |
| 精细 | HEIC | 95% | 16,384 px |
| 均衡 | JPEG | 92% | 8,192 px |
| 小文件 | JPEG | 78% | 4,096 px |
| 自定义 | HEIC 或 JPEG | 45% 至 100% | 1,024 至 16,384 px 可选 |

HEIC 和 JPEG 会将透明区域合成到白色背景，另选实色时使用所选底色。两者的总像素上限为 4,800 万，超过限制会尝试等比缩小并提示，包括选择原尺寸排版时。百分比表示编码器的质量参数，即使 100% 也属于有损编码。结果页默认对照组为 PNG、HEIC 95 和 JPEG 95，第一次生成的格式保留原来的设置。比较不会修改下次导出偏好。

### 七张图的同尺寸实测

在 macOS 上运行下方合成图测试，使用七张带渐变、噪点及细纹的 1728 × 2304 Display P3 图像，竖拼后均为 **1728 × 16128**。体积差异只来自编码。表中 MB 按十进制计算。亮度 PSNR 以 PNG 为参考值，数值越高表示亮度误差越小。

| 输出 | 实际字节 | 文件大小 | 亮度 PSNR |
| --- | ---: | ---: | ---: |
| PNG | 60,586,562 | 60.59 MB | 参考 |
| HEIC 95 | 18,555,873 | 18.56 MB | 51.52 dB |
| JPEG 95 | 13,646,625 | 13.65 MB | 44.37 dB |

测试用例在 [SevenPhotoTests.swift](Tests/SevenPhotoTests.swift)。图像内容、编码器和设备都会影响结果。照片、文字截图和插画的最佳选择可能不同，建议查看成片的 100% 细节。

## 清晰度与限制

- 从「照片」或「文件」选择系统支持的 HEIC、相机 JPG、PNG 等静态图。需要直接显影 DNG 时，建议从「文件」选择原始文件。可识别的 DNG / RAW 通过系统 Core Image RAW 解码器显影，应用相机裁切和方向，无法完整显影会报错。系统选择器也可能交付已处理的静态图。
- 编辑预览用缩略图，导出重新读取原文件。支持八种 EXIF 方向。全图布局逐行分批暂存，PNG 通过系统 zlib 逐扫描行写入。结果页直接读取成片，超过 3,600 万像素的 PNG 逐行解码取样。比较多个格式需要额外临时空间，关闭结果页会移除这些临时成片。
- 输出为 **8 位 SDR**。DNG 和识别到的 Display P3、Adobe RGB 等广色域输入会使用 Display P3 画布，其他输入使用 sRGB。PNG 无损保存合成后的像素。RAW 显影、缩放、裁切、混合色域、透明度取整和位深转换都可能改变显示效果。拼图不保留实况视频、动画、RAW 原始数据、HDR 增益图、GPS 或相机元数据。
- 一次最多 30 张，单张输入与单块渲染区域各限 6,400 万像素、单边 65,535 px。全图布局的 PNG 最多 2.56 亿像素、单边 131,072 px。高清对齐与模板超过上限会缩小并提示。原尺寸 PNG 超限时停止导出。实际容量还受设备内存、磁盘空间和解码器限制。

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
