/*
 * Copyright (c) 2025 Huawei Device Co., Ltd.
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

// [Start router_hsp22]
// 在HSP共享包的Index.ets（入口文件）中导出页面，使外部模块可以通过路由表引用：
// export { PageInHSP } from './src/main/ets/pages/PageInHSP';
// 在entry模块中，通过相对路径直接引用同目录下的PageInHSP：
export { PageInHSP } from './Hsp21';
// [End router_hsp22]
