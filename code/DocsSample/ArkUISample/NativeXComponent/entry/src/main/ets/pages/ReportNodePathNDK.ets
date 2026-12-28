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

import nativeNode from 'libnativerender.so';
import { NodeContent } from '@kit.ArkUI';

const REPORT_TAG: string = 'ReportNodePathNDK';

@Builder
export function ReportNodePathNDKBuilder(name: string, param: Object) {
  ReportNodePathNDK()
}

@Component
export struct ReportNodePathNDK {
  @State currentStatus: string = 'init';
  @State inputPath: string = 'root/external_view/external_button';
  private nodeContent: NodeContent = new NodeContent();

  aboutToAppear(): void {
    nativeNode.createNativeNode(this.nodeContent, REPORT_TAG);
  }

  build() {
    NavDestination() {
      Column() {
        Row() {
          Text('ReportNodePath Sample')
            .fontSize('24fp')
            .fontWeight(500)
            .margin({
              left: 24,
              top: 12
            })
        }
        .margin({ top: 24 })
        .width('100%')
        .height(56)

        Column({ space: 10 }) {
          ContentSlot(this.nodeContent);
          Text(this.currentStatus)
            .fontSize('16fp')
            .fontWeight(500)
        }
        .margin({
          top: 27,
          left: 12,
          right: 12
        })
        .width('90%')

        Column({ space: 10 }) {
          Text('输入节点路径：')
            .fontSize('16fp')
            .fontWeight(500)
            .width('100%')

          TextInput({ text: this.inputPath })
            .width('100%')
            .height(40)
            .fontSize('16fp')
            .onChange((value: string) => {
              this.inputPath = value;
            })

          Button('Report Node Path')
            .fontSize('16fp')
            .fontWeight(500)
            .width('100%')
            .height(40)
            .onClick(() => {
              if (this.inputPath.length === 0) {
                this.currentStatus = 'path is empty, please input a path';
                return;
              }
              // 向ArkUI上报XComponent宿主节点的路径信息
              let ret: number = nativeNode.reportNodePath(REPORT_TAG, this.inputPath);
              if (ret === 0) {
                this.currentStatus = 'report success, path: ' + this.inputPath;
              } else {
                this.currentStatus = 'report failed, errorCode: ' + ret;
              }
            })
        }
        .width('90%')
        .margin({ top: 20 })
      }
      .width('100%')
      .height('100%')
    }
  }
}
