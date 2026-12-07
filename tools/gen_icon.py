#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
生成 Quiddre Tab OS 应用图标（纯标准库，不依赖 PIL）。
用法: python tools/gen_icon.py <输出目录> [--no-docs]
"""
import os
import sys
import zlib
import struct
import math

ACCENT = (0x33, 0xb5, 0xe5)


def write_png(path, w, h, px):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw += px[y * w * 4:(y + 1) * w * 4]

    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data +
                struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff))

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def in_round_rect(x, y, s, r):
    """x,y 归一化 0..1；圆角矩形命中测试"""
    cx = min(max(x, r), 1 - r)
    cy = min(max(y, r), 1 - r)
    dx = x - cx
    dy = y - cy
    return (dx * dx + dy * dy) <= r * r


def seg_dist(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    L = vx * vx + vy * vy
    t = 0.0 if L == 0 else max(0.0, min(1.0, (wx * vx + wy * vy) / L))
    dx = px - (ax + t * vx)
    dy = py - (ay + t * vy)
    return math.sqrt(dx * dx + dy * dy)


def render(size):
    S = float(size)
    px = bytearray(size * size * 4)
    r = 0.215                      # 圆角半径
    cxr = 0.5 * S
    cyr = 0.455 * S
    ring_r = 0.245 * S             # 圆环中线半径
    thick = 0.082 * S              # 圆环线宽

    ss = 3                         # 3x3 超采样抗锯齿

    for y in range(size):
        for x in range(size):
            acc = [0.0, 0.0, 0.0, 0.0]
            for sy in range(ss):
                for sx in range(ss):
                    fx = (x + (sx + 0.5) / ss) / S
                    fy = (y + (sy + 0.5) / ss) / S
                    pxx = x + (sx + 0.5) / ss
                    pyy = y + (sy + 0.5) / ss

                    if not in_round_rect(fx, fy, 1.0, r):
                        continue

                    # 底色：上浅下深的石墨渐变
                    g = fy
                    base = (int(0x26 - 0x1a * g), int(0x28 - 0x1c * g), int(0x2c - 0x1e * g))

                    # 顶部高光
                    if fy < 0.5:
                        k = (0.5 - fy) / 0.5 * 0.10
                        base = (int(base[0] + 255 * k), int(base[1] + 255 * k), int(base[2] + 255 * k))

                    # 蓝色描边（距边缘 2%~4%）
                    edge = min(fx, fy, 1 - fx, 1 - fy)
                    if 0.020 < edge < 0.036:
                        a = 0.55
                        base = (int(base[0] * (1 - a) + ACCENT[0] * a),
                                int(base[1] * (1 - a) + ACCENT[1] * a),
                                int(base[2] * (1 - a) + ACCENT[2] * a))

                    col = base

                    # 圆环 "Q"
                    d = math.sqrt((pxx - cxr) ** 2 + (pyy - cyr) ** 2)
                    if abs(d - ring_r) <= thick / 2.0:
                        aa = 1.0
                        if abs(d - ring_r) > thick / 2.0 - 0.8:
                            aa = 0.6
                        col = (int(col[0] * (1 - aa) + 0x6f * aa),
                               int(col[1] * (1 - aa) + 0xf0 * aa),
                               int(col[2] * (1 - aa) + 0xff * aa))

                    # Q 的尾巴
                    if seg_dist(pxx, pyy, 0.615 * S, 0.615 * S, 0.795 * S, 0.795 * S) <= 0.045 * S:
                        col = (0x8f, 0xf4, 0xff)

                    acc[0] += col[0]
                    acc[1] += col[1]
                    acc[2] += col[2]
                    acc[3] += 255.0

            n = ss * ss
            i = (y * size + x) * 4
            a = acc[3] / n
            if a <= 0:
                px[i:i + 4] = b"\x00\x00\x00\x00"
            else:
                # 反预乘
                cov = acc[3] / 255.0
                px[i] = int(min(255, acc[0] / cov))
                px[i + 1] = int(min(255, acc[1] / cov))
                px[i + 2] = int(min(255, acc[2] / cov))
                px[i + 3] = int(min(255, a))
    return px


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    no_docs = "--no-docs" in sys.argv
    out = args[0] if args else "."
    targets = [
        (os.path.join(out, "drawable-mdpi"), 48),
        (os.path.join(out, "drawable-hdpi"), 72),
        (os.path.join(out, "drawable-xhdpi"), 96),
        (os.path.join(out, "drawable-xxhdpi"), 144),
    ]
    for d, s in targets:
        os.makedirs(d, exist_ok=True)
        p = os.path.join(d, "ic_launcher.png")
        write_png(p, s, s, render(s))
        print("icon:", p, s, "px")

    if no_docs:
        return

    # 仓库用大图
    big_dir = os.path.join(out, "..", "docs")
    os.makedirs(big_dir, exist_ok=True)
    p = os.path.join(big_dir, "icon-512.png")
    write_png(p, 512, 512, render(512))
    print("icon:", os.path.normpath(p), 512, "px")


if __name__ == "__main__":
    main()