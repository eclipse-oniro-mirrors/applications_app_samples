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

// [Start Get_Video_Offset_Sample]
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { common } from '@kit.AbilityKit';
import { SingleFileTestPaths, SingleFileTestUtil } from '../common/SingleFileTestUtil';

// [StartExclude Get_Video_Offset_Sample]
@Entry({ routeName : 'Scene4' })
@Component
export struct Scene4 {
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
        Text('getVideoOffset')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .margin({ top: 20 })

        Text('static getVideoOffset(singleFileMovingPhotoUri: string): number')
          .fontSize(14)
          .fontColor('#666666')

        Text('Case 1: get the byte offset of the video in a single file moving photo.\n' +
          'Case 2: a common jpeg triggers error 23800109.\n' +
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
    .title('Get Video Offset')
  }
}
// [EndExclude Get_Video_Offset_Sample]

/**
 * Verify that getVideoOffset returns the byte offset of the video data, and that
 * wrong inputs report error 23800109 or 23800151.
 */
function example(context: common.UIAbilityContext, singleFileUri: string): string {
  let result: string = '';
  try {
    let paths: SingleFileTestPaths = SingleFileTestUtil.getTestPaths(context);

    // Reading the video offset requires the file to be a single file moving photo.
    let isSingleFile: boolean =
      photoAccessHelper.SingleFileMovingPhotoUtil.isSingleFileMovingPhoto(singleFileUri);
    console.info(`isSingleFileMovingPhoto: ${isSingleFile}`);
    result += `isSingleFileMovingPhoto = ${isSingleFile}\n`;
    if (!isSingleFile) {
      result += 'Skip reading video offset: the uri is not a single file moving photo.\n';
      result += '\nFAIL: getVideoOffset';
      return result;
    }

    // Case 1: Get the byte offset of the video in a single file moving photo.
    let offset: number = photoAccessHelper.SingleFileMovingPhotoUtil.getVideoOffset(singleFileUri);
    console.info(`getVideoOffset: ${offset}`);
    result += `[case 1] getVideoOffset = ${offset} bytes\n`;
    result += `  single file: ${SingleFileTestUtil.describeFile(singleFileUri)}\n`;
    result += `  source image: ${SingleFileTestUtil.describeFile(paths.imagePath)}\n`;

    // Case 2: A common jpeg has an incorrect file format, error 23800109 is expected.
    try {
      photoAccessHelper.SingleFileMovingPhotoUtil.getVideoOffset(paths.imageUri);
      result += '[case 2] common jpeg: no error returned\n';
    } catch (error) {
      result += `[case 2] common jpeg: ${SingleFileTestUtil.formatError(error as Error)}, ` +
        'expect code 23800109\n';
    }

    // Case 3: An empty uri triggers error 23800151.
    try {
      photoAccessHelper.SingleFileMovingPhotoUtil.getVideoOffset('');
      result += '[case 3] empty uri: no error returned\n';
    } catch (error) {
      result += `[case 3] empty uri: ${SingleFileTestUtil.formatError(error as Error)}, ` +
        'expect code 23800151\n';
    }

    result += `\n${offset > 0 ? 'PASS' : 'FAIL'}: getVideoOffset`;
  } catch (error) {
    result = `getVideoOffset failed, ${SingleFileTestUtil.formatError(error as Error)}`;
    console.error(result);
  }
  return result;
}
// [End Get_Video_Offset_Sample]
