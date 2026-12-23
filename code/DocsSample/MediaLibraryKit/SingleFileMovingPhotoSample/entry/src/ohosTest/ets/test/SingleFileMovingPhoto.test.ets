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

import { hilog } from '@kit.PerformanceAnalysisKit';
import { describe, it, expect } from '@ohos/hypium';
import { Driver, ON, MatchPattern, Component } from '@ohos.UiTest';

const DOMAIN: number = 0xF811;
const TAG: string = '[Sample_SingleFileMovingPhoto]';
const BUNDLE: string = 'SingleFileMovingPhotoSample_';
const DELAY_MS: number = 1000;
const PREPARE_DELAY_MS: number = 5000;

/**
 * Enter a scene, prepare the sandbox files, run the example and check the result.
 */
async function runSceneTest(driver: Driver, entryLabel: string, passMark: string): Promise<void> {
  let entryButton: Component = await driver.findComponent(ON.text(entryLabel));
  await entryButton.click();
  await driver.delayMs(DELAY_MS);

  let prepareButton: Component = await driver.findComponent(ON.text('Prepare Test Files'));
  await prepareButton.click();
  await driver.delayMs(PREPARE_DELAY_MS);

  let exampleButton: Component = await driver.findComponent(ON.text('example'));
  await exampleButton.click();
  await driver.delayMs(DELAY_MS);

  hilog.info(DOMAIN, TAG, `check result contains: ${passMark}`);
  await driver.assertComponentExist(ON.text(passMark, MatchPattern.CONTAINS));
  await driver.pressBack();
  await driver.delayMs(DELAY_MS);
}

export default function singleFileMovingPhotoTest() {
  describe('SingleFileMovingPhotoTest', () => {
    /**
     * Check that the five scene entries are displayed on the main page.
     */
    it(`${BUNDLE}MainPage_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}MainPage_001, begin`);
      try {
        let driver: Driver = Driver.create();
        await driver.delayMs(DELAY_MS);
        await driver.assertComponentExist(ON.text('1. isSingleFileMovingPhoto'));
        await driver.assertComponentExist(ON.text('2. unpackingSingleFileMovingPhoto'));
        await driver.assertComponentExist(ON.text('3. packingSingleFileMovingPhoto'));
        await driver.assertComponentExist(ON.text('4. getVideoOffset'));
        await driver.assertComponentExist(ON.text('5. Save to Media Library (addResource)'));
      } catch (error) {
        hilog.error(DOMAIN, TAG, `${BUNDLE}MainPage_001, failed: ${(error as Error).message}`);
        expect(false).assertFail();
      } finally {
        hilog.info(DOMAIN, TAG, `${BUNDLE}MainPage_001, end`);
        done();
      }
    });

    /**
     * Verify isSingleFileMovingPhoto with a single file moving photo and a common jpeg.
     */
    it(`${BUNDLE}IsSingleFileMovingPhoto_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}IsSingleFileMovingPhoto_001, begin`);
      try {
        let driver: Driver = Driver.create();
        await runSceneTest(driver, '1. isSingleFileMovingPhoto', 'PASS: isSingleFileMovingPhoto');
      } catch (error) {
        hilog.error(DOMAIN, TAG,
          `${BUNDLE}IsSingleFileMovingPhoto_001, failed: ${(error as Error).message}`);
        expect(false).assertFail();
      } finally {
        hilog.info(DOMAIN, TAG, `${BUNDLE}IsSingleFileMovingPhoto_001, end`);
        done();
      }
    });

    /**
     * Verify unpackingSingleFileMovingPhoto returns one image and one video.
     */
    it(`${BUNDLE}UnpackingSingleFileMovingPhoto_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}UnpackingSingleFileMovingPhoto_001, begin`);
      try {
        let driver: Driver = Driver.create();
        await runSceneTest(driver, '2. unpackingSingleFileMovingPhoto',
          'PASS: unpackingSingleFileMovingPhoto');
      } catch (error) {
        hilog.error(DOMAIN, TAG,
          `${BUNDLE}UnpackingSingleFileMovingPhoto_001, failed: ${(error as Error).message}`);
        expect(false).assertFail();
      } finally {
        hilog.info(DOMAIN, TAG, `${BUNDLE}UnpackingSingleFileMovingPhoto_001, end`);
        done();
      }
    });

    /**
     * Verify packingSingleFileMovingPhoto returns a generated single file moving photo.
     */
    it(`${BUNDLE}PackingSingleFileMovingPhoto_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}PackingSingleFileMovingPhoto_001, begin`);
      try {
        let driver: Driver = Driver.create();
        await runSceneTest(driver, '3. packingSingleFileMovingPhoto',
          'PASS: packingSingleFileMovingPhoto');
      } catch (error) {
        hilog.error(DOMAIN, TAG,
          `${BUNDLE}PackingSingleFileMovingPhoto_001, failed: ${(error as Error).message}`);
        expect(false).assertFail();
      } finally {
        hilog.info(DOMAIN, TAG, `${BUNDLE}PackingSingleFileMovingPhoto_001, end`);
        done();
      }
    });

    /**
     * Verify getVideoOffset returns the byte offset of the video data.
     */
    it(`${BUNDLE}GetVideoOffset_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}GetVideoOffset_001, begin`);
      try {
        let driver: Driver = Driver.create();
        await runSceneTest(driver, '4. getVideoOffset', 'PASS: getVideoOffset');
      } catch (error) {
        hilog.error(DOMAIN, TAG, `${BUNDLE}GetVideoOffset_001, failed: ${(error as Error).message}`);
        expect(false).assertFail();
      } finally {
        hilog.info(DOMAIN, TAG, `${BUNDLE}GetVideoOffset_001, end`);
        done();
      }
    });

    /**
     * Verify the sandbox single file moving photo fileUri is ready for addResource.
     * Clicking SaveButton requires user authorization, so it is covered by a manual case.
     */
    it(`${BUNDLE}SaveSingleFileMovingPhoto_001`, 0, async (done: Function) => {
      hilog.info(DOMAIN, TAG, `${BUNDLE}SaveSingleFileMovingPhoto_001, begin`);
      try {
        let driver: Driver = Driver.create();
        let entryButton: Component =
          await driver.findComponent(ON.text('5. Save to Media Library (addResource)'));
        await entryButton.click();
        await driver.delayMs(DELAY_MS);

        let prepareButton: Component = await driver.findComponent(ON.text('Prepare Test Files'));
        await prepareButton.click();
        await driver.delayMs(PREPARE_DELAY_MS);

        hilog.info(DOMAIN, TAG, 'check single file moving photo fileUri');
        await driver.assertComponentExist(ON.text('Single file moving photo:', MatchPattern.CONTAINS));
        await driver.pressBack();
        await driver.delayMs(DELAY_MS);
      } catch (error) {
        hilog.error(DOMAIN, TAG,
          `${BUNDLE}SaveSingleFileMovingPhoto_001, failed: ${(error as Error).message}`);
        expect(false).assertFail();
      } finally {
        hilog.info(DOMAIN, TAG, `${BUNDLE}SaveSingleFileMovingPhoto_001, end`);
        done();
      }
    });
  });
}
