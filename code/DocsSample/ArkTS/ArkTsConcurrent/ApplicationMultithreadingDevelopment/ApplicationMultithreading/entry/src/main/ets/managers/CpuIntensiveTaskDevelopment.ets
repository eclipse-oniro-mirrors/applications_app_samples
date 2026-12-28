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

// [Start process_image_histogram]
import { taskpool } from '@kit.ArkTS';
// [StartExclude process_image_histogram]
// [Start call_worker_message]
import { worker } from '@kit.ArkTS';
// [EndExclude process_image_histogram]
import { BusinessError } from '@kit.BasicServicesKit';

// [StartExclude process_image_histogram]
const workerInstance: worker.ThreadWorker = new worker.ThreadWorker('entry/ets/workers/MyWorker1.ets');

let done = false;

// 接收Worker子线程的结果
workerInstance.onmessage = (() => {
  console.info('MyWorker1.ets onmessage');
  if (!done) {
    // 执行预测，传入预测条件
    workerInstance.postMessage({ 'type': 1, 'area': 80, 'room': 4 });
    done = true;
  }
})

workerInstance.onerror = (() => {
  // 接收Worker子线程的错误信息
})

// 向Worker子线程发送训练消息
workerInstance.postMessage({ 'type': 0 });
// [End call_worker_message]

// [Start after_destroy_callback]
// Worker线程销毁后，执行onexit回调方法
workerInstance.onexit = (): void => {
  console.info('worker thread terminate');
}
// [End after_destroy_callback]
// [EndExclude process_image_histogram]

@Concurrent
function imageProcessing(dataSlice: ArrayBuffer): ArrayBuffer {
  // 步骤1: 具体的图像处理操作及其他耗时操作
  return dataSlice;
}

async function histogramStatistic(pixelBuffer: ArrayBuffer): Promise<void> {
  // 步骤2: 分成三段并发调度
  let number: number = pixelBuffer.byteLength / 3;
  let buffer1: ArrayBuffer = pixelBuffer.slice(0, number);
  let buffer2: ArrayBuffer = pixelBuffer.slice(number, number * 2);
  let buffer3: ArrayBuffer = pixelBuffer.slice(number * 2);

  let group: taskpool.TaskGroup = new taskpool.TaskGroup();
  group.addTask(imageProcessing, buffer1);
  group.addTask(imageProcessing, buffer2);
  group.addTask(imageProcessing, buffer3);

  // 步骤3: 等待任务组全部执行完成，任务结果将以数组形式返回
  await taskpool.execute(group, taskpool.Priority.HIGH);
}

@Entry
@Component
struct Index {
  @State message: string = 'Hello World'

  build() {
    Row() {
      Column() {
        Text(this.message)
          .fontSize(50)
          .fontWeight(FontWeight.Bold)
          .onClick(() => {
            let buffer: ArrayBuffer = new ArrayBuffer(24);
            histogramStatistic(buffer).then(() => {
              this.message = 'success';
            }).catch((e: BusinessError) => {
              this.message = 'failed';
              console.error(`Failed to execute histogramStatistic. Code: ${e.code}, message: ${e.message}`);
            });
            
            // [StartExclude process_image_histogram]
            // 销毁Worker线程
            workerInstance.terminate();
            // [EndExclude process_image_histogram]
          })
      }
      .width('100%')
    }
    .height('100%')
  }
}
// [End process_image_histogram]