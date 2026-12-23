# 高像素图片处理示例

## 简介

本示例展示了如何在C/C++侧正确处理高像素（如2亿像素）图片。高像素图片具有更高的图像分辨率，放大查看时细节更清晰，但文件体积、解码内存、渲染内存、网络传输成本和处理耗时也更高。应用在上传、分享、备份、编辑、预览和大图浏览等场景处理高像素图片时，应先确认业务是否需要原始分辨率，再选择获取高像素原图、降采样解码、区域解码或像素格式转换等方案。本示例通过Native API获取图片真实MIME类型并判断图片是否为高像素图，帮助开发者以最终获取到的文件为准进行后续处理。

本示例使用的核心包包括：
- [@kit.MediaLibraryKit](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/media/medialibrary/Readme-CN.md) - 提供媒体资源管理能力
- [@kit.ImageKit](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/media/image/Readme-CN.md) - 提供ImageSource Native API用于获取图片信息
- [@kit.AbilityKit](https://gitcode.com/openharmony/docs/blob/master/zh-cn/application-dev/application-models/Readme-CN.md) - 提供应用能力相关支持

## 使用说明

1. 开发前需要在module.json5中申请ohos.permission.READ_IMAGEVIDEO权限；
2. 在CMake脚本中链接依赖中添加`libimage_source.so`和`libimage_common.so`动态库；
3. 在代码中包含必要的头文件：image_source_native.h和image_common.h；
4. 通过fd创建ImageSource实例，获取图片真实的MIME类型，避免依赖URI后缀判断图片格式；
5. 读取图片真实宽高，按`width * height >= 100000000`判断图片是否为高像素图。

## 工程目录
```
entry/src/main/cpp/
├─CMakeLists.txt                         # CMake构建配置文件
├─types/libentry/
│  └─Index.d.ts                          # TypeScript类型定义
├─napi_init.cpp                          # 获取图片MIME类型的Native实现
└─check_high_resolution_image.cpp        # 判断高像素图片的Native实现
entry/src/main/ets/
├─entryability
│  └─EntryAbility.ets                    # 应用入口
├─entrybackupability
│  └─EntryBackupAbility.ets              # 备份能力
├─requestmediaassetsability
│  └─RequestMediaAssetsAbility.ets       # 请求媒体资源能力
└─pages
   └─Index.ets                           # 主界面
```

## 具体实现

### 1. 链接动态库

在CMake脚本中链接图片解码相关动态库，源码参考：[CMakeLists.txt](entry/src/main/cpp/CMakeLists.txt)

- 添加动态库链接：在CMakeLists.txt中使用target_link_libraries链接libimage_source.so和libimage_common.so；
- 配置头文件路径：确保包含必要的头文件搜索路径；
- 编译Native模块：使用CMake构建系统编译Native代码。

### 2. 获取图片真实MIME类型

通过文件描述符获取图片真实的MIME类型，避免依赖URI后缀或文件名判断图片格式，源码参考：[napi_init.cpp](entry/src/main/cpp/napi_init.cpp)

- 包含头文件：引入image_source_native.h和image_common.h；
- 创建ImageSource：调用OH_ImageSourceNative_CreateFromFd()通过fd创建ImageSource实例；
- 获取图片信息：调用OH_ImageSourceInfo_Create()和OH_ImageSourceNative_GetImageInfo()获取图片信息；
- 读取MIME类型：调用OH_ImageSourceInfo_GetMimeType()获取真实的MIME类型；
- 资源释放：使用完成后及时调用OH_ImageSourceInfo_Release()和OH_ImageSourceNative_Release()释放资源。

### 3. 判断图片是否为高像素图

通过图片宽高计算像素总数，结合阈值判断图片是否属于高像素图片，源码参考：[check_high_resolution_image.cpp](entry/src/main/cpp/check_high_resolution_image.cpp)

- 定义判断阈值：以`width * height >= 100000000`（1亿像素）作为高像素图片判断条件；
- 创建ImageSource：调用OH_ImageSourceNative_CreateFromFd()通过fd创建ImageSource实例；
- 获取图片宽高：调用OH_ImageSourceInfo_GetWidth()和OH_ImageSourceInfo_GetHeight()获取图片真实宽高；
- 计算像素总数：将宽高相乘得到像素总数，与阈值比较判断是否为高像素图；
- 资源释放：判断完成后及时释放ImageSource和ImageInfo，避免内存占用。

## 相关权限

- ohos.permission.READ_IMAGEVIDEO - 读取媒体资源时需要

## 依赖

无

## 约束与限制

1. 本示例仅支持标准系统上运行；
2. 本示例支持API23版本SDK，版本号：6.1.0.23；
3. 本示例需要使用DevEco Studio 6.0.0 Canary1（构建版本：6.0.0.63，构建于2025年10月30日）及以上版本才可编译运行。

## 下载

如需单独下载本工程，执行如下命令：
```
git init
git config core.sparsecheckout true
echo code/DocsSample/MediaLibraryKit/HighResolutionImageCppSample/ > .git/info/sparse-checkout
git remote add origin https://gitcode.com/openharmony/applications_app_samples.git
git pull origin master
```
