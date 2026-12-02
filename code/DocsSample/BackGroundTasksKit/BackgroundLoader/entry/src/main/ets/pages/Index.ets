/*
 * Copyright (c) 2026-2026 Huawei Device Co., Ltd.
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

import { backgroundLoaderModel } from '../feature/BackgroundLoaderFeature';

/**
 * TaskInfoDialog 自定义对话框
 * 用于输入abilityName和taskId，支持注册/注销任务时使用
 */
@CustomDialog
struct TaskInfoDialog {
  controller!: CustomDialogController;
  @State abilityName: string = 'EntryAbility';
  @State taskId: string = '0';
  onConfirm!: (abilityName: string, taskId: number) => void;

  build() {
    Column() {
      Text($r('app.string.label_ability_name'))
        .fontSize(14)
        .margin({ top: 10, bottom: 4 })
      TextInput({ text: this.abilityName })
        .width('100%')
        .onChange((value: string) => {
          this.abilityName = value;
        })

      Text($r('app.string.label_task_id'))
        .fontSize(14)
        .margin({ top: 10, bottom: 4 })
      TextInput({ text: this.taskId })
        .width('100%')
        .type(InputType.Number)
        .onChange((value: string) => {
          this.taskId = value;
        })

      Flex({ justifyContent: FlexAlign.SpaceAround }) {
        Button($r('app.string.button_cancel'))
          .onClick(() => {
            this.controller.close();
          })
          .backgroundColor('#cccccc')
          .fontColor('#333333')
        Button($r('app.string.button_ok'))
          .onClick(() => {
            this.onConfirm(this.abilityName, Number(this.taskId));
            this.controller.close();
          })
      }
      .margin({ top: 20 })
    }
    .padding(20)
  }
}

/**
 * TaskIdDialog 自定义对话框
 * 用于输入taskId，支持查询任务信息时使用
 */
@CustomDialog
struct TaskIdDialog {
  controller!: CustomDialogController;
  @State taskId: string = '0';
  onConfirm!: (taskId: number) => void;

  build() {
    Column() {
      Text($r('app.string.label_task_id'))
        .fontSize(14)
        .margin({ top: 10, bottom: 4 })
      TextInput({ text: this.taskId })
        .width('100%')
        .type(InputType.Number)
        .onChange((value: string) => {
          this.taskId = value;
        })

      Flex({ justifyContent: FlexAlign.SpaceAround }) {
        Button($r('app.string.button_cancel'))
          .onClick(() => {
            this.controller.close();
          })
          .backgroundColor('#cccccc')
          .fontColor('#333333')
        Button($r('app.string.button_ok'))
          .onClick(() => {
            this.onConfirm(Number(this.taskId));
            this.controller.close();
          })
      }
      .margin({ top: 20 })
    }
    .padding(20)
  }
}

/**
 * ResultDialog 自定义对话框
 * 用于展示API调用的返回结果，支持滚动查看长内容
 */
@CustomDialog
struct ResultDialog {
  controller!: CustomDialogController;
  @State title: string = '';
  @State result: string = '';

  build() {
    Column() {
      Text(this.title)
        .fontSize(18)
        .fontWeight((FontWeight.Bold))
        .margin({ bottom: 12 })

      Scroll() {
        Text(this.result)
          .fontSize(14)
          .fontColor('#333333')
          .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: 200})

      Button($r('app.string.button_ok'))
        .margin({ top: 16 })
        .onClick(() => {
          this.controller.close();
        })
    }
    .padding(20)
  }
}

/**
 * Index 主页面
 * 提供三个操作按钮，分别对应注册、查询、注销后台加载任务
 * 每个按钮点击后弹出对应的输入对话框，确认后调用BackgroundLoaderModel中的API并显示结果
 */
@Entry
@Component
struct Index {
  @State resultTitle: string = '';
  @State resultContent: string = '';
  @StorageLink('onStartCount') onStartCount: number = 0;
  @StorageLink('onStopCount') onStopCount: number = 0;
  @StorageLink('skipFinish') skipFinish: boolean = false;
  resultDialogController: CustomDialogController = new CustomDialogController({
    builder: ResultDialog({
      title: this.resultTitle,
      result: this.resultContent,
    })
  })
  registerDialogController: CustomDialogController = new CustomDialogController({
    builder: TaskInfoDialog({
      onConfirm: (abilityName: string, taskId: number) => {
        AppStorage.setOrCreate('taskAbilityName', abilityName);
        AppStorage.setOrCreate('taskId', taskId);
        backgroundLoaderModel.registerTask(abilityName, taskId).then((result: string) => {
          this.resultTitle = 'registerTask Result';
          this.resultContent = `abilityName: ${abilityName}\ntaskId: ${taskId}\n\n${result}`;
          this.resultDialogController.open();
        });
      }
    })
  })
  getTaskInfoDialogController: CustomDialogController = new CustomDialogController({
    builder: TaskIdDialog({
      onConfirm: (taskId: number) => {
        backgroundLoaderModel.getTaskInfo(taskId).then((result: string) => {
          this.resultTitle = 'getTaskInfo Result';
          this.resultContent = `taskId: ${taskId}\n\n${result}`;
          this.resultDialogController.open();
        });
      }
    })
  })
  unregisterTaskDialogController: CustomDialogController = new CustomDialogController({
    builder: TaskInfoDialog({
      onConfirm: (abilityName: string, taskId: number) => {
        backgroundLoaderModel.unregisterTask(abilityName, taskId).then((result: string) => {
          this.resultTitle = 'unregisterTask Result';
          this.resultContent = `abilityName: ${abilityName}\ntaskId: ${taskId}\n\n${result}`;
          this.resultDialogController.open();
        });
      }
    })
  })

  build() {
    Column() {
      Text($r('app.string.title_test'))
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .margin({ top: 20, bottom: 20})

      Text(`ON_START count: ${this.onStartCount}`)
        .fontSize(16)
        .margin({ bottom: 8 })

      Text(`ON_STOP count: ${this.onStopCount}`)
        .fontSize(16)
        .margin({ bottom: 16 })

      Row() {
        Text($r('app.string.label_skip_finish'))
          .fontSize(16)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.skipFinish })
          .onChange((isOn: boolean) => {
            this.skipFinish = isOn;
          })
      }
      .width('100%')
      .margin({ bottom: 16 })

      Grid() {
        GridItem() {
          Button($r('app.string.button_register_task'))
            .width('100%')
            .onClick(() => {
              this.registerDialogController.open();
            })
        }

        GridItem() {
          Button($r('app.string.button_get_task_info'))
            .width('100%')
            .onClick(() => {
              this.getTaskInfoDialogController.open();
            })
        }

        GridItem() {
          Button($r('app.string.button_unregister_task'))
            .width('100%')
            .onClick(() => {
              this.unregisterTaskDialogController.open();
            })
        }
      }
      .columnsTemplate('1fr 1fr')
      .rowsGap(10)
      .columnsGap(10)
      .width('100%')
      .padding(10)
    }
    .width('100%')
    .height('100%')
    .padding(10)
  }
}
