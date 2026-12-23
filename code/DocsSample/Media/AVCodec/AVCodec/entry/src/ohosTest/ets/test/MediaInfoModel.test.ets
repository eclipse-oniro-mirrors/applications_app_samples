/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { describe, expect, it } from '@ohos/hypium';
import { MediaInfo } from 'libplayer.so';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { buildMediaInfoSections, MediaInfoSection } from '../../../main/ets/model/MediaInfoModel';
import { runTestCase } from './TestCaseLogger';

function buildTestSections(info: MediaInfo, sourceTitle: string = ''): MediaInfoSection[] {
  const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext().createModuleContext('entry_test');
  return buildMediaInfoSections(info, context.resourceManager, sourceTitle);
}

function getTestText(resource: Resource): string {
  try {
    const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext().createModuleContext('entry_test');
    return context.resourceManager.getStringSync(resource.id);
  } catch (error) {
    expect(false).assertTrue();
    return '';
  }
}

function createMediaInfo(): MediaInfo {
  return {
    available: true,
    elementaryStream: false,
    fileSize: 2097152,
    durationUs: 65000000,
    trackCount: 2,
    sourceFormatDump: 'track_count = 2',
    video: {
      codecMime: 'video/avc', width: 1920, height: 1080, frameRate: 59.94,
      bitrate: 8000000, profile: 100, rotation: 0,
      isHdrVividContainerSignaled: true, isHdrVividConfirmed: false
    },
    audio: {
      codecMime: 'audio/mp4a-latm', sampleFormat: 1, sampleRate: 48000, channelCount: 2,
      channelLayout: 3, bitrate: 192000, aacAdts: 0, codecConfigLength: 2
    },
    decoder: { type: 1, runMode: 0, syncMode: 0, videoDumpEnabled: false, softwareDecoderFallbackUsed: false },
    tracks: [
      {
        index: 0, type: 1, codecMime: 'video/avc', audioSampleRate: 0, audioChannelCount: 0,
        bitrate: 8000000, formatDump: 'codec_mime = video/avc'
      },
      {
        index: 1, type: 0, codecMime: 'audio/mp4a-latm', audioSampleRate: 48000, audioChannelCount: 2,
        bitrate: 192000, formatDump: 'codec_mime = audio/mp4a-latm'
      }
    ]
  };
}

export default function mediaInfoModelTest(): void {
  describe('MediaInfoModelTest', () => {
    it('AVCodec_MediaInfo_StructuredAndRawSections_001', 0, () => {
      runTestCase('AVCodec_MediaInfo_StructuredAndRawSections_001', () => {
        const sections = buildTestSections(createMediaInfo(), 'sample.mp4');
        expect(sections.length).assertEqual(7);
        expect(sections[0].rows[0].value).assertEqual('sample.mp4');
        expect(sections[0].rows[1].value).assertContain('2.00 MiB');
        expect(sections[0].rows[1].value).assertContain('2097152 bytes');
        expect(sections[1].rows[1].value).assertEqual('1920 × 1080');
        expect(sections[1].rows[6].value).assertEqual(getTestText($r('app.string.media_info_yes')));
        expect(sections[1].rows[7].value).assertEqual(getTestText($r('app.string.playback_diagnostics_unconfirmed')));
        expect(sections[2].rows[1].value).assertEqual('48000 Hz');
        expect(sections[5].rawText).assertContain('video/avc');
        expect(sections[6].rawText).assertContain('audio/mp4a-latm');
      });
    });

    it('AVCodec_MediaInfo_MissingTrackHandling_002', 0, () => {
      runTestCase('AVCodec_MediaInfo_MissingTrackHandling_002', () => {
        const info = createMediaInfo();
        info.audio.codecMime = '';
        info.tracks = [{
          index: 0, type: 1, codecMime: 'video/avc', audioSampleRate: 0, audioChannelCount: 0,
          bitrate: 0, formatDump: ''
        }];
        const sections: MediaInfoSection[] = buildTestSections(info);
        expect(sections.length).assertEqual(5);
        expect(sections[2].title).assertEqual(getTestText($r('app.string.media_info_decoder_output')));
        expect(sections[4].rawText).assertEqual(getTestText($r('app.string.media_info_no_data')));
        expect(sections[0].rows[0].value).assertEqual(getTestText($r('app.string.media_info_not_provided')));
      });
    });

    it('AVCodec_MediaInfo_GraphicsRunModes_004', 0, () => {
      runTestCase('AVCodec_MediaInfo_GraphicsRunModes_004', () => {
        const info = createMediaInfo();
        info.decoder.runMode = 2;
        expect(buildTestSections(info)[3].rows[1].value).assertEqual('OpenGLMode');
        info.decoder.runMode = 3;
        expect(buildTestSections(info)[3].rows[1].value).assertEqual('VulkanMode');
      });
    });

    it('AVCodec_MediaInfo_UnavailableMedia_003', 0, () => {
      runTestCase('AVCodec_MediaInfo_UnavailableMedia_003', () => {
        const info = createMediaInfo();
        info.available = false;
        expect(buildTestSections(info).length).assertEqual(0);
      });
    });
  });
}
