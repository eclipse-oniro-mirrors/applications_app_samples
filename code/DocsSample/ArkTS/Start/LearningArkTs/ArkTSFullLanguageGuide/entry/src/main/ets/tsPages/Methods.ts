/*
 * Copyright (C) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
// @ts-nocheck

export {};


// [Start ts_method_access_modifiers]
class Service {
  // public：公开方法
  public start(): void {
    console.info(`Service started`);
    this.initialize();
  }

  // private：私有方法，仅类内部
  private initialize(): void {
    console.info(`Initializing...`);
    this.loadConfig();
  }

  // protected：受保护方法，子类可访问
  protected loadConfig(): void {
    console.info(`Loading configuration`);
  }

  // 公开方法调用私有方法
  public stop(): void {
    this.cleanup();
    console.info(`Service stopped`);
  }

  private cleanup(): void {
    console.info(`Cleaning up resources`);
  }
}

let service: Service = new Service();

// public方法可调用
service.start(); // Service started, Initializing..., Loading configuration
service.stop(); // Cleaning up resources, Service stopped

// private方法不可访问
service.initialize(); // 编译错误

// protected方法不可访问
service.loadConfig(); // 编译错误

// 子类访问protected方法
class CustomService extends Service {
  configure(): void {
    this.loadConfig(); // 可访问protected
  }
}
// [End ts_method_access_modifiers]



// [Start ts_override_access_modifiers]
class Base {
  // public方法
  public publicMethod(): void {
    console.info(`Base public`);
  }

  // protected方法
  protected protectedMethod(): void {
    console.info(`Base protected`);
  }

  // private方法（不能覆盖）
  private privateMethod(): void {
    console.info(`Base private`);
  }

  protected loweredPublicMethod(): void {}
}

class Derived extends Base {
  // 覆盖public方法：保持public
  public publicMethod(): void {
    console.info(`Derived public`);
  }

  // 覆盖protected方法：可保持protected或改为public
  public protectedMethod(): void {
    console.info(`Derived public (was protected)`);
  }

  // 不能覆盖private方法
  // private privateMethod(): void {} // 编译错误

  // 不能降低访问权限
  // private loweredPublicMethod(): void {} // 编译错误：不能从protected改为private

  callProtected(): void {
    this.protectedMethod(); // 可访问父类protected
  }
}

let derived: Derived = new Derived();
derived.publicMethod(); // 'Derived public'
derived.protectedMethod(); // 'Derived public (was protected)'
derived.callProtected(); // 'Derived public (was protected)'
// [End ts_override_access_modifiers]



// [Start ts_this_type_guard]
// TypeScript的this is T类型守卫，ArkTS不支持（arkts-no-is）
class TsFileSystemObject {
  isFile(): this is TsFileRep {
    return this instanceof TsFileRep;
  }
}

class TsFileRep extends TsFileSystemObject {
  public content: string = '';
}

let tsFsObj: TsFileSystemObject = new TsFileRep();
if (tsFsObj.isFile()) {
  console.info(`${tsFsObj.content}`); // TypeScript通过类型守卫收窄为TsFileRep
}
// [End ts_this_type_guard]

// ===== ts_this_usage_limitation =====
// [Start ts_this_usage_limitation]
class TsThisLimitA {
  public n: number = 0;
  f1(arg1: this) {} // 编译错误：不支持this类型（arkts-no-typing-with-this）
  static f2(arg1: number): void {
    this.n = arg1; // 编译错误：不支持在静态方法中使用this
  }
}

function foo(arg1: number) {
  this.n = arg1; // 编译错误：不支持在函数中使用this
}
// [End ts_this_usage_limitation]

