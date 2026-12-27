/*
* Copyright (C) 2026 Huawei Device Co., Ltd.
* Licensed under the Apache License, Version 2.0 (the "License");
* you may not use this file except in compliance with the License.
* You may obtain a copy of the License at
*
* http://www.apache.org/licenses/LICENSE-2.0
*
* Unless required by applicable law or agreed to in writing, software
* distributed under the License is distributed on an "AS IS" BASIS,
* WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
* See the License for the specific language governing permissions and
* limitations under the License.
*/

// [Start subscribeCurrentRenderer]
// [Start monitorOutputConnection]
// [Start unsubscribeCurrentRenderer]
import type { audio } from '@kit.AudioKit';
import { BusinessError } from '@kit.BasicServicesKit';

function audioError(operation: string, err: BusinessError): Error {
  return new Error(operation + '，错误码：' + err.code + '，' + err.message);
}

// [StartExclude monitorOutputConnection]
// [StartExclude unsubscribeCurrentRenderer]
async function createRenderer(): Promise<audio.AudioRenderer> {
  if (canIUse('SystemCapability.Multimedia.Audio.Core') &&
    canIUse('SystemCapability.Multimedia.Audio.Renderer')) {
    const audioModule = await import('@ohos.multimedia.audio');
    const options: audio.AudioRendererOptions = {
      streamInfo: {
        samplingRate: audioModule.default.AudioSamplingRate.SAMPLE_RATE_48000,
        channels: audioModule.default.AudioChannel.CHANNEL_2,
        sampleFormat: audioModule.default.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audioModule.default.AudioEncodingType.ENCODING_TYPE_RAW
      },
      rendererInfo: {
        usage: audioModule.default.StreamUsage.STREAM_USAGE_MUSIC,
        rendererFlags: 0
      }
    };
    return audioModule.default.createAudioRenderer(options);
  }
  throw new Error('当前设备不支持音频播放');
}

// [EndExclude monitorOutputConnection]
// [EndExclude unsubscribeCurrentRenderer]
class DeviceMonitor {
  private renderer?: audio.AudioRenderer;
  private routing?: audio.AudioRoutingManager;
  private registered: boolean = false;

  private log: (message: string) => void;

  constructor(log: (message: string) => void) {
    this.log = log;
  }

  // [StartExclude monitorOutputConnection]
  private onOutput = (info: audio.AudioStreamDeviceChangeInfo): void => {
    this.log(`输出设备变化，原因：${info.changeReason}`);
    info.devices.forEach((device: audio.AudioDeviceDescriptor) => {
      this.log(`输出设备 ID：${device.id}，名称：${device.name}`);
    });
  };

  // [StartExclude subscribeCurrentRenderer]
  // [StartExclude unsubscribeCurrentRenderer]
  // [EndExclude monitorOutputConnection]
  private onConnection?: (action: audio.DeviceChangeAction) => void;

  // [StartExclude monitorOutputConnection]
  async switchWithoutSubscription(): Promise<void> {
    // 错误示例：实例A已注册监听，切换到实例B时遗漏了注册。
    await this.close();
    const rendererB = await createRenderer();
    this.renderer = rendererB;
    await this.play(rendererB);
  }

  // [EndExclude subscribeCurrentRenderer]
  // [EndExclude unsubscribeCurrentRenderer]
  private subscribe(renderer: audio.AudioRenderer): void {
    try {
      renderer.on('outputDeviceChangeWithInfo', this.onOutput);
      this.registered = true;
    } catch (err) {
      throw audioError('注册音频流输出设备监听失败', err as BusinessError);
    }
  }

  async playNext(): Promise<void> {
    // 首次播放和切换音频流时都调用此方法。先取消旧实例的监听并释放旧实例。
    await this.close();
    const renderer = await createRenderer();
    this.renderer = renderer;
    this.subscribe(renderer);
    this.log(`注册监听，音频流 ID：${await renderer.getAudioStreamId()}`);
    await this.play(renderer);
  }

  // [StartExclude subscribeCurrentRenderer]
  // [StartExclude unsubscribeCurrentRenderer]
  async listenOnIdleRenderer(): Promise<void> {
    // 错误示例：未启动播放，不能依靠音频流的输出设备变化事件监听耳机插拔。
    const renderer = await createRenderer();
    this.renderer = renderer;
    this.subscribe(renderer);
  }

