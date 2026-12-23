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




// [Start ts_template_literal_type]
// TypeScript对照写法，ArkTS中不支持
type TltWorld = 'world';
type TltGreeting = `hello ${TltWorld}`; // 'hello world'

// 联合展开
type TltLocale = `${'en' | 'ja'}_${'welcome' | 'bye'}`;
// 'en_welcome' | 'en_bye' | 'ja_welcome' | 'ja_bye'

// 内置字符串操作类型
type TltUpper = Uppercase<'hello'>; // 'HELLO'
type TltLower = Lowercase<'HELLO'>; // 'hello'
type TltCap = Capitalize<'hello'>; // 'Hello'
type TltUncap = Uncapitalize<'Hello'>; // 'hello'
// [End ts_template_literal_type]

