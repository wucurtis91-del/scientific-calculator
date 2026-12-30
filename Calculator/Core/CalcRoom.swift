import Foundation

/// 一层套一层的算式很吃栈。手机的主线程只有一兆，后台任务的线程只有半兆，开发版套上几层就会闪退，
/// 所以真算的时候换到一条栈够大的线程上。已经在那条线程上就直接算。
enum CalcRoom {
    private final class Stop: @unchecked Sendable {
        private let lock = NSLock()
        private var on = false
        var raised: Bool { lock.withLock { on } }
        func raise() { lock.withLock { on = true } }
    }
    private final class Job<T>: @unchecked Sendable {
        let work: () throws -> T, stop = Stop(), done = DispatchSemaphore(value:0)
        var result: Result<T,Error>?                                     // 那条线程写完才发信号，这边等到信号才读
        init(_ work: @escaping () throws -> T) { self.work = work }
    }
    private static let key = "calc.room"

    static func deep<T>(_ work: @escaping () throws -> T) throws -> T {
        if Thread.current.threadDictionary[key] != nil { return try work() }
        try Task.checkCancellation()
        let job = Job(work)
        let thread = Thread {
            Thread.current.threadDictionary[key] = job.stop
            job.result = Result { try job.work() }
            job.done.signal()
        }
        thread.stackSize = 32 << 20                                      // 用到多少才占多少内存
        thread.qualityOfService = Thread.current.qualityOfService
        thread.start()
        // 外面的任务取消了，那条线程自己不知道，这里转告
        while job.done.wait(timeout:.now()+0.02) == .timedOut { if Task.isCancelled { job.stop.raise() } }
        guard let result = job.result else { throw CancellationError() }
        return try result.get()
    }
    /// 长的求和、积分隔一会儿问一声还要不要算
    static func check() throws {
        try Task.checkCancellation()
        if (Thread.current.threadDictionary[key] as? Stop)?.raised == true { throw CancellationError() }
    }
}
