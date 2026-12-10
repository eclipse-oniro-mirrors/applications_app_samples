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
// [Start CustomTransition]
// 视频详情页（竖屏小窗）与全屏播放页（横屏全屏）的一镜到底切换
import { componentUtils, UIContext, window } from '@kit.ArkUI';
import { VideoNodeController } from './VideoCommon';

// 共享视频节点（全局单例，两个页面先后挂载同一个节点）
let myVideoController: VideoNodeController | undefined;

function createVideoNode(context: UIContext): void {
  myVideoController = new VideoNodeController(false);
  myVideoController.Init(context);
}

function getVideoNode(): VideoNodeController | undefined {
  return myVideoController;
}

// 自定义转场回调注册表
// 以页面的navDestinationId为键注册各页面的转场动画，customNavContentTransition触发转场时按键取出并调用
interface AnimateCallback {
  animation: ((isPush: boolean, isExit: boolean, transitionProxy: NavigationTransitionProxy) => void) | undefined;
}

const customTransitionMap: Map<string, AnimateCallback> = new Map();

class CustomTransition {
  private constructor() {
  }

  private static delegate: CustomTransition = new CustomTransition();

  static GetInstance(): CustomTransition {
    return CustomTransition.delegate;
  }

  RegisterNavParam(pageId: string,
    animationCallback: (isPush: boolean, isExit: boolean, transitionProxy: NavigationTransitionProxy) => void): void {
    let params: AnimateCallback = { animation: animationCallback };
    customTransitionMap.set(pageId, params);
  }

  UnregisterNavParam(pageId: string): void {
    customTransitionMap.delete(pageId);
  }

  GetAnimateParam(pageId: string): AnimateCallback {
    return {
      animation: customTransitionMap.get(pageId)?.animation
    }
  }
}

// 小窗视频区域信息
class RectInfoInPx {
  public left: number = 0;
  public top: number = 0;
  public right: number = 0;
  public bottom: number = 0;
  public width: number = 0;
  public height: number = 0;
}

class ComponentAttrUtils {
  // 根据组件id获取其在窗口中的实际区域（px），组件设置过平移、缩放时按变换后的区域计算
  public static GetRectInfoById(context: UIContext, id: string): RectInfoInPx {
    let componentInfo: componentUtils.ComponentInfo = context.getComponentUtils().getRectangleById(id);
    let rstRect: RectInfoInPx = new RectInfoInPx();
    const widthScaleGap = componentInfo.size.width * (1 - componentInfo.scale.x) / 2;
    const heightScaleGap = componentInfo.size.width * (1 - componentInfo.scale.y) / 2;
    rstRect.left = componentInfo.translate.x + componentInfo.windowOffset.x + widthScaleGap;
    rstRect.top = componentInfo.translate.y + componentInfo.windowOffset.y + heightScaleGap;
    rstRect.right =
      componentInfo.translate.x + componentInfo.windowOffset.x + componentInfo.size.width - widthScaleGap;
    rstRect.bottom =
      componentInfo.translate.y + componentInfo.windowOffset.y + componentInfo.size.height - heightScaleGap;
    rstRect.width = rstRect.right - rstRect.left;
    rstRect.height = rstRect.bottom - rstRect.top;
    return rstRect;
  }
}

// 窗口尺寸信息（转场动画计算的输入）
class WindowUtils {
  public static window: window.Window | undefined = undefined;
  public static windowWidthPx: number = 0;
  public static windowHeightPx: number = 0;
}
// [End CustomTransition]

// [Start AnimationProperties]
// 一镜到底转场动画
// 全屏页内容容器的动画属性：
// push起始状态为与竖屏小窗视频吻合的区域（等宽高+方向旋转90°+平移），
// 动画将宽高放大到100%、平移与旋转还原为0；pop播放相反动画
export class AnimationProperties {
  public width: number | string = '100%';
  public height: number | string = '100%';
  public translateX: number | string = 0;
  public translateY: number | string = 0;
  public rotate: number = 0;

