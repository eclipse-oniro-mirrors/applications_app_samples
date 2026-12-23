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


import { TranscodeWatermark } from 'libtranscoder.so';
import Logger from '../common/utils/Logger';

const WATERMARK_FONT_SIZE: number = 48;
const WATERMARK_PADDING: number = 8;
const WATERMARK_MAX_WIDTH: number = 1024;
const WATERMARK_CANVAS_PROBE: number = 1;
const WATERMARK_HALF: number = 2;
const WATERMARK_BYTES_PER_PIXEL: number = 4;
const WATERMARK_FONT: string = `${WATERMARK_FONT_SIZE}px sans-serif`;

// 文字在离屏画布上绘制成位图，Native只读取每个像素的透明度。
export class WatermarkRenderer {
  // 渲染失败时返回undefined并记录原因，转码和页面渲染不因此中断。
  static render(text: string): TranscodeWatermark | undefined {
    const content: string = text.trim();
    if (content.length === 0) {
      return undefined;
    }
    try {
      return WatermarkRenderer.draw(content);
    } catch (error) {
      Logger.warn('TranscodeQueue', 'Watermark rendering failed: ' + JSON.stringify(error));
      return undefined;
    }
  }

  private static draw(content: string): TranscodeWatermark {
    const probe: OffscreenCanvas = new OffscreenCanvas(WATERMARK_CANVAS_PROBE, WATERMARK_CANVAS_PROBE);
    const measure: OffscreenCanvasRenderingContext2D = probe.getContext('2d');
    measure.font = WATERMARK_FONT;
    const width: number = Math.min(WATERMARK_MAX_WIDTH,
      Math.ceil(measure.measureText(content).width) + WATERMARK_PADDING * WATERMARK_HALF);
    const height: number = WATERMARK_FONT_SIZE + WATERMARK_PADDING * WATERMARK_HALF;
    const canvas: OffscreenCanvas = new OffscreenCanvas(width, height);
    const context: OffscreenCanvasRenderingContext2D = canvas.getContext('2d');
    context.clearRect(0, 0, width, height);
    context.font = WATERMARK_FONT;
    context.textBaseline = 'middle';
    context.fillStyle = '#FFFFFF';
    context.fillText(content, WATERMARK_PADDING, height / WATERMARK_HALF,
      width - WATERMARK_PADDING * WATERMARK_HALF);
    // 离屏画布按屏幕像素密度分配存储，返回的宽高可能大于请求值，水印以实际像素尺寸为准。
    const pixels = context.getImageData(0, 0, width, height);
    const data = pixels.data;
    const expected: number = pixels.width * pixels.height * WATERMARK_BYTES_PER_PIXEL;
    if (pixels.width <= 0 || pixels.height <= 0 || data.length !== expected) {
      throw new Error('Unexpected watermark pixels: ' + pixels.width + 'x' + pixels.height + ', bytes ' + data.length);
    }
    const rgba: ArrayBuffer = new ArrayBuffer(data.length);
    new Uint8Array(rgba).set(data);
    return { width: pixels.width, height: pixels.height, rgba: rgba };
  }
}