  // [EndExclude monitorOutputConnection]
  async listenForConnections(): Promise<void> {
    if (!canIUse('SystemCapability.Multimedia.Audio.Core') ||
      !canIUse('SystemCapability.Multimedia.Audio.Device')) {
      throw new Error('当前设备不支持音频设备连接状态监听');
    }
    const audioModule = await import('@ohos.multimedia.audio');
    const routing = audioModule.default.getAudioManager().getRoutingManager();
    const onConnection = (action: audio.DeviceChangeAction): void => {
      const state = action.type === audioModule.default.DeviceChangeType.CONNECT ? '已连接' : '已断开';
      action.deviceDescriptors.forEach((device: audio.AudioDeviceDescriptor) => {
        this.log(`${state}：设备 ID ${device.id}，类型 ${device.deviceType}，名称 ${device.name}`);
      });
    };
    try {
      routing.on('deviceChange', audioModule.default.DeviceFlag.OUTPUT_DEVICES_FLAG, onConnection);
      this.routing = routing;
      this.onConnection = onConnection;
    } catch (err) {
      throw audioError('注册输出设备连接状态监听失败', err as BusinessError);
    }
  }

  stopListeningForConnections(): void {
    if (this.routing && this.onConnection) {
      try {
        this.routing.off('deviceChange', this.onConnection);
        this.routing = undefined;
        this.onConnection = undefined;
      } catch (err) {
        throw audioError('取消输出设备连接状态监听失败', err as BusinessError);
      }
    }
  }

  // [StartExclude monitorOutputConnection]
  async unsubscribeOther(): Promise<void> {
    // 错误示例：在实例B上取消监听，实例A的回调仍然有效。
    const rendererB = await createRenderer();
    try {
      this.log(`尝试取消监听，实例B的音频流 ID：${await rendererB.getAudioStreamId()}`);
      rendererB.off('outputDeviceChangeWithInfo');
    } catch (err) {
      throw audioError('在实例B上取消监听失败', err as BusinessError);
    } finally {
      await rendererB.release();
    }
  }

  // [EndExclude unsubscribeCurrentRenderer]
  unsubscribeCurrent(): void {
    // 使用playNext中保存的实例和注册时的回调引用。
    if (this.renderer && this.registered) {
      try {
        this.renderer.off('outputDeviceChangeWithInfo', this.onOutput);
        this.registered = false;
      } catch (err) {
        throw audioError('取消音频流输出设备监听失败', err as BusinessError);
      }
    }
  }

  // [StartExclude unsubscribeCurrentRenderer]
  private async play(renderer: audio.AudioRenderer): Promise<void> {
    // 持续写入低振幅的双声道测试音，便于验证实际输出路由。
    let frame = 0;
    try {
      renderer.on('writeData', (buffer: ArrayBuffer) => {
        const samples = new Int16Array(buffer);
        for (let i = 0; i < samples.length; i += 2) {
          const value = Math.round(500 * Math.sin(2 * Math.PI * frame / 120));
          samples[i] = value;
          samples[i + 1] = value;
          frame = (frame + 1) % 120;
        }
      });
    } catch (err) {
      throw audioError('注册音频数据写入回调失败', err as BusinessError);
    }
    await renderer.start();
    await this.inspect();
  }

  // [EndExclude subscribeCurrentRenderer]
  async inspect(): Promise<void> {
    const renderer = this.renderer;
    if (renderer) {
      const devices = await renderer.getCurrentOutputDevices();
      const ids = devices.map((device: audio.AudioDeviceDescriptor) => device.id);
      this.log(`音频流 ID：${await renderer.getAudioStreamId()}，输出设备 ID：${ids.join(', ')}`);
    }
  }

  // [StartExclude subscribeCurrentRenderer]
  // [EndExclude unsubscribeCurrentRenderer]
  async close(): Promise<void> {
    this.stopListeningForConnections();
    const renderer = this.renderer;
    if (renderer) {
      try {
        this.unsubscribeCurrent();
      } finally {
        await renderer.release();
        this.registered = false;
        this.renderer = undefined;
      }
    }
  }
  // [EndExclude subscribeCurrentRenderer]
  // [EndExclude monitorOutputConnection]
}
// [End subscribeCurrentRenderer]
// [End monitorOutputConnection]
// [End unsubscribeCurrentRenderer]