  public DoAnimation(uiContext: UIContext, nodeInfoInPx: RectInfoInPx, isPush: boolean, isExit: boolean,
    transitionProxy: NavigationTransitionProxy, prePageOnFinish: () => void,
    myNodeController: VideoNodeController | undefined): void {
    if (isPush && !isExit) {
      // push进入全屏页：正向动画。
      // 起始平移量 = 目标中心 - 当前中心。目标中心：小窗视频中心换算到全屏页（横屏）坐标系；
      // 当前中心：转场起始时内容容器的自身中心。NavDestination内容区对子组件默认水平居中、
      // 垂直顶部对齐，容器起始高度又被设为小窗高度，因此当前中心 =
      // （页面宽的一半windowHeightPx/2，容器自身高度的一半nodeInfoInPx.height/2）。
      // 注：竖/横屏轴向的对应关系由rotate(-90)承担（rotate绕组件自身中心，不改变中心位置），
      // 因此fullCenter取旋转前的布局落位即可
      let notFullCenterX: number = nodeInfoInPx.top + nodeInfoInPx.height / 2;
      let notFullCenterY: number = WindowUtils.windowWidthPx - (nodeInfoInPx.left + nodeInfoInPx.width / 2);
      let fullCenterX: number = WindowUtils.windowHeightPx / 2;
      let fullCenterY: number = nodeInfoInPx.height / 2;
      let initTranslateX: number = notFullCenterX - fullCenterX;
      let initTranslateY: number = notFullCenterY - fullCenterY;

      // 起始状态：内容区域与小窗视频等宽高、反向旋转90°并平移到与其吻合的位置
      this.width = uiContext.px2vp(nodeInfoInPx.width);
      this.height = uiContext.px2vp(nodeInfoInPx.height);
      this.translateX = uiContext.px2vp(initTranslateX);
      this.translateY = uiContext.px2vp(initTranslateY);
      this.rotate = -90;

      // 结束状态：宽高放大到全屏，平移与旋转还原
      uiContext.animateTo({
        duration: 500,
        curve: Curve.EaseInOut,
        onFinish: () => {
          transitionProxy.finishTransition();
        }
      }, () => {
        this.width = '100%';
        this.height = '100%';
        this.translateX = 0;
        this.translateY = 0;
        this.rotate = 0;
      })
    } else if (!isPush && isExit) {
      // pop退出全屏页：反向动画，从全屏还原到与竖屏小窗吻合的区域
      let notFullCenterX: number = nodeInfoInPx.top + nodeInfoInPx.height / 2;
      let notFullCenterY: number = WindowUtils.windowHeightPx - (nodeInfoInPx.left + nodeInfoInPx.width / 2);
      let fullCenterX: number = WindowUtils.windowWidthPx / 2;
      let fullCenterY: number = nodeInfoInPx.height / 2;
      let initTranslateX: number = notFullCenterX - fullCenterX;
      let initTranslateY: number = notFullCenterY - fullCenterY;

      uiContext.animateTo({
        duration: 500,
        curve: Curve.EaseInOut,
        onFinish: () => {
          transitionProxy.finishTransition();
          // 动画结束后交接视频节点：
          // 先通过回调让详情页重新挂载视频节点，再将视频节点从全屏页卸载
          prePageOnFinish();
          if (myNodeController != undefined) {
            myNodeController.OnRemove();
          }
        }
      }, () => {
        this.width = uiContext.px2vp(nodeInfoInPx.width);
        this.height = uiContext.px2vp(nodeInfoInPx.height);
        this.translateX = uiContext.px2vp(initTranslateX);
        this.translateY = uiContext.px2vp(initTranslateY);
        this.rotate = -90;
      })
    }
  }
}
// [End AnimationProperties]

// [Start VideoDetailPage]
// 视频详情页：竖屏小窗播放
@Component
struct VideoDetailPage {
  @State nodeController: VideoNodeController | undefined = new VideoNodeController(false);
  private stack: NavPathStack | null = null;
  private pageId: string = '';

  aboutToAppear(): void {
    let node = getVideoNode();
    if (node === undefined) {
      createVideoNode(this.getUIContext());
    }
    this.nodeController = getVideoNode();
  }

  // pop返回本页、转场动画结束后重新挂载共享视频节点
  private DoFinishTransition(): void {
    this.nodeController = getVideoNode();
  }

