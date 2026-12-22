import Foundation

/// 사진 줄의 사진 한 장 (GH-61 R-10, GH-206 R-1). 고른 사진은 저장할 때 파일로 쓴다.
/// 원본 데이터가 커서 같은지는 id 로만 본다 — 같은 id 의 내용은 바뀌지 않는다
struct WishFormPhoto: Identifiable, Equatable {
    enum Source {
        /// 이미 저장된 사진 파일. 다른 기기에서 붙였으면 아직 이 기기에 파일이 없을 수 있다
        case stored(fileName: String)
        /// 새로 고른 사진 원본
        case picked(Data)
    }

    let id: String
    let source: Source

    static func stored(fileName: String) -> WishFormPhoto {
        WishFormPhoto(id: fileName, source: .stored(fileName: fileName))
    }

    static func picked(_ data: Data) -> WishFormPhoto {
        WishFormPhoto(id: UUID().uuidString, source: .picked(data))
    }

    static func == (lhs: WishFormPhoto, rhs: WishFormPhoto) -> Bool {
        lhs.id == rhs.id
    }
}

/// 고치는 중인 사진 목록. 맨 앞이 대표다 (GH-206 R-2, R-3). 문서와 이룬 싶 편집 시트가 같이 쓴다
struct WishPhotoDraft: Equatable {
    private(set) var photos: [WishFormPhoto]
    private let initialIds: [String]

    init(fileNames: [String] = []) {
        photos = fileNames.map(WishFormPhoto.stored(fileName:))
        initialIds = fileNames
    }

    var isEmpty: Bool { photos.isEmpty }
    var remainingCount: Int { max(0, WishPhotoNames.maxCount - photos.count) }
    var isFull: Bool { remainingCount == 0 }
    /// 처음과 사진이나 순서가 달라졌는지
    var hasChanges: Bool { photos.map(\.id) != initialIds }

    /// 남은 장수까지만 고른 순서대로 붙이고, 붙은 사진을 돌려준다.
    /// - Parameter atFront: 화면에 보이는 사진이 없을 때(이름만 있고 파일은 아직 안 받음). 새 사진이 대표가 되고 안 받은 사진은 뒤에 남는다
    mutating func add(_ images: [Data], atFront: Bool = false) -> [WishFormPhoto] {
        let added = images.prefix(remainingCount).map(WishFormPhoto.picked)
        photos.insert(contentsOf: added, at: atFront ? 0 : photos.count)
        return added
    }

    mutating func remove(id: String) {
        photos.removeAll { $0.id == id }
    }

    mutating func removeAll() {
        photos = []
    }

    /// 끌고 있는 사진을 `targetId` 사진 자리로 옮긴다
    mutating func move(id: String, to targetId: String) {
        guard id != targetId,
              let from = photos.firstIndex(where: { $0.id == id }),
              let target = photos.firstIndex(where: { $0.id == targetId }) else { return }
        let photo = photos.remove(at: from)
        photos.insert(photo, at: target)
    }
}

/// 고치는 사이 다른 기기에서 바뀐 사진을 이번 저장과 합친다 (GH-206 TC-12)
enum WishPhotoMerge {
    /// - Parameters:
    ///   - edited: 이번에 저장하려는 이름
    ///   - initial: 고치기 시작할 때의 이름
    ///   - latest: 지금 저장돼 있는 이름. 모르면(위시를 못 읽으면) nil
    /// - Returns: 그사이 들어온 사진은 뒤에 남기고 그사이 지워진 사진은 뺀다. 합쳐서 10장을 넘어도 사진을 잃지 않게 자르지 않는다
    static func merge(edited: [String], initial: [String], latest: [String]?) -> [String] {
        guard let latest else { return edited }
        guard edited != initial else { return latest }
        let kept = edited.filter { !initial.contains($0) || latest.contains($0) }
        return kept + latest.filter { !initial.contains($0) && !kept.contains($0) }
    }
}

/// 새로 고른 사진들을 순서대로 파일로 쓴다. 하나라도 실패하면 이번에 쓴 파일을 모두 지운다 (GH-36 R-3, GH-206 TC-18)
struct WishPhotoFileWriter {
    struct Output: Equatable {
        /// 저장할 파일 이름 전부, 사진 순서대로
        var fileNames: [String] = []
        /// 그중 이번에 쓴 것. 위시 저장이 실패하면 부른 쪽이 지운다
        var newFileNames: [String] = []
    }

    let photoStorage: WishPhotoStorage

    /// 새로 고른 사진이 없으면 바로(동기로) 끝난다
    func write(_ photos: [WishFormPhoto], wishId: String, completion: @escaping (Result<Output, WishPhotoStorageError>) -> Void) {
        write(photos[...], wishId: wishId, output: Output(), completion: completion)
    }

    func delete(_ fileNames: [String]) {
        fileNames.forEach(photoStorage.deletePhoto(fileName:))
    }

    private func write(
        _ photos: ArraySlice<WishFormPhoto>,
        wishId: String,
        output: Output,
        completion: @escaping (Result<Output, WishPhotoStorageError>) -> Void
    ) {
        var output = output
        guard let photo = photos.first else { return completion(.success(output)) }
        switch photo.source {
        case .stored(let fileName):
            output.fileNames.append(fileName)
            write(photos.dropFirst(), wishId: wishId, output: output, completion: completion)
        case .picked(let data):
            photoStorage.savePhoto(imageData: data, wishId: wishId) { result in
                switch result {
                case .success(let fileName):
                    output.fileNames.append(fileName)
                    output.newFileNames.append(fileName)
                    write(photos.dropFirst(), wishId: wishId, output: output, completion: completion)
                case .failure(let error):
                    delete(output.newFileNames)
                    completion(.failure(error))
                }
            }
        }
    }
}

/// 상세에서 바꾼 사진 목록을 저장한다: 파일 쓰기 → 위시에 이름 저장 → 빠진 파일 지우기 (GH-206 R-7, R-9)
struct WishPhotoAlbumSaver {
    let wishRepository: WishRepository
    let photoStorage: WishPhotoStorage

    /// 성공하면 저장한 파일 이름들(대표가 맨 앞)을 돌려준다
    func save(
        _ photos: [WishFormPhoto],
        wishId: String,
        previousFileNames: [String],
        completion: @escaping (Result<WishPhotoFileWriter.Output, Error>) -> Void
    ) {
        let writer = WishPhotoFileWriter(photoStorage: photoStorage)
        writer.write(photos, wishId: wishId) { result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(var output):
                output.fileNames = WishPhotoMerge.merge(
                    edited: output.fileNames,
                    initial: previousFileNames,
                    latest: wishRepository.fetchWish(id: wishId)?.photoFileNames
                )
                switch wishRepository.updatePhotos(wishId: wishId, fileNames: output.fileNames) {
                case .success:
                    writer.delete(previousFileNames.filter { !output.fileNames.contains($0) })
                    completion(.success(output))
                case .failure(let error):
                    // 위시에 붙이지 못한 파일은 남기지 않는다 (GH-36 R-3)
                    writer.delete(output.newFileNames)
                    completion(.failure(error))
                }
            }
        }
    }
}
