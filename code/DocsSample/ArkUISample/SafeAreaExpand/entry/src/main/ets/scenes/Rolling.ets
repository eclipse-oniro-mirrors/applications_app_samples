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

// [Start safe_area_expand_rolling]
// 将标题栏和输入栏的背景铺到窗口边缘，再切换列表裁剪范围观察上下两端的消息。
// 示例中$r('app.string.*')资源位于resources/base/element/string.json，单独编译请复制或替换为展示文本。
interface TrailMessage {
  id: number;
  text: ResourceStr;
  mine: boolean;
}

@Entry
@Component
struct Rolling {
  @State extended: boolean = false;
  @State draft: string = '';
  @State messages: TrailMessage[] = [
    { id: 1, text: $r('app.string.chat_message_01'), mine: false },
    { id: 2, text: $r('app.string.chat_message_02'), mine: true },
    { id: 3, text: $r('app.string.chat_message_03'), mine: false },
    { id: 4, text: $r('app.string.chat_message_04'), mine: true },
    { id: 5, text: $r('app.string.chat_message_05'), mine: false },
    { id: 6, text: $r('app.string.chat_message_06'), mine: true },
    { id: 7, text: $r('app.string.chat_message_07'), mine: false },
    { id: 8, text: $r('app.string.chat_message_08'), mine: true },
    { id: 9, text: $r('app.string.chat_message_09'), mine: false },
    { id: 10, text: $r('app.string.chat_message_10'), mine: true },
    { id: 11, text: $r('app.string.chat_message_11'), mine: false },
    { id: 12, text: $r('app.string.chat_message_12'), mine: true },
    { id: 13, text: $r('app.string.chat_message_13'), mine: false },
    { id: 14, text: $r('app.string.chat_message_14'), mine: true },
    { id: 15, text: $r('app.string.chat_message_15'), mine: false },
    { id: 16, text: $r('app.string.chat_message_16'), mine: true }
  ];

  private send(): void {
    const text = this.draft.trim();
    if (text.length > 0) {
      this.messages = [...this.messages, { id: this.messages.length + 1, text: text, mine: true }];
      this.draft = '';
    }
  }

  build() {
    Stack() {
      Stack() {
        List({ space: 10 }) {
          ForEach(this.messages, (message: TrailMessage) => {
            ListItem() {
              Row({ space: 8 }) {
                if (!message.mine) {
                  Text($r('app.string.avatar_initial'))
                    .width(30)
                    .height(30)
                    .textAlign(TextAlign.Center)
                    .borderRadius(15)
                    .backgroundColor('#367779')
                    .fontColor(Color.White)
                }
                Text(message.text)
                  .fontSize(15)
                  .fontColor('#173D45')
                  .constraintSize({ maxWidth: '76%' })
                  .padding({ left: 12, right: 12, top: 15, bottom: 15 })
                  .backgroundColor(message.mine ? '#B8E2D7' : '#FFFFFF')
                  .borderRadius(14)
              }
              .width('100%')
              .padding({ left: 14, right: 14 })
              .justifyContent(message.mine ? FlexAlign.End : FlexAlign.Start)
            }
          }, (message: TrailMessage) => message.id.toString())
        }
        .width('100%')
        .height('100%')
        .id('chat-list')
        // 切换子项的可见范围，List的布局范围和首尾停靠位置保持一致。
        .clipContent(this.extended ? ContentClipMode.SAFE_AREA : ContentClipMode.CONTENT_ONLY)
      }
      .width('100%')
      .height('100%')
      .safeAreaPadding({ top: 62, bottom: 60 })

      Column() {
        Row({ space: 10 }) {
          Text($r('app.string.avatar_initial'))
            .width(38)
            .height(38)
            .textAlign(TextAlign.Center)
            .borderRadius(19)
            .backgroundColor('#367779')
            .fontColor(Color.White)
          Column({ space: 2 }) {
            Text($r('app.string.contact_name'))
              .fontSize(19)
              .fontWeight(FontWeight.Medium)
              .fontColor('#173D45')
            Text($r('app.string.conversation_title'))
              .fontSize(12)
              .fontColor('#3C6264')
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Button(this.extended ? $r('app.string.clip_extended') : $r('app.string.clip_default'))
            .id('clip-toggle')
            .height(32)
            .fontSize(12)
            .backgroundColor('#256B64')
            .onClick(() => {
              this.extended = !this.extended;
            })
        }
        .width('100%')
        .height(62)
        .id('chat-header')
        .padding({ left: 14, right: 14 })
        // 只延伸背景，标题和裁剪按钮继续按安全区域布局。
        .background('#BDEAF6F5', { ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP] })

        Blank()

        Row({ space: 8 }) {
          TextInput({ text: this.draft, placeholder: $r('app.string.message_hint') })
            .layoutWeight(1)
            .height(38)
            .onChange((value: string) => {
              this.draft = value;
            })
          Button($r('app.string.send_message')).height(36).backgroundColor('#256B64').onClick(() => this.send())
        }
        .width('100%')
        .height(60)
        .id('chat-input-bar')
        .padding({ left: 14, right: 14 })
        .background('#BDEAF6F5', { ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM] })
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    .background('#D9EAE9')
  }
}
// [End safe_area_expand_rolling]