  PushLandscape(): void {
    // push前记录小窗中视频的区域，与回调一起作为参数传给全屏页
    let nodeInfo: RectInfoInPx = ComponentAttrUtils.GetRectInfoById(this.getUIContext(), 'myVideoComponent');
    let param: Record<string, Object> = {};
    param['nodeRectInfo'] = nodeInfo;
    param['DoDefaultTransition'] = (): void => {
      this.DoFinishTransition();
    };
    if (this.stack) {
      this.stack.pushPath({ name: 'VideoFullscreenPage', param: param });
    }
    // 将视频节点从本页的NodeContainer上卸载，供全屏页挂载
    if (this.nodeController != undefined) {
      this.nodeController.OnRemove();
    }
  }

  build() {
    NavDestination() {
      Column() {
        // 小窗视频区域：宽度100%、高度35%，位于页面上方
        Stack({ alignContent: Alignment.BottomEnd }) {
          NodeContainer(this.nodeController)
            .width('100%')
            .height('100%')
          // 右下角全屏图标：点击切换到横屏全屏页
          SymbolGlyph($r('sys.symbol.arrow_up_left_and_arrow_down_right'))
            .fontSize(28)
            .fontColor([Color.White])
            .margin(12)
            .onClick(() => {
              this.PushLandscape()
            })
        }
        .width('100%')
        .height('35%')
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    // 详情页固定竖屏
    .preferredOrientation(window.Orientation.PORTRAIT)
    .width('100%')
    .height('100%')
    .onDisAppear(() => {
      CustomTransition.GetInstance().UnregisterNavParam(this.pageId);
      if (this.nodeController != undefined) {
        this.nodeController.OnRemove();
      }
    })
    .onReady((ctx: NavDestinationContext) => {
      this.pageId = ctx.navDestinationId ?? '';
      this.stack = ctx.pathStack;
      // 详情页自身不展示转场动画，注册空实现（customNavContentTransition要求转场双方均注册回调）
      CustomTransition.GetInstance().RegisterNavParam(this.pageId,
        (isPush: boolean, isExit: boolean, transitionProxy: NavigationTransitionProxy) => {})
    })
  }
}
// [End VideoDetailPage]

// [Start VideoFullscreenPage]
// 全屏播放页：横屏全屏播放，页面内容容器承载一镜到底转场动画
@Component
struct VideoFullscreenPage {
  @State nodeController: VideoNodeController | undefined = new VideoNodeController(false);
  @State animationProperties: AnimationProperties = new AnimationProperties();
  private stack: NavPathStack | null = null;
  private pageId: string = '';
  private prePageDoFinishTransition: () => void = () => {};
  private nodeRectInfo: RectInfoInPx = new RectInfoInPx();

  aboutToAppear(): void {
    this.nodeController = getVideoNode();
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        NodeContainer(this.nodeController)
          .width('100%')
          .height('100%')
        // 右下角退出全屏图标：点击返回竖屏详情页
        SymbolGlyph($r('sys.symbol.arrow_down_right_and_arrow_up_left'))
          .fontSize(28)
          .fontColor([Color.White])
          .margin(16)
          .onClick(() => {
            this.stack?.pop();
          })
      }
      // 内容容器绑定动画属性：转场起始时宽高为小窗视频区域、反向旋转90°并平移到吻合位置
      .width(this.animationProperties.width)
      .height(this.animationProperties.height)
      .translate({ x: this.animationProperties.translateX, y: this.animationProperties.translateY })
      .rotate({ angle: this.animationProperties.rotate })
    }
    .hideTitleBar(true)
     // 全屏页固定横屏，并隐藏状态栏与导航条，获得完整的全屏观看区域
     .preferredOrientation(window.Orientation.LANDSCAPE)
    .enableStatusBar(false, false)
    .enableNavigationIndicator(false)
    .width('100%')
    .height('100%')
    // 背景需保持透明：转场动画期间内容容器小于页面，要透出底下的详情页，一镜到底画面才连续
    .backgroundColor(Color.Transparent)
    .onDisAppear(() => {
      CustomTransition.GetInstance().UnregisterNavParam(this.pageId);
    })
    .onReady((ctx: NavDestinationContext) => {
      this.pageId = ctx.navDestinationId ?? '';
      this.stack = ctx.pathStack;
      // 接收详情页push时传入的小窗视频区域与回调
      let param = ctx.pathInfo?.param as Record<string, Object>;
      this.nodeRectInfo = param['nodeRectInfo'] as RectInfoInPx;
      this.prePageDoFinishTransition = param['DoDefaultTransition'] as () => void;
      // 注册转场动画：push进入播放正向动画，pop退出播放反向动画
      CustomTransition.GetInstance().RegisterNavParam(this.pageId,
        (isPush: boolean, isExit: boolean, transitionProxy: NavigationTransitionProxy) => {
          this.animationProperties.DoAnimation(this.getUIContext(), this.nodeRectInfo, isPush, isExit,
            transitionProxy, this.prePageDoFinishTransition, this.nodeController);
        });
    })
  }
}
// [End VideoFullscreenPage]

