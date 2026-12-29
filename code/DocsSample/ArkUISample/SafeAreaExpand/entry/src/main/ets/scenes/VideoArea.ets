/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

// [Start safe_area_expand_video_area]
// 让视频画面延伸至上下避让区域，播放按钮和进度文字继续按安全区域布局。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
// 视频与预览图位于resources/rawfile/coast.mp4和resources/base/media/coast.svg，单独编译请复制或替换为本地资源。
@Entry
@Component
struct VideoArea {
  @State playing: boolean = false;
  @State elapsed: number = 0;
  private player: VideoController = new VideoController();

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Video({ src: $rawfile('coast.mp4'), previewUri: $r('app.media.coast'), controller: this.player })
        .width(LayoutPolicy.matchParent)
        .height(LayoutPolicy.matchParent)
        .objectFit(ImageFit.Cover)
        .muted(true)
        .loop(true)
        .controls(false)
        // 只延伸Video的布局范围，作为兄弟节点的播放控制区继续避让。
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM],
          [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
        .onStart(() => {
          this.playing = true;
        })
        .onPause(() => {
          this.playing = false;
        })
        // PlaybackInfo.time的单位为秒（s）。
        .onUpdate((event) => {
          this.elapsed = event?.time ?? 0;
        })

      Row({ space: 12 }) {
        Text($r('app.string.video_time', Math.floor(this.elapsed)))
          .fontColor('#17364A')
          .id('playback-time')
        Button(this.playing ? $r('app.string.video_pause') : $r('app.string.video_play'))
          .id('playback-toggle')
          .onClick(() => {
            if (this.playing) {
              this.player.pause();
            } else {
              this.player.start();
            }
          })
      }
      .padding(12)
      .backgroundColor('#EDF8FA')
      .borderRadius(12)
      .margin({ bottom: 16 })
    }
    .width('100%')
    .height('100%')
  }
}
// [End safe_area_expand_video_area]
