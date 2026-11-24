import Foundation
import Security
import Testing
import CoreKit

private let testService = "com.lingobar.tests.p0-002"

@Test func keychainCRUDWithDedicatedService() throws {
    let store = KeychainStore(service: testService)
    let account = KeychainStore.account(providerID: "p0-002-\(UUID().uuidString)")
    defer { try? store.delete(account: account) }

    #expect(store.service != KeychainStore.productionService)

    try store.set("synthetic-key-one", account: account)
    #expect(try store.get(account: account) == "synthetic-key-one")

    try store.set("synthetic-key-two", account: account)
    #expect(try store.get(account: account) == "synthetic-key-two")

    try store.update("synthetic-key-three", account: account)
    #expect(try store.get(account: account) == "synthetic-key-three")

    try store.delete(account: account)
    #expect(try store.get(account: account) == nil)

    do {
        try store.delete(account: account)
        Issue.record("Expected item-not-found after deletion")
    } catch let error as KeychainError {
        #expect(error == .osStatus(errSecItemNotFound))
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func keychainServicesAreIsolated() throws {
    let serviceA = testService + ".a"
    let serviceB = testService + ".b"
    let storeA = KeychainStore(service: serviceA)
    let storeB = KeychainStore(service: serviceB)
    let account = KeychainStore.account(providerID: "p0-002-\(UUID().uuidString)")
    defer {
        try? storeA.delete(account: account)
        try? storeB.delete(account: account)
    }

    try storeA.set("value-a", account: account)
    try storeB.set("value-b", account: account)

    #expect(try storeA.get(account: account) == "value-a")
    #expect(try storeB.get(account: account) == "value-b")
}

@Test func keychainAccountFormatIsStable() {
    #expect(KeychainStore.account(providerID: "mock") == "provider:mock:apiKey")
    #expect(KeychainStore.account(providerID: "openai") == "provider:openai:apiKey")
}