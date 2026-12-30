/* 命令行检查共用：用 swiftc 在 Mac 上直接编计算器的代码，不开模拟器，也不启动软件 */
'use strict';
const fs = require('fs'), os = require('os'), path = require('path'), { execFileSync } = require('child_process');
const app = path.join(__dirname, '../Calculator');
const swift = dir => fs.readdirSync(path.join(app, dir), { withFileTypes: true }).sort((a, b) => a.name < b.name ? -1 : 1)
  .flatMap(f => f.isDirectory() ? swift(path.join(dir, f.name)) : f.name.endsWith('.swift') ? [path.join(app, dir, f.name)] : []);
const args = ['swiftc', '-swift-version', '5'];
// 有的沙盒不让写默认的缓存，也不能再开一层沙盒展开宏
if (process.env.CODEX_SANDBOX === 'seatbelt') {
  const host = path.join(execFileSync('xcrun', ['--sdk', 'macosx', '--show-sdk-platform-path'], { encoding: 'utf8' }).trim(), 'Developer/usr/lib/swift/host');
  args.push('-module-cache-path', process.env.CLANG_MODULE_CACHE_PATH || path.join(os.tmpdir(), 'calculator-modules'));
  const option = (k, f) => args.push('-Xfrontend', k, '-Xfrontend', path.join(host, f));
  option('-in-process-plugin-server-path', 'libSwiftInProcPluginServer.dylib');
  for (const m of ['SwiftUI', 'Observation']) option('-load-plugin-library', 'plugins/lib' + m + 'Macros.dylib');
}
args.push('-target', (process.arch === 'x64' ? 'x86_64' : 'arm64') + '-apple-macos26.0');
/* 编出来跑一遍，跑完临时文件都删掉 */
function run(files, { flags = [], argv = [], env = {} } = {}) {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'calculator-check-'));
  try {
    const exe = path.join(temp, 'check');
    execFileSync('xcrun', [...args, '-whole-module-optimization', ...flags, ...files, '-o', exe], { stdio: 'inherit' });
    execFileSync(exe, argv, { stdio: 'inherit', timeout: 300000, env: { ...process.env, ...env } });
  } catch (e) { if (!e.status) console.error(String(e)); process.exitCode = 1; } finally { fs.rmSync(temp, { recursive: true, force: true }); }
}
module.exports = { app, swift, args, run };
