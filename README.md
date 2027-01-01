# Scientific Calculator · 科学计算器

A scientific calculator for iPhone and iPad, written in Swift and SwiftUI. It works offline, collects nothing and has no accounts or ads.

- Natural maths input: fractions, roots, powers, integrals and sums look the way you would write them, and the cursor moves through them.
- Exact answers where there is one (`√12 + √27 = 5√3`), and a decimal at the press of a key.
- Thirteen modes, including equations, tables, statistics, distributions, matrices, vectors, complex numbers, number bases and a spreadsheet.
- Chinese and English, light and dark, VoiceOver labels, external keyboards.

适配 iPhone 和 iPad 的科学计算器，用 Swift 和 SwiftUI 写成。不联网，不收集任何信息，没有账号和广告。

- 算式照纸上的样子写：分数、根号、次方、积分、求和都能直接输入，光标可以在里面走。
- 能精确的给精确值，例如 `√12 + √27 = 5√3`，按一下变成小数。方程、复数、矩阵这些模式的结果也能整页换。
- 十三种计算模式，包括方程、函数表、统计、概率分布、矩阵、向量、复数、进制和电子表格。
- 中文和英文，浅色和深色，支持旁白和外接键盘。

## 装到自己的 iPhone 或 iPad 上

不用付费的开发者账号，普通的 Apple ID 就行。要准备：一台 Apple 芯片的 Mac（App Store 里的 Xcode 27 要 macOS 26.6 或更新）、一根数据线、系统是 iOS 或 iPadOS 26 以上的设备。

1. 在 Mac 的 App Store 里装 **Xcode**（这里用的是 Xcode 27），打开一次，让它把 iOS 的组件装好。
2. 下载代码：点这个页面上的 **Code → Download ZIP** 再解压，或者在终端里运行

   ```
   git clone https://github.com/wucurtis91-del/scientific-calculator.git
   ```

3. 双击打开 `Calculator.xcodeproj`。
4. 菜单栏 **Xcode → Settings → Apple Accounts**，把自己的 Apple ID 加进去。
5. 左边点最上面蓝色的 **Calculator**，中间选 **TARGETS → Calculator → Signing & Capabilities**：
   - **Team** 选自己的名字（免费账号后面写着 Personal Team）；
   - **Bundle Identifier** 改成别人没用过的，例如 `com.你的名字拼音.calculator`。不改的话，签名时可能报这个标识已经有人用了。
6. 用数据线连上手机，在手机上点「信任」。打开手机的 **设置 → 隐私与安全性 → 开发者模式**，按提示重启。没有这一项的话，先在 Xcode 里选中这台手机，它就会出现。
7. Xcode 窗口顶上的设备选自己的手机，按左上角的三角形（或 ⌘R）。第一次要编译一两分钟。
8. 手机上如果提示「不受信任的开发者」，去 **设置 → 通用 → VPN 与设备管理**，点自己的 Apple ID，选「信任」，再打开。

用免费账号签的，7 天后会打不开，连上电脑再按一次 ⌘R 就好；同一台设备上最多装 3 个这样的 app。付费的开发者账号没有这个限制。

## Build it yourself

You need Xcode and a device or simulator on iOS / iPadOS 26 or later. This was built with Xcode 27, which needs an Apple silicon Mac on macOS 26.6 or later. A free Apple Account is enough. Open `Calculator.xcodeproj`, choose your team under **Signing & Capabilities**, change the bundle identifier to one of your own, pick your device and run. With a free account the app stops opening after 7 days until you run it from Xcode again.

If you pull updates often, use `Config/Local.xcconfig`, which git ignores, instead of **Signing & Capabilities**. Settings made there are written into the project and win over this file, so run `git checkout Calculator.xcodeproj` first if you already chose a team:

```
DEVELOPMENT_TEAM = XXXXXXXXXX
PRODUCT_BUNDLE_IDENTIFIER = com.example.calculator
```

## Layout · 代码在哪

| Folder | What is in it |
| --- | --- |
| `Calculator/Core` | Parsing, exact arithmetic and every mode. Foundation only · 计算，不碰界面 |
| `Calculator/Desk` | `CalcDesk`, the state behind the screen and what each key does · 整台计算器的状态和每颗键做什么 |
| `Calculator/Look` | Colours, motion, maths typesetting, key style, sounds · 颜色、动效、数学排版、按键样子、声音 |
| `Calculator/Board` | Views both devices share: display, keypad, menus, forms · 两种设备共用的显示屏、键盘、菜单、表单 |
| `Calculator/Phone`, `Calculator/Pad` | The full screen on each device · 各自的整屏 |
| `checks` | Command-line checks · 命令行检查 |

## Checks · 检查

```
checks/all.sh
```

This compiles the calculator with `swiftc` on a Mac and needs Node and Python 3, but no simulator. `calc.cjs` compares 20,000 random expressions with a second implementation written separately in big-integer arithmetic; the others press keys, solve and substitute back, and look for missing translations.

在 Mac 上直接编译计算代码来检查，不用模拟器。其中 `calc.cjs` 随机出两万条算式，跟另外用大整数写的一份算法对答案。

## Fonts · 字体

STIX Two Text, and Paper Math, a modified version of STIX Two Math built by `tools/build_math_font.py`. Both are under the [SIL Open Font License](Calculator/Resources/Fonts/OFL.txt).

This is an independent project and is not affiliated with any calculator maker.

© 2026 Keao Wu. [Copyright · 版权](COPYRIGHT.md)
