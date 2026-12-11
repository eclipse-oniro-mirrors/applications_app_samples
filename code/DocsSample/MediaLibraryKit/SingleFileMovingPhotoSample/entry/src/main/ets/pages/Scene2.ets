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

// [Start Unpacking_Single_File_Moving_Photo_Sample]
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { common } from '@kit.AbilityKit';
import { SingleFileTestPaths, SingleFileTestUtil } from '../common/SingleFileTestUtil';

// [StartExclude Unpacking_Single_File_Moving_Photo_Sample]
@Entry({ routeName : 'Scene2' })
@Component
export struct Scene2 {
  @State statusMessage: string = '';
  @State singleFileUri: string = '';

  async prepareTestFiles(): Promise<void> {
    try {
      let context: common.UIAbilityContext =
        this.getUIContext().getHostContext() as common.UIAbilityContext;
      let prepared: string = await SingleFileTestUtil.prepareTestFiles(context);
      let paths: SingleFileTestPaths = SingleFileTestUtil.getTestPaths(context);
      this.singleFileUri = SingleFileTestUtil.createSingleFileMovingPhoto(paths);
      this.statusMessage = `Test files prepared:\n${prepared}\nSingle file moving photo: ${this.singleFileUri}`;
      console.info('test files and single file moving photo prepared');
    } catch (error) {
      this.statusMessage = `Prepare failed: ${SingleFileTestUtil.formatError(error as Error)}`;
      console.error(this.statusMessage);
    }
  }

  build() {
    NavDestination() {
      Column({ space: 20 }) {
        Text('unpackingSingleFileMovingPhoto')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .margin({ top: 20 })

        Text('static unpackingSingleFileMovingPhoto(singleFileMovingPhotoUri: string, ' +
          'outImageParentFolder: string, outVideoParentFolder: string): string[]')
          .fontSize(14)
          .fontColor('#666666')

        Text('Case 1: split a single file moving photo into one image and one video.\n' +
          'Case 2: an incorrect file format triggers error 23800109.\n' +
          'Case 3: an empty uri triggers error 23800151.')
          .fontSize(14)
          .fontColor('#666666')
          .textAlign(TextAlign.Start)
          .width('90%')

        Button('Prepare Test Files')
          .width('80%')
          .height(50)
          .fontSize(16)
          .backgroundColor('#4CAF50')
          .onClick(() => {
            this.prepareTestFiles();
          })

        Button('example')
          .width('80%')
          .height(50)
          .fontSize(16)
          .onClick(() => {
            if (this.singleFileUri === '') {
              this.statusMessage = 'Please prepare test files first!';
              return;
            }
            let context: common.UIAbilityContext =
              this.getUIContext().getHostContext() as common.UIAbilityContext;
            this.statusMessage = example(context, this.singleFileUri);
          })

        if (this.statusMessage !== '') {
          Scroll() {
            Text(this.statusMessage)
              .fontSize(12)
              .width('90%')
              .padding(15)
              .backgroundColor('#F5F5F5')
              .borderRadius(8)
          }
          .width('100%')
          .layoutWeight(1)
          .margin({ top: 10 })
        }
      }
      .width('100%')
      .height('100%')
    }
    .title('Unpacking Single File Moving Photo')
  }
}
// [EndExclude Unpacking_Single_File_Moving_Photo_Sample]

/**
 * Verify that unpackingSingleFileMovingPhoto returns the generated image and video
 * paths, and that wrong inputs report error 23800109 or 23800151.
 */
function example(context: common.UIAbilityContext, singleFileUri: string): string {
  let result: string = '';
  try {
    let paths: SingleFileTestPaths = SingleFileTestUtil.getTestPaths(context);

    // Unpacking requires the file to be a single file moving photo.
    let isSingleFile: boolean =
      photoAccessHelper.SingleFileMovingPhotoUtil.isSingleFileMovingPhoto(singleFileUri);
    console.info(`isSingleFileMovingPhoto: ${isSingleFile}`);
    result += `isSingleFileMovingPhoto = ${isSingleFile}\n`;
    if (!isSingleFile) {
      result += 'Skip unpacking: the uri is not a single file moving photo.\n';
      result += '\nFAIL: unpackingSingleFileMovingPhoto';
      return result;
    }

    // Case 1: Split a single file moving photo into an image and a video.
    let output: string[] = photoAccessHelper.SingleFileMovingPhotoUtil.unpackingSingleFileMovingPhoto(
      singleFileUri, paths.imageFolderUri, paths.videoFolderUri);
    console.info(`unpackingSingleFileMovingPhoto result: ${JSON.stringify(output)}`);
    result += `[case 1] result: ${JSON.stringify(output)}\n`;
    result += `  result length = ${output.length}, expect 2\n`;
    if (output.length >= 2) {
      result += `  image: ${SingleFileTestUtil.describeFile(output[0])}\n`;
      result += `  video: ${SingleFileTestUtil.describeFile(output[1])}\n`;
    }

    // Case 2: A common jpeg is not a single file moving photo, error 23800109 is expected.
    try {
      photoAccessHelper.SingleFileMovingPhotoUtil.unpackingSingleFileMovingPhoto(
        paths.imageUri, paths.imageFolderUri, paths.videoFolderUri);
      result += '[case 2] common jpeg: no error returned\n';
    } catch (error) {
      result += `[case 2] common jpeg: ${SingleFileTestUtil.formatError(error as Error)}, ` +
        'expect code 23800109\n';
    }

    // Case 3: An empty uri triggers error 23800151.
    try {
      photoAccessHelper.SingleFileMovingPhotoUtil.unpackingSingleFileMovingPhoto(
        '', paths.imageFolderUri, paths.videoFolderUri);
      result += '[case 3] empty uri: no error returned\n';
    } catch (error) {
      result += `[case 3] empty uri: ${SingleFileTestUtil.formatError(error as Error)}, ` +
        'expect code 23800151\n';
    }

    result += `\n${output.length === 2 ? 'PASS' : 'FAIL'}: unpackingSingleFileMovingPhoto`;
  } catch (error) {
    result = `unpackingSingleFileMovingPhoto failed, ${SingleFileTestUtil.formatError(error as Error)}`;
    console.error(result);
  }
  return result;
}
// [End Unpacking_Single_File_Moving_Photo_Sample]
