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

import cloudDisk from 'libentry.so';
import { PromptAction } from '@kit.ArkUI';

@Entry
@Component
struct SetFileSyncStates {
  @StorageLink('syncFolderPath') syncFolderPath: string = '';
  @State lengthStr: string = '';
  private length: number = 0;
  @State inputItems: Array<FormItem> = [];
  private nextId: number = 1;
  private promptAction: PromptAction = this.getUIContext().getPromptAction();

  private resStr(res: Resource): string {
    return getContext(this).resourceManager.getStringSync(res.id);
  }

  // 错误码与展示文案的映射
  private errorMap: Record<number, Resource> = {
    0: $r('app.string.err_0'), 201: $r('app.string.err_201'), 401: $r('app.string.err_401'),
    801: $r('app.string.err_801'), 34400001: $r('app.string.err_34400001'),
    34400002: $r('app.string.err_34400002'), 34400003: $r('app.string.err_34400003'),
    34400004: $r('app.string.err_34400004'), 34400005: $r('app.string.err_34400005'),
    34400006: $r('app.string.err_34400006'), 34400007: $r('app.string.err_34400007'),
    34400008: $r('app.string.err_34400008'), 34400010: $r('app.string.err_34400010'),
    34400014: $r('app.string.err_34400014'), 34400015: $r('app.string.err_34400015'),
    34400016: $r('app.string.err_34400016'), 34400017: $r('app.string.err_34400017'),
    34400018: $r('app.string.err_34400018'), 34400019: $r('app.string.err_34400019'),
    34400020: $r('app.string.err_34400020'), 34400021: $r('app.string.err_34400021'),
    34400022: $r('app.string.err_34400022'), 34400023: $r('app.string.err_34400023'),
    34400024: $r('app.string.err_34400024'), 34400033: $r('app.string.err_34400033'),
  };

  getErrorCodeMsg(code: number): string {
    const res = this.errorMap[code];
    if (res) {
      return this.resStr(res);
    }
    return this.resStr($r('app.string.err_unknown')) + code.toString();
  }

  // 提交后弹窗提示设置结果（成功/失败及错误码原因）
  showResult(result: number) {
    if (result === 0) {
      this.promptAction.showDialog({
        title: $r('app.string.execute_success'),
        buttons: [{ text: $r('app.string.confirm'), color: '#000000' }]
      });
    } else {
      this.promptAction.showDialog({
        title: $r('app.string.execute_failed'),
        message: this.resStr($r('app.string.error_code_label')) + result.toString() + '\n' +
          this.resStr($r('app.string.reason_label')) + this.getErrorCodeMsg(result),
        buttons: [{ text: $r('app.string.confirm'), color: '#000000' }]
      });
    }
  }
  private stateOptions: SelectOption[] = [
    { value: $r('app.string.state_idle') },
    { value: $r('app.string.state_syncing') },
    { value: $r('app.string.state_success') },
    { value: $r('app.string.state_failed') },
    { value: $r('app.string.state_canceled') },
    { value: $r('app.string.state_conflict') },
    { value: $r('app.string.state_invalid_1') },
    { value: $r('app.string.state_invalid_2') },
    { value: $r('app.string.state_invalid_3') },
    { value: $r('app.string.state_invalid_4') },
  ];

  @Builder
  formItemBuilder(item: FormItem) {
    Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Center }) {
      Text($r('app.string.file_path_label'))
      TextInput({ text: item.data.path, placeholder: $r('app.string.input_file_path') })
        .width('40%')
        .onChange((value: string) => {
          item.data.path = value;
        })
        .margin(10)
      Select(this.stateOptions)
        .width(120)
        .height(40)
        .selected(item.data.state)
        .onSelect((index: number) => {
          item.data.state = index;
        })
        .margin(10)

      Button('-')
        .width(40)
        .height(40)
        .onClick(() => {
          this.inputItems = this.inputItems.filter((i: FormItem) => i.id !== item.id);
        })
        .margin(10)
    }
    .width('100%')
    .margin({ bottom: 10 })
  }

  build() {
    Scroll() {
      Column() {
        Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Center }) {
          Text($r('app.string.sync_root_path_label'))
          TextInput({ text: this.syncFolderPath })
            .onChange((value: string) => {
              this.syncFolderPath = value;
            })
            .width('40%')
            .margin(10)
          Text('length：')
          TextInput({ text: $$this.lengthStr })
            .type(InputType.Number)
            .inputFilter('^\\d*$', (errVal) => {})
            .onChange((value: string) => {
              const minValue = 0;
              const maxValue = 0xffffffff;
              let processedValue = value.replace(/^0+(?=\d)/, '') || '0';
              const numericValue = parseInt(processedValue);
              if (!isNaN(numericValue)) {
                const clampedValue = Math.min(Math.max(numericValue, minValue), maxValue);
                processedValue = clampedValue.toString();
              }
              if (/^0+$/.test(processedValue)) {
                processedValue = '0';
              }
              if (this.lengthStr !== processedValue) {
                this.lengthStr = processedValue;
              }
              this.length = parseInt(processedValue);
            })
            .width('10%')
            .margin(10)
          Button($r('app.string.add_row'))
            .id('setAddRowBtn')
            .onClick(() => {
              if (this.inputItems.length < 5) {
                let fileState: cloudDisk.FileSyncState = {
                  path: this.syncFolderPath,
                  state: 0
                };
                let item: FormItem = {
                  id: this.nextId++,
                  data: fileState
                };
                this.inputItems.push(item);
              }
            })
            .margin(10)
          Button($r('app.string.submit'))
            .id('setSubmitBtn')
            .onClick(() => {
              let syncStates: cloudDisk.FileSyncState[] =
                this.inputItems.map((item: FormItem): cloudDisk.FileSyncState => item.data);
              let ret: number = cloudDisk.setFileSyncStates(this.syncFolderPath, this.length, syncStates);
              this.showResult(ret);
            })
            .margin(10)
        }
        // 动态列表区域
        List() {
          ForEach(this.inputItems, (item: FormItem) => {
            ListItem() {
              this.formItemBuilder(item)
            }
          })
        }
        .width('100%')
        .height('80%')
      }
    }
    .padding(20)
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .id('setSyncStatesPage')
  }
}

interface FormItem {
  id: number,
  data: cloudDisk.FileSyncState
}
