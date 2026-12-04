# 高像素图片处理示例

## 简介

介绍高像素（如2亿像素）图片的处理原则与常见问题，涵盖上传、分享、备份等场景下的降采样解码、区域解码、像素格式选择、内存管理及声明高像素原图处理能力的方法。

## 使用说明

1. 开发前需要在module.json5中申请ohos.permission.READ_IMAGEVIDEO权限；
2. 在CMake脚本中链接依赖中添加`libimage_source.so`和`libimage_common.so`o动态库；
3. 在代码中包含必要的头文件：image_source_native.h和image_common.h。

## 工程目录

```
entry/src/main/cpp/
├─CMakeLists.txt                         # CMake构建配置文件
├─types/libentry/
│  └─Index.d.ts                          # TypeScript类型定义
└─napi_init.cpp                          # Native C++实现代码
entry/src/main/ets/
├─entryability
│  └─EntryAbility.ets                    # 应用入口
├─entrybackupability
│  └─EntryBackupAbility.ets              # 备份能力
└─pages
   └─Index.ets                           # 主界面
```