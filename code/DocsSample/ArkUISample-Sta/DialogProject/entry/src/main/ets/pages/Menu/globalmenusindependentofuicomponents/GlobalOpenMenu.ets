'use static'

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

import {
  Entry,
  Component,
  Column,
  Button,
  ButtonType,
  NavDestination,
  Builder,
  FrameNode,
  UIContext,
  ComponentContent,
  wrapBuilder,
  Menu,
  MenuItem,
  Placement,
  MenuOptions,
  $r
} from '@kit.ArkUI';
import { PromptAction } from '@ohos.arkui.UIContext';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = '[Sample_dialogproject]';
const DOMAIN: int = 0xFF00;

export class Params {
  public message: string = '';

  constructor(message: string) {
    this.message = message;
  }
}

// [Start build_text]
@Builder
export function buildText(params: Params): void {
  Column(undefined) {
    Menu() {
      MenuItem({ startIcon: $r('app.media.app_icon'), content: '菜单选项1' })
      MenuItem({ startIcon: $r('app.media.app_icon'), content: '菜单选项2' })
    }
  }
  .width('80%')
  .padding('20lpx')
}

// [End build_text]

@Entry
@Component
export struct OpenPopup {
  message: Params = new Params('hello');
  private uiContext: UIContext = this.getUIContext();
  public promptAction: PromptAction = this.uiContext.getPromptAction();
  // [Start content_node]
  private contentNode: ComponentContent<Params> =
    new ComponentContent<Params>(this.getUIContext(), wrapBuilder(buildText), this.message);
  // [End content_node]
  // [Start menu_options]
  private options: MenuOptions = { enableArrow: true, placement: Placement.Bottom } as MenuOptions;

  // [End menu_options]

  openMenu(): void {
    let frameNode: FrameNode | null = this.uiContext.getFrameNodeByUniqueId(this.getUniqueId());
    let targetId: int = frameNode?.getChild(0)?.getUniqueId() as int;
    // [Start open_menu]
    this.getUIContext().getPromptAction()
      .openMenu(this.contentNode, { id: 'button' }, {
        enableArrow: true
      })
      .then(() => {
        hilog.info(DOMAIN, 'globalOpenMenu', 'openMenu success');
      })
      .catch((err) => {
        hilog.error(DOMAIN, 'globalOpenMenu', 'openMenu error: %{public}s', err);
      });
    // [End open_menu]
    setTimeout((): void => {
      this.updateMenu();
    }, 2000);
    setTimeout((): void => {
      this.closeMenu();
    }, 4000);
  }

  updateMenu(): void {
    // [Start update_menu]
    this.getUIContext().getPromptAction()
      .updateMenu(this.contentNode, {
        enableArrow: false
      }, true)
      .then(() => {
        hilog.info(DOMAIN, 'globalOpenMenu', 'updateMenu success');
      })
      .catch((err) => {
        hilog.error(DOMAIN, 'globalOpenMenu', 'updateMenu error: %{public}s', err);
      });
    // [End update_menu]
  }

  closeMenu(): void {
    // [Start close_menu]
    this.getUIContext().getPromptAction()
      .closeMenu(this.contentNode)
      .then(() => {
        hilog.info(DOMAIN, 'globalOpenMenu', 'closeMenu success');
      })
      .catch((err) => {
        hilog.error(DOMAIN, 'globalOpenMenu', 'closeMenu error: %{public}s', err);
      });
    // [End close_menu]
  }

  build(): void {
    NavDestination() {
      Column(undefined) {
        Button('OpenMenu', { type: ButtonType.Normal, stateEffect: true })
          .borderRadius('16lpx')
          .width('80%')
          .margin(10)
          .onClick((): void => {
            // [Start frame_node]
            let frameNode: FrameNode | null = this.getUIContext().getFrameNodeByUniqueId(this.getUniqueId());
            let targetId: int = frameNode?.getChild(0)?.getUniqueId() as int;
            // [End frame_node]
            this.openMenu();
          })
          .id('button')
      }
    }
  }
}