@Entry
@Component
struct DeviceChangeTroubleshooting {
  @State logs: string = '';
  @State busy: boolean = false;
  @State playing: boolean = false;
  @State subscribed: boolean = false;
  private leaving: boolean = false;
  private stopRequested: boolean = false;
  private monitor: DeviceMonitor = new DeviceMonitor((message: string) => this.record(message));

  private record(message: string): void {
    console.info(message);
    this.logs = (message + '\n' + this.logs).slice(0, 1600);
  }

  private report(error: BusinessError): void {
    const code = error.code === undefined ? '' : error.code + '，';
    this.record('操作失败：' + code + error.message);
  }

  private async run(action: () => Promise<void>): Promise<void> {
    if (this.busy || this.leaving) {
      return;
    }
    this.busy = true;
    try {
      await action();
    } catch (err) {
      this.report(err as BusinessError);
      if (!this.playing) {
        try {
          await this.monitor.close();
        } catch (cleanupError) {
          this.report(cleanupError as BusinessError);
        }
      }
    } finally {
      if (this.stopRequested) {
        await this.cleanup();
      }
      this.busy = false;
    }
  }

  private async cleanup(): Promise<void> {
    this.playing = false;
    this.subscribed = false;
    await this.monitor.close().catch((err: BusinessError) => this.report(err));
    this.stopRequested = false;
  }

  onPageHide(): void {
    this.stopRequested = true;
    if (!this.busy) {
      this.busy = true;
      this.cleanup().then(() => {
        this.busy = false;
      });
    }
  }

  aboutToDisappear(): void {
    this.leaving = true;
    this.onPageHide();
  }

  @Builder
  action(label: string, task: () => Promise<void>, available: boolean = true) {
    Button(label)
      .enabled(!this.busy && available)
      .onClick(() => {
        this.run(task);
      })
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text('音频输出设备变化回调排查').fontSize(22).fontWeight(FontWeight.Bold)
        Text('1. 切换音频流').fontWeight(FontWeight.Bold)
        Text('请先调低音量。播放测试音后切换实例，插拔耳机并查询输出设备，比较前后的设备 ID。')
        this.action('播放或切换并注册监听', async () => {
          this.playing = false;
          await this.monitor.playNext();
          this.subscribed = true;
          this.playing = true;
        })
        this.action('反例：切换后不注册', async () => {
          this.playing = false;
          await this.monitor.switchWithoutSubscription();
          this.subscribed = false;
          this.playing = true;
          this.record('新实例未注册监听');
        }, this.playing)
        this.action('查询音频流和输出设备', async () => {
          await this.monitor.inspect();
        }, this.playing)
        Text('2. 不播放时插拔耳机').fontWeight(FontWeight.Bold)
        Text('选择一种监听方式后插拔耳机。切换方式会先停止播放并清理旧监听。')
        this.action('反例：监听未播放的音频流', async () => {
          this.playing = false;
          await this.monitor.close();
          await this.monitor.listenOnIdleRenderer();
          this.record('已监听未播放的音频流');
        })
        this.action('监听输出设备连接状态', async () => {
          this.playing = false;
          await this.monitor.close();
          await this.monitor.listenForConnections();
          this.record('已监听输出设备连接状态');
        })
        Text('3. 取消当前音频流的监听').fontWeight(FontWeight.Bold)
        Text('先播放并注册监听，分别尝试以下操作，每次取消后改变输出设备。测试音会继续播放。')
        this.action('反例：在其他实例取消', async () => {
          await this.monitor.unsubscribeOther();
          this.record('当前音频流的监听未取消');
        }, this.playing && this.subscribed)
        this.action('在当前实例取消', async () => {
          this.monitor.unsubscribeCurrent();
          this.subscribed = false;
          this.record('已取消当前实例的监听');
        }, this.playing && this.subscribed)
        this.action('停止并清理监听', async () => {
          this.playing = false;
          await this.monitor.close();
          this.record('已停止并清理监听');
        })
        Text('事件日志（最新在前）').fontWeight(FontWeight.Bold)
        Text(this.logs).id('deviceChangeLog').width('100%')
      }.width('100%').padding(16)
    }.id('deviceChangeScroll').width('100%').height('100%')
  }
}
