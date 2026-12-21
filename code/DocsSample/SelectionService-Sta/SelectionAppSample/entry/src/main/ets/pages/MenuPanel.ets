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

// [Start MenuPanel]
import { SelectionModel } from '../models/SelectionModel';
import { PanelInfo, PanelType } from '@ohos.selectionInput.SelectionPanel';
import selectionManager from '@ohos.selectionInput.selectionManager';
import SelectionExtensionContext from '@ohos.selectionInput.SelectionExtensionContext';
import Want from '@ohos.app.ability.Want';
import { BusinessError } from '@ohos.base';
import hilog from '@ohos.hilog';
import {Entry, Text, Column, Component, Button, ClickEvent } from '@ohos.arkui.component';
import { State } from '@ohos.arkui.stateManagement';

@Entry
@Component
struct MenuPanel {
  @State message: string = 'MenuPanel';
  selectionInfo: selectionManager.SelectionInfo | undefined = undefined;

  async createMainPanel(): Promise<void> {
    this.selectionInfo = SelectionModel.getInstance()?.getSelectionInfo();
    const existingPanel = SelectionModel.getInstance()?.getSelectionPanel();
    if (existingPanel !== undefined) {
      try {
        if (this.selectionInfo !== undefined) {
          await existingPanel.moveToGlobalDisplay(
            (this.selectionInfo as selectionManager.SelectionInfo).startDisplayX + 100,
            (this.selectionInfo as selectionManager.SelectionInfo).startDisplayY + 100);
        }
        await existingPanel.show();
        hilog.info(0x0000, 'SelectionExtensionAbility', 'Succeed to reuse existing main panel.');
        return;
      } catch (error) {
        hilog.error(0x0000, 'SelectionExtensionAbility', `Failed to reuse existing panel: ${JSON.stringify(error)}`);
        try {
          selectionManager.destroyPanel(existingPanel);
        } catch (destroyError) {
          hilog.error(0x0000, 'SelectionExtensionAbility',
            `Failed to destroyPanel on reuse failure: ${JSON.stringify(destroyError)}`);
        }
        SelectionModel.getInstance()?.setSelectionPanel(undefined);
      }
    }
    await this.createNewPanel();
  }

  async createNewPanel(): Promise<void> {
    const panelInfo: PanelInfo = {
      panelType: PanelType.MAIN_PANEL,
      x: 0,
      y: 0,
      width: 1500,
      height: 1000
    }
    const contextTemp: SelectionExtensionContext | undefined = SelectionModel.getInstance()?.getContext();
    if (contextTemp !== undefined) {
      let panel: selectionManager.Panel;
      try {
        panel = await selectionManager.createPanel(contextTemp, panelInfo);
      } catch (error) {
        hilog.error(0x0000, 'SelectionExtensionAbility',
          `Failed to createPanel, error code: ${error.code}, error message: ${error.message}`);
        return;
      }
      SelectionModel.getInstance()?.setSelectionPanel(panel);
      hilog.info(0x0000, 'SelectionExtensionAbility', 'Succeed to create main panel');
      if (this.selectionInfo !== undefined) {
        try {
          await panel.moveToGlobalDisplay(
            (this.selectionInfo as selectionManager.SelectionInfo).startDisplayX + 100,
            (this.selectionInfo as selectionManager.SelectionInfo).startDisplayY + 100);
        } catch (error) {
          hilog.error(0x0000, 'SelectionExtensionAbility',
            `Failed to move main panel, error code: ${error.code}, error message: ${error.message}`);
          try {
            selectionManager.destroyPanel(panel);
          } catch (destroyError) {
            hilog.error(0x0000, 'SelectionExtensionAbility',
              `Failed to destroyPanel after move failure: ${JSON.stringify(destroyError)}`);
          }
          SelectionModel.getInstance()?.setSelectionPanel(undefined);
          return;
        }
      }
      try {
        panel.onDestroy(() => {
          hilog.info(0x0000, 'SelectionExtensionAbility', 'panel has destroyed');
          SelectionModel.getInstance()?.setSelectionPanel(undefined);
        });
      } catch (error) {
        hilog.error(0x0000, 'SelectionExtensionAbility', 'Failed to listen window destroy');
      }
      try {
        await panel.setUiContent('pages/MainPanel');
        hilog.info(0x0000, 'SelectionExtensionAbility', 'Succeed to setUiContent [pages/MainPanel].');
      } catch (error) {
        hilog.error(0x0000, 'SelectionExtensionAbility',
          `Failed to setUiContent of main panel, error code: ${error.code}, error message: ${error.message}`);
        try {
          selectionManager.destroyPanel(panel);
        } catch (destroyError) {
          hilog.error(0x0000, 'SelectionExtensionAbility',
            `Failed to destroyPanel after setUiContent failure: ${JSON.stringify(destroyError)}`);
        }
        SelectionModel.getInstance()?.setSelectionPanel(undefined);
        return;
      }
      try {
        await panel.show();
        hilog.info(0x0000, 'SelectionExtensionAbility', 'Succeed to show main panel.');
      } catch (error) {
        hilog.error(0x0000, 'SelectionExtensionAbility',
          `Failed to show main panel, error code: ${error.code}, error message: ${error.message}`);
        try {
          selectionManager.destroyPanel(panel);
        } catch (destroyError) {
          hilog.error(0x0000, 'SelectionExtensionAbility',
            `Failed to destroyPanel after show failure: ${JSON.stringify(destroyError)}`);
        }
        SelectionModel.getInstance()?.setSelectionPanel(undefined);
      }
    }
  }

  startEntryAbility() {   // 拉起应用
    const wantAbility: Want = {
      bundleName: 'com.selection.selectionapplication',   // 应用的bundleName
      abilityName: 'EntryAbility',    // 应用的abilityName
    };
    const context: SelectionExtensionContext | undefined = SelectionModel.getInstance()?.getContext();
    if (context !== undefined) {
      context.startAbility(wantAbility)
        .then(() => {
          hilog.info(0x0000, 'SelectionExtensionAbility', `startAbility success, want: ${wantAbility.abilityName}`);
        })
        .catch((error: BusinessError) => {
          hilog.error(0x0000, 'SelectionExtensionAbility', `startAbility failed, error: ${JSON.stringify(error)}`);
        });
    }
  }

  build() {
    Column() {
      Button('click to show MAIN_PANEL')
        .onClick(() => {
          this.createMainPanel().catch((error: BusinessError) => {
            hilog.error(0x0000, 'SelectionExtensionAbility', `createMainPanel failed: ${JSON.stringify(error)}`);
          });
        })
      Button('start EntryAbility')
        .onClick(() => {
          this.startEntryAbility();
        })
    }
    .backgroundColor('#AAFFFF')
    .height('100%')
    .width('100%')
  }
}
// [End MenuPanel]