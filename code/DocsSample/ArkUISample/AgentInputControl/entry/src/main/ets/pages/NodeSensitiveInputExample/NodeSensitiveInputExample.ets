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
// [Start node_sensitive_input]
import {
  NodeSensitiveInputCallback,
  NodeSensitiveInputEventType,
  NodeSensitiveInputInfo
} from '@ohos.arkui.UIContext';

@Entry
@Component
struct NodeSensitiveInputExample {
  private listening: boolean = false;
  private inputCallback: NodeSensitiveInputCallback = (info: NodeSensitiveInputInfo): void => {
    console.info('isAgent=' + info.isAgent + ', type=' + info.type);
    if (info.type === NodeSensitiveInputEventType.TOUCH && info.touchEvent) {
      console.info('触摸事件类型：' + info.touchEvent.type);
    } else if (info.type === NodeSensitiveInputEventType.MOUSE && info.mouseEvent) {
      console.info('鼠标事件动作：' + info.mouseEvent.action);
    } else if (info.type === NodeSensitiveInputEventType.KEY && info.keyEvent) {
      console.info('按键事件类型：' + info.keyEvent.type);
    }
  };

  aboutToDisappear(): void {
    this.getUIContext().getUIObserver().offNodeSensitiveInput('sensitiveButton', this.inputCallback);
  }

  build() {
    Column({ space: 12 }) {
      Button('被监听节点')
        .id('sensitiveButton')
        .agentControlMode(AgentControlMode.DENY)
        .onClick(() => {
          console.info('节点收到点击事件');
        })
      Button('注册监听')
        .onClick(() => {
          if (!this.listening) {
            this.getUIContext().getUIObserver().onNodeSensitiveInput('sensitiveButton', this.inputCallback);
            this.listening = true;
          }
        })
      Button('注销指定回调')
        .onClick(() => {
          this.getUIContext().getUIObserver().offNodeSensitiveInput('sensitiveButton', this.inputCallback);
          this.listening = false;
        })
      Button('注销该节点的全部敏感输入监听')
        .onClick(() => {
          this.getUIContext().getUIObserver().offNodeSensitiveInput('sensitiveButton');
          this.listening = false;
        })
    }
    .width('100%')
    .padding(20)
  }
}
// [End node_sensitive_input]