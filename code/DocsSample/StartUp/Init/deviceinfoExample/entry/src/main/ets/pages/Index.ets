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

// [Start JSApiInitDeviceInfo]
import { deviceInfo, BusinessError } from '@kit.BasicServicesKit';
// [StartExclude JSApiInitDeviceInfo]
@Entry
@Component
struct Index {
  @State message: string = 'Hello World';

aboutToAppear(): void {
// [EndExclude JSApiInitDeviceInfo]
let deviceTypeInfo: string = deviceInfo.deviceType;
console.info('the value of the deviceType is :' + deviceTypeInfo);

let manufactureInfo: string = deviceInfo.manufacture;
console.info('the value of the manufactureInfo is :' + manufactureInfo);

let brandInfo: string = deviceInfo.brand;
console.info('the value of the device brand is :' + brandInfo);

let marketNameInfo: string = deviceInfo.marketName;
console.info('the value of the deviceInfo marketName is :' + marketNameInfo);

let productSeriesInfo: string = deviceInfo.productSeries;
console.info('the value of the deviceInfo productSeries is :' + productSeriesInfo);

let productModelInfo: string = deviceInfo.productModel;
console.info('the value of the deviceInfo productModel is :' + productModelInfo);

let productModelAliasInfo: string = deviceInfo.productModelAlias;
console.info('the value of the deviceInfo productModelAlias is :' + productModelAliasInfo);

let softwareModelInfo: string = deviceInfo.softwareModel;
console.info('the value of the deviceInfo softwareModel is :' + softwareModelInfo);

let hardwareModelInfo: string = deviceInfo.hardwareModel;
console.info('the value of the deviceInfo hardwareModel is :' + hardwareModelInfo);

try {
  let serialInfo: string = deviceInfo.serial;
  console.info('the value of the deviceInfo serial is :' + serialInfo);
} catch (error) {
  const err = error as BusinessError;
  console.info('get serial failed, code: ' + err.code + ', message: ' + err.message);
}

let bootloaderVersionInfo: string = deviceInfo.bootloaderVersion;
console.info('the value of the deviceInfo bootloaderVersion is :' + bootloaderVersionInfo);

let abiListInfo: string = deviceInfo.abiList;
console.info('the value of the deviceInfo abiList is :' + abiListInfo);

let securityPatchTagInfo: string = deviceInfo.securityPatchTag;
console.info('the value of the deviceInfo securityPatchTag is :' + securityPatchTagInfo);

let displayVersionInfo: string = deviceInfo.displayVersion;
console.info('the value of the deviceInfo displayVersion is :' + displayVersionInfo);

let incrementalVersionInfo: string = deviceInfo.incrementalVersion;
console.info('the value of the deviceInfo incrementalVersion is :' + incrementalVersionInfo);

let osReleaseTypeInfo: string = deviceInfo.osReleaseType;
console.info('the value of the deviceInfo osReleaseType is :' + osReleaseTypeInfo);

let osFullNameInfo: string = deviceInfo.osFullName;
console.info('the value of the deviceInfo osFullName is :' + osFullNameInfo);

let majorVersionInfo: number = deviceInfo.majorVersion;
console.info('the value of the deviceInfo majorVersion is :' + majorVersionInfo);

let seniorVersionInfo: number = deviceInfo.seniorVersion;
console.info('the value of the deviceInfo seniorVersion is :' + seniorVersionInfo);

let featureVersionInfo: number = deviceInfo.featureVersion;
console.info('the value of the deviceInfo featureVersion is :' + featureVersionInfo);

let buildVersionInfo: number = deviceInfo.buildVersion;
console.info('the value of the deviceInfo buildVersion is :' + buildVersionInfo);

let sdkApiVersionInfo: number = deviceInfo.sdkApiVersion;
console.info('the value of the deviceInfo sdkApiVersion is :' + sdkApiVersionInfo);

let sdkMinorApiVersionInfo: number = deviceInfo.sdkMinorApiVersion;
console.info('the value of the deviceInfo sdkMinorApiVersion is :' + sdkMinorApiVersionInfo);

let sdkPatchApiVersionInfo: number = deviceInfo.sdkPatchApiVersion;
console.info('the value of the deviceInfo sdkPatchApiVersion is :' + sdkPatchApiVersionInfo);

let firstApiVersionInfo: number = deviceInfo.firstApiVersion;
console.info('the value of the deviceInfo firstApiVersion is :' + firstApiVersionInfo);

let versionIdInfo: string = deviceInfo.versionId;
console.info('the value of the deviceInfo versionId is :' + versionIdInfo);

let buildTypeInfo: string = deviceInfo.buildType;
console.info('the value of the deviceInfo buildType is :' + buildTypeInfo);

let buildUserInfo: string = deviceInfo.buildUser;
console.info('the value of the deviceInfo buildUser is :' + buildUserInfo);

let buildHostInfo: string = deviceInfo.buildHost;
console.info('the value of the deviceInfo buildHost is :' + buildHostInfo);

let buildTimeInfo: string = deviceInfo.buildTime;
console.info('the value of the deviceInfo buildTime is :' + buildTimeInfo);

let buildRootHashInfo: string = deviceInfo.buildRootHash;
console.info('the value of the deviceInfo buildRootHash is :' + buildRootHashInfo);

try {
  let udid: string = deviceInfo.udid;
  console.info('the value of the deviceInfo udid is :' + udid);
} catch (error) {
  const err = error as BusinessError;
  console.info('get udid failed, code: ' + err.code + ', message: ' + err.message);
}

let distributionOSName: string = deviceInfo.distributionOSName;
console.info('the value of the deviceInfo distributionOSName is :' + distributionOSName);

let distributionOSVersion: string = deviceInfo.distributionOSVersion;
console.info('the value of the deviceInfo distributionOSVersion is :' + distributionOSVersion);

let distributionOSApiVersion: number = deviceInfo.distributionOSApiVersion;
console.info('the value of the deviceInfo distributionOSApiVersion is :' + distributionOSApiVersion);

let distributionOSApiName: string = deviceInfo.distributionOSApiName;
console.info('the value of the deviceInfo distributionOSApiName is :' + distributionOSApiName);

let distributionOSReleaseType: string = deviceInfo.distributionOSReleaseType;
console.info('the value of the deviceInfo distributionOSReleaseType is :' + distributionOSReleaseType);

let odid: string = deviceInfo.ODID;
console.info('the value of the deviceInfo odid is :' + odid);

try {
  let diskSN: string = deviceInfo.diskSN;
  console.info('the value of the deviceInfo diskSN is :' + diskSN);
} catch (error) {
  const err = error as BusinessError;
  console.info('get diskSN failed, code: ' + err.code + ', message: ' + err.message);
}

let performanceClass: deviceInfo.PerformanceClassLevel = deviceInfo.performanceClass;
console.info('the value of the deviceInfo performanceClass is :' + performanceClass);

let chipType: string = deviceInfo.chipType;
console.info('the value of the deviceInfo chipType is :' + chipType);

let bootCount: number = deviceInfo.bootCount;
console.info('the value of the deviceInfo bootCount is :' + bootCount);

let deviceColor: string = deviceInfo.deviceColor;
console.info('the value of the deviceColor is :' + deviceColor);

let kernelVersion: string = deviceInfo.kernelVersion;
console.info('the value of the kernelVersion is :' + kernelVersion);

try {
  let installTime: string = deviceInfo.installTime;
  console.info('the value of the installTime is :' + installTime);
} catch (error) {
  const err = error as BusinessError;
  console.info('get installTime failed, code: ' + err.code + ', message: ' + err.message);
}
// [End JSApiInitDeviceInfo]
}

  build() {
    RelativeContainer() {
      Text(this.message)
        .id('HelloWorld')
        .fontSize($r('app.float.page_text_font_size'))
        .fontWeight(FontWeight.Bold)
        .alignRules({
          center: { anchor: '__container__', align: VerticalAlign.Center },
          middle: { anchor: '__container__', align: HorizontalAlign.Center }
        })
        .onClick(() => {
          this.message = 'Welcome';
        })
    }
    .height('100%')
    .width('100%')
  }
}
