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
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';

const RAW_IMAGE_NAME: string = 'single_file_image.jpg';
const RAW_VIDEO_NAME: string = 'single_file_video.mp4';
const IMAGE_FOLDER_NAME: string = 'images';
const VIDEO_FOLDER_NAME: string = 'videos';
const OUTPUT_FOLDER_NAME: string = 'output';
const URI_PREFIX: string = 'file://';

/**
 * Sandbox paths and fileUris used by the SingleFileMovingPhotoUtil test cases.
 */
export class SingleFileTestPaths {
  public filesDir: string = '';
  public imagePath: string = '';
  public videoPath: string = '';
  public imageUri: string = '';
  public videoUri: string = '';
  public imageFolderUri: string = '';
  public videoFolderUri: string = '';
  public outputFolderUri: string = '';
}

/**
 * Prepares the image, the video, the output folders and the single file moving photo
 * which is the required input of the other three interfaces.
 */
export class SingleFileTestUtil {
  static getTestPaths(context: common.UIAbilityContext): SingleFileTestPaths {
    let paths: SingleFileTestPaths = new SingleFileTestPaths();
    paths.filesDir = context.filesDir;
    paths.imagePath = `${context.filesDir}/${RAW_IMAGE_NAME}`;
    paths.videoPath = `${context.filesDir}/${RAW_VIDEO_NAME}`;
    paths.imageUri = fileUri.getUriFromPath(paths.imagePath);
    paths.videoUri = fileUri.getUriFromPath(paths.videoPath);
    paths.imageFolderUri = fileUri.getUriFromPath(`${context.filesDir}/${IMAGE_FOLDER_NAME}`);
    paths.videoFolderUri = fileUri.getUriFromPath(`${context.filesDir}/${VIDEO_FOLDER_NAME}`);
    paths.outputFolderUri = fileUri.getUriFromPath(`${context.filesDir}/${OUTPUT_FOLDER_NAME}`);
    return paths;
  }

  static async prepareTestFiles(context: common.UIAbilityContext): Promise<string> {
    let paths: SingleFileTestPaths = SingleFileTestUtil.getTestPaths(context);
    SingleFileTestUtil.ensureFolder(`${paths.filesDir}/${IMAGE_FOLDER_NAME}`);
    SingleFileTestUtil.ensureFolder(`${paths.filesDir}/${VIDEO_FOLDER_NAME}`);
    SingleFileTestUtil.ensureFolder(`${paths.filesDir}/${OUTPUT_FOLDER_NAME}`);
    await SingleFileTestUtil.copyRawFile(context, RAW_IMAGE_NAME, paths.imagePath);
    await SingleFileTestUtil.copyRawFile(context, RAW_VIDEO_NAME, paths.videoPath);
    return `Image: ${paths.imageUri}\nVideo: ${paths.videoUri}\n` +
      `Image folder: ${paths.imageFolderUri}\nVideo folder: ${paths.videoFolderUri}\n` +
      `Output folder: ${paths.outputFolderUri}`;
  }

  /**
   * A single file moving photo can only be produced by packingSingleFileMovingPhoto,
   * so the other test cases use it as their preset condition.
   */
  static createSingleFileMovingPhoto(paths: SingleFileTestPaths): string {
    let output: string = photoAccessHelper.SingleFileMovingPhotoUtil.packingSingleFileMovingPhoto(
      paths.imageUri, paths.videoUri, paths.outputFolderUri);
    return SingleFileTestUtil.toUri(output);
  }

  static toUri(pathOrUri: string): string {
    return pathOrUri.startsWith(URI_PREFIX) ? pathOrUri : fileUri.getUriFromPath(pathOrUri);
  }

  static toPath(pathOrUri: string): string {
    return pathOrUri.startsWith(URI_PREFIX) ? new fileUri.FileUri(pathOrUri).path : pathOrUri;
  }

  static describeFile(pathOrUri: string): string {
    try {
      let path: string = SingleFileTestUtil.toPath(pathOrUri);
      if (!fileIo.accessSync(path)) {
        return `not exists: ${path}`;
      }
      return `exists, size: ${fileIo.statSync(path).size} bytes, path: ${path}`;
    } catch (error) {
      return `stat failed: ${SingleFileTestUtil.formatError(error as Error)}`;
    }
  }

  static formatError(error: Error): string {
    let businessError: BusinessError = error as BusinessError;
    return `code: ${businessError.code}, message: ${businessError.message}`;
  }

  private static ensureFolder(path: string): void {
    if (!fileIo.accessSync(path)) {
      fileIo.mkdirSync(path, true);
    }
  }

  private static async copyRawFile(context: common.UIAbilityContext, rawName: string,
    targetPath: string): Promise<void> {
    let data: Uint8Array = await context.resourceManager.getRawFileContent(rawName);
    const file: fileIo.File = fileIo.openSync(targetPath,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY);
    try {
      fileIo.writeSync(file.fd, data.buffer);
    } finally {
      fileIo.closeSync(file);
    }
  }
}
