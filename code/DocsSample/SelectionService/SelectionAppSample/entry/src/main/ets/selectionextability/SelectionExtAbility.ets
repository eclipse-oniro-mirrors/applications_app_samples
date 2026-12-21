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

// [Start SelectionExtAbility]
import { selectionManager, PanelInfo, PanelType, SelectionExtensionAbility } from '@kit.BasicServicesKit';
import { SelectionModel } from '../models/SelectionModel';
import { Want } from '@kit.AbilityKit';
import { rpc } from '@kit.IPCKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

class SelectionAbilityStub extends rpc.RemoteObject {
  constructor(des: string) {
    super(des);
  }

  onRemoteMessageRequest(
    code: number,
    data: rpc.MessageSequence,
    reply: rpc.MessageSequence,
    options: rpc.MessageOption
  ): boolean | Promise<boolean> {
    return true;
  }
}

class SelectionExtAbility extends SelectionExtensionAbility {
  private panel_: selectionManager.Panel | undefined = undefined;
  private selectionCompletedCallback: ((info: selectionManager.SelectionInfo) => void) | undefined = undefined;
  private creatingPanel: Promise<void> | undefined = undefined;

  onConnect(want: Want): rpc.RemoteObject {
    try {
      SelectionModel.getInstance().setContext(this.context);
      if (this.selectionCompletedCallback) {
        selectionManager.off('selectionCompleted', this.selectionCompletedCallback);
      }
      this.selectionCompletedCallback = async (info: selectionManager.SelectionInfo) => {
        await this.ensureSelectionPanel();
        this.onSelected(info);
      };
      selectionManager.on('selectionCompleted', this.selectionCompletedCallback);
    } catch (error) {
      hilog.error(0x0000, 'SelectionExtensionAbility', `Failed to onConnect, error: ${JSON.stringify(error)}`);
      throw new Error(`Failed to onConnect, error: ${JSON.stringify(error)}`);
    }
    return new SelectionAbilityStub('remote');
  }

  onDisconnect(): void {
    if (this.selectionCompletedCallback) {
      selectionManager.off('selectionCompleted', this.selectionCompletedCallback);
      this.selectionCompletedCallback = undefined;
    }
    if (this.panel_) {
      try {
        selectionManager.destroyPanel(this.panel_);
      } catch (error) {
        hilog.error(0x0000, 'SelectionExtensionAbility', `Failed to destroyPanel, error: ${JSON.stringify(error)}`);
      }
      this.panel_ = undefined;
      SelectionModel.getInstance().setSelectionPanel(undefined);
    }
  }

  private async ensureSelectionPanel(): Promise<void> {
    if (this.panel_ !== undefined) {
      return;
    }
    if (this.creatingPanel) {
      await this.creatingPanel;
      return;
    }
    this.creatingPanel = this.createSelectionPanel();
    try {
      await this.creatingPanel;
    } finally {
      this.creatingPanel = undefined;
    }
  }

  private async createSelectionPanel(): Promise<void> {
    const panelInfo: PanelInfo = {
      panelType: PanelType.MENU_PANEL,
      x: 0,
      y: 0,
      width: 500,
      height: 300
    };
    try {
      // 创建菜单面板
      const panel: selectionManager.Panel = await selectionManager.createPanel(this.context, panelInfo);
      this.panel_ = panel;
      try {
        panel.on('hidden', () => {    // 监听弹窗隐藏（窗口失焦时会触发隐藏）
          hilog.info(0x0000, 'SelectionExtensionAbility', 'panel has hidden.');
        });
      } catch (error) {
        hilog.error(0x0000, 'SelectionExtensionAbility', 'Failed to listen panel hidden');
      }
      try {
        await panel.setUiContent('pages/MenuPanel');   // 设置菜单面板样式
        hilog.info(0x0000, 'SelectionExtensionAbility', 'Succeed to setUiContent [pages/MenuPanel].');
      } catch (error) {
        hilog.error(0x0000, 'SelectionExtensionAbility', `Failed to setUiContent, error: ${JSON.stringify(error)}`);
        try {
          selectionManager.destroyPanel(panel);
        } catch (destroyError) {
          hilog.error(0x0000, 'SelectionExtensionAbility',
            `Failed to destroyPanel after setUiContent failure: ${JSON.stringify(destroyError)}`);
        }
        this.panel_ = undefined;
        SelectionModel.getInstance().setSelectionPanel(undefined);
      }
    } catch (error) {
      hilog.error(0x0000, 'SelectionExtensionAbility', `Failed to createPanel, error: ${JSON.stringify(error)}`);
    }
  }

  private async onSelected(info: selectionManager.SelectionInfo): Promise<void> {
    SelectionModel.getInstance().setSelectionInfo(info);
    try {
      const content = await selectionManager.getSelectionContent();   // 获取划词内容
      SelectionModel.getInstance().setSelectionContent(content);
    } catch (error) {
      hilog.error(0x0000, 'SelectionExtensionAbility', `Failed to get selection content: ${JSON.stringify(error)}`);
      return;
    }
    if (!this.panel_) {
      hilog.info(0x0000, 'SelectionExtensionAbility', 'Panel is not created yet.');
      return;
    }
    try {
      // 将弹窗移动到用户鼠标划词的起始点
      await this.panel_.moveToGlobalDisplay(info.startDisplayX, info.startDisplayY);
      hilog.info(0x0000, 'SelectionExtensionAbility', 'Move succeed.');
    } catch (error) {
      hilog.error(0x0000, 'SelectionExtensionAbility', `Failed to move, error: ${JSON.stringify(error)}`);
      return;
    }

    try {
      await this.panel_.show();    // 显示弹窗
      hilog.info(0x0000, 'SelectionExtensionAbility', 'Show succeed.');
    } catch (error) {
      hilog.error(0x0000, 'SelectionExtensionAbility', `Failed to show panel, error: ${JSON.stringify(error)}`);
      return;
    }
  }
}

export default SelectionExtAbility;
// [End SelectionExtAbility]