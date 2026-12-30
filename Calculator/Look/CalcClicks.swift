import Foundation
#if os(iOS)
import AVFAudio
#endif

/// 按键音。每次按键只发一次声，求值、翻历史和内部转换不出声。跟随设备静音，不打断正在播放的其他声音
///   CalcClicks.key(.key(.equals))      键盘上的键
///   CalcClicks.label("AC")             按字认的小键盘
/// 声音文件由 tools/make_key_sounds.py 合成。开关在「设置 → 系统设置 → 按键音」
@MainActor final class CalcClicks {
    static let shared = CalcClicks()
    private init() {}

    nonisolated static func sound(for action: CWAction) -> String {
        switch action {
        case .key(.digit(let n)): String(n)
        case .key(.dot): "dot"
        case .key(.add),.key(.sub),.key(.mul),.key(.div),.key(.minus): "operator"
        case .key(.equals),.approximate,.ok: "equals"
        case .key(.clear),.off,.power: "clear"
        case .key(.back),.undo: "delete"
        case .key(.left),.key(.right),.key(.up),.key(.down),.boundary,.pageBy,.back: "move"
        case .shift,.page: "shift"
        default: "function"
        }
    }
    static func key(_ action: CWAction) { shared.play(sound(for: action)) }
    static func label(_ key: String) {
        let names = ["AC":"clear","⌫":"delete","EXE":"equals","计算":"equals","↩":"move","◀":"move","▶":"move","下一格":"move",
                     "×":"operator","÷":"operator","+":"operator","−":"operator","(−)":"operator",".":"dot"]
        shared.play(Int(key) == nil || key.count > 1 ? names[key] ?? "function" : key)
    }

    #if os(iOS)
    private var players: [String: AVAudioPlayer] = [:]
    private var ready = false
    /// 先把声音读进来，头一下按键才不会慢
    func prepare() {
        guard !ready, CalcDesk.now.prefs.sound else { return }
        do { try AVAudioSession.sharedInstance().setCategory(.ambient) } catch { return }
        ready = true
        for name in (0...9).map(String.init) + ["dot","operator","equals","clear","delete","move","shift","function"] {
            guard let url = Bundle.main.url(forResource: "key-" + name, withExtension: "wav") else { continue }
            players[name] = try? AVAudioPlayer(contentsOf: url)
            players[name]?.prepareToPlay()
        }
    }
    func stop() { players.removeAll(); ready = false }
    private func play(_ name: String) {
        guard CalcDesk.now.prefs.sound else { return }
        prepare()
        guard let player = players[name] else { return }
        if player.isPlaying { player.currentTime = 0 }
        player.play()
    }
    #else
    func prepare() {}
    func stop() {}
    private func play(_ name: String) {}
    #endif
}
