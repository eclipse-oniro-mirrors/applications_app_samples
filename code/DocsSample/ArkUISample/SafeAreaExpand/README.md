# Safe Area Expand

[中文](README_zh.md)

## Overview

This Stage-model ArkTS sample shows how to extend a background, component layout, or scrolling content into an avoidance area while keeping controls usable. See the [ArkUI safe area reference](https://gitcode.com/openharmony/docs/blob/master/en/application-dev/reference/apis-arkui/arkui-ts/ts-universal-attributes-expand-safe-area.md).

## Preview

| Index | Chat clipping | Dynamic inset |
| --- | --- | --- |
| <img src="screenshots/overview.jpeg" width="200" alt="Index"> | <img src="screenshots/scroll_clipping.jpeg" width="200" alt="Chat clipping"> | <img src="screenshots/dynamic_inset.jpeg" width="200" alt="Dynamic inset"> |

## Run the sample

- Build and install the `default` product. The index opens the ten public scenes, including background, video, layout, tabs, chat, split layout, and rotation.
- Start `StrategyAbility` from a cold process with the `strategy` launch parameter set to `on` or `off`. See the launch settings in the [Chinese README](README_zh.md#使用说明).
- Build the `system` product with the OpenHarmony system SDK and install it using a system application profile. Toggle the bottom action area to see the scroll viewport resize.

## Source and verification

The project needs OpenHarmony API 26.1.0 and a compatible version of DevEco Studio. The `default` product uses public APIs. The `system` product also needs the `safeAreaInset` system API. The apps use bundled images and video generated for this sample. The [video generation source](media_source/generate_coast_video.py) uses Pillow and imageio-ffmpeg.

Each scene exposes a named source region for the companion guide. The [test report](ohosTest.md) covers both products and their UI automation. See the [download instructions](README_zh.md#下载) to fetch the sample directory and its Git LFS media.
