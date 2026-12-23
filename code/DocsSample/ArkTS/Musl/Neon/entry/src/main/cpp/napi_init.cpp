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

#if defined(CPU_FEATURES_ARCH_ARM)
#include "cpuinfo_arm.h"
#elif defined(CPU_FEATURES_ARCH_AARCH64)
#include "cpuinfo_aarch64.h"
#endif

#define KERNEL_GROUP_SIZE 4

#undef LOG_TAG
#define LOG_TAG "[Sample_Musl]"
// [Start neon_call_intrinsics]
#include "cpu_features_macros.h"
#define KERNEL_HALF_SIZE 2
void CallNeonIntrinsics(short *output, const short *input, const short *kernel, int width, int kernelSize)
{
    if (kernelSize <= 0) {
        return;
    }
    int offset = -kernelSize / KERNEL_HALF_SIZE;
    for (int nn = 0; nn < width; nn++) {
        int32x4_t sum_vec = vdupq_n_s32(0); // Neon指令函数
        for (int mm = 0; mm < kernelSize / KERNEL_GROUP_SIZE; mm++) {
            int16x4_t kernel_vec = vld1_s16(kernel + mm * KERNEL_GROUP_SIZE);
            // input 指针前需预留 |offset| 个元素的填充区，保证 input + offset 不越界
            int16x4_t input_vec = vld1_s16(input + (nn + offset + mm * KERNEL_GROUP_SIZE));
            sum_vec = vmlal_s16(sum_vec, kernel_vec, input_vec);
        }
        // ...
    }
    // ...
}
// [End neon_call_intrinsics]


// [Start neon_cpu_features_check]
void Compute(void)
{
#if defined (CPU_FEATURES_ARCH_ARM)
    static const ArmFeatures features = GetArmInfo().features;
    // 根据features的字段进行支持cpu features的特性判断
    if (features.neon) {
        // Run optimized code.
    } else {
        // call normal function written in c
    }
#endif
}
// [End neon_cpu_features_check]


EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"compute",
         nullptr,
         [](napi_env env, napi_callback_info info) -> napi_value {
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
