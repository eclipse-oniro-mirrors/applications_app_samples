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

import { LengthMetrics } from '@kit.ArkUI';
import type { UIContext } from '@kit.ArkUI';
import {
  registerContentChange,
  unregisterContentChange
} from 'libentry.so';
import type { ContentChangeEvent, ContentChangeOptions, RegistrationResult } from 'libentry.so';
import { failure } from '../common/Collection';

const MAX_LOG_ENTRIES: number = 30;
const SCROLL_ROWS: number = 30;

interface EventRecord {
  typeName: string;
  timestamp: string;
  durationNs: number;
  json: string;
}

interface PopupVisibilityEvent {
  isVisible: boolean;
}

@Entry
@Component
struct ChangeEventPage {
  @State withStart: boolean = true;
  @State watchPage: boolean = true;
  @State watchScroll: boolean = true;
  @State watchOverlay: boolean = true;
  @State ignoreScrollBy: boolean = false;
  @State ignoreScrollTo: boolean = false;
  @State ignoreToast: boolean = false;
  @State registered: boolean = false;
  @State subscriptionId: number = 0;
  @State status: string = '';
  @State events: EventRecord[] = [];
  @State swiperIndex: number = 0;
  @State tabsIndex: number = 0;
  @State popupVisible: boolean = false;
  private scroller: Scroller = new Scroller();
  private rows: number[] = [];
  private popupMessage: string = '';

  aboutToAppear(): void {
    for (let index: number = 0; index < SCROLL_ROWS; index++) {
      this.rows.push(index);
    }
    // The popup message option only accepts a plain string, so the resource is resolved once here.
    this.popupMessage = this.getUIContext().getHostContext()?.resourceManager
      .getStringSync($r('app.string.change_popup_message').id) ?? '';
  }

  aboutToDisappear(): void {
    // Keyed on the subscription id instead of the registered flag: a failed re-registration can
    // leave an active subscription while the flag is false, and that subscription still needs to
    // be removed when the page exits.
    if (this.subscriptionId !== 0) {
      try {
        const code: number = unregisterContentChange(this.getUIContext(), this.subscriptionId);
        if (code === 0) {
          this.subscriptionId = 0;
          this.registered = false;
        } else {
          this.status = `code=${code}`;
        }
      } catch (error) {
        this.status = failure(error);
      }
    }
  }

  // [Start ui_change_event_register_ets]
  private register(): void {
    if (!this.watchPage && !this.watchScroll && !this.watchOverlay) {
      this.status = failure(new Error('eventMask must contain at least one category'));
      return;
    }
    try {
      const context: UIContext = this.getUIContext();
      const options: ContentChangeOptions = {
        withStart: this.withStart,
        watchPage: this.watchPage,
        watchScroll: this.watchScroll,
        watchOverlay: this.watchOverlay,
        ignoreScrollBy: this.ignoreScrollBy,
        ignoreScrollTo: this.ignoreScrollTo,
        ignoreToast: this.ignoreToast
      };
      const result: RegistrationResult =
        registerContentChange(context, options, (event: ContentChangeEvent) => this.onEvent(event));
      this.registered = result.code === 0;
      this.subscriptionId = result.id;
      this.status = this.registered ? `subscriptionId=${result.id} eventMask=${result.eventMask} ` +
        `ignoreMask=${result.ignoreMask}` : `code=${result.code}`;
    } catch (error) {
      this.status = failure(error);
    }
  }

  private unregister(): void {
    try {
      const code: number = unregisterContentChange(this.getUIContext(), this.subscriptionId);
      this.status = `code=${code}`;
      if (code === 0) {
        this.registered = false;
        this.subscriptionId = 0;
      }
    } catch (error) {
      this.status = failure(error);
    }
  }
  // [End ui_change_event_register_ets]

  // [Start ui_change_event_receive]
  private onEvent(event: ContentChangeEvent): void {
    const record: EventRecord = {
      typeName: event.typeName,
      timestamp: event.timestamp,
      durationNs: event.durationNs,
      json: event.json.length > 0 ? event.json : '-'
    };
    this.events.unshift(record);
    if (this.events.length > MAX_LOG_ENTRIES) {
      this.events.splice(MAX_LOG_ENTRIES);
    }
  }
  // [End ui_change_event_receive]

  private scrollDown(): void {
    this.scroller.scrollTo({ xOffset: 0, yOffset: this.scroller.currentOffset().yOffset + 120,
      animation: { duration: 300, curve: Curve.Linear } });
  }

