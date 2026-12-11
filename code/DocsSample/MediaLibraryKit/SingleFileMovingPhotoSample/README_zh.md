# 支持合一动态照片流转示例

## 简介

本示例围绕合一动态照片单文件的处理流程组织：在应用沙箱内将图片与视频合并生成合一动态照片，判断文件是否为合一动态照片，按需拆分或读取视频偏移量，以及通过addResource与applyChanges保存为媒体库资产，覆盖单文件的生成、识别、解析与入库。

本示例验证 [SingleFileMovingPhotoUtil](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-media-library-kit/arkts-apis-photoAccessHelper-SingleFileMovingPhotoUtil.md) 提供的 4 个静态接口，并演示如何使用 [MediaAssetChangeRequest.addResource](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-media-library-kit/arkts-apis-photoAccessHelper-MediaAssetChangeRequest.md#addresource11) 将应用沙箱中的合一动态照片保存为媒体库资产。合一动态照片将图片数据和视频数据依次拼接在同一个文件中，视频数据位于图片数据之后，相比图片、视频分别保存的双文件形式，更便于传输、备份和分享。

本示例覆盖的接口：

| 接口 | 返回值 | 测试场景 |
| ---- | ------ | -------- |
| isSingleFileMovingPhoto(uri: string) | boolean | 判断合一动态照片、普通图片，以及无效 URI 的错误码 23800151 |
| unpackingSingleFileMovingPhoto(singleFileMovingPhotoUri, outImageParentFolder, outVideoParentFolder) | string[] | 拆分为一张图片和一个视频，以及文件格式错误 23800109、参数错误 23800151 |
| packingSingleFileMovingPhoto(imageUri, videoUri, outParentFolder) | string | 将 jpeg 和 mp4 合并为合一动态照片，以及格式不符、输出目录为空的错误码 23800151 |
| getVideoOffset(singleFileMovingPhotoUri) | number | 获取视频数据的字节偏移，以及文件格式错误 23800109、参数错误 23800151 |
| addResource(ResourceType.PRIVATE_MOVING_PHOTO_RESOURCE, fileUri) + PhotoAccessHelper.applyChanges | void / Promise\<void\> | 从应用沙箱 fileUri 指定合一动态照片，创建资产变更请求并提交到媒体库 |

其中 `PRIVATE_MOVING_PHOTO_RESOURCE` 为 [ResourceType](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-media-library-kit/arkts-apis-photoAccessHelper-e.md#resourcetype11) 枚举值 4，表示私有动态照片资源，起始版本 26.1.0。

本示例使用的核心包包括：

- [@kit.MediaLibraryKit](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/media/medialibrary/Readme-CN.md) - 提供 SingleFileMovingPhotoUtil、MediaAssetChangeRequest、PhotoAccessHelper 接口
- [@kit.AbilityKit](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/application-models/Readme-CN.md) - 提供 UIAbilityContext，用于获取应用沙箱路径
- [@kit.CoreFileKit](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/file-management/Readme-CN.md) - 提供 fileIo、fileUri 能力，用于准备测试文件与生成 fileUri
- [@kit.BasicServicesKit](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-basic-services-kit/js-apis-base.md) - 提供 BusinessError，用于读取错误码
- [@kit.PerformanceAnalysisKit](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-performance-analysis-kit/Readme-CN.md) - 提供 hilog 日志能力
- [@ohos/hypium](https://gitcode.com/openharmony/testfwk_arkxtest) 与 [@ohos.UiTest](https://gitcode.com/openharmony/testfwk_arkxtest) - 提供 UI 自动化用例能力

## 效果预览

| 主界面 | 判断合一动态照片 | 拆分合一动态照片 | 保存合一动态照片 |
| ------ | ----------------------- | ------------------------------ | ---------------- |
| ![image](./assets/images/main_page.jpg) | ![image](./assets/images/is_single_file.jpg) | ![image](./assets/images/unpacking.jpg) | ![image](./assets/images/save_to_media_library.jpg) |

## 使用说明

1. 编译并安装 sample 应用，启动后主界面展示 5 个场景入口；
2. 进入任一场景后，先点击 "Prepare Test Files" 按钮，将 rawfile 中的 `single_file_image.jpg` 与 `single_file_video.mp4` 写入应用沙箱，并创建 images、videos、output 三个输出目录；
3. 除合并场景外，准备过程会调用 packingSingleFileMovingPhoto 生成一个合一动态照片，作为其余场景的输入（合一动态照片只能由该接口生成）；
4. 除保存场景外，其余场景点击 "example" 按钮执行对应接口的示例，底部文本框会输出调用结果、返回对象 URI、文件大小等信息；
5. 第 5 个场景点击安全控件 "保存图片"，在 "安全保存图片和视频" 弹框中点击 "允许"，即通过 addResource 与 applyChanges 把沙箱中的合一动态照片保存为媒体库资产，底部文本框显示输入的 fileUri 与新建资产 URI；
6. 每个场景相互独立，均需先执行步骤 2；
7. UI 自动化用例位于 `entry/src/ohosTest/ets/test/SingleFileMovingPhoto.test.ets`，可验证主界面入口、各接口场景的执行结果和第 5 个场景的前置准备。

## 工程目录

```
entry/src/main/ets/
├─common
│  └─SingleFileTestUtil.ets                       # 测试素材准备、fileUri 转换、错误码格式化
├─entryability
│  └─EntryAbility.ets                             # 应用入口
├─entrybackupability
│  └─EntryBackupAbility.ets                       # 备份能力
└─pages
   ├─Index.ets                                   # 主界面，5 个场景入口
   ├─Scene1.ets                                  # isSingleFileMovingPhoto 测试
   ├─Scene2.ets                                  # unpackingSingleFileMovingPhoto 测试
   ├─Scene3.ets                                  # packingSingleFileMovingPhoto 测试
   ├─Scene4.ets                                  # getVideoOffset 测试
   └─Scene5.ets                                  # addResource + applyChanges 保存资产
entry/src/main/resources/rawfile/
├─single_file_image.jpg                           # 测试图片
└─single_file_video.mp4                           # 测试视频
entry/src/ohosTest/ets/test/
├─SingleFileMovingPhoto.test.ets                  # 5 个场景的 UI 自动化用例
├─Ability.test.ets                               # Ability 测试用例
└─List.test.ets                                   # 测试用例列表
```

## 具体实现

### 1. 判断合一动态照片

使用isSingleFileMovingPhoto判断应用沙箱中的文件是否为合一动态照片，源码参考：[Scene1.ets](entry/src/main/ets/pages/Scene1.ets)

- 准备判断对象：公共方法封装在[SingleFileTestUtil.ets](entry/src/main/ets/common/SingleFileTestUtil.ets)，通过`resourceManager.getRawFileContent`读取rawfile中的图片与视频，经`fileIo.openSync`/`writeSync`写入`context.filesDir`，再调用`packingSingleFileMovingPhoto`生成合一动态照片，并用`fileUri.getUriFromPath`得到其fileUri；
- 调用接口：把fileUri传入`photoAccessHelper.SingleFileMovingPhotoUtil.isSingleFileMovingPhoto`，返回的boolean表示该资产是否为合一动态照片；
- 处理判断结果：在界面输出判断结果；对来源不确定的文件，返回false时按普通图片处理，不继续执行加载、拆分或偏移读取。

### 2. 拆分合一动态照片

使用unpackingSingleFileMovingPhoto把合一动态照片拆分为图片和视频，源码参考：[Scene2.ets](entry/src/main/ets/pages/Scene2.ets)

- 准备输出目录：在`context.filesDir`下创建images、videos目录，通过`fileUri.getUriFromPath`生成两个输出父目录的fileUri；
- 前置判断：拆分前调用`photoAccessHelper.SingleFileMovingPhotoUtil.isSingleFileMovingPhoto`确认fileUri对应的是合一动态照片，返回false时按普通图片处理，不调用拆分接口；
- 调用接口：传入合一动态照片的fileUri和两个输出父目录的fileUri，由接口在对应目录下生成图片和视频文件；
- 使用拆分结果：返回的string[]包含生成文件的路径，通过`new fileUri.FileUri(uri).path`兼容接口返回的路径或URI，再用[fileIo.statSync](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-core-file-kit/js-apis-file-fs.md)读取文件大小，供后续裁剪、转码等单独处理使用。

### 3. 合并合一动态照片

使用packingSingleFileMovingPhoto把图片和视频合并为合一动态照片，源码参考：[Scene3.ets](entry/src/main/ets/pages/Scene3.ets)

- 准备输入资源：调用`resourceManager.getRawFileContent`读取rawfile中的`single_file_image.jpg`与`single_file_video.mp4`，通过`fileIo.openSync`/`writeSync`写入`context.filesDir`；
- 创建输出目录：在`context.filesDir`下创建output目录，并用`fileUri.getUriFromPath`把输入文件和输出目录都转换为fileUri；
- 调用接口：把jpeg、mp4的fileUri及输出父目录的fileUri传给`packingSingleFileMovingPhoto`，接口按"图片数据在前、视频数据在后"的顺序生成合一动态照片并返回其路径；
- 复用生成结果：各场景的"Prepare Test Files"均通过该接口生成所需的合一动态照片，作为其余接口的输入。

### 4. 获取视频偏移量

使用getVideoOffset定位合一动态照片中视频数据的起始位置，源码参考：[Scene4.ets](entry/src/main/ets/pages/Scene4.ets)

- 准备输入URI：用`fileUri.getUriFromPath`把应用沙箱中合一动态照片的路径转换为fileUri；若拿到的是URI，可通过`new fileUri.FileUri(uri).path`转换回沙箱路径；
- 前置判断：读取偏移前调用`photoAccessHelper.SingleFileMovingPhotoUtil.isSingleFileMovingPhoto`确认fileUri对应的是合一动态照片，返回false时按普通图片处理，不调用偏移读取接口；
- 调用接口：把该fileUri传给`photoAccessHelper.SingleFileMovingPhotoUtil.getVideoOffset`，得到视频数据的字节偏移；
- 结合文件大小：通过`fileIo.statSync`读取源图片与合一动态照片的大小，便于确认视频数据位于图片数据之后；应用可从该偏移量开始读取视频数据；
- 注意：该接口只处理应用沙箱内的文件URI，不接受媒体库URI。

### 5. 通过 addResource 与 applyChanges 保存合一动态照片

使用MediaAssetChangeRequest创建资产变更请求，从应用沙箱fileUri添加私有动态照片资源，并通过PhotoAccessHelper.applyChanges提交到媒体库，源码参考：[Scene5.ets](entry/src/main/ets/pages/Scene5.ets)

- 前置准备：调用 `packingSingleFileMovingPhoto` 在应用沙箱生成合一动态照片，并用 `fileUri.getUriFromPath` 得到该应用文件的 fileUri，例如 `file://com.example.singlefilemovingphotosample/data/storage/el2/base/haps/entry/files/output/xxx.jpg`；
- 通过 SaveButton 安全控件获得临时写权限（无需在 module.json5 中声明受限权限），在 `SaveButtonOnClickResult.SUCCESS` 回调中执行以下步骤：
  1. `photoAccessHelper.getPhotoAccessHelper(context)` 获取 PhotoAccessHelper 实例；
  2. `MediaAssetChangeRequest.createAssetRequest(context, photoAccessHelper.PhotoType.IMAGE, 'jpg', { title: 'single_file_moving_photo' })` 创建图片资产变更请求，使用默认子类型，不设置 `PhotoSubtype.MOVING_PHOTO`（该子类型对应图片+视频双文件动态照片）；
  3. `assetChangeRequest.addResource(photoAccessHelper.ResourceType.PRIVATE_MOVING_PHOTO_RESOURCE, singleFileUri)` 从应用沙箱 fileUri 指定合一动态照片；
  4. `await phAccessHelper.applyChanges(assetChangeRequest)` 提交创建资产的变更请求；
  5. 通过 `assetChangeRequest.getAsset().uri` 输出新建资产的媒体库 URI。
- 若应用本身已具备 `ohos.permission.WRITE_IMAGEVIDEO` 受限权限，可去掉 SaveButton，在 `example` 函数中直接执行步骤 1至5。

## 相关权限

- 除保存场景外，其余场景无需申请权限，接口只处理应用沙箱内可打开的 fileUri；
- 第 5 个场景的 `PhotoAccessHelper.applyChanges` 需要 `ohos.permission.WRITE_IMAGEVIDEO`（受限权限）。本示例通过 SaveButton 安全控件在用户点击时获得临时写权限，因此工程未声明该权限；若改为直接调用 `applyChanges`，需为应用配置该受限权限，参考[保存媒体库资源](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/media/medialibrary/photoAccessHelper-savebutton.md)。

## 依赖

无

## 约束与限制

1. 本示例仅支持标准系统上运行，仅支持 Stage 模型；
2. 4 个 SingleFileMovingPhotoUtil 接口与 `PRIVATE_MOVING_PHOTO_RESOURCE` 均自 API 26.1.0 起支持，工程 targetSdkVersion、compatibleSdkVersion、compileSdkVersion 均配置为 26；
3. 本示例需要使用 DevEco Studio 6.0.0 及以上版本才可编译运行；
4. packingSingleFileMovingPhoto 的图片格式仅支持 jpeg、jpg、heic、heif，视频格式仅支持 mp4；
5. getVideoOffset、isSingleFileMovingPhoto 等接口的入参必须是应用沙箱 fileUri，传入媒体库 URI 会触发错误码 23800151；传入非合一动态照片会触发错误码 23800109；
6. `addResource(type, fileUri)` 的 fileUri 必须指向应用沙箱内的文件，否则触发错误码 13900002；同一个资产变更请求成功添加资源后不支持重复调用该接口；
7. 每次点击 "Prepare Test Files" 都会在 output 目录生成新的合一动态照片，测试时请注意沙箱空间占用。

## 下载

如需单独下载本工程，执行如下命令：
```
git init
git config core.sparsecheckout true
echo code/DocsSample/MediaLibraryKit/SingleFileMovingPhotoSample/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