// [Start NavigationVideoDemo]
@Entry
@Component
struct NavigationVideoDemo {
  private pageStack: NavPathStack = new NavPathStack();

  private InitParam(win: window.Window): void {
    WindowUtils.window = win;
    WindowUtils.windowWidthPx = win.getWindowProperties().windowRect.width;
    WindowUtils.windowHeightPx = win.getWindowProperties().windowRect.height;
    // 转场结束时窗口方向一帧切换到目标页面的方向，宽高随之互换；
    // 需监听windowSizeChange同步，供下一次转场计算使用
    win.on('windowSizeChange', (data) => {
      WindowUtils.windowWidthPx = data.width;
      WindowUtils.windowHeightPx = data.height;
    });
  }

  aboutToAppear(): void {
    // 获取主窗口并记录窗口尺寸
    let ctx = this.getUIContext().getHostContext();
    if (ctx) {
      window.getLastWindow(ctx).then((win: window.Window) => {
        this.InitParam(win);
      })
    }
  }

  // 仅在详情页与全屏页之间启用一镜到底转场，其余转场（如首页与详情页之间）返回undefined走系统默认动画
  CustomTransition(from: NavContentInfo, to: NavContentInfo,
    operation: NavigationOperation): NavigationAnimatedTransition | undefined {
    let fromPortraitToLandscape: boolean = from.name === 'VideoDetailPage' && to.name === 'VideoFullscreenPage';
    let fromLandscapeToPortrait: boolean = from.name === 'VideoFullscreenPage' && to.name === 'VideoDetailPage';
    if (!fromPortraitToLandscape && !fromLandscapeToPortrait) {
      return undefined;
    }
    let fromParam: AnimateCallback = CustomTransition.GetInstance().GetAnimateParam(from.navDestinationId ?? '');
    let toParam: AnimateCallback = CustomTransition.GetInstance().GetAnimateParam(to.navDestinationId ?? '');
    if (fromParam.animation === undefined || toParam.animation === undefined) {
      return undefined;
    }
    return {
      timeout: 2000,
      transition: (transitionProxy: NavigationTransitionProxy) => {
        // 转场双方分别执行注册的动画：退出侧isExit=true，进入侧isExit=false
        if (fromParam.animation) {
          fromParam.animation(operation === NavigationOperation.PUSH, true, transitionProxy);
        }
        if (toParam.animation) {
          toParam.animation(operation === NavigationOperation.PUSH, false, transitionProxy);
        }
      }
    };
  }

  build() {
    Navigation(this.pageStack) {
      Column({ space: 12 }) {
        Button('push VideoDetailPage')
          .width('80%')
          .onClick(() => {
            this.pageStack.pushPathByName('VideoDetailPage', null);
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .title('MainPage')
    .navDestination(this.pageMap)
    // 显式指定单栏模式，防止窗口旋转到横屏后Auto模式切换为分栏布局
    .mode(NavigationMode.Stack)
    .customNavContentTransition(this.CustomTransition)
    .width('100%')
    .height('100%')
  }

  @Builder
  pageMap(name: string) {
    if (name === 'VideoDetailPage') {
      VideoDetailPage()
    } else if (name === 'VideoFullscreenPage') {
      VideoFullscreenPage()
    }
  }
}
// [End NavigationVideoDemo]
