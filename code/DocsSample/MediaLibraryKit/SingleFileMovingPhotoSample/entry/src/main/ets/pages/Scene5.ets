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

// [Start Save_Single_File_Moving_Photo_Sample]
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { common } from '@kit.AbilityKit';
import { SingleFileTestPaths, SingleFileTestUtil } from '../common/SingleFileTestUtil';

// [StartExclude Save_Single_File_Moving_Photo_Sample]
@Entry({ routeName : 'Scene5' })
@Component
export struct Scene5 {
  @State statusMessage: string = '';
  @State singleFileUri: string = '';

  saveButtonOptions: SaveButtonOptions = {
    icon: SaveIconStyle.FULL_FILLED,
    text: SaveDescription.SAVE_IMAGE,
    buttonType: ButtonType.Capsule
  };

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
        Text('Save Single File Moving Photo')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .margin({ top: 20 })

        Text('addResource(PRIVATE_MOVING_PHOTO_RESOURCE, fileUri) + applyChanges()')
          .fontSize(14)
          .fontColor('#666666')

        Text('Prepare a single file moving photo in the sandbox, then use SaveButton to obtain ' +
          'the temporary write permission and submit the asset change request.')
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

        SaveButton(this.saveButtonOptions)
          .onClick(async (event, result: SaveButtonOnClickResult) => {
            if (result !== SaveButtonOnClickResult.SUCCESS) {
              this.statusMessage = 'SaveButtonOnClickResult: temporary permission not granted';
              console.error(this.statusMessage);
              return;
            }
            if (this.singleFileUri === '') {
              this.statusMessage = 'Please prepare test files first!';
              return;
            }
            let context: common.UIAbilityContext =
              this.getUIContext().getHostContext() as common.UIAbilityContext;
            this.statusMessage = await example(context, this.singleFileUri);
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
    .title('Save Single File Moving Photo')
  }
}
// [EndExclude Save_Single_File_Moving_Photo_Sample]

/**
 * Create an image asset from a sandbox single file moving photo fileUri, add the
 * private moving photo resource, and submit the request with applyChanges.
 */
async function example(context: common.UIAbilityContext, singleFileUri: string): Promise<string> {
  try {
    let phAccessHelper: photoAccessHelper.PhotoAccessHelper =
      photoAccessHelper.getPhotoAccessHelper(context);
    let assetChangeRequest: photoAccessHelper.MediaAssetChangeRequest =
      photoAccessHelper.MediaAssetChangeRequest.createAssetRequest(context,
        photoAccessHelper.PhotoType.IMAGE, 'jpg', {
          title: 'single_file_moving_photo'
        });

    // The fileUri must point to an application file in the sandbox.
    assetChangeRequest.addResource(photoAccessHelper.ResourceType.PRIVATE_MOVING_PHOTO_RESOURCE,
      singleFileUri);

    await phAccessHelper.applyChanges(assetChangeRequest);

    let assetUri: string = assetChangeRequest.getAsset().uri;
    console.info(`create single file moving photo asset successfully, uri: ${assetUri}`);
    return `addResource(PRIVATE_MOVING_PHOTO_RESOURCE) succeeded.\n` +
      `  fileUri: ${singleFileUri}\n  asset uri: ${assetUri}\n\n` +
      'PASS: applyChanges with PRIVATE_MOVING_PHOTO_RESOURCE';
  } catch (error) {
    let message =
      `create single file moving photo asset failed, ${SingleFileTestUtil.formatError(error as Error)}`;
    console.error(message);
    return message;
  }
}
// [End Save_Single_File_Moving_Photo_Sample]
