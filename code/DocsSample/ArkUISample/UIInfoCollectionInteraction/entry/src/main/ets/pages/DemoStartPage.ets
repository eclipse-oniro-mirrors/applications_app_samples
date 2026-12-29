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

import { router, NodeContent } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import nativeUi from 'libentry.so';
import type { AutoDemoOptions, DemoStep } from 'libentry.so';

const DEMO_STEP_TIMEOUT_MS: number = 5000;
const DEMO_STEP_DELAY_MS: number = 1200;
const MAX_DEMO_LOG_LINES: number = 40;
// 自动演示总步骤数：步骤码达到该值且完成时视为演示成功。
const DEMO_TOTAL_STEPS: number = 8;

const DOMAIN: number = 0xF811;
const TAG: string = '[Sample_UIInfoCollectionInteraction]';

// AppStorage键：演示日志与结果在两个演示页面间共享。
const KEY_DEMO_LOG: string = 'demoLog';
const KEY_DEMO_STATUS: string = 'demoStatus';
// 置顶展示的当前操作与预期结果（按步骤码在资源层解析，双页同步）。
const KEY_DEMO_OP: string = 'demoOp';
const KEY_DEMO_EXPECT: string = 'demoExpect';

@Entry
@Component
struct DemoStartPage {
  @State busy: boolean = false;
  @StorageLink(KEY_DEMO_LOG) demoLog: string = '';
  @StorageLink(KEY_DEMO_STATUS) demoStatus: string = 'idle';
  @StorageLink(KEY_DEMO_OP) demoOp: string = '';
  @StorageLink(KEY_DEMO_EXPECT) demoExpect: string = '';

  /** Hosts the native anchor node that provides the ArkUI context of this page. */
  private anchorContent: NodeContent = new NodeContent();

  aboutToAppear(): void {
    nativeUi.attach(this.anchorContent, this.getUIContext());
  }

  // 返回本页后重新挂载锚点，支持再次运行演示。
  onPageShow(): void {
    nativeUi.attach(this.anchorContent, this.getUIContext());
  }

  aboutToDisappear(): void {
    // 演示进行中离开页面不主动停止：状态机经超时与取消机制自行收敛。
  }

  // 记录步骤进度并写入共享存储，舞台页实时展示。
  // 演示叙事文案：特性只上报步骤码，本地化文案在本页资源层按步骤码解析。
  private resolveText(res: Resource): string {
    return this.getUIContext().getHostContext()?.resourceManager.getStringSync(res.id) ?? '';
  }

  private stepOperationText(step: number): string {
    switch (step) {
      case 1: return this.resolveText($r('app.string.demo_step1_operation'));
      case 2: return this.resolveText($r('app.string.demo_step2_operation'));
      case 3: return this.resolveText($r('app.string.demo_step3_operation'));
      case 4: return this.resolveText($r('app.string.demo_step4_operation'));
      case 5: return this.resolveText($r('app.string.demo_step5_operation'));
      case 6: return this.resolveText($r('app.string.demo_step6_operation'));
      case 7: return this.resolveText($r('app.string.demo_step7_operation'));
      case 8: return this.resolveText($r('app.string.demo_step8_operation'));
      default: return '';
    }
  }

  private stepExpectationText(step: number): string {
    switch (step) {
      case 1: return this.resolveText($r('app.string.demo_step1_expectation'));
      case 2: return this.resolveText($r('app.string.demo_step2_expectation'));
      case 3: return this.resolveText($r('app.string.demo_step3_expectation'));
      case 4: return this.resolveText($r('app.string.demo_step4_expectation'));
      case 5: return this.resolveText($r('app.string.demo_step5_expectation'));
      case 6: return this.resolveText($r('app.string.demo_step6_expectation'));
      case 7: return this.resolveText($r('app.string.demo_step7_expectation'));
      case 8: return this.resolveText($r('app.string.demo_step8_expectation'));
      default: return '';
    }
  }

  // 追加一行演示日志（容量受 MAX_DEMO_LOG_LINES 限制）。
  private appendDemoLog(line: string): void {
    if (line.length === 0) {
      return;
    }
    const lines: string[] = this.demoLog.length === 0 ? [] : this.demoLog.split('\n');
    lines.push(line);
    while (lines.length > MAX_DEMO_LOG_LINES) {
      lines.shift();
    }
    this.demoLog = lines.join('\n');
  }

