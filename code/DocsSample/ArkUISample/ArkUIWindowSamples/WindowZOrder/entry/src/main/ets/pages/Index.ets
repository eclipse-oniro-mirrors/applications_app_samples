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

// [Start modal_sub_window]
import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

// 弹出确认删除操作的模态窗口
async function showDeleteConfirm(context: common.UIAbilityContext): Promise<void> {
  let mainWindow = context.windowStage.getMainWindowSync();
  let options: window.SubWindowOptions = {
    title: 'Delete Confirmation',
    decorEnabled: false,
    isModal: true,
    modalityType: window.ModalityType.WINDOW_MODALITY
  };
  try {
    // 步骤1：创建模态窗口
    let subWindow = await mainWindow.createSubWindowWithOptions('deleteConfirm', options);
    // 步骤2：加载确认弹窗页面并显示
    let storage: LocalStorage = new LocalStorage();
    subWindow.loadContent('pages/DeleteConfirm', storage, (err: BusinessError) => {
      if (err.code) {
        console.error(`Failed to load the content. Cause code: ${err.code}, message: ${err.message}`);
        return;
      }
      subWindow.showWindow();
    });
  } catch (exception) {
    console.error(`Failed to create the subwindow. Cause code: ${exception.code}, message: ${exception.message}`);
  }
}
// [End modal_sub_window]

// [Start window_topmost]
// Index.ets
@Entry
@Component
struct Index {
  @State isTopmost: boolean = false;
  private context = (this.getUIContext()?.getHostContext() as common.UIAbilityContext);

  build() {
    Column({ space: 24 }) {
// [StartExclude window_topmost]
      Button('Delete')
        .onClick(() => {
          showDeleteConfirm(this.context);
        })
// [EndExclude window_topmost]

      Button(this.isTopmost ? 'Cancel Topmost' : 'Set Topmost')
        .onClick(() => {
          let mainWindow = this.context.windowStage.getMainWindowSync();
          // 步骤2：确认当前是否处于自由窗口状态（置顶仅在该状态下生效）
          if (!mainWindow.isInFreeWindowMode()) {
            console.info('The window is not in free window mode, topmost is not supported.');
            return;
          }
          // 步骤3：调用setWindowTopmost()传入true实现主窗口置顶；窗口已置顶时传入false取消置顶
          this.isTopmost = !this.isTopmost;
          mainWindow.setWindowTopmost(this.isTopmost).then(() => {
            console.info('Succeeded in setting window topmost.');
          }).catch((err: BusinessError) => {
            console.error(`Failed to set window topmost. Cause code: ${err.code}, message: ${err.message}`);
          });
        })
    }
    .height('100%')
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }
}
// [End window_topmost]
