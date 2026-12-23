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

export class Mod {}

export class Something {}

// [Start export_classC]
// ExportMod.ets
export class C {
  // ...
}
// [End export_classC]

export class Normalize {}

// N 命名空间运行时实现（声明见 ExportMod.d.ets，供 NoModuleWildcards.ets 运行时解析；位于代码段标记之外，不影响文档同源）
export namespace N {
  export function foo(x: number): number {
    return x;
  }
}

// [Start no_exportAssignOne]
// ExportMod.ets
export class Point {
  constructor(x: number, y: number) {}
  public static origin = new Point(0, 0)
}
// [End no_exportAssignOne]

// [Start no_globalThisExport]
// ExportMod.ets
export let abc: number = 100;
// [End no_globalThisExport]

export function foo() {}

// 为NoAmbientDecls.ets的字面量示例提供normalize导出（位于代码段标记之外，不影响文档同源内容）
export { Normalize as normalize };

export {};
