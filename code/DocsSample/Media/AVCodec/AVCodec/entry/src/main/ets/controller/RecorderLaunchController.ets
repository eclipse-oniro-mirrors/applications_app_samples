/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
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

import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import recorder from 'librecorder.so';
import { LocalizedText } from '../common/LocalizedText';
import Logger from '../common/utils/Logger';
import { CameraDataModel } from '../model/CameraDataModel';
import { ConfigurationFeedback } from '../model/ConfigurationFeedback';
import { MediaFileActivity } from '../model/MediaFileActivity';
import { MediaTaskCoordinator, MediaTaskLease } from '../model/MediaTaskCoordinator';
import { MediaSessionStore } from '../model/MediaSessionStore';
import { RecorderOutputController } from './RecorderOutputController';
import { RecordingFileCloser } from './RecordingFileCloser';

export class RecorderLaunchController {
  private launching: boolean = false;
  private revision: number = 0;

  cancel(): void {
    ++this.revision;
  }

  async launch(ui: UIContext, data: CameraDataModel, route: boolean = true): Promise<boolean> {
    const context = ui.getHostContext();
    if (context === undefined || this.launching) {
      return false;
    }
    if (!MediaFileActivity.beginLaunch()) {
      ui.getPromptAction().showToast({ message: LocalizedText.get($r('app.string.recorder_cleanup_busy')) });
      return false;
    }
    this.launching = true;
    const request: number = ++this.revision;
    const lease: MediaTaskLease | undefined = MediaTaskCoordinator.acquire('recording');
    if (lease === undefined) { this.launching = false; MediaFileActivity.endLaunch(); return false; }
    if (route) { data.recordingGroupId = lease.id; data.segmentIndex = 1; }
    let initialized: boolean = false;
    let outputsRequested: boolean = false;
    let transferred: boolean = false;
    try {
      await MediaSessionStore.begin(context, { id: lease.id, operation: 'recording', startedAt: lease.startedAt });
      if (request !== this.revision) { return false; }
      const constraint: string = ConfigurationFeedback.recordingConstraint(data, deviceInfo.sdkApiVersion);
      if (constraint.length > 0) {
        throw new Error(constraint);
      }
      data.outputUri = '';
      data.secondaryOutputUri = '';
      data.outputfd = -1;
      data.secondaryOutputfd = -1;
      outputsRequested = true;
      await RecorderOutputController.open(context, data, route);
      initialized = true;
      if (request !== this.revision) { return false; }
      // 路由发出后由其结果决定资源归属；页面隐藏不能撤销成功交接。
      if (route) { await ui.getRouter().pushUrl({ url: 'recorder/pages/Recorder', params: data }); }
      // 路由成功后，Recorder页面负责在Native完成收尾后关闭这两个fd。
      transferred = true;
    } catch (error) {
      const failure = error as BusinessError;
      Logger.error('RecorderLaunch', `Recording launch failed, code=${failure?.code ?? 'unknown'}`);
      if (request === this.revision) {
        ui.getPromptAction().showToast({ message: String(error), duration: 5000 });
      }
    } finally {
      try {
        if (!transferred) {
          await this.discardLaunch(ui, context, data, lease, outputsRequested, initialized, request);
        }
      } finally {
        this.launching = false;
        MediaFileActivity.endLaunch();
      }
    }
    return transferred;
  }

  private async discardLaunch(ui: UIContext, context: common.Context, data: CameraDataModel, lease: MediaTaskLease,
    outputsRequested: boolean, initialized: boolean, request: number): Promise<void> {
    if (outputsRequested && !await this.closeUnstartedOutputs(data, initialized)) {
      MediaTaskCoordinator.cancelling(lease);
      if (request === this.revision) {
        ui.getPromptAction().showToast({ message: $r('app.string.recorder_close_unconfirmed'), duration: 5000 });
      }
      return;
    }
    const galleryCleaned: boolean = !outputsRequested || await RecorderOutputController.discardUnstarted(context, data);
    MediaTaskCoordinator.release(lease);
    await MediaSessionStore.finish(context, lease.id)
      .catch((error: Error): void => Logger.warn('RecorderLaunch', error.message));
    if (!galleryCleaned) {
      ui.getPromptAction().showToast({ message: $r('app.string.recorder_gallery_cleanup_failed'), duration: 5000 });
    }
  }

  private async closeUnstartedOutputs(data: CameraDataModel, initialized: boolean): Promise<boolean> {
    if (initialized || recorder.getDiagnostics().active) {
      try {
        await recorder.stopEndNative();
      } catch (error) {
        Logger.error('RecorderLaunch', `Failed to release native recorder: ${JSON.stringify(error)}`);
      }
    }
    if (recorder.getDiagnostics().active) {
      return false;
    }
    const primaryClosed: boolean = await RecordingFileCloser.close(data.outputfd);
    const secondaryClosed: boolean = await RecordingFileCloser.close(data.secondaryOutputfd);
    if (primaryClosed) { data.outputfd = -1; }
    if (secondaryClosed) { data.secondaryOutputfd = -1; }
    return primaryClosed && secondaryClosed;
  }
}
