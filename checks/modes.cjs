/* 各个计算模式：方程、统计、矩阵、分布……用手算样例、独立参考值和回代一起验证
     node checks/modes.cjs */
'use strict';
const path = require('path'), { swift, run } = require('./build.js');
run([...swift('Core'), path.join(__dirname, 'modes/pen.swift'), path.join(__dirname, 'modes/main.swift')]);
