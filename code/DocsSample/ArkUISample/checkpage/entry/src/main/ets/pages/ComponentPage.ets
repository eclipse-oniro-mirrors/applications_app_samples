/*
 * Copyright (c) 2025 Huawei Device Co., Ltd.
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
// [Start uiContextTree_start]
import { UIContext } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

interface InspectorNode {
  $type: string;
  $ID?: number;
  $children?: InspectorNode[];
}

@Entry
@Component
struct ComponentPage {
  loopConsole(node: InspectorNode, i: string) {
    if (node.$ID === undefined) {
      hilog.info(0x0000, 'InsTree', 'InsTree %{public}s| type: %{public}s', i, node.$type);
    } else {
      hilog.info(0x0000, 'InsTree', 'InsTree %{public}s| type: %{public}s, ID: %{public}d', i, node.$type, node.$ID);
    }
    if (node.$children) {
      i += '-';
      for (let index = 0; index < node.$children.length; index++) {
        this.loopConsole(node.$children[index], i);
      }
    }
  }

  build() {
    Column() {
      Text('Hello World')
        .fontSize(20)
        .id('TEXT')
      Button('content').onClick(() => {
        const uiContext: UIContext = this.getUIContext();
        const inspectorStr = uiContext.getFilteredInspectorTree(['content']);
        hilog.info(0x0000, 'InsTree', 'getFilteredInspectorTree(filters=%{public}s) -> %{public}s',
          '[content]', inspectorStr);
        try {
          this.loopConsole(JSON.parse(inspectorStr) as InspectorNode, '-');
        } catch (e) {
          hilog.error(0x0000, 'InsTree', 'getFilteredInspectorTree(filters=%{public}s) error: %{public}s',
            '[content]', `${e}`);
        }
      })
      Button('isLayoutInspector').onClick(() => {
        const uiContext: UIContext = this.getUIContext();
        const inspectorStr = uiContext.getFilteredInspectorTree(['isLayoutInspector']);
        hilog.info(0x0000, 'InsTree', 'getFilteredInspectorTree(filters=%{public}s) -> %{public}s',
          '[isLayoutInspector]', inspectorStr);
        try {
          this.loopConsole(JSON.parse(inspectorStr).content as InspectorNode, '-');
        } catch (e) {
          hilog.error(0x0000, 'InsTree', 'getFilteredInspectorTree(filters=%{public}s) error: %{public}s',
            '[isLayoutInspector]', `${e}`);
        }
      })
      Button('getFilteredInspectorTreeById').onClick(() => {
        const uiContext: UIContext = this.getUIContext();
        try {
          let inspectorStr = uiContext.getFilteredInspectorTreeById('TEXT', 1, ['id', 'src']);
          hilog.info(0x0000, 'InsTree',
            'result1: getFilteredInspectorTreeById(id=%{public}s, depth=%{public}d, filters=%{public}s) -> %{public}s',
            'TEXT', 1, '[id, src]', inspectorStr);
          inspectorStr = JSON.stringify(JSON.parse(inspectorStr)['$children'][0]);
          hilog.info(0x0000, 'InsTree',
            'result2: $children[0] (id=%{public}s, depth=%{public}d, filters=%{public}s) -> %{public}s',
            'TEXT', 1, '[id, src]', inspectorStr);
          inspectorStr = uiContext.getFilteredInspectorTreeById('TEXT', 1, ['src']);
          inspectorStr = JSON.stringify(JSON.parse(inspectorStr)['$children'][0]);
          hilog.info(0x0000, 'InsTree',
            'result3: $children[0] (id=%{public}s, depth=%{public}d, filters=%{public}s) -> %{public}s',
            'TEXT', 1, '[src]', inspectorStr);
        } catch (e) {
          hilog.error(0x0000, 'InsTree', 'getFilteredInspectorTreeById(id=%{public}s) error: %{public}s', 'TEXT',
            `${e}`);
        }
      })

    }
    .width('100%')
    .height('100%')
  }
}

// [End uiContextTree_start]