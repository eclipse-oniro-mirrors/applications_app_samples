# 支持合一动态照片流转示例工程测试用例归档

## 用例表

| 测试功能 | 预置条件 | 输入 | 预期输出 | 是否自动 | 测试结果 |
| -------- | -------- | ---- | -------- | -------- | -------- |
| 主界面展示 5 个场景入口 | 编译 sample 工程并安装 sample app | 1. 打开 sample 应用，进入主界面 | 界面展示 "1. isSingleFileMovingPhoto"、"2. unpackingSingleFileMovingPhoto"、"3. packingSingleFileMovingPhoto"、"4. getVideoOffset"、"5. Save to Media Library (addResource)" 5 个 Button | 是 | Pass |
| isSingleFileMovingPhoto | 编译 sample 工程并安装 sample app | 1. 打开 sample 应用，点击 "1. isSingleFileMovingPhoto"；<br>2. 点击 "Prepare Test Files"，等待沙箱素材与合一动态照片准备完成；<br>3. 点击 "example" | 底部文本框显示 3 条用例结果：合一动态照片返回 true，普通 jpeg 返回 false，空 URI 返回错误码 23800151；末尾显示 "PASS: isSingleFileMovingPhoto" | 是 | Pass |
| unpackingSingleFileMovingPhoto | 编译 sample 工程并安装 sample app | 1. 打开 sample 应用，点击 "2. unpackingSingleFileMovingPhoto"；<br>2. 点击 "Prepare Test Files"；<br>3. 点击 "example" | 底部文本框显示拆分包返回的路径数组，长度为 2，图片与视频文件均存在且大小大于 0；普通 jpeg 返回错误码 23800109，空 URI 返回 23800151；末尾显示 "PASS: unpackingSingleFileMovingPhoto" | 是 | Pass |
| packingSingleFileMovingPhoto | 编译 sample 工程并安装 sample app | 1. 打开 sample 应用，点击 "3. packingSingleFileMovingPhoto"；<br>2. 点击 "Prepare Test Files"；<br>3. 点击 "example" | 底部文本框显示生成的合一动态照片路径，文件存在且大小大于源图片大小；视频入参传入 jpeg 与输出目录为空时返回错误码 23800151；末尾显示 "PASS: packingSingleFileMovingPhoto" | 是 | Pass |
| getVideoOffset | 编译 sample 工程并安装 sample app | 1. 打开 sample 应用，点击 "4. getVideoOffset"；<br>2. 点击 "Prepare Test Files"；<br>3. 点击 "example" | 底部文本框显示视频数据的字节偏移量（大于 0），并输出合一动态照片与源图片的大小；普通 jpeg 返回错误码 23800109，空 URI 返回 23800151；末尾显示 "PASS: getVideoOffset" | 是 | Pass |
| 保存合一动态照片的前置准备 | 编译 sample 工程并安装 sample app | 1. 打开 sample 应用，点击 "5. Save to Media Library (addResource)"；<br>2. 点击 "Prepare Test Files" | 底部文本框显示 "Single file moving photo:" 及应用沙箱 fileUri | 是 | Pass |
| addResource(PRIVATE_MOVING_PHOTO_RESOURCE) + applyChanges | 1. 编译 sample 工程并安装 sample app；<br>2. 完成上一行的前置准备 | 1. 点击安全控件 "保存图片"；<br>2. 在弹出的 "安全保存图片和视频" 对话框中点击 "允许" | 底部文本框显示 "addResource(PRIVATE_MOVING_PHOTO_RESOURCE) succeeded."、输入的沙箱 fileUri、新建资产的媒体库 URI，末尾显示 "PASS: applyChanges with PRIVATE_MOVING_PHOTO_RESOURCE"；进入图库可查看新建资产 | 否 | Pass |
