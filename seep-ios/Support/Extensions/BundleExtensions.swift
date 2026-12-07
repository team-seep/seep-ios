//
//  BundleExtensions.swift
//  seep-ios
//
//  Created by Hyun Sik Yoo on 2021/12/02.
//

import Foundation

extension Bundle {
    static var realmName: String {
        guard let realmName = Self.main.object(
            forInfoDictionaryKey: "REALM_NAME"
        ) as? String else {
            fatalError("REALM_NAME를 로드할 수 없습니다.")
        }
        return realmName
    }

    /// 개발 앱·운영 앱이 같은 App Group 을 쓰므로, App Group UserDefaults 키에 붙여 서로 덮어쓰지 않게 하는 값 ("dev"·"default").
    /// DB 파일 이름(`AppDatabase`)과 같은 규칙이다
    static var appGroupKeySuffix: String {
        (realmName as NSString).deletingPathExtension
    }
}
