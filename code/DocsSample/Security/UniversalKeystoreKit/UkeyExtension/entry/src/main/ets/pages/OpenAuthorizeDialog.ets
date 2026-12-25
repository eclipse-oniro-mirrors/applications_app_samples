/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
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

// [Start open_authorize_dialog_ets]
import { certificateManagerDialog, certificateManager } from '@kit.DeviceCertificateKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';

@Entry
@Component
struct AuthorizeDialogPage {
  private context: common.Context = this.getUIContext().getHostContext() as common.Context;

  build() {
    Column() {
      Button($r('app.string.open_authorize_dialog'))
        .onClick(() => {
          this.openAuthorizeDialog();
        })
    }
    .width('100%')
    .height('100%')
  }

  private openAuthorizeDialog(): void {
    let certTypes: certificateManagerDialog.CertificateType[] = [
      certificateManagerDialog.CertificateType.CREDENTIAL_USER,
      certificateManagerDialog.CertificateType.CREDENTIAL_APP,
      certificateManagerDialog.CertificateType.CREDENTIAL_UKEY
    ];
    let certPurpose: certificateManager.CertificatePurpose =
      certificateManager.CertificatePurpose.PURPOSE_DEFAULT;
    let authorizeRequest: certificateManagerDialog.AuthorizeRequest = {
      certTypes: certTypes, certPurpose: certPurpose
    };
    try {
      certificateManagerDialog.openAuthorizeDialog(this.context, authorizeRequest)
        .then((certReference: certificateManagerDialog.CertReference) => {
          /* 需要记录选择证书弹窗中获取到的keyUri，方便后续使用 */
          let keyUri = certReference.keyUri;
          console.info('Succeeded in opening authorize dialog.');
        }).catch((err: BusinessError) => {
          console.error(`Failed to open authorize dialog. Code: ${err.code}, message: ${err.message}`);
        });
    } catch (err) {
      let error = err as BusinessError;
      console.error(`Failed to open authorize dialog. Code: ${error.code}, message: ${error.message}`);
    }
  }
}
// [End open_authorize_dialog_ets]
