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
// [Start RichEditor2OnDrop]
import { unifiedDataChannel, uniformTypeDescriptor } from '@kit.ArkData';

@Entry
@Component
struct RichEditor2OnDrop {
  controller: RichEditorController = new RichEditorController();

  build() {
    Column() {
      RichEditor({ controller: this.controller })
        .width('100%')
        .height(200)
        .allowDrop([uniformTypeDescriptor.UniformDataType.PLAIN_TEXT])
        .onDrop((event: DragEvent) => {
          const records = event.getData().getRecords();
          if (!records || records.length === 0) {
            event.setResult(DragResult.DRAG_FAILED);
            return;
          }
          const plainText = records[0] as unifiedDataChannel.PlainText;
          if (!plainText.textContent) {
            event.setResult(DragResult.DRAG_FAILED);
            return;
          }
          this.controller.addTextSpan(plainText.textContent, { style: { fontSize: 18 } });
          event.setResult(DragResult.DRAG_SUCCESSFUL);
        })
    }
    .padding(20)
  }
}
// [End RichEditor2OnDrop]
