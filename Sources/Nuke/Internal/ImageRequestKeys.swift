// The MIT License (MIT)
//
// Copyright (c) 2015-2026 Alexander Grebenyuk (github.com/kean).

import Foundation

/// Uniquely identifies a cache processed image.
final class MemoryCacheKey: Hashable, Sendable {
    // Using a reference type turned out to be significantly faster
    private let customKey: String?
    private let imageID: String?
    private let scale: CGFloat
    private let thumbnail: ImageRequest.ThumbnailOptions?
    private let processors: [ImageProcessorID]
    private let _hashValue: Int

    init(customKey: String) {
        self.customKey = customKey
        self.imageID = nil
        self.scale = 1
        self.thumbnail = nil
        self.processors = []

        var hasher = Hasher()
        hasher.combine(customKey)
        self._hashValue = hasher.finalize()
    }

    init(_ request: ImageRequest) {
        self.customKey = nil
        self.imageID = request.imageID
        self.scale = request.scale
        self.thumbnail = request.thumbnail
        self.processors = request.processorsIdentity

        var hasher = Hasher()
        hasher.combine(imageID)
        hasher.combine(scale)
        hasher.combine(thumbnail)
        hasher.combine(processors.count)
        self._hashValue = hasher.finalize()
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(_hashValue)
    }

    static func == (lhs: MemoryCacheKey, rhs: MemoryCacheKey) -> Bool {
        lhs === rhs || (lhs._hashValue == rhs._hashValue && lhs.customKey == rhs.customKey && lhs.imageID == rhs.imageID && lhs.scale == rhs.scale && lhs.thumbnail == rhs.thumbnail && lhs.processors == rhs.processors)
    }
}

// MARK: - Identifying Tasks

/// Uniquely identifies a task of retrieving the processed image.
final class TaskLoadImageKey: Hashable, Sendable {
    private let loadKey: TaskFetchOriginalImageKey
    private let options: ImageRequest.Options
    private let processors: [ImageProcessorID]
    // Computed once: the pool hashes a key on lookup, on insert, and again when
    // the task is disposed.
    private let _hashValue: Int

    init(_ request: ImageRequest) {
        self.loadKey = TaskFetchOriginalImageKey(request)
        self.options = request.options
        self.processors = request.processorsIdentity

        var hasher = Hasher()
        hasher.combine(loadKey)
        hasher.combine(options)
        hasher.combine(processors.count)
        self._hashValue = hasher.finalize()
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(_hashValue)
    }

    static func == (lhs: TaskLoadImageKey, rhs: TaskLoadImageKey) -> Bool {
        lhs === rhs || (lhs._hashValue == rhs._hashValue && lhs.loadKey == rhs.loadKey && lhs.options == rhs.options && lhs.processors == rhs.processors)
    }
}

/// Uniquely identifies a task of retrieving the original image.
struct TaskFetchOriginalImageKey: Hashable {
    // Declared first, so the synthesized `==` rejects on it before it compares
    // the image IDs.
    private let _hashValue: Int
    private let dataLoadKey: TaskFetchOriginalDataKey
    private let scale: CGFloat
    private let thumbnail: ImageRequest.ThumbnailOptions?

    init(_ request: ImageRequest) {
        self.dataLoadKey = TaskFetchOriginalDataKey(request)
        self.scale = request.scale
        self.thumbnail = request.thumbnail

        var hasher = Hasher()
        hasher.combine(dataLoadKey)
        hasher.combine(scale)
        hasher.combine(thumbnail)
        self._hashValue = hasher.finalize()
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(_hashValue)
    }
}

/// Uniquely identifies a task of retrieving the original image data.
///
/// The task loads the `URLRequest` of the request that started it, and stores
/// the data under that request's ID, so the requests that join it need both.
struct TaskFetchOriginalDataKey: Hashable {
    // Declared first, so the synthesized `==` rejects on it before it compares
    // the image IDs.
    private let _hashValue: Int
    private let imageID: String?
    private let customImageID: String?
    // A request that skips the queue must not join a fetch waiting in it.
    private let skipsDataLoadingQueue: Bool
    // Compared, but not hashed: hashing a `URLRequest` takes longer than the
    // rest of the key, and two keys only get to compare it when everything
    // else is equal.
    private let urlRequest: LoadedURLRequest

    init(_ request: ImageRequest) {
        self.imageID = request.originalImageID
        self.customImageID = request.customImageID
        self.skipsDataLoadingQueue = request.options.contains(.skipDataLoadingQueue)
        if case let .urlRequest(urlRequest) = request.resource {
            self.urlRequest = LoadedURLRequest(value: urlRequest)
        } else {
            self.urlRequest = LoadedURLRequest(value: nil)
        }

        var hasher = Hasher()
        hasher.combine(imageID)
        hasher.combine(customImageID)
        hasher.combine(skipsDataLoadingQueue)
        self._hashValue = hasher.finalize()
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(_hashValue)
    }
}

/// The `URLRequest` a data task loads. Two keys only compare it when their
/// image IDs, and so their URLs, are equal.
private struct LoadedURLRequest: Equatable {
    /// `nil` for a `.url` resource, which loads `URLRequest(url:)`, and for
    /// the resources that don't load a URL.
    let value: URLRequest?

    static func == (lhs: LoadedURLRequest, rhs: LoadedURLRequest) -> Bool {
        switch (lhs.value, rhs.value) {
        case (nil, nil):
            return true
        case let (lhs?, rhs?):
            return isEquivalent(lhs, rhs)
        case let (request?, nil), let (nil, request?):
            guard let url = request.url else { return false }
            return isEquivalent(request, URLRequest(url: url))
        }
    }

    /// `URLRequest`'s own `==` covers the URL, the method, the headers, the
    /// cache policy, and the network access options, but not the body.
    private static func isEquivalent(_ lhs: URLRequest, _ rhs: URLRequest) -> Bool {
        lhs == rhs && lhs.httpBody == rhs.httpBody
    }
}
