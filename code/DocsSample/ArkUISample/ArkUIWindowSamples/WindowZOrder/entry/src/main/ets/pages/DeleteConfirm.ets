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

import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';

// [Start modal_sub_window_close]
@Entry
@Component
struct DeleteConfirm {
  build() {
    Column({ space: 24 }) {
      Text('Are you sure you want to delete this item?')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)

      Row({ space: 16 }) {
        Button('Cancel')
          .onClick(() => {
            this.destroySubWindow();
          })
        Button('Delete')
          .onClick(() => {
            // 执行删除逻辑
            this.destroySubWindow();
          })
      }
    }
    .height('100%')
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  // 步骤3：用户确认或取消后，销毁模态窗口，被遮蔽窗口恢复交互
  private destroySubWindow(): void {
    let subWindow = window.findWindow('deleteConfirm');
    subWindow.destroyWindow().then(() => {
      console.info('Succeeded in destroying the subwindow.');
    }).catch((err: BusinessError) => {
      console.error(`Failed to destroy the subwindow. Cause code: ${err.code}, message: ${err.message}`);
    });
  }
}
// [End modal_sub_window_close]
