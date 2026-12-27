//
//  FeedDownload.swift
//  LocomoSwift
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Downloads a file, without revealing the API key to another server.
///
/// Providers often redirect a download to a storage service. That service has no
/// use for the key, and some refuse a request that carries one.
///
/// A session delegate is used because, on Linux, `URLSession` follows
/// redirections without asking when a download is awaited or has a completion
/// handler.
final class FeedDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let request: URLRequest
    private let destination: URL
    // Set before the task starts, then only used in the serial queue of the session.
    private var continuation: CheckedContinuation<URLResponse?, any Error>?
    private var fileError: (any Error)?

    init(_ request: URLRequest, to destination: URL) {
        self.request = request
        self.destination = destination
    }

    func run() async throws -> URLResponse? {
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                continuation = $0
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    /// Gives the headers of the first request to the ones sent to the same
    /// server, and removes them from the others.
    func request(redirectedTo redirected: URLRequest) -> URLRequest {
        let origin = request.url, url = redirected.url
        let isSameServer = url?.scheme == origin?.scheme && url?.host == origin?.host && url?.port == origin?.port
        var redirected = redirected
        for (name, value) in request.allHTTPHeaderFields ?? [:] {
            redirected.setValue(isSameServer ? value : nil, forHTTPHeaderField: name)
        }
        return redirected
    }

    // MARK: URLSessionDownloadDelegate

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(self.request(redirectedTo: request))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        do {
            try FileManager.default.moveItem(at: location, to: destination)
        } catch {
            fileError = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        if let error = error ?? fileError {
            continuation?.resume(throwing: error)
        } else {
            continuation?.resume(returning: task.response)
        }
        continuation = nil
    }
}