  private onStep(step: DemoStep): void {
    const phase: string = step.phase === 0 ? 'begin' : (step.phase === 1 ? 'done' : 'fail');
    const line: string = `[${step.step}] ${phase}: ${step.detail} (result=${step.result})`;
    this.appendDemoLog(line);
    const operation: string = this.stepOperationText(step.step);
    if (operation.length > 0) {
      this.demoOp = operation;
    }
    const expectation: string = this.stepExpectationText(step.step);
    if (expectation.length > 0) {
      this.demoExpect = expectation;
    }
    if (step.phase === 2) {
      this.demoStatus = `failed at step ${step.step}: ${step.detail}`;
      this.busy = false;
    } else if (step.step === DEMO_TOTAL_STEPS && step.phase === 1) {
      this.demoStatus = 'succeeded';
      this.busy = false;
    }
  }

  private start(): void {
    if (this.busy) { return; }
    this.busy = true;

    this.demoLog = '';
    this.demoStatus = 'running';
    // 修复：确保 attached=true——onPageShow 的 attach 可能被舞台页
    // aboutToDisappear 的 detach 撤销（生命周期时序），此处置挂兜底。
    // 幂等：已挂载同句柄直接返回 OK，被 detach 后走替换式重挂。
    nativeUi.attach(this.anchorContent, this.getUIContext());
    // 演示目标均以 compid 声明：跳转按钮、新页面标识、setText目标、采集图片。
    const options: AutoDemoOptions = {
      stepTimeoutMs: DEMO_STEP_TIMEOUT_MS,
      stepDelayMs: DEMO_STEP_DELAY_MS,
      clickTargetCompid: 'navTarget',
      pageMarkCompid: 'rebuildStageMark',
      inputCompid: 'demoInput',
      inputText: 'auto injected text',
      imageCompid: 'demoImage'
    };
    const code: number = nativeUi.runAutoDemo(this.getUIContext(), options,
      (step: DemoStep) => this.onStep(step));
    if (code !== 0) {
      this.demoStatus = `rejected: ${code}`;
      this.busy = false;
    }
  }

  private stop(): void {
    const code: number = nativeUi.stopAutoDemo();
    if (code === 0) {
      this.busy = false;
      this.demoStatus = 'stopped';
    }
  }

  build() {
    Column() {
      // 置顶固定区：当前操作与预期结果，不随内容滚动。
      Text(this.demoOp)
        .id('demoCurrentOp')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(Color.Black)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .padding({ left: 16, right: 16, top: 8 })
      Text(this.demoExpect)
        .id('demoExpected')
        .fontSize(12)
        .fontColor(Color.Gray)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 4 })
      Divider().strokeWidth(1)
      Scroll() {
        Column({ space: 12 }) {
        Text($r('app.string.demo_start_title'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        Text($r('app.string.demo_start_intro'))
          .fontSize(14)
          .fontColor(Color.Gray)
        Row({ space: 12 }) {
          Button($r('app.string.demo_start_button'))
            .id('demoStartButton')
            .enabled(!this.busy)
            .onClick(() => { this.start(); })
          Button($r('app.string.demo_stop_button'))
            .id('demoStopButton')
            .enabled(this.busy)
            .onClick(() => { this.stop(); })
        }
        // 注入点击的目标：演示采集该按钮的位置后注入点击完成页面跳转，
        // 无需用户手动按下。
        Button($r('app.string.demo_nav_target'))
          .id('navTarget')
          .width('80%')
          .onClick(() => {
            // 让注入点击的因果链可感知：hilog 供 native 侧验证，
            // demoLog 经 AppStorage 共享，舞台页日志中可见本条痕迹。
            hilog.info(DOMAIN, TAG, 'navTarget onClick: injected click took effect');
            this.appendDemoLog(this.resolveText($r('app.string.demo_nav_trace')));
            router.pushUrl({ url: 'pages/DemoStagePage' }).catch((err: Error) => {
              hilog.error(DOMAIN, TAG, `cannot push DemoStagePage: ${err.message}`);
            });
          })
        Text($r('app.string.demo_start_status', this.demoStatus))
          .id('demoStatus')
          .fontSize(14)
          .fontColor(Color.Gray)
        Text(this.demoLog)
          .id('demoLog')
          .fontSize(12)
          .fontColor(Color.Gray)
          .maxLines(24)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        // Hosts the native anchor node. The wrapper keeps it invisible; ContentSlot itself has no
        // size attributes.
        Row() {
          ContentSlot(this.anchorContent)
        }
        .width(1)
        .height(1)
      }
      .alignItems(HorizontalAlign.Start)
      .padding(16)
    }
    .layoutWeight(1)
    .width('100%')
    }
    .height('100%')
    .width('100%')
  }
}
