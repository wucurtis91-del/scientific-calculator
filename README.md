# Scientific Calculator · 科学计算器

A scientific calculator for iPhone and iPad, written in Swift and SwiftUI. It works offline, collects nothing and has no accounts or ads.

- Natural maths input: fractions, roots, powers, integrals and sums look the way you would write them, and the cursor moves through them.
- Exact answers where there is one (`√12 + √27 = 5√3`), and a decimal at the press of a key.
- Thirteen modes, including equations, tables, statistics, distributions, matrices, vectors, complex numbers, number bases and a spreadsheet.
- Chinese and English, light and dark, VoiceOver labels, external keyboards.

适配 iPhone 和 iPad 的科学计算器，用 Swift 和 SwiftUI 写成。不联网，不收集任何信息，没有账号和广告。

- 算式照纸上的样子写：分数、根号、次方、积分、求和都能直接输入，光标可以在里面走。
- 能精确的给精确值，例如 `√12 + √27 = 5√3`，按一下变成小数。
- 十三种计算模式，包括方程、函数表、统计、概率分布、矩阵、向量、复数、进制和电子表格。
- 中文和英文，浅色和深色，支持旁白和外接键盘。

## Build · 编译

Xcode 27 or later, iOS / iPadOS 26 or later. Open `Calculator.xcodeproj` and run the `Calculator` scheme.

To run it on your own device, create `Config/Local.xcconfig` (git ignores it) with your team and an identifier of your own:

用 Xcode 27 以上打开 `Calculator.xcodeproj` 就能运行，系统要 iOS、iPadOS 26 以上。装到自己的设备上，要新建一个 `Config/Local.xcconfig`（不会进仓库）：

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
