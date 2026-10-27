//
//  AccountAPI.swift
//  LearnLayer
//
//  Devices, consents, export, delete and the encrypted memory endpoints.
//

import Foundation

struct RemoteDevice: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var createdAt: Date
    var lastSeenAt: Date?
    var revoked: Bool
    var current: Bool
}

struct ConsentVersions: Codable, Equatable, Sendable {
    var terms: String
    var privacy: String
}

struct ConsentStatus: Decodable, Equatable, Sendable {
    var current: ConsentVersions
    var upToDate: Bool
}

struct RemoteDeviceKey: Codable, Equatable, Sendable {
    var deviceId: String
    var keyVersion: Int
    var publicKey: String
    var wrappedKey: String?
}

struct RemoteBlob: Codable, Equatable, Sendable {
    var id: String
    var version: Int
    var keyVersion: Int
    var nonce: String
    var ciphertext: String
}

enum BlobPutResult: Equatable, Sendable {
    case stored(version: Int)
    case conflict(currentVersion: Int)
}

extension BackendClient {
    private struct DevicesBody: Decodable { var devices: [RemoteDevice] }
    private struct KeysBody: Decodable { var keys: [RemoteDeviceKey] }
    private struct BlobsBody: Decodable { var blobs: [RemoteBlob] }
    private struct StoredBody: Decodable { var version: Int }
    private struct ConflictBody: Decodable { var currentVersion: Int? }

    private func encode<T: Encodable>(_ value: T) throws -> Data { try JSONEncoder().encode(value) }

    func devices(accessToken: String) async throws -> [RemoteDevice] {
        try await send(path: "/v1/devices", method: "GET", json: nil, token: accessToken, as: DevicesBody.self).devices
    }

    func revokeDevice(_ id: String, accessToken: String) async throws {
        let path = "/v1/devices/" + (id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id) + "/revoke"
        _ = try await send(path: path, method: "POST", json: Data("{}".utf8), token: accessToken, as: OKBody.self)
    }

    func consents(accessToken: String) async throws -> ConsentStatus {
        try await send(path: "/v1/account/consents", method: "GET", json: nil, token: accessToken, as: ConsentStatus.self)
    }

    func acceptConsents(_ versions: ConsentVersions, accessToken: String) async throws {
        _ = try await send(path: "/v1/account/consents", method: "POST", json: encode(versions), token: accessToken, as: OKBody.self)
    }

    /// The export as the server wrote it, so the file keeps every field.
    func exportAccount(accessToken: String) async throws -> Data {
        let (status, data) = try await raw(path: "/v1/account/export", method: "GET", json: nil, token: accessToken)
        guard (200..<300).contains(status) else { throw BackendFailure(status: status, code: "http", message: "") }
        return data
    }

    func deleteAccount(confirmEmail: String, accessToken: String) async throws {
        _ = try await send(path: "/v1/account/delete", method: "POST", json: encode(["confirm": confirmEmail]), token: accessToken, as: OKBody.self)
    }

    func memoryKeys(accessToken: String) async throws -> [RemoteDeviceKey] {
        try await send(path: "/v1/memory/keys", method: "GET", json: nil, token: accessToken, as: KeysBody.self).keys
    }

    func putMemoryKey(_ key: RemoteDeviceKey, accessToken: String) async throws {
        _ = try await send(path: "/v1/memory/keys", method: "PUT", json: encode(key), token: accessToken, as: OKBody.self)
    }

    func memoryBlobs(accessToken: String) async throws -> [RemoteBlob] {
        try await send(path: "/v1/memory/blobs", method: "GET", json: nil, token: accessToken, as: BlobsBody.self).blobs
    }

    func putMemoryBlob(id: String, expectedVersion: Int, keyVersion: Int, nonce: String, ciphertext: String, accessToken: String) async throws -> BlobPutResult {
        struct Body: Encodable { var expectedVersion: Int; var keyVersion: Int; var nonce: String; var ciphertext: String }
        let body = try encode(Body(expectedVersion: expectedVersion, keyVersion: keyVersion, nonce: nonce, ciphertext: ciphertext))
        let (status, data) = try await raw(path: "/v1/memory/blobs/" + id, method: "PUT", json: body, token: accessToken)
        if status == 409, let conflict = try? JSONDecoder().decode(ConflictBody.self, from: data) {
            return .conflict(currentVersion: conflict.currentVersion ?? 0)
        }
        guard (200..<300).contains(status) else {
            throw BackendFailure(status: status, code: status == 401 ? "unauthorized" : "http", message: "")
        }
        return .stored(version: try JSONDecoder().decode(StoredBody.self, from: data).version)
    }
}
