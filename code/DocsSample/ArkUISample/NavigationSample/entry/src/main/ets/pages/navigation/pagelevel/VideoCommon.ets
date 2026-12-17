/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the 'License');
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an 'AS IS' BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
// [Start VideoCommon]
// VideoCommon.ets：共享视频组件与节点控制器
import { BuilderNode, FrameNode, NodeController, UIContext } from '@kit.ArkUI';

@Component
struct MyVideoComponent {
  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 为了方便演示，此处使用Stack组件，实际使用时可将Stack组件替换为Video组件播放视频
      Stack() {
        Text('VideoArea')
      }
      .width('75%')
      .height('75%')
      .backgroundColor('#fffffbf0')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Black)
  }
}

@Builder
function VideoBuilder() {
  // id用于push前通过componentUtils.getRectangleById获取小窗中视频的区域
  MyVideoComponent()
    .width('100%')
    .height('100%')
    .id('myVideoComponent')
}

export class VideoNodeController extends NodeController {
  private rootNode: BuilderNode<[]> | null = null;
  private wrapBuilder: WrappedBuilder<[]> = wrapBuilder(VideoBuilder);
  private needCreate: boolean = false;
  private isRemove: boolean = false;

  constructor(create: boolean) {
    super();
    this.needCreate = create;
  }

  makeNode(uiContext: UIContext): FrameNode | null {
    if (this.isRemove) {
      return null;
    }
    if (this.needCreate && this.rootNode === null) {
      this.rootNode = new BuilderNode(uiContext);
      this.rootNode.build(this.wrapBuilder);
    }
    return this.rootNode?.getFrameNode() ?? null;
  }

  // 主动创建视频节点
  Init(uiContext: UIContext): void {
    this.rootNode = new BuilderNode(uiContext);
    this.rootNode.build(this.wrapBuilder)
  }

  // 将视频节点从当前挂载的NodeContainer上卸载：
  // 置isRemove并rebuild，触发已挂载的容器重新调用makeNode拿到null从而卸载节点；
  // 随后复位isRemove，使下一个页面的NodeContainer挂载时makeNode能正常返回节点
  OnRemove(): void {
    this.isRemove = true;
    this.rebuild();
    this.isRemove = false;
  }
}
// [End VideoCommon]
