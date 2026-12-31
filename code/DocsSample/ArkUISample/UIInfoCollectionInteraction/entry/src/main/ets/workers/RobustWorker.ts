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

// 健壮性测试专用Worker：在非UI线程调用采集接口，验证UICAGENT_E_WRONG_THREAD安全拒绝。
// 协议：'ping'→'pong'（加载与通信自检）；'collectTreeSync'→'ok'或'failed:<错误消息>'。
// napi模块经动态导入加载：加载失败可捕获并回报，避免Worker加载期静默失败。
import { MessageEvents, ThreadWorkerGlobalScope, worker } from '@kit.ArkTS';
import type { TreeOptions, TreeResult } from 'libentry.so';

const workerPort: ThreadWorkerGlobalScope = worker.workerPort;

type LibEntryModule = { default: { collectTreeSync: (options: TreeOptions) => TreeResult } };

async function collectOnWorkerThread(): Promise<string> {
  const nativeModule: LibEntryModule = await import('libentry.so');
  nativeModule.default.collectTreeSync({
    visibleOnly: false,
    filterLayout: false,
    filterOccluded: false,
    occlusionThreshold: 1.0,
    interaction: false,
    accessibility: false,
    visual: false,
    functional: false
  });
  return 'ok';
}

workerPort.onmessage = (e: MessageEvents) => {
  if (e.data === 'ping') {
    workerPort.postMessage('pong');
    return;
  }
  if (e.data !== 'collectTreeSync') {
    workerPort.postMessage('unsupported');
    return;
  }
  collectOnWorkerThread().then((result: string) => {
    workerPort.postMessage(result);
  }).catch((err: Error) => {
    const message: string = err.message ?? String(err);
    workerPort.postMessage(`failed:${message}`);
  });
};
