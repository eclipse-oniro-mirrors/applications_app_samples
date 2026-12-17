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

// [Start Is_Single_File_Moving_Photo_Sample]
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { common } from '@kit.AbilityKit';
import { SingleFileTestPaths, SingleFileTestUtil } from '../common/SingleFileTestUtil';

// [StartExclude Is_Single_File_Moving_Photo_Sample]
@Entry({ routeName : 'Scene1' })
@Component
export struct Scene1 {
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
        Text('isSingleFileMovingPhoto')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .margin({ top: 20 })

        Text('static isSingleFileMovingPhoto(uri: string): boolean')
          .fontSize(14)
          .fontColor('#666666')

        Text('Case 1: a single file moving photo returns true.\n' +
          'Case 2: a common jpeg returns false.\n' +
          'Case 3: an invalid uri triggers error 23800151.')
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
    .title('Is Single File Moving Photo')
  }
}
// [EndExclude Is_Single_File_Moving_Photo_Sample]

/**
 * Verify that isSingleFileMovingPhoto distinguishes a single file moving photo
 * from a common image, and that an invalid uri reports error 23800151.
 */
function example(context: common.UIAbilityContext, singleFileUri: string): string {
  let result: string = '';
  try {
    let paths: SingleFileTestPaths = SingleFileTestUtil.getTestPaths(context);

    // Case 1: A single file moving photo is identified as true.
    let isSingleFile: boolean =
      photoAccessHelper.SingleFileMovingPhotoUtil.isSingleFileMovingPhoto(singleFileUri);
    console.info(`isSingleFileMovingPhoto: ${isSingleFile}`);
    result += `[case 1] uri: ${singleFileUri}\n`;
    result += `  isSingleFileMovingPhoto = ${isSingleFile}, expect true\n`;

    // Case 2: A common jpeg is not a single file moving photo.
    let isCommonImage: boolean =
      photoAccessHelper.SingleFileMovingPhotoUtil.isSingleFileMovingPhoto(paths.imageUri);
    result += `[case 2] uri: ${paths.imageUri}\n`;
    result += `  isSingleFileMovingPhoto = ${isCommonImage}, expect false\n`;

    // Case 3: An invalid uri triggers error 23800151.
    try {
      photoAccessHelper.SingleFileMovingPhotoUtil.isSingleFileMovingPhoto('');
      result += '[case 3] invalid uri: no error returned\n';
    } catch (error) {
      result += `[case 3] invalid uri: ${SingleFileTestUtil.formatError(error as Error)}, ` +
        'expect code 23800151\n';
    }

    result += `\n${isSingleFile && !isCommonImage ? 'PASS' : 'FAIL'}: isSingleFileMovingPhoto`;
  } catch (error) {
    result = `isSingleFileMovingPhoto failed, ${SingleFileTestUtil.formatError(error as Error)}`;
    console.error(result);
  }
  return result;
}
// [End Is_Single_File_Moving_Photo_Sample]
