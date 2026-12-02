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

import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo } from '@kit.CoreFileKit';
import recorder, { RecorderOptions } from 'librecorder.so';
import { CameraDataModel } from '../model/CameraDataModel';
import { RecorderPreprocessModel } from '../model/RecorderPreprocessModel';
import { DumpPolicyModel } from '../model/DumpPolicyModel';
import { CommonConstants as Const } from '../common/CommonConstants';
import { LocalizedText } from '../common/LocalizedText';
import Logger from '../common/utils/Logger';

const RECORDING_SEGMENT_DIRECTORY: string = 'recording_segments';
const FILE_ALREADY_EXISTS: number = 13900015;

export class RecorderOutputController {
  static async open(context: common.Context, data: CameraDataModel, galleryAuthorized: boolean): Promise<void> {
    const extension: string = data.outputFormat === Const.FORMAT_FLV ? 'flv' : 'mp4';
    const title: string = `AVCodecVideo_${Date.now()}_part${data.segmentIndex}`;
    data.outputTitle = `${title}.${extension}`;
    if (galleryAuthorized) {
      await RecorderOutputController.openGallery(context, data, title, extension);
    } else {
      await RecorderOutputController.openSegment(context, data, title, extension);
    }
    await RecorderOutputController.initialize(context, data);
  }

  private static async openGallery(context: common.Context, data: CameraDataModel, title: string,
    extension: string): Promise<void> {
    const helper = photoAccessHelper.getPhotoAccessHelper(context);
    try {
      data.outputUri = await helper.createAsset(photoAccessHelper.PhotoType.VIDEO, extension, { title: title });
      const primary: fileIo.File = await fileIo.open(data.outputUri, fileIo.OpenMode.READ_WRITE);
      data.outputfd = primary.fd;
      if (data.enableDualOutput) {
        data.secondaryOutputUri = await helper.createAsset(photoAccessHelper.PhotoType.VIDEO, extension,
          { title: `${title}_secondary` });
        const secondary: fileIo.File = await fileIo.open(data.secondaryOutputUri, fileIo.OpenMode.READ_WRITE);
        data.secondaryOutputfd = secondary.fd;
      }
    } finally {
      await helper.release().catch((): void => {});
    }
  }

  private static async openSegment(context: common.Context, data: CameraDataModel, title: string,
    extension: string): Promise<void> {
    // 自动切段脱离了安全保存按钮的授权回调，后续文件保存在应用私有目录。
    const directory: string = RecorderOutputController.segmentDirectory(context);
    try {
      await fileIo.mkdir(directory);
    } catch (error) {
      if ((error as BusinessError).code !== FILE_ALREADY_EXISTS) { throw error as Error; }
    }
    const stat: fileIo.Stat = await fileIo.lstat(directory);
    if (!stat.isDirectory() || stat.isSymbolicLink()) { throw new Error('Invalid recording segment directory'); }
    const mode: number = fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.NOFOLLOW;
    const primaryPath: string = `${directory}/${title}.${extension}`;
    const primary: fileIo.File = await fileIo.open(primaryPath, mode);
    data.outputUri = primaryPath;
    data.outputfd = primary.fd;
    if (data.enableDualOutput) {
      const secondaryPath: string = `${directory}/${title}_secondary.${extension}`;
      const secondary: fileIo.File = await fileIo.open(secondaryPath, mode);
      data.secondaryOutputUri = secondaryPath;
      data.secondaryOutputfd = secondary.fd;
    }
  }

  private static segmentDirectory(context: common.Context): string {
    return `${context.filesDir}/${RECORDING_SEGMENT_DIRECTORY}`;
  }

