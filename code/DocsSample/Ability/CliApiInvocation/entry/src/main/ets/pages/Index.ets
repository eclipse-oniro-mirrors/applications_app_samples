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
// [Start cli_api_query_tools]
import { cliManager } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';

const DOMAIN: number = 0x0000;

// 查询当前设备可用的CLI工具，返回工具列表信息
function queryTools(): Promise<string> {
  return cliManager.queryToolSummaries().then((toolSummaries) => {
    let lines: string[] = [`tool count: ${toolSummaries.length}`];
    for (const summary of toolSummaries) {
      lines.push(`tool: ${summary.name}, version: ${summary.version}`);
      hilog.info(DOMAIN, 'CliManager', 'tool: %{public}s, version: %{public}s', summary.name, summary.version);
    }
    return lines.join('\n');
  }).catch((error: BusinessError) => {
    hilog.error(DOMAIN, 'CliManager', 'queryToolSummaries failed, code: %{public}d, message: %{public}s',
      error.code, error.message);
    return `queryToolSummaries failed, code: ${error.code}, message: ${error.message}`;
  });
}
// [End cli_api_query_tools]

// [Start cli_api_exec_cmd]
// 调用execCmd执行ohos-aa start命令，返回执行结果信息
function startAbilityByCli(): Promise<string> {
  let lines: string[] = [];
  let cmd: string = 'ohos-aa start --bundlename com.example.myapplication --abilityname EntryAbility';
  let options: cliManager.ExecCmdOptions = {
    callback: {
      onEvent: (event) => {
        // event.data为ohos-aa输出的JSON结果
        hilog.info(DOMAIN, 'CliManager', 'event type: %{public}s, data: %{public}s', event.toolEventType, event.data);
        lines.push(`[event] type: ${event.toolEventType}, data: ${event.data}`);
      }
    }
  };
  return cliManager.execCmd(cmd, options).then((sessionInfo) => {
    hilog.info(DOMAIN, 'CliManager', 'execCmd done, sessionId: %{public}s, status: %{public}s',
      sessionInfo.sessionId, sessionInfo.status);
    lines.push(`[session] sessionId: ${sessionInfo.sessionId}, status: ${sessionInfo.status}`);
    if (sessionInfo.result) {
      lines.push(`[result] exitCode: ${sessionInfo.result.exitCode}, outputText: ${sessionInfo.result.outputText}` +
        `, errorText: ${sessionInfo.result.errorText}, timeOut: ${sessionInfo.result.timeOut}`);
    }
    return lines.join('\n');
  }).catch((error: BusinessError) => {
    hilog.error(DOMAIN, 'CliManager', 'execCmd failed, code: %{public}d, message: %{public}s', error.code, error.message);
    return `execCmd failed, code: ${error.code}, message: ${error.message}`;
  });
}
// [End cli_api_exec_cmd]

@Entry
@Component
struct Index {
  @State message: string | Resource = $r('app.string.page_title');
  @State resultText: string = '';

  build() {
    Column() {
      Text(this.message)
        .id('text_message')
        .fontSize($r('app.float.page_text_font_size'))
        .fontWeight(FontWeight.Bold)

      Button($r('app.string.button_query_tools'))
        .id('button_query_tools')
        .margin({ top: 20 })
        .onClick(() => {
          queryTools().then((resultText: string) => {
            this.resultText = resultText;
          });
        })

      Button($r('app.string.button_start_target_app'))
        .id('button_start_target_app')
        .margin({ top: 20 })
        .onClick(() => {
          startAbilityByCli().then((resultText: string) => {
            this.resultText = resultText;
          });
        })

      Scroll() {
        Text(this.resultText)
          .id('text_result')
          .fontSize(16)
          .fontColor('#E6000000')
          .textAlign(TextAlign.Start)
          .width('100%')
      }
      .id('scroll_result')
      .align(Alignment.TopStart)
      .layoutWeight(1)
      .width('100%')
      .backgroundColor('#F1F3F5')
      .borderRadius(8)
      .padding(8)
      .margin({ top: 16 })
    }
    .height('100%')
    .width('100%')
    .padding(16)
  }
}
