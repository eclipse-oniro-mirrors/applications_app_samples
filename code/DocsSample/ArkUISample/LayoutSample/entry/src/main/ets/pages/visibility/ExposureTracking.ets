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

// [Start visibility_exposure_tracking]
class ListDataSource implements IDataSource {
  private list: number[] = [];
  private listeners: DataChangeListener[] = [];

  constructor(list: number[]) {
    this.list = list;
  }

  totalCount(): number {
    return this.list.length;
  }

  getData(index: number): number {
    return this.list[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const pos = this.listeners.indexOf(listener);
    if (pos >= 0) {
      this.listeners.splice(pos, 1);
    }
  }

  notifyDataDelete(index: number): void {
    this.listeners.forEach(listener => {
      listener.onDataDelete(index);
    });
  }

  notifyDataAdd(index: number): void {
    this.listeners.forEach(listener => {
      listener.onDataAdd(index);
    });
  }

  public deleteItem(index: number): void {
    this.list.splice(index, 1);
    this.notifyDataDelete(index);
  }

  public insertItem(index: number, data: number): void {
    this.list.splice(index, 0, data);
    this.notifyDataAdd(index);
  }
}

class ExposureTrackingData {
  // 使用一个map记录当前正在展示的广告位，以及它开始被展示的时间戳，以便在它不可见时可以计算在屏幕上的展示时长
  private visibleAdvertisingInfos = new Map<string, number>();
  // 使用一个map记录每个广告位的展示总时长
  private exposureData = new Map<string, number>();

  constructor() {
  }

  notifyAdvertisingSlotIsAppearing(slot: string): void {
    // 广告位开始展示，记录起始时间戳
    let startTimestamp = Date.now();
    this.visibleAdvertisingInfos.set(slot, startTimestamp);
  }

  notifyAdvertisingSlotIsDisappearing(slot: string): void {
    // 广告位开始消失，计算本次展示时长，并累加到总时长数据中
    let endTimestamp: number = Date.now();
    let advertisingInfo = this.visibleAdvertisingInfos.get(slot);
    let duration: number = 0;
    if (advertisingInfo) {
      duration = endTimestamp - advertisingInfo.valueOf();
    }
    // 刷新展示总时长
    this.updateExposureData(slot, duration);
    // 从当前可见的map中删除这个广告位信息
    this.visibleAdvertisingInfos.delete(slot);
  }

  notifyPageHiding(): void {
    // 页面正在退出，上报统计数据
    this.reportData();
  }

  updateExposureData(slot: string, duration: number) {
    if (duration <= 0) {
      return;
    }
    let oldDuration = 0;
    let dataItem = this.exposureData.get(slot);
    if (dataItem) {
      oldDuration = dataItem.valueOf();
    }
    this.exposureData.set(slot, oldDuration + duration);
  }

  consumeAllCurrentVisibleSlots(): void {
    this.visibleAdvertisingInfos.forEach((value: number, key: string) => {
      this.notifyAdvertisingSlotIsDisappearing(key);
    });
    this.visibleAdvertisingInfos.clear();
  }

  reportData(): void {
    // 上报之前先将当前正在展示的广告位统计信息刷新到总时长
    this.consumeAllCurrentVisibleSlots();
    // 发送数据到分析平台
    console.info(`曝光数据上报: ` + Array.from(this.exposureData));
    // 上报后清空
    this.exposureData.clear();
  }
}

@Entry
@ComponentV2
struct ExposureTrackingPage {
  private data: ListDataSource =
    new ListDataSource([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20]);
  private exposureData = new ExposureTrackingData();

  onPageHide(): void {
    // 在页面退出时，上报统计数据到分析平台
    this.exposureData.notifyPageHiding();
  }

  build() {
    Column() {
      List({ space: 20, initialIndex: 0 }) {
        LazyForEach(this.data, (item: number) => {
          ListItem() {
            Text(this.getAdvertisingSlotInfo(item))
              .width('100%')
              .height(100)
              .fontSize(20)
              .fontColor(Color.White)
              .textAlign(TextAlign.Center)
              .borderRadius(10)
              .backgroundColor(this.calculateItemBackgroundColor(item))
          }
          // 为每一个列表条目都增加一个可见性监听回调，给定阈值0.5，即如果广告位在屏幕上显示超过自身一半，就认为已经曝光；
          // 尽管这里代码只写了一行，但实际会为每个显示出来的列表项都绑定一个回调，因此这里我们使用可控制计算频率的回调接口。
          .onVisibleAreaApproximateChange({ ratios: [0.5], expectedUpdateInterval: 500 },
            (isExpanding: boolean, currentRatio: number) => {
              this.handleExposureTracking(item, isExpanding, currentRatio);
            })
        }, (item: number) => item.toString())
      }
      .listDirection(Axis.Vertical)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('90%')
      .margin(5)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(0xDCDCDC)
    .padding({ top: 5 })
  }

  private isAdvertisingSlot(index: number): boolean {
    // 假设每隔5个组件就是一个广告位
    return (index % 5 == 0);
  }

  private calculateAdvertisingSlot(index: number): number | null {
    if (this.isAdvertisingSlot(index)) {
      return (index / 5);
    }
    return null;
  }

  private calculateItemBackgroundColor(index: number): Color {
    if (this.isAdvertisingSlot(index)) {
      return Color.Green;
    }

    return Color.Gray;
  }

  private getAdvertisingSlotInfo(index: number): string {
    let advertisingSlot = this.calculateAdvertisingSlot(index);
    if (advertisingSlot !== null) {
      return advertisingSlot + ' 号广告位';
    }
    return '普通内容 ' + index;
  }

  private handleExposureTracking(index: number, isExpanding: boolean, currentRatio: number): void {
    if (!this.isAdvertisingSlot(index)) {
      // 不处理非广告位
      return;
    }
    let slot = this.getAdvertisingSlotInfo(index);
    if (isExpanding) {
      // 可见比例正在增大，说明组件正在出现
      this.exposureData.notifyAdvertisingSlotIsAppearing(slot);
      return;
    }
    // 可见比例正在减小，说明组件正在消失
    this.exposureData.notifyAdvertisingSlotIsDisappearing(slot);
  }
}
// [End visibility_exposure_tracking]
