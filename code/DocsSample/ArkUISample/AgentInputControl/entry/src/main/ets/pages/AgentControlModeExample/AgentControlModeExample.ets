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
// [Start agent_control_mode]
@Entry
@Component
struct AgentControlModeExample {
  @State controlMode: AgentControlMode | undefined = AgentControlMode.ALLOW;

  build() {
    Column({ space: 12 }) {
      Button('目标组件')
        .agentControlMode(this.controlMode)
        .onClick(() => {
          console.info('目标组件收到点击事件');
        })
      Button('允许Agent输入')
        .onClick(() => {
          this.controlMode = AgentControlMode.ALLOW;
        })
      Button('阻止Agent输入')
        .onClick(() => {
          this.controlMode = AgentControlMode.DENY;
        })
      Button('传入undefined')
        .onClick(() => {
          this.controlMode = undefined;
        })
    }
    .width('100%')
    .padding(20)
  }
}
// [End agent_control_mode]