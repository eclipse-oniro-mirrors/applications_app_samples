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
// [Start MultiEntryOnDragStart]
import { unifiedDataChannel, uniformDataStruct, uniformTypeDescriptor } from '@kit.ArkData';

@Entry
@Component
struct MultiEntryDragExample {
  @State text: string = '';

  build() {
    Column({ space: 20 }) {
      Text('Drag Multi-Entry Data')
        .width(200)
        .height(80)
        .textAlign(TextAlign.Center)
        .backgroundColor('#FFE5E5E5')
        .draggable(true)
        .onDragStart((event: DragEvent) => {
          const plainText: uniformDataStruct.PlainText = {
            uniformDataType: 'general.plain-text',
            textContent: 'Hello Multi-Entry'
          };
          const html: uniformDataStruct.HTML = {
            uniformDataType: 'general.html',
            htmlContent: '<div>Hello Multi-Entry</div>'
          };
          const record = new unifiedDataChannel.UnifiedRecord(
            uniformTypeDescriptor.UniformDataType.PLAIN_TEXT, plainText);
          record.addEntry(uniformTypeDescriptor.UniformDataType.HTML, html);
          event.setData(new unifiedDataChannel.UnifiedData(record));
        })

      Text(this.text)
        .width(200)
        .height(80)
        .textAlign(TextAlign.Center)
        .backgroundColor('#FFCCCCCC')
        .allowDrop([uniformTypeDescriptor.UniformDataType.PLAIN_TEXT])
        .onDrop((event: DragEvent) => {
          const records = event.getData().getRecords();
          if (!records || records.length === 0) {
            event.setResult(DragResult.DRAG_FAILED);
            return;
          }
          const plainText = records[0].getEntry(
            uniformTypeDescriptor.UniformDataType.PLAIN_TEXT) as uniformDataStruct.PlainText;
          this.text = plainText.textContent;
          event.setResult(DragResult.DRAG_SUCCESSFUL);
        })
    }
    .padding(20)
  }
}
// [End MultiEntryOnDragStart]
