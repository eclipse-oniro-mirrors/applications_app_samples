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



// [Start ts_nested_try_catch]
function nestedErrorHandling(): void {
  try {
    console.info(`外层 try`);

    try {
      console.info(`内层 try`);
      throw new Error('内层错误');
    } catch (innerError) {
      console.error(`内层 catch: ${(innerError as Error).message}`);
      // 决定是否向上层抛出错误
      throw innerError as Error; // 将错误传递到外层
    }

    console.info(`外层 try 继续`); // 不会执行：内层catch重新抛出错误后，控制流直接进入外层catch
  } catch (outerError) {
    console.error(`外层 catch: ${(outerError as Error).message}`);
  }
}

nestedErrorHandling();
// 输出:
// 外层 try
// 内层 try
// 内层 catch: 内层错误
// 外层 catch: 内层错误
// [End ts_nested_try_catch]

// [Start ts_throw_best_practices]
// TypeScript对照写法，ArkTS中不要这样写：
function badExample1(): void {
  throw '这是一个字符串错误';
}

function badExample2(): void {
  throw 404;
}

function badExample3(): void {
  throw { code: 1001, message: '自定义错误对象' };
}

// 正确做法：始终抛出Error实例
function goodExample(): void {
  throw new Error('这是一个标准错误');
}

try {
  goodExample();
} catch (error) {
  if (error instanceof Error) {
    console.error(`Error 对象: ${error.message}`);
  } else {
    console.error('未知类型错误');
  }
}
// [End ts_throw_best_practices]




// [Start ts_assertion_functions]
// TypeScript对照写法，ArkTS中用if检查替代
function assert(value: unknown): asserts value {
  if (value === undefined || value === null) {
    throw new Error('Value must be defined');
  }
}

function assertString(val: unknown): asserts val is string {
  if (typeof val !== 'string') {
    throw new Error('Expected string');
  }
}
// [End ts_assertion_functions]
