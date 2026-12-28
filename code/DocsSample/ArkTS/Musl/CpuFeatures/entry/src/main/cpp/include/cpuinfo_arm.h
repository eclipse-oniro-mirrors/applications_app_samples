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

#ifndef CPUINFO_ARM_H_
#define CPUINFO_ARM_H_

#include <cstdint>

struct ArmFeatures {
    int neon = 0;
    int aes = 0;
};

struct ArmInfo {
    ArmFeatures features;
};

ArmInfo GetArmInfo();

#endif  // CPUINFO_ARM_H_
