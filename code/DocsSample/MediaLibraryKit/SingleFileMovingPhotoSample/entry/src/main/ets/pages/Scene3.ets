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

// [Start Packing_Single_File_Moving_Photo_Sample]
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { common } from '@kit.AbilityKit';
import { SingleFileTestPaths, SingleFileTestUtil } from '../common/SingleFileTestUtil';

// [StartExclude Packing_Single_File_Moving_Photo_Sample]
@Entry({ routeName : 'Scene3' })
@Component
export struct Scene3 {
  @State statusMessage: string = '';
  @State prepared: boolean = false;

  async prepareTestFiles(): Promise<void> {
    try {
      let context: common.UIAbilityContext =
        this.getUIContext().getHostContext() as common.UIAbilityContext;
      let preparedFiles: string = await SingleFileTestUtil.prepareTestFiles(context);
      this.prepared = true;
      this.statusMessage = `Test files prepared:\n${preparedFiles}`;
      console.info('test files prepared');
    } catch (error) {
      this.statusMessage = `Prepare failed: ${SingleFileTestUtil.formatError(error as Error)}`;
      console.error(this.statusMessage);
    }
  }

  build() {
    NavDestination() {
      Column({ space: 20 }) {
        Text('packingSingleFileMovingPhoto')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .margin({ top: 20 })

        Text('static packingSingleFileMovingPhoto(imageUri: string, videoUri: string, ' +
          'outParentFolder: string): string')
          .fontSize(14)
          .fontColor('#666666')

        Text('Case 1: pack a jpeg and an mp4 into a single file moving photo.\n' +
          'Case 2: an unsupported video format triggers error 23800151.\n' +
          'Case 3: an empty output folder triggers error 23800151.')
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
            if (!this.prepared) {
              this.statusMessage = 'Please prepare test files first!';
              return;
            }
            let context: common.UIAbilityContext =
              this.getUIContext().getHostContext() as common.UIAbilityContext;
            this.statusMessage = example(context);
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
    .title('Packing Single File Moving Photo')
  }
}
// [EndExclude Packing_Single_File_Moving_Photo_Sample]

/**
 * Verify that packingSingleFileMovingPhoto returns a generated single file moving
 * photo path, and that unsupported formats report error 23800151.
 */
function example(context: common.UIAbilityContext): string {
  let result: string = '';
  try {
    let paths: SingleFileTestPaths = SingleFileTestUtil.getTestPaths(context);

    // Case 1: Pack a jpeg and an mp4 into a single file moving photo.
    let output: string = photoAccessHelper.SingleFileMovingPhotoUtil.packingSingleFileMovingPhoto(
      paths.imageUri, paths.videoUri, paths.outputFolderUri);
    console.info(`packingSingleFileMovingPhoto result: ${output}`);
    result += `[case 1] result: ${output}\n`;
    result += `  generated file: ${SingleFileTestUtil.describeFile(output)}\n`;
    result += `  source image: ${SingleFileTestUtil.describeFile(paths.imagePath)}\n`;
    result += `  source video: ${SingleFileTestUtil.describeFile(paths.videoPath)}\n`;

    // Case 2: A jpeg is not a valid video format, error 23800151 is expected.
    try {
      photoAccessHelper.SingleFileMovingPhotoUtil.packingSingleFileMovingPhoto(
        paths.imageUri, paths.imageUri, paths.outputFolderUri);
      result += '[case 2] unsupported video format: no error returned\n';
    } catch (error) {
      result += `[case 2] unsupported video format: ${SingleFileTestUtil.formatError(error as Error)}, ` +
        'expect code 23800151\n';
    }

    // Case 3: An empty output folder triggers error 23800151.
    try {
      photoAccessHelper.SingleFileMovingPhotoUtil.packingSingleFileMovingPhoto(
        paths.imageUri, paths.videoUri, '');
      result += '[case 3] empty output folder: no error returned\n';
    } catch (error) {
      result += `[case 3] empty output folder: ${SingleFileTestUtil.formatError(error as Error)}, ` +
        'expect code 23800151\n';
    }

    result += `\n${output.length > 0 ? 'PASS' : 'FAIL'}: packingSingleFileMovingPhoto`;
  } catch (error) {
    result = `packingSingleFileMovingPhoto failed, ${SingleFileTestUtil.formatError(error as Error)}`;
    console.error(result);
  }
  return result;
}
// [End Packing_Single_File_Moving_Photo_Sample]
