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

import voipAudio from 'libentry.so';

const PLAYBACK_CAPTURE_SYSCAP: string = 'SystemCapability.Multimedia.Audio.PlaybackCapture';
const RESULT_SUCCESS: number = 0;

@Entry
@Component
struct VoipPlaybackTest {
  @State runningResult: string = '暂无运行结果';

  aboutToDisappear(): void {
    voipAudio.releaseVoip();
  }

  private showTip(title: string, message: string): void {
    this.getUIContext().showAlertDialog({
      title: title,
      message: message,
      confirm: {
        value: '确定',
        action: (): void => {}
      }
    });
  }

  private play(privacyShared: boolean): void {
    const capabilitySupported: boolean = !privacyShared || canIUse(PLAYBACK_CAPTURE_SYSCAP);
    let result = voipAudio.playVoip(privacyShared && capabilitySupported);
    if (result.code === RESULT_SUCCESS) {
      if (privacyShared && (!capabilitySupported || !result.privacyApplied)) {
        this.runningResult = 'AudioPrivacyType(PRIVACY_TYPE_SHARED)设置失败，已按默认隐私策略播放，重复播放蜂鸣声';
      } else if (privacyShared) {
        this.runningResult = 'share播放已启动，AudioPrivacyType=PRIVACY_TYPE_SHARED，重复播放蜂鸣声';
      } else {
        this.runningResult = '通常播放已启动，重复播放蜂鸣声';
      }
      return;
    }
    this.runningResult = `启动播放失败，错误码：${result.code}`;
    this.showTip('提示', `启动播放失败，错误码：${result.code}`);
  }

  private releasePlay(): void {
    let result: number = voipAudio.releaseVoip();
    if (result === RESULT_SUCCESS) {
      this.runningResult = '已释放播放资源';
    } else {
      this.runningResult = `释放播放资源失败，错误码：${result}`;
    }
  }

  private checkCapability(): void {
    const syscapSupported: boolean = canIUse(PLAYBACK_CAPTURE_SYSCAP);
    // 根据Native侧设置PRIVACY_TYPE_SHARED的结果判断系统是否支持该隐私类型。
    const privacySupported: boolean = syscapSupported && voipAudio.checkSharedPrivacySupported();
    const message: string = `SystemCapability.Multimedia.Audio.PlaybackCapture：${syscapSupported ? '支持' : '不支持'}\n` +
      `AudioPrivacyType(PRIVACY_TYPE_SHARED) 设置：${privacySupported ? '支持' : '不支持'}`;
    this.runningResult = `PlaybackCapture 能力：${syscapSupported ? '支持' : '不支持'}，` +
      `AudioPrivacyType 设置：${privacySupported ? '支持' : '不支持'}`;
    this.showTip('检查能力', message);
  }

  build(): void {
    Column() {
      Text('测试voip投播')
        .id('voip_back')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 12 })
        .onClick((e: ClickEvent) => {
          this.getUIContext().getRouter().back();
        })

      Column() {
        Text('运行结果')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .margin({ bottom: 8 })
        Text(this.runningResult)
          .fontSize(12)
          .fontColor('#007DFF')
          .width('100%')
          .padding(10)
          .backgroundColor('#F0F0F0')
          .borderRadius(8)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .margin({ bottom: 20 })

      Row() {
        Button() {
          Text('通常播放').fontSize(15).fontColor(Color.White)
        }
        .id('voip_play_normal')
        .layoutWeight(1)
        .height(40)
        .onClick((): void => this.play(false))

        Button() {
          Text('share播放').fontSize(15).fontColor(Color.White)
        }
        .id('voip_play_shared')
        .layoutWeight(1)
        .height(40)
        .margin({ left: 12 })
        .onClick((): void => this.play(true))
      }
      .width('100%')
      .margin({ bottom: 12 })

      Row() {
        Button() {
          Text('释放播放').fontSize(15).fontColor(Color.White)
        }
        .id('voip_release')
        .layoutWeight(1)
        .height(40)
        .onClick((): void => this.releasePlay())

        Button() {
          Text('检查能力').fontSize(15).fontColor(Color.White)
        }
        .id('voip_check_capability')
        .layoutWeight(1)
        .height(40)
        .margin({ left: 12 })
        .onClick((): void => this.checkCapability())
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .backgroundColor('#F1F3F5')
  }
}