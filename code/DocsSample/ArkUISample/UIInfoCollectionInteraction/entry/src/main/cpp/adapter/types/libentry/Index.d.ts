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
import type { NodeContent, UIContext } from '@kit.ArkUI';
import type { image } from '@kit.ImageKit';

/*
 * 宿主侧类型契约：本模块是特性的宿主NAPI适配层（不属于特性），
 * 仅做 ArkTS 对象与 C 句柄的转换以及回调桥接。
 */

export interface TreeOptions {
  visibleOnly: boolean;
  filterLayout: boolean;
  filterOccluded: boolean;
  occlusionThreshold: number;
  interaction: boolean;
  accessibility: boolean;
  visual: boolean;
  functional: boolean;
}

// 采集结果回显的生效配置：不同开关的差异性直接由此体现。
export interface TreeConfig {
  treeMode: number;
  filterLayout: number;
  filterOccluded: number;
  occlusionThreshold: number;
  interaction: number;
  accessibility: number;
  visual: number;
  functional: number;
}

// 单次采集结果直接得出的轻量统计。
export interface TreeStats {
  totalNodes: number;
  withInteraction: number;
  withAccessibility: number;
  withVisual: number;
  withFunctional: number;
}

// [Start ui_tree_page_result]
// 控件树采集结果：json 为树JSON字符串，解析在特性Native侧完成。
export interface TreeResult {
  config: TreeConfig;
  stats: TreeStats;
  json: string;
}
// [End ui_tree_page_result]

// 挂载锚点：content 为页面内容挂载点；context 为页面 UIContext（由适配层持久持有，
// 每次注入前新鲜转换为窗口级上下文句柄）。
export const attach: (content: NodeContent, context: UIContext) => number;



export const detach: () => number;

// 同步采集：失败时抛出携带错误码的异常。
export const collectTreeSync: (options: TreeOptions) => TreeResult;

// 异步采集：结果经Promise返回，失败时reject。
export const collectTree: (options: TreeOptions) => Promise<TreeResult>;

// 同步采集页面文本：返回页面文本JSON字符串，失败时抛出异常。
export const collectPageText: () => string;

// 注入类接口由页面传入当前 UIContext：适配层在调用栈内新鲜转换为窗口级句柄。
export const injectClick: (context: UIContext, x: number, y: number) => number;

// [Start ui_command_bridge_type]
export interface CommandResult {
  result: number;
}

// 向 compid 目标提交控件命令：特性内部重新采集最新控件树完成 compid→节点ID映射。
export const injectCommand: (context: UIContext, compid: string, command: string) => Promise<CommandResult>;

export const injectSetText: (context: UIContext, compid: string, text: string) => Promise<CommandResult>;
// [End ui_command_bridge_type]

// [Start ndk_image_result_type]
export interface ImageItemResult {
  // 本结果项的节点ID。每个请求的节点ID都有一项，失败项也包含在内。
  nodeId: number;
  // 从集合中取出该项的结果。0表示取出成功。
  takeError: number;
  // 该节点图片的采集结果。非0表示该项没有图片。
  itemError: number;
  // 图片的像素尺寸。该项没有图片时这两个字段不存在。
  width?: number;
  height?: number;
  // 采集到的图片。已转换为ArkTS对象，由ArkTS持有。
  pixelMap?: image.PixelMap;
}

export interface ImageCollectionResult {
  // 请求的受理结果。非0表示请求被拒绝，没有任何结果项。
  submitError: number;
  // 回调上报的整体结果。部分失败时仍会返回全部结果项。
  overallError: number;
  items: ImageItemResult[];
}

// nodeIds为各目标节点的唯一节点ID。
export const collectImages: (nodeIds: number[]) => Promise<ImageCollectionResult>;
// [End ndk_image_result_type]

export const rebuild: () => number;

export interface ContentChangeOptions {
  withStart: boolean;
  watchPage: boolean;
  watchScroll: boolean;
  watchOverlay: boolean;
  ignoreScrollBy: boolean;
  ignoreScrollTo: boolean;
  ignoreToast: boolean;
}

export interface ContentChangeEvent {
  type: number;
  // 事件类型名称（如 PAGE_CHANGE/SCROLL_START），由适配层随事件下发。
  typeName: string;
  durationNs: number;
  json: string;
  jsonSize: number;
}

export interface RegistrationResult {
  code: number;
  eventMask: number;
  ignoreMask: number;
}

export const registerContentChange: (options: ContentChangeOptions,
  callback: (event: ContentChangeEvent) => void) => RegistrationResult;

export const unregisterContentChange: () => number;

// mask为交互事件类别按位或组合，传0表示关注全部9类事件。
export const registerInteractionObserver: (mask: number, callback: (json: string) => void) => number;

export const unregisterInteractionObserver: () => number;

// [Start ui_demo_bridge_type]
export interface AutoDemoOptions {
  stepTimeoutMs: number;
  stepDelayMs: number;
  clickTargetCompid: string;
  pageMarkCompid: string;
  inputCompid: string;
  inputText: string;
  imageCompid: string;
}

export interface DemoStep {
  step: number;
  phase: number;
  result: number;
  // 步骤说明（英文日志文本）。本地化叙事文案由宿主按 step 序号在资源层维护。
  detail: string;
}

// 端到端自动演示：受理后立即返回，步骤进度经callback在UI线程上报。
export const runAutoDemo: (context: UIContext, options: AutoDemoOptions,
  onStep: (step: DemoStep) => void) => number;

export const stopAutoDemo: () => number;
// [End ui_demo_bridge_type]
