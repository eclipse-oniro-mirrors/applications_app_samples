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

#include "scheme_handler_error.h"

#include "hilog/log.h"
#include "web/arkweb_net_error_list.h"
#include "web/arkweb_scheme_handler.h"

#undef LOG_TAG
#define LOG_TAG "ss-handler-error"

namespace {

ArkWeb_SchemeHandler *g_errorSchemeHandler = nullptr;

constexpr int32_t CUSTOM_ERROR_CODE = 1001;
constexpr int32_t MODE_DID_FAIL_WITH_ERROR_V2 = 0;
constexpr int32_t MODE_DID_FAIL_WITH_ERROR_INFO = 1;
constexpr int32_t MODE_DID_FAIL_WITH_RESPONSE_ERROR_INFO = 2;

struct ErrorInfoUserData {
    ArkWeb_ErrorInfo *errorInfo = nullptr;
};

void OnErrorRequestStop(const ArkWeb_SchemeHandler *schemeHandler,
                        const ArkWeb_ResourceRequest *request)
{
    if (!request) {
        OH_LOG_ERROR(LOG_APP, "on error request stop request is nullptr.");
        return;
    }

    auto *userData = static_cast<ErrorInfoUserData *>(OH_ArkWebResourceRequest_GetUserData(request));
    if (userData) {
        if (userData->errorInfo) {
            OH_ArkWeb_DestroyErrorInfo(userData->errorInfo);
            userData->errorInfo = nullptr;
        }
        delete userData;
    }
}

// [Start did_fail_with_error_v2_cpp]
void OnURLRequestStart(const ArkWeb_SchemeHandler *schemeHandler, ArkWeb_ResourceRequest *resourceRequest,
                       const ArkWeb_ResourceHandler *resourceHandler, bool *intercept)
{
    *intercept = true;
    // 直接返回网络错误码ARKWEB_ERR_CONNECTION_FAILED结束该请求。
    OH_ArkWebResourceHandler_DidFailWithErrorV2(resourceHandler, ARKWEB_ERR_CONNECTION_FAILED, true);
}
// [End did_fail_with_error_v2_cpp]

void OnURLRequestStartWithErrorInfo(const ArkWeb_SchemeHandler *schemeHandler,
                                    ArkWeb_ResourceRequest *resourceRequest,
                                    const ArkWeb_ResourceHandler *resourceHandler,
                                    bool *intercept)
{
    *intercept = true;
    // [Start did_fail_with_error_info_cpp]
    // 创建一个ArkWeb_ErrorInfo对象。
    ArkWeb_ErrorInfo *errorInfo;
    OH_ArkWeb_CreateErrorInfo(&errorInfo);

    // 设置网络错误码，用于结束当前请求并触发onErrorReceive。
    OH_ArkWebErrorInfo_SetErrorCode(errorInfo, ARKWEB_ERR_FAILED);
    // 设置自定义错误码，Web内核不解析该错误码，仅通过onErrorReceive事件透传给应用。
    OH_ArkWebErrorInfo_SetCustomErrorCode(errorInfo, CUSTOM_ERROR_CODE);
    // 设置为true时，无需先调用OH_ArkWebResourceHandler_DidReceiveResponse。
    OH_ArkWebErrorInfo_SetCompleteIfNoResponse(errorInfo, true);

    // 结束当前请求并携带错误信息，Web内核触发onErrorReceive事件时将自定义错误码透传给应用。
    OH_ArkWebResourceHandler_DidFailWithErrorInfo(resourceHandler, errorInfo);

    // ArkWeb_ErrorInfo不再使用时需要销毁，避免内存泄漏。
    OH_ArkWeb_DestroyErrorInfo(errorInfo);
    // [End did_fail_with_error_info_cpp]
}

void OnURLRequestStartWithResponseErrorInfo(const ArkWeb_SchemeHandler *schemeHandler,
                                            ArkWeb_ResourceRequest *resourceRequest,
                                            const ArkWeb_ResourceHandler *resourceHandler,
                                            bool *intercept)
{
    *intercept = true;
    ArkWeb_ErrorInfo *errorInfo = nullptr;
    OH_ArkWeb_CreateErrorInfo(&errorInfo);
    OH_ArkWebErrorInfo_SetErrorCode(errorInfo, ARKWEB_ERR_FAILED);
    OH_ArkWebErrorInfo_SetCustomErrorCode(errorInfo, CUSTOM_ERROR_CODE);

    // errorInfo所有权不会转移，保存在UserData中确保在ArkWeb_OnRequestStop触发前保持有效，并在Stop回调中销毁。
    auto *userData = new ErrorInfoUserData();
    userData->errorInfo = errorInfo;
    OH_ArkWebResourceRequest_SetUserData(resourceRequest, userData);

    // [Start response_set_error_info_cpp]
    // 创建一个ArkWeb_Response对象。
    ArkWeb_Response *response;
    OH_ArkWeb_CreateResponse(&response);

    // 将携带网络错误码与自定义错误码的错误信息设置到Response。
    OH_ArkWebResponse_SetErrorInfo(response, errorInfo);

    // 将Response传递给Web内核。
    OH_ArkWebResourceHandler_DidReceiveResponse(resourceHandler, response);

    // 使用网络错误码结束当前请求。
    OH_ArkWebResourceHandler_DidFailWithError(resourceHandler, ARKWEB_ERR_FAILED);

    // ArkWeb_Response不再使用时需要销毁，避免内存泄漏。
    OH_ArkWeb_DestroyResponse(response);
    // [End response_set_error_info_cpp]
}

} // namespace

napi_value SetErrorSchemeHandler(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value argv[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);

    int32_t mode = MODE_DID_FAIL_WITH_ERROR_V2;
    if (argc >= 1) {
        napi_get_value_int32(env, argv[0], &mode);
    }

    if (g_errorSchemeHandler == nullptr) {
        OH_ArkWeb_CreateSchemeHandler(&g_errorSchemeHandler);
    }

    if (mode == MODE_DID_FAIL_WITH_ERROR_INFO) {
        OH_ArkWebSchemeHandler_SetOnRequestStart(g_errorSchemeHandler, OnURLRequestStartWithErrorInfo);
    } else if (mode == MODE_DID_FAIL_WITH_RESPONSE_ERROR_INFO) {
        OH_ArkWebSchemeHandler_SetOnRequestStart(g_errorSchemeHandler, OnURLRequestStartWithResponseErrorInfo);
    } else {
        OH_ArkWebSchemeHandler_SetOnRequestStart(g_errorSchemeHandler, OnURLRequestStart);
    }
    OH_ArkWebSchemeHandler_SetOnRequestStop(g_errorSchemeHandler, OnErrorRequestStop);

    OH_ArkWeb_SetSchemeHandler("https", "scheme-handler-error", g_errorSchemeHandler);
    return nullptr;
}