  private scrollTop(): void {
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0, animation: { duration: 300, curve: Curve.Linear } });
  }

  private scrollByStep(): void {
    this.scroller.scrollBy(0, 100);
  }

  private nextSwiper(): void {
    this.swiperIndex = (this.swiperIndex + 1) % 3;
  }

  private nextTabs(): void {
    this.tabsIndex = (this.tabsIndex + 1) % 3;
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text($r('app.string.change_page_title'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        Text($r('app.string.change_page_intro'))
          .fontSize(14)
          .fontColor(Color.Gray)
        Text($r('app.string.change_page_hilog_hint'))
          .fontSize(12)
          .fontColor(Color.Blue)

        Text($r('app.string.change_section_register'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .margin({ top: 8 })
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Toggle({ type: ToggleType.Switch, isOn: this.withStart })
              .id('toggleWithStart')
              .onChange((value: boolean) => { this.withStart = value; })
            Text($r('app.string.change_option_with_start'))
              .fontSize(14)
          }
          Text($r('app.string.change_event_mask_caption'))
            .fontSize(12)
            .fontColor(Color.Gray)
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(6) } }) {
            Row({ space: 8 }) {
              Toggle({ type: ToggleType.Checkbox, isOn: this.watchPage })
                .id('toggleCategoryPage')
                .onChange((value: boolean) => { this.watchPage = value; })
              Text($r('app.string.change_category_page'))
                .fontSize(14)
            }
            Row({ space: 8 }) {
              Toggle({ type: ToggleType.Checkbox, isOn: this.watchScroll })
                .id('toggleCategoryScroll')
                .onChange((value: boolean) => { this.watchScroll = value; })
              Text($r('app.string.change_category_scroll'))
                .fontSize(14)
            }
            Row({ space: 8 }) {
              Toggle({ type: ToggleType.Checkbox, isOn: this.watchOverlay })
                .id('toggleCategoryOverlay')
                .onChange((value: boolean) => { this.watchOverlay = value; })
              Text($r('app.string.change_category_overlay'))
                .fontSize(14)
            }
          }
          Text($r('app.string.change_ignore_mask_caption'))
            .fontSize(12)
            .fontColor(Color.Gray)
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(6) } }) {
            Row({ space: 8 }) {
              Toggle({ type: ToggleType.Checkbox, isOn: this.ignoreScrollBy })
                .id('toggleIgnoreScrollBy')
                .onChange((value: boolean) => { this.ignoreScrollBy = value; })
              Text($r('app.string.change_ignore_scrollby'))
                .fontSize(14)
            }
            Row({ space: 8 }) {
              Toggle({ type: ToggleType.Checkbox, isOn: this.ignoreScrollTo })
                .id('toggleIgnoreScrollTo')
                .onChange((value: boolean) => { this.ignoreScrollTo = value; })
              Text($r('app.string.change_ignore_scrollto'))
                .fontSize(14)
            }
            Row({ space: 8 }) {
              Toggle({ type: ToggleType.Checkbox, isOn: this.ignoreToast })
                .id('toggleIgnoreToast')
                .onChange((value: boolean) => { this.ignoreToast = value; })
              Text($r('app.string.change_ignore_toast'))
                .fontSize(14)
            }
          }
          Row({ space: 12 }) {
            Button($r('app.string.change_register_button'))
              .id('changeRegisterButton')
              .enabled(!this.registered)
              .onClick(() => { this.register(); })
            Button($r('app.string.change_unregister_button'))
              .id('changeUnregisterButton')
              .enabled(this.subscriptionId !== 0)
              .onClick(() => { this.unregister(); })
          }
          Text(this.status)
            .id('changeStatus')
            .fontSize(12)
            .fontColor(Color.Gray)
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .padding(12)
        .border({ width: 1, color: $r('app.color.panel_border_color') })
        .borderRadius(8)

        Text($r('app.string.change_section_scenario'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .margin({ top: 8 })
        Column({ space: 8 }) {
          Text($r('app.string.change_scenario_page_caption'))
            .fontSize(12)
            .fontColor(Color.Gray)
          Button($r('app.string.change_push_page_button'))
            .id('changePushPageButton')
            .onClick(() => {
              this.getUIContext().getRouter().pushUrl({ url: 'pages/ChangeSubPage' });
            })
          Text($r('app.string.change_scenario_scroll_caption'))
            .fontSize(12)
            .fontColor(Color.Gray)
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(6) } }) {
            Button($r('app.string.change_scroll_down_button'))
              .id('changeScrollDownButton')
              .onClick(() => { this.scrollDown(); })
            Button($r('app.string.change_scroll_top_button'))
              .id('changeScrollTopButton')
              .onClick(() => { this.scrollTop(); })
            Button($r('app.string.change_scroll_by_button'))
              .id('changeScrollByButton')
              .onClick(() => { this.scrollByStep(); })
          }
          Scroll(this.scroller) {
            Column() {
              ForEach(this.rows, (row: number) => {
                Text($r('app.string.change_scroll_row', row))
                  .fontSize(14)
                  .height(36)
                  .width('100%')
              }, (row: number) => `row_${row}`)
            }
          }
          .id('changeScrollArea')
          .height(160)
          .width('100%')
          .backgroundColor($r('app.color.scroll_area_background'))
          Text($r('app.string.change_scenario_overlay_caption'))
            .fontSize(12)
            .fontColor(Color.Gray)
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(6) } }) {
            Button($r('app.string.change_dialog_button'))
              .id('changeDialogButton')
              .onClick(() => {
                this.getUIContext().showAlertDialog({
                  title: $r('app.string.change_dialog_title'),
                  message: $r('app.string.change_dialog_message'),
                  confirm: {
                    value: $r('app.string.change_dialog_confirm'),
                    action: () => {}
                  }
                });
              })
            Button($r('app.string.change_toast_button'))
              .id('changeToastButton')
              .onClick(() => {
                this.getUIContext().getPromptAction().showToast({
                  message: $r('app.string.change_toast_message'),
                  duration: 2000
                });
              })
            Button($r('app.string.change_popup_button'))
              .id('changePopupButton')
              .onClick(() => { this.popupVisible = !this.popupVisible; })
              .bindPopup(this.popupVisible, {
                message: this.popupMessage,
                onStateChange: (event: PopupVisibilityEvent) => { this.popupVisible = event.isVisible; }
              })
          }
          Text($r('app.string.change_scenario_swiper_caption'))
            .fontSize(12)
            .fontColor(Color.Gray)
          Row({ space: 12 }) {
            Button($r('app.string.change_swiper_next_button'))
              .id('changeSwiperNextButton')
              .onClick(() => { this.nextSwiper(); })
            Text($r('app.string.change_swiper_state', this.swiperIndex))
              .fontSize(14)
              .fontColor(Color.Gray)
          }
          Swiper() {
            Text($r('app.string.swiper_item_0'))
              .width('100%')
              .height(80)
              .textAlign(TextAlign.Center)
              .backgroundColor($r('app.color.swiper_item_background'))
            Text($r('app.string.swiper_item_1'))
              .width('100%')
              .height(80)
              .textAlign(TextAlign.Center)
              .backgroundColor($r('app.color.swiper_item_background_alt'))
            Text($r('app.string.swiper_item_2'))
              .width('100%')
              .height(80)
              .textAlign(TextAlign.Center)
              .backgroundColor($r('app.color.swiper_item_background'))
          }
          .id('changeSwiper')
          .height(84)
          .width('100%')
          .loop(false)
          .index(this.swiperIndex)
          .onChange((index: number) => { this.swiperIndex = index; })
          Text($r('app.string.change_scenario_tabs_caption'))
            .fontSize(12)
            .fontColor(Color.Gray)
          Button($r('app.string.change_tabs_next_button'))
            .id('changeTabsNextButton')
            .onClick(() => { this.nextTabs(); })
          Tabs({ index: this.tabsIndex }) {
            TabContent() {
              Text($r('app.string.tabs_item_0'))
                .width('100%')
                .height(60)
                .textAlign(TextAlign.Center)
            }
            .tabBar($r('app.string.tabs_item_0'))
            TabContent() {
              Text($r('app.string.tabs_item_1'))
                .width('100%')
                .height(60)
                .textAlign(TextAlign.Center)
            }
            .tabBar($r('app.string.tabs_item_1'))
            TabContent() {
              Text($r('app.string.tabs_item_2'))
                .width('100%')
                .height(60)
                .textAlign(TextAlign.Center)
            }
            .tabBar($r('app.string.tabs_item_2'))
          }
          .id('changeTabs')
          .height(120)
          .width('100%')
          .barPosition(BarPosition.Start)
          .onChange((index: number) => { this.tabsIndex = index; })
        }
        .alignItems(HorizontalAlign.Start)

        Text($r('app.string.change_section_log'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .margin({ top: 8 })
        Row({ space: 12 }) {
          Text($r('app.string.change_event_count', this.events.length))
            .fontSize(14)
            .layoutWeight(1)
          Button($r('app.string.change_clear_log_button'))
            .id('changeClearLogButton')
            .onClick(() => { this.events = []; })
        }
        .width('100%')
        List({ space: 4 }) {
          ForEach(this.events, (record: EventRecord, index: number) => {
            ListItem() {
              Column({ space: 2 }) {
                Text(record.typeName)
                  .fontSize(12)
                  .fontColor(Color.Blue)
                Text(`timestamp=${record.timestamp}`)
                  .fontSize(10)
                  .fontColor(Color.Gray)
                if (record.durationNs > 0) {
                  Text(`durationNs=${record.durationNs}`)
                    .fontSize(10)
                    .fontColor(Color.Gray)
                }
                Text(record.json)
                  .fontSize(10)
                  .fontColor(Color.Gray)
                  .maxLines(3)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .width('100%')
              .padding(6)
              .backgroundColor($r('app.color.event_record_background'))
              .borderRadius(4)
            }
          }, (record: EventRecord, index: number) => `${record.timestamp}_${index}`)
        }
        .id('changeEventList')
        .height(240)
        .width('100%')
        .padding(4)
        .border({ width: 1, color: $r('app.color.panel_border_color') })
        .borderRadius(8)
      }
      .alignItems(HorizontalAlign.Start)
      .padding(16)
    }
    .id('changePageScroll')
    .height('100%')
    .width('100%')
  }
}
