# Copyright (c) 2026 Huawei Device Co., Ltd.
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

from math import sin, tau
import argparse
import subprocess
from PIL import Image, ImageDraw
import imageio_ffmpeg

parser = argparse.ArgumentParser(description='Generate the original Safe Area Expand example animation.')
parser.add_argument('output', help='Output MP4 path')
args = parser.parse_args()
width, height, nframes = 360, 640, 96
command = [imageio_ffmpeg.get_ffmpeg_exe(), '-hide_banner', '-loglevel', 'error', '-y',
         '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{width}x{height}', '-r', '16', '-i', '-',
         '-an', '-c:v', 'libx264', '-profile:v', 'baseline', '-pix_fmt', 'yuv420p', '-crf', '22',
         '-movflags', '+faststart', args.output]
with subprocess.Popen(command, stdin=subprocess.PIPE) as proc:
    for frame in range(nframes):
        shift = sin(tau * frame / nframes)
        image = Image.new('RGB', (width, height), '#A8D6E9')
        draw = ImageDraw.Draw(image)
        draw.ellipse((244, 100, 298, 154), fill='#FFE6A7')
        draw.polygon([(0, 310), (75, 269), (143, 237), (203, 267), (271, 225), (360, 255), (360, 640), (0, 640)],
                     fill='#357B8D')
        draw.polygon([(0, 397), (90, 336), (152, 354), (225, 300), (300, 318), (360, 291), (360, 640), (0, 640)],
                     fill='#4A9997')
        draw.polygon([(0, 530), (88, 492), (150, 494), (222, 440), (299, 422), (360, 381), (360, 640), (0, 640)],
                     fill='#7BC7BD')
        draw.polygon([(0, 600), (74, 584), (130, 567), (208, 563), (290, 523), (360, 483), (360, 640), (0, 640)],
                     fill='#F2D8AA')
        x, y = int(170 + 44 * shift), int(389 + 7 * shift)
        draw.polygon([(x - 16, y + 8), (x + 17, y + 8), (x + 10, y + 13), (x - 10, y + 13)], fill='#214F65')
        draw.polygon([(x, y - 15), (x, y + 6), (x - 14, y + 6)], fill='#F7F3E6')
        draw.polygon([(x + 2, y - 12), (x + 2, y + 6), (x + 12, y + 6)], fill='#F3C475')
        proc.stdin.write(image.tobytes())
    proc.stdin.close()
    if proc.wait():
        raise SystemExit(proc.returncode)
