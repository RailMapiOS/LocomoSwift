import CJNI
import Foundation

/// Called by `LocomoSwift.loadTrip` in Kotlin. JNI finds it by its name: `Java_`,
/// then the package, the class, and the function.
///
/// Returns the trip as JSON, or throws an exception that Kotlin can catch.
/// It blocks its thread: do not call it from the main thread.
@_cdecl("Java_com_example_locomoswift_LocomoSwift_loadTrip")
public func loadTrip(
    env: UnsafeMutablePointer<JNIEnv?>, this: jobject, path: jstring, headSign: jstring
) -> jstring? {
    let jni = env.pointee!.pointee
    let file = URL(fileURLWithPath: string(path, env))
    let headSign = string(headSign, env)

    switch waitFor({ try await JSONEncoder().encode(Trip.load(from: file, to: headSign)) }) {
    case .success(let json):
        return jni.NewStringUTF(env, String(decoding: json, as: UTF8.self))
    case .failure(let error):
        _ = jni.ThrowNew(env, jni.FindClass(env, "java/io/IOException"), error.localizedDescription)
        return nil
    }
}

private func string(_ value: jstring, _ env: UnsafeMutablePointer<JNIEnv?>) -> String {
    let jni = env.pointee!.pointee
    guard let characters = jni.GetStringUTFChars(env, value, nil) else { return "" }
    defer { jni.ReleaseStringUTFChars(env, value, characters) }
    return String(cString: characters)
}

/// JNI does not know `async`, so this waits for the result.
private func waitFor<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) -> Result<T, any Error> {
    let box = Box<T>()
    let done = DispatchSemaphore(value: 0)
    Task.detached {
        do { box.result = .success(try await work()) } catch { box.result = .failure(error) }
        done.signal()
    }
    done.wait()
    return box.result
}

/// The semaphore ensures that `result` is written before it is read.
private final class Box<T: Sendable>: @unchecked Sendable {
    var result: Result<T, any Error>!
}
