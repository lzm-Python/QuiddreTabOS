# Quiddre Tab OS

面向 **Android 3.0（Honeycomb / API 11）** 的平板系统外壳，界面完全由 **HTML + CSS** 绘制，通过 WebView 加载，打包为原生 APK。

不依赖任何前端框架、外部字体或 CDN 资源，单文件 `index.html` 即可运行。

---

## 功能

**系统层**

- 顶部状态栏：时间、Wi-Fi、电量、通知点，点按可下拉通知面板
- 底部 Holo 系统栏：返回 / 主页 / 最近任务 / 时钟
- 最近任务面板：卡片式切换已打开的应用
- 应用切换走 hash 路由，Android 返回键可逐级回退

**桌面**

- Holo 深色壁纸、大时钟与日期
- 图标网格（4 列）、右侧系统状态小组件、页面指示点

**内置应用**

| 应用 | 说明 |
| --- | --- |
| 时钟 | 指针表盘 + 数字时间 + 日期，秒针实时走动 |
| 计算器 | 四则运算、百分比、正负号、清除 |
| 便签 | 多条目增删改，内容存 localStorage |
| 画板 | Canvas 手写绘画，5 种颜色、粗细切换、清空 |
| 文件 | 虚拟文件树，目录进出与面包屑路径 |
| 浏览器 | WebView / iframe 内嵌网页，地址栏补全协议 |
| 设置 | 4 套主题色、3 套壁纸、24 小时制、显示秒、数据重置 |
| 关于 | 设备与系统信息 |

---

## 目录结构

```
QuiddreTabOS/
├── web/index.html                     # 整个系统界面（HTML + CSS + ES5）
├── android/
│   ├── AndroidManifest.xml            # minSdk 11 / targetSdk 34
│   ├── assets/index.html              # 构建时由 web/index.html 同步
│   ├── res/drawable-*/ic_launcher.png # 由 tools/gen_icon.py 生成
│   └── src/com/quiddre/tabos/MainActivity.java
├── tools/
│   ├── gen_icon.py                    # 纯标准库生成图标
│   └── build-linux.sh                 # CI / Linux 构建脚本
├── build.ps1                          # Windows 一键构建
└── dist/QuiddreTabOS-1.0.apk          # 产物
```

---

## 构建

需要 JDK 17 + Android SDK（`build-tools;34.0.0`、`platforms;android-34`）。

**Windows**

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1 -Jdk "C:\path\to\jdk"
```

**Linux / macOS**

```bash
export ANDROID_SDK_ROOT=/path/to/android-sdk
python3 tools/gen_icon.py android/res
bash tools/build-linux.sh
```

产物在 `dist/QuiddreTabOS-1.0.apk`。推送到 `main` 时 GitHub Actions 会自动构建并发布 Release。

---

## 兼容性说明

Android 3.0 的 WebView 内核是 WebKit 534.13，因此界面刻意避开以下特性：

- CSS：不使用 flex / grid / CSS 变量 / `calc()` / `vw` `vh`，只用绝对定位、float、表格布局
- CSS3：一律加 `-webkit-` 前缀（渐变、变换、过渡、圆角、阴影）
- JavaScript：纯 ES5，无 `let` / 箭头函数 / 模板字符串 / `Promise` / `fetch`
- 图标：全部用 div 拼绘，不依赖 SVG、字体图标或位图资源

APK 的 `minSdkVersion` 为 11，可安装在 Android 3.0 及以上设备；同时以 `targetSdkVersion 34` 编译，便于在新系统上安装测试。

## 已知限制

- 浏览器应用受同源策略与目标站点 `X-Frame-Options` 限制，部分网站无法内嵌
- 文件管理器为演示用虚拟文件树，不对应真实存储
- 便签数据保存在 WebView 的 localStorage 中，清除应用数据会丢失

## 许可

MIT License，见 [LICENSE](LICENSE)。