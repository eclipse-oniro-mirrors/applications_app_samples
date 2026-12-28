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

#ifndef NEON_CPU_FEATURES_MACROS_H_
#define NEON_CPU_FEATURES_MACROS_H_

#if defined(__aarch64__)
#include <arm_neon.h>
#define CPU_FEATURES_ARCH_AARCH64 1
#elif defined(__arm__)
#include <arm_neon.h>
#define CPU_FEATURES_ARCH_ARM 1
#endif // NEON_CPU_FEATURES_MACROS_H_

#endif // NEON_CPU_FEATURES_MACROS_H_
