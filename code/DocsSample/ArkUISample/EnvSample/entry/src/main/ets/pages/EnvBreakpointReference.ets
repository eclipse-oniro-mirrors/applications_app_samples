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

// [Start EnvBreakpointReference]
import { uiObserver } from '@kit.ArkUI';

@Entry
@Component
struct Index {
  @Env(SystemProperties.BREAK_POINT) breakpoint: uiObserver.WindowSizeLayoutBreakpointInfo;
  @State breakpointCopy: uiObserver.WindowSizeLayoutBreakpointInfo | undefined = undefined;
  private breakpointCopy2: uiObserver.WindowSizeLayoutBreakpointInfo | undefined = undefined;

  aboutToAppear(): void {
    // 将断点对象赋给@State变量会导致运行时报错，错误码为140115
    // this.breakpointCopy = this.breakpoint;
    // 常规变量可以保存断点对象的引用
    this.breakpointCopy2 = this.breakpoint;
  }

  build() {
    Column() {
      Text(`当前宽度断点：${this.breakpoint.widthBreakpoint}`)
      Text(`通过对象引用读取的宽度断点：${this.breakpointCopy2?.widthBreakpoint}`)
      BreakpointExample()
    }
  }
}

@ComponentV2
struct BreakpointExample {
  @Env(SystemProperties.BREAK_POINT) breakpoint: uiObserver.WindowSizeLayoutBreakpointInfo;
  // 声明成员变量时直接读取@Env装饰的变量会导致编译报错
  // @Local initialBreakpoint: WidthBreakpoint = this.breakpoint.widthBreakpoint;
  @Local breakpointRef: uiObserver.WindowSizeLayoutBreakpointInfo | undefined = undefined;

  aboutToAppear(): void {
    this.breakpointRef = this.breakpoint;
  }

  build() {
    Column() {
      Text(`当前宽度断点：${this.breakpoint.widthBreakpoint}`)
      Text(`通过对象引用读取的宽度断点：${this.breakpointRef?.widthBreakpoint}`)
    }
  }
}
// [End EnvBreakpointReference]
