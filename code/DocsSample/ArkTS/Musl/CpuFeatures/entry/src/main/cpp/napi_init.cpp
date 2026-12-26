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

#include "napi/native_api.h"

#undef LOG_TAG
#define LOG_TAG "[Sample_Musl]"
// [Start cpu_features_detection]
// ...
// 包含CPU架构目标检测头文件
#include "cpu_features_macros.h"
// 在ARM架构上，这个宏在上面头文件中根据目标自动定义
#if defined (CPU_FEATURES_ARCH_ARM)
#include "cpuinfo_arm.h" // 包含ARM架构的cpuinfo头文件
#elif defined (CPU_FEATURES_ARCH_AARCH64)
#include "cpuinfo_aarch64.h" // 包含ARM64架构的cpuinfo头文件
#endif
// C++代码 需要添加对应的命名空间
// 根据不同架构，获取相应的CPU特性信息
#if defined (CPU_FEATURES_ARCH_ARM)
static const ArmFeatures g_features = GetArmInfo().features;
#elif defined (CPU_FEATURES_ARCH_AARCH64)
static const Aarch64Features g_features = GetAarch64Info().features;
#endif
void Compute(void)
{
    // 根据features的字段进行支持CPU features的特性判断
#if defined (CPU_FEATURES_ARCH_ARM) || defined (CPU_FEATURES_ARCH_AARCH64)
    if (g_features.aes) {
        // ...
    } else {
        // ...
    }
#endif
}
// [End cpu_features_detection]


EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"compute",
         nullptr,
         [](napi_env, napi_callback_info) -> napi_value {
#if defined(CPU_FEATURES_ARCH_ARM) || defined(CPU_FEATURES_ARCH_AARCH64)
             Compute();
#endif
             return nullptr;
         },
         nullptr, nullptr, nullptr, napi_default, nullptr}};
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module demoModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "entry",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterEntryModule(void) { napi_module_register(&demoModule); }