  static async discardUnstarted(context: common.Context, data: CameraDataModel): Promise<boolean> {
    const uris: string[] = [data.outputUri, data.secondaryOutputUri].filter((uri: string): boolean => uri.length > 0);
    if (uris.length === 0) {
      return true;
    }
    try {
      if (uris[0].startsWith(`${RecorderOutputController.segmentDirectory(context)}/`)) {
        await RecorderOutputController.discardSegments(uris);
      } else {
        await photoAccessHelper.MediaAssetChangeRequest.deleteAssets(context, uris);
      }
      data.outputUri = '';
      data.secondaryOutputUri = '';
      return true;
    } catch (error) {
      const failure: BusinessError = error as BusinessError;
      Logger.warn('RecorderOutput', `Remove unstarted recording outputs failed, code=${failure?.code ?? 'unknown'}`);
      return false;
    }
  }

  private static async discardSegments(paths: string[]): Promise<void> {
    const results: PromiseSettledResult<void>[] = await Promise.allSettled(
      paths.map((path: string): Promise<void> => fileIo.unlink(path)));
    for (const result of results) {
      if (result.status === 'rejected') { throw result.reason as Error; }
    }
  }

  private static async initialize(context: common.Context, data: CameraDataModel): Promise<void> {
    const dumpPrefix: string = context.filesDir + '/recording_' + Date.now();
    const dumpExtension: string = data.videoCodecMime === Const.MIME_VIDEO_AVC ? '.h264' : '.h265';
    const primaryDump: string = data.enableVideoDump ? dumpPrefix + '_primary' + dumpExtension : '';
    const secondaryDump: string = data.enableVideoDump && data.enableDualOutput ?
      dumpPrefix + '_secondary' + dumpExtension : '';
    data.primaryDumpPath = primaryDump;
    data.secondaryDumpPath = secondaryDump;
    // 所有值在启动前形成快照；后续界面选项变化不会改动已经入队的Native初始化任务。
    const plan = RecorderPreprocessModel.forCamera(data);
    const options: RecorderOptions = {
      video: {
        mime: data.videoCodecMime ?? Const.MIME_VIDEO_AVC, codecName: data.videoCodecName,
        width: data.cameraWidth, height: data.cameraHeight, frameRate: data.frameRate,
        bitrate: data.bitRate, pixelFormat: data.format, bitrateMode: data.bitrateMode,
        iFrameInterval: data.iFrameInterval,
        hdrVivid: data.isHDRVivid !== 0,
        synchronous: data.isSync !== 0,
        bufferInput: data.bufferInput,
        grayscale: data.bufferInput && data.bufferGrayscale,
        watermark: data.bufferInput && data.bufferWatermark
      },
      audio: {
        enabled: data.recordAudio,
        sampleRate: data.audioSampleRate, channelCount: data.audioChannelCount,
        bitrate: data.audioBitRate, latencyMode: data.audioCaptureLatencyMode
      },
      preprocess: {
        mode: data.preprocMode, downsamplingWidth: data.downsamplingWidth,
        downsamplingHeight: data.downsamplingHeight, dropToFrameRate: data.dropToFrameRate,
        cropLeft: data.cropLeft, cropTop: data.cropTop, cropRight: data.cropRight, cropBottom: data.cropBottom
      },
      secondary: {
        enabled: data.enableDualOutput, fd: data.secondaryOutputfd,
        width: plan.secondaryWidth, height: plan.secondaryHeight
      },
      dump: {
        enabled: data.enableVideoDump, primaryPath: primaryDump, secondaryPath: secondaryDump,
        maxMiB: DumpPolicyModel.maxMiB, maxSeconds: DumpPolicyModel.maxSeconds
      },
      output: { fd: data.outputfd, format: data.outputFormat }
    };
    const result = await recorder.initNative(options);
    if (result.code !== 0 || result.outputId.length === 0) {
      const failure = recorder.getDiagnostics().failure;
      throw new Error(LocalizedText.get($r('app.string.recorder_configuration_failed_prefix')) +
        failure.stage + ' · ' + result.code + ' · ' + failure.message);
    }

    data.outputId = result.outputId;
  }
}
