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

@Entry
@Component
struct GetFileSyncStates {
  @StorageLink('syncFolderPath') syncFolderPath: string = '';
  @State lengthStr: string = '';
  private length: number = 0;
  @State inputItems: Array<FormItem> = [];
  @State resultItems: Array<cloudDisk.ResultList> = [];
  private nextId: number = 1;

  // CloudDisk_SyncState枚举值与展示文案的映射
  private syncStateMap: Record<number, Resource> = {
    0: $r('app.string.state_idle'),
    1: $r('app.string.state_syncing'),
    2: $r('app.string.state_success'),
    3: $r('app.string.state_failed'),
    4: $r('app.string.state_canceled'),
    5: $r('app.string.state_conflict'),
  };

  // CloudDisk_ErrorReason枚举值与展示文案的映射
  private errorReasonMap: Record<number, Resource> = {
    0: $r('app.string.err_reason_0'),
    1: $r('app.string.err_reason_1'),
    2: $r('app.string.err_reason_2'),
    3: $r('app.string.err_reason_3'),
    4: $r('app.string.err_reason_4'),
  };

  // 结果列文案：查询成功显示同步状态，失败显示失败原因（未知枚举值回退为数字）
  getResultText(item: cloudDisk.ResultList): ResourceStr {
    if (item.isSuccess) {
      const stateRes = this.syncStateMap[item.syncState ?? -1];
      return stateRes ? stateRes : (item.syncState?.toString() ?? '');
    }
    const reasonRes = this.errorReasonMap[item.errorReason ?? -1];
    return reasonRes ? reasonRes : (item.errorReason?.toString() ?? '');
  }

  @Builder
  formItemBuilder(item: FormItem) {
    Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Center }) {
      Text($r('app.string.file_path_label'))
      TextInput({ text: item.path, placeholder: $r('app.string.input_file_path') })
        .width('60%')
        .onChange((value: string) => {
          item.path = value;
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
            .id('getAddRowBtn')
            .onClick(() => {
              if (this.inputItems.length < 5) {
                let item: FormItem = {
                  id: this.nextId++,
                  path: this.syncFolderPath,
                };
                this.inputItems.push(item);
              }
            })
            .margin(10)
          Button($r('app.string.submit'))
            .id('getSubmitBtn')
            .onClick(() => {
              let paths: string[] = this.inputItems.map((item: FormItem) => item.path);
              let results: cloudDisk.ResultList[] | null =
                cloudDisk.getFileSyncStates(this.syncFolderPath, this.length, paths);
              this.resultItems = results ?? [];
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
        .height('40%')
        // 查询结果表格：每行展示文件路径、是否成功与同步状态/失败原因
        Column() {
          Row() {
            Text($r('app.string.result_path_column')).width('50%').textAlign(TextAlign.Start)
            Text($r('app.string.is_success_column')).width('15%').textAlign(TextAlign.Center)
            Text($r('app.string.sync_result_column')).width('35%').textAlign(TextAlign.Center)
          }
          .padding(12)
          .backgroundColor('#f5f5f5')
          .border({ width: 1, color: '#ddd' })
          if (this.resultItems.length > 0) {
            List({ space: 0 }) {
              ForEach(this.resultItems, (item: cloudDisk.ResultList) => {
                ListItem() {
                  Row() {
                    Text(item.path).width('50%').textAlign(TextAlign.Start)
                    Text(item.isSuccess ? $r('app.string.yes_label') : $r('app.string.no_label'))
                      .width('15%').textAlign(TextAlign.Center)
                    Text(this.getResultText(item)).width('35%').textAlign(TextAlign.Center)
                  }
                  .padding(12)
                  .border({ width: 1, color: '#ddd' })
                }
              }, (item: cloudDisk.ResultList, index: number) => item.path + index.toString())
            }
            .width('100%')
          } else {
            Row() {
              Text($r('app.string.query_failed')).width('100%').textAlign(TextAlign.Center).id('noResultText')
            }
            .padding(12)
            .border({ width: 1, color: '#ddd' })
          }
        }
        .id('getSyncStatesResultTable')
      }
    }
    .padding(20)
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .id('getSyncStatesPage')
  }
}

interface FormItem {
  id: number,
  path: string
}
