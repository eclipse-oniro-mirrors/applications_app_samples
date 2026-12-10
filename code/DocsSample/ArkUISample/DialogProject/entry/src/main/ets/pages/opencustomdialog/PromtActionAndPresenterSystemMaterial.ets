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

// [Start prompt_action_and_presenter_system_material]
import { PromptAction, promptAction, uiMaterial, ComponentContent, DialogPresenter, DialogResult, dialog } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';

class TextParams {
  text: string = '';
  controller: promptAction.DialogController | null = null;

  constructor(text: string, controller?: promptAction.DialogController) {
    this.text = text;
    if (controller) {
      this.controller = controller;
    }
  }
}

@Entry
@Component
export struct PromptActionAndPresenterSystemMaterial {
  promptAction: PromptAction = this.getUIContext().getPromptAction();
  dialogPresenter: DialogPresenter = this.getUIContext().getDialogPresenter();
  private contentNode: ComponentContent<TextParams> | null = null;
  private controllerDialogNode: ComponentContent<TextParams> | null = null;
  private customDialogId: number = 0;
  private presentDialogId: number = 0;
  private dialogPresenterDialogId: number = 0;
  private presentDialogController: promptAction.DialogController = new promptAction.DialogController();

  @Builder
  customDialogBuilder() {
    Column() {
      Text('CustomDialogOptions 弹窗')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 20 })
      Row({ space: 10 }) {
        Button('取消')
          .onClick(() => {
            this.promptAction.closeCustomDialog(this.customDialogId);
          })
        Button('确定')
          .onClick(() => {
            this.promptAction.closeCustomDialog(this.customDialogId);
          })
      }
    }
    .height(150)
    .padding(20)
    .justifyContent(FlexAlign.SpaceBetween)
  }

  @Builder
  presentDialogBuilder() {
    Column() {
      Text('presentCustomDialog 弹窗')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 20 })
      Row({ space: 10 }) {
        Button('DialogId关闭')
          .onClick(() => {
            this.promptAction.closeCustomDialog(this.presentDialogId);
          })
        Button('Controller关闭')
          .onClick(() => {
            this.presentDialogController.close();
          })
      }
    }
    .height(180)
    .padding(20)
    .justifyContent(FlexAlign.SpaceBetween)
  }

  @Builder
  dialogPresenterContentBuilder() {
    Column() {
      Text('DialogPresenter (自定义样式)\nULTRA_THIN 系统材质')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .margin({ bottom: 20 })
      Button('关闭弹窗')
        .onClick(() => {
          this.dialogPresenter.dismiss(this.dialogPresenterDialogId)
            .then(() => {
              console.info('DialogPresenter dismiss success');
            })
            .catch((error: BusinessError) => {
              console.error(`DialogPresenter dismiss error code is ${error.code}, message is ${error.message}`);
            });
        })
    }
    .padding(20)
  }

  aboutToDisappear(): void {
    this.contentNode?.dispose();
    this.controllerDialogNode?.dispose();
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: 12 }) {
          Text('PromptAction & DialogPresenter systemMaterial 用例')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .margin({ top: 12 })

          Button('1. showToast (THIN)')
            .width('90%')
            .onClick(() => {
              try {
                this.promptAction.showToast({
                  message: 'Toast 沉浸光感效果 (THIN)',
                  duration: 3000,
                  showMode: promptAction.ToastShowMode.DEFAULT,
                  systemMaterial: new uiMaterial.ImmersiveMaterial({
                    style: uiMaterial.ImmersiveStyle.THIN
                  })
                });
              } catch (error) {
                let message = (error as BusinessError).message;
                let code = (error as BusinessError).code;
                console.error(`showToast error code is ${code}, message is ${message}`);
              }
            })

          Button('2. showDialog callback (REGULAR)')
            .width('90%')
            .onClick(() => {
              try {
                this.promptAction.showDialog({
                  title: 'showDialog (callback)',
                  message: '通过callback回调的对话框，设置REGULAR系统材质',
                  systemMaterial: new uiMaterial.ImmersiveMaterial({
                    style: uiMaterial.ImmersiveStyle.REGULAR
                  }),
                  buttons: [
                    { text: 'button1', color: '#000000' },
                    { text: 'button2', color: '#000000' }
                  ]
                }, (err: BusinessError, data: promptAction.ShowDialogSuccessResponse) => {
                  if (err) {
                    console.error(`showDialog err: ${err}`);
                    return;
                  }
                  console.info('showDialog callback success, click button: ' + data.index);
                });
              } catch (error) {
                let message = (error as BusinessError).message;
                let code = (error as BusinessError).code;
                console.error(`showDialog callback error code is ${code}, message is ${message}`);
              }
            })

          Button('3. showDialog promise (THICK)')
            .width('90%')
            .onClick(() => {
              this.promptAction.showDialog({
                title: 'showDialog (promise)',
                message: '通过Promise获取结果的对话框，设置THICK系统材质',
                systemMaterial: new uiMaterial.ImmersiveMaterial({
                  style: uiMaterial.ImmersiveStyle.THICK
                }),
                buttons: [
                  { text: 'button1', color: '#000000' },
                  { text: 'button2', color: '#000000' }
                ]
              })
                .then(data => {
                  console.info('showDialog promise success, click button: ' + data.index);
                })
                .catch((err: BusinessError) => {
                  console.error('showDialog promise error: ' + err.code + ' ' + err.message);
                })
            })

          Button('4. showActionMenu callback (REGULAR)')
            .width('90%')
            .onClick(() => {
              try {
                this.promptAction.showActionMenu({
                  title: 'showActionMenu (callback)',
                  systemMaterial: new uiMaterial.ImmersiveMaterial({
                    style: uiMaterial.ImmersiveStyle.REGULAR
                  }),
                  buttons: [
                    { text: 'item1', color: '#666666' },
                    { text: 'item2', color: '#000000' }
                  ]
                }, (err: BusinessError, data: promptAction.ActionMenuSuccessResponse) => {
                  if (err) {
                    console.error('showActionMenu err: ' + err);
                    return;
                  }
                  console.info('showActionMenu callback success, click button: ' + data.index);
                });
              } catch (error) {
                let message = (error as BusinessError).message;
                let code = (error as BusinessError).code;
                console.error(`showActionMenu callback error code is ${code}, message is ${message}`);
              }
            })

          Button('5. showActionMenu promise (THICK)')
            .width('90%')
            .onClick(() => {
              this.promptAction.showActionMenu({
                title: 'showActionMenu (promise)',
                systemMaterial: new uiMaterial.ImmersiveMaterial({
                  style: uiMaterial.ImmersiveStyle.THICK
                }),
                buttons: [
                  { text: 'item1', color: '#666666' },
                  { text: 'item2', color: '#000000' }
                ]
              })
                .then(data => {
                  console.info('showActionMenu promise success, click button: ' + data.index);
                })
                .catch((err: BusinessError) => {
                  console.error(`showActionMenu promise error code is ${err.code}, message is ${err.message}`);
                })
            })

          Button('6. openCustomDialog CustomDialogOptions (ULTRA_THIN)')
            .width('90%')
            .onClick(() => {
              this.promptAction.openCustomDialog({
                builder: () => {
                  this.customDialogBuilder();
                },
                systemMaterial: new uiMaterial.ImmersiveMaterial({
                  style: uiMaterial.ImmersiveStyle.ULTRA_THIN
                })
              })
                .then((dialogId: number) => {
                  this.customDialogId = dialogId;
                })
                .catch((error: BusinessError) => {
                  console.error(`openCustomDialog CustomDialogOptions error code is ${error.code}, message is ${error.message}`);
                })
            })

          Button('7. presentCustomDialog (REGULAR)')
            .width('90%')
            .onClick(() => {
              this.promptAction.presentCustomDialog(() => {
                this.presentDialogBuilder();
              }, this.presentDialogController, {
                systemMaterial: new uiMaterial.ImmersiveMaterial({
                  style: uiMaterial.ImmersiveStyle.REGULAR
                })
              })
                .then((dialogId: number) => {
                  this.presentDialogId = dialogId;
                })
                .catch((err: BusinessError) => {
                  console.error('presentCustomDialog error: ' + err.code + ' ' + err.message);
                })
            })

          Button('8. DialogPresenter.present 固定样式 (ULTRA_THICK)')
            .width('90%')
            .onClick(() => {
              this.dialogPresenter.present({
                title: 'DialogPresenter (固定样式)',
                message: { content: '设置ULTRA_THICK系统材质的固定样式弹出框' },
                systemMaterial: new uiMaterial.ImmersiveMaterial({
                  style: uiMaterial.ImmersiveStyle.ULTRA_THICK
                }),
                buttons: [
                  {
                    value: '取消',
                    action: () => {
                      console.info('DialogPresenter present 取消 clicked');
                    }
                  },
                  {
                    value: '确定',
                    action: () => {
                      console.info('DialogPresenter present 确定 clicked');
                    }
                  }
                ]
              })
                .then((result: DialogResult) => {
                  this.dialogPresenterDialogId = result.dialogId;
                  console.info('DialogPresenter present success, dialogId: ' + result.dialogId);
                })
                .catch((error: BusinessError) => {
                  console.error(`DialogPresenter present error code is ${error.code}, message is ${error.message}`);
                })
            })

          Button('9. DialogPresenter.present 自定义样式 (ULTRA_THIN)')
            .width('90%')
            .onClick(() => {
              this.dialogPresenter.present(() => {
                this.dialogPresenterContentBuilder();
              }, {
                systemMaterial: new uiMaterial.ImmersiveMaterial({
                  style: uiMaterial.ImmersiveStyle.ULTRA_THIN
                })
              })
                .then((result: DialogResult) => {
                  this.dialogPresenterDialogId = result.dialogId;
                  console.info('DialogPresenter present custom success, dialogId: ' + result.dialogId);
                })
                .catch((error: BusinessError) => {
                  console.error(`DialogPresenter present custom error code is ${error.code}, message is ${error.message}`);
                })
            })
        }
        .width('100%')
        .padding({ bottom: 24 })
      }
      .width('100%')
      .height('100%')
    }
    .backgroundColor('#f1f2f3')
    .title($r('app.string.PromptActionAndPresenterSystemMaterial_title'))
  }
}
// [End prompt_action_and_presenter_system_material]