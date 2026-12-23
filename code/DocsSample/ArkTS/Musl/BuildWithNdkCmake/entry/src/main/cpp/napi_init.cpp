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

static int Sum(int a, int b)
{
    return a + b;
}

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"sum",
         nullptr,
         [](napi_env env, napi_callback_info info) -> napi_value {
             size_t argc = 2;
             napi_value args[2] = {nullptr};
             napi_status st = napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
             if (st != napi_ok || argc < 2) {
                 return nullptr;
             }
             int32_t a = 0;
             int32_t b = 0;
             if (napi_get_value_int32(env, args[0], &a) != napi_ok) {
                 return nullptr;
             }
             if (napi_get_value_int32(env, args[1], &b) != napi_ok) {
                 return nullptr;
             }
             napi_value result = nullptr;
             if (napi_create_int32(env, Sum(a, b), &result) != napi_ok) {
                 return nullptr;
             }
             return result;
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
