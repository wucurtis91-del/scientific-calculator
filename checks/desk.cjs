/* 照着键盘一颗一颗按：光标、菜单、历史、设置、外接键盘。走的是界面用的那一个 CalcDesk，不启动软件，也不碰存着的设置
     node checks/desk.cjs */
'use strict';
const path = require('path'), { app, swift, run } = require('./build.js');
run([...swift('Core'), ...swift('Desk'), ...swift('Look'), path.join(app, 'Pad/PadRoute.swift'), path.join(__dirname, 'desk/forms.swift'), path.join(__dirname, 'desk/numbers.swift'), path.join(__dirname, 'desk/decimals.swift'), path.join(__dirname, 'desk/main.swift')],
  { flags: ['-D', 'DEBUG', '-parse-as-library'], argv: ['-CleanDesk', '1', '-AppleLanguages', '(zh-Hans)'], env: { CALC_FONTS: path.join(app, 'Resources/Fonts') } });
