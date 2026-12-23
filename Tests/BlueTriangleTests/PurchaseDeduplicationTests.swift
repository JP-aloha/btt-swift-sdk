//
//  PurchaseDeduplicationTests.swift
//
//  Copyright © 2026 Blue Triangle. All rights reserved.
//

import XCTest
@testable import BlueTriangle

final class PurchaseDeduplicationTests: XCTestCase {
    private let sessionStore = SessionStore()
    private var sessionManager: SessionManager!

    override func setUp() {
        super.setUp()
        sessionStore.removeSessionData()
        sessionManager = makeSessionManager()
    }

    override func tearDown() {
        sessionStore.removeSessionData()
        sessionManager = nil
        super.tearDown()
    }

    private func makeSessionManager(configRepo: BTTConfigurationRepo = BTTConfigurationRepo(BTTRemoteConfig.defaultConfig)) -> SessionManager {
        let logger = LoggerMock()
        let updater = BTTConfigurationUpdater(configFetcher: MockBTTConfigurationFetcher(), configRepo: configRepo, logger: logger)
        let syncer = BTTStoredConfigSyncer(configRepo: configRepo, logger: logger)
        return SessionManager(logger, configRepo, updater, syncer)
    }

    private func purchase(_ orderNumber: String = "ORDER-1", cartValue: Decimal = 49.99, orderTime: TimeInterval = 1_000_000) -> PurchaseConfirmation {
        PurchaseConfirmation(cartValue: cartValue, cartCount: 3, cartCountCheckout: 3, orderNumber: orderNumber, orderTime: orderTime)
    }

    // MARK: - isDuplicate (same order within ±1 hour)

    func testSameOrderSameTimeIsEqual() {
        XCTAssertTrue(purchase().isDuplicate(of: purchase()))
    }

    func testSameOrderWithinOneHourIsEqual() {
        XCTAssertTrue(purchase(orderTime: 1_000_000).isDuplicate(of: purchase(orderTime: 1_000_000 + 3_599)))
        XCTAssertTrue(purchase(orderTime: 1_000_000).isDuplicate(of: purchase(orderTime: 1_000_000 - 3_599)))
    }

    func testSameOrderExactlyOneHourApartIsEqual() {
        XCTAssertTrue(purchase(orderTime: 1_000_000).isDuplicate(of: purchase(orderTime: 1_000_000 + .hour)))
    }

    func testSameOrderMoreThanOneHourApartIsNotEqual() {
        XCTAssertFalse(purchase(orderTime: 1_000_000).isDuplicate(of: purchase(orderTime: 1_000_000 + .hour + 1)))
        XCTAssertFalse(purchase(orderTime: 1_000_000).isDuplicate(of: purchase(orderTime: 1_000_000 - .hour - 1)))
    }

    func testDifferentOrderIsNotEqual() {
        XCTAssertFalse(purchase("ORDER-1").isDuplicate(of: purchase("ORDER-2")))
    }

    func testSameValueDifferentOrderIsNotEqual() {
        // Two genuine orders of the same value at the same time must not be merged.
        XCTAssertFalse(purchase("ORDER-1", cartValue: 10).isDuplicate(of: purchase("ORDER-2", cartValue: 10)))
    }

    func testPublicEqualityIsUnchanged() {
        // Same as released versions: same cart value and (same order number or within ±1 day).
        XCTAssertTrue(purchase("ORDER-1", cartValue: 10) == purchase("ORDER-1", cartValue: 10))
        XCTAssertTrue(purchase("ORDER-1", cartValue: 10, orderTime: 1_000_000) == purchase("ORDER-2", cartValue: 10, orderTime: 1_000_000 + .day))
        XCTAssertFalse(purchase("ORDER-1", cartValue: 10, orderTime: 1_000_000) == purchase("ORDER-2", cartValue: 10, orderTime: 1_000_000 + .day + 1))
        XCTAssertFalse(purchase("ORDER-1", cartValue: 10) == purchase("ORDER-1", cartValue: 20))
    }

    // MARK: - PurchaseConfirmation helpers

    func testDeduplicateMovesCartValueToPageValue() {
        let p = purchase(cartValue: 49.99)
        p.deduplicate(keeping: purchase(cartValue: 49.99))
        XCTAssertEqual(p.pageValue, 49.99)
        XCTAssertEqual(p.cartValue, 0)
        XCTAssertEqual(p.orderNumber, "ORDER-1")
        XCTAssertEqual(p.cartCount, 3)
    }

    func testMakeCopyIsIndependent() {
        let original = purchase()
        let copy = original.makeCopy()
        original.orderNumber = "CHANGED"
        original.cartValue = 1
        XCTAssertEqual(copy.orderNumber, "ORDER-1")
        XCTAssertEqual(copy.cartValue, 49.99)
        XCTAssertEqual(copy.orderTime, 1_000_000)
    }

    func testCodableRoundTrip() throws {
        let original = PurchaseConfirmation(pageValue: 5, cartValue: 49.99, cartCount: 3, cartCountCheckout: 2, orderNumber: "ORDER-1", orderTime: 1_000_000)
        let decoded = try JSONDecoder().decode(PurchaseConfirmation.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(decoded.pageValue, 5)
        XCTAssertEqual(decoded.cartValue, 49.99)
        XCTAssertEqual(decoded.cartCount, 3)
        XCTAssertEqual(decoded.cartCountCheckout, 2)
        XCTAssertEqual(decoded.orderNumber, "ORDER-1")
        XCTAssertEqual(decoded.orderTime, 1_000_000)
    }

    // MARK: - SessionManager.deduplicatePurchase

    func testFirstPurchaseIsNotDeduplicatedAndIsSaved() {
        let first = purchase()
        sessionManager.deduplicatePurchase(first)

        XCTAssertEqual(first.cartValue, 49.99)
        XCTAssertEqual(first.pageValue, 0)
        XCTAssertEqual(sessionStore.retrieveSessionData()?.lastPurchaseConfirmation?.orderNumber, "ORDER-1")
    }

    func testRepeatedPurchaseWithinOneHourIsDeduplicated() {
        sessionManager.deduplicatePurchase(purchase(orderTime: 1_000_000))
        let repeated = purchase(orderTime: 1_000_000 + 600)
        sessionManager.deduplicatePurchase(repeated)

        XCTAssertEqual(repeated.cartValue, 0)
        XCTAssertEqual(repeated.pageValue, 49.99)
    }

    func testEveryRepeatAfterFirstIsDeduplicated() {
        sessionManager.deduplicatePurchase(purchase(orderTime: 1_000_000))
        let second = purchase(orderTime: 1_000_100)
        let third = purchase(orderTime: 1_000_200)
        sessionManager.deduplicatePurchase(second)
        sessionManager.deduplicatePurchase(third)

        XCTAssertEqual(second.cartValue, 0)
        XCTAssertEqual(third.cartValue, 0)
        XCTAssertEqual(third.pageValue, 49.99)
    }

    func testSameObjectSentThreeTimesKeepsFirstPurchaseValue() {
        let p = purchase(cartValue: 49.99, orderTime: 1_000_000)
        sessionManager.deduplicatePurchase(p) // first: counted as revenue
        sessionManager.deduplicatePurchase(p) // second: duplicate
        sessionManager.deduplicatePurchase(p) // third: still a duplicate of the first, value not lost
        XCTAssertEqual(p.pageValue, 49.99)
        XCTAssertEqual(p.cartValue, 0)
        XCTAssertEqual(sessionManager.getSessionData()?.lastPurchaseConfirmation?.cartValue, 49.99)
    }

    func testSameOrderAfterMoreThanOneHourIsNotDeduplicated() {
        sessionManager.deduplicatePurchase(purchase(orderTime: 1_000_000))
        let later = purchase(orderTime: 1_000_000 + .hour + 1)
        sessionManager.deduplicatePurchase(later)

        XCTAssertEqual(later.cartValue, 49.99)
        XCTAssertEqual(later.pageValue, 0)
    }

    func testDifferentOrderIsNotDeduplicatedAndReplacesLastPurchase() {
        sessionManager.deduplicatePurchase(purchase("ORDER-1"))
        let other = purchase("ORDER-2")
        sessionManager.deduplicatePurchase(other)

        XCTAssertEqual(other.cartValue, 49.99)
        XCTAssertEqual(sessionStore.retrieveSessionData()?.lastPurchaseConfirmation?.orderNumber, "ORDER-2")

        // Only the last purchase is kept, so ORDER-1 again is a new purchase.
        let firstAgain = purchase("ORDER-1")
        sessionManager.deduplicatePurchase(firstAgain)
        XCTAssertEqual(firstAgain.cartValue, 49.99)
    }

    func testEmptyOrderNumberIsIgnored() {
        sessionManager.deduplicatePurchase(purchase(""))
        let second = purchase("")
        sessionManager.deduplicatePurchase(second)

        XCTAssertEqual(second.cartValue, 49.99)
        XCTAssertNil(sessionStore.retrieveSessionData()?.lastPurchaseConfirmation)
    }

    func testDuplicateDoesNotOverwriteSavedLastPurchase() {
        sessionManager.deduplicatePurchase(purchase(orderTime: 1_000_000))
        sessionManager.deduplicatePurchase(purchase(orderTime: 1_000_600))

        let saved = sessionStore.retrieveSessionData()?.lastPurchaseConfirmation
        XCTAssertEqual(saved?.orderTime, 1_000_000)
        XCTAssertEqual(saved?.cartValue, 49.99)
    }

    func testDeduplicationSurvivesAppRelaunchInSameSession() {
        sessionManager.deduplicatePurchase(purchase())

        // A new SessionManager reads the saved, unexpired session, like after the app is killed and relaunched.
        let relaunched = makeSessionManager()
        let repeated = purchase(orderTime: 1_000_300)
        relaunched.deduplicatePurchase(repeated)

        XCTAssertEqual(repeated.cartValue, 0)
        XCTAssertEqual(repeated.pageValue, 49.99)
    }

    func testNewSessionResetsLastPurchase() {
        sessionManager.deduplicatePurchase(purchase())

        sessionStore.removeSessionData()
        let newSession = makeSessionManager()
        let repeated = purchase()
        newSession.deduplicatePurchase(repeated)

        XCTAssertEqual(repeated.cartValue, 49.99)
        XCTAssertEqual(repeated.pageValue, 0)
    }

    // MARK: - Thread safety

    func testSessionCanBeReadWhileItIsBeingSaved() {
        // Saving to UserDefaults notifies observers on the same thread, while the session lock is held.
        let manager = sessionManager!
        let sessionID = manager.getSessionData()?.sessionID
        var sessionIDsRead = [Identifier?]()
        let observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: nil) { _ in
            sessionIDsRead.append(manager.getSessionData()?.sessionID)
        }
        manager.deduplicatePurchase(purchase())
        NotificationCenter.default.removeObserver(observer)

        XCTAssertFalse(sessionIDsRead.isEmpty)
        XCTAssertTrue(sessionIDsRead.allSatisfy { $0 == sessionID })
    }

    func testPurchasesWhileRemoteConfigChanges() throws {
        let configRepo = useTestConfiguration()
        let manager = makeSessionManager(configRepo: configRepo)
        manager.start(with: 30 * 60 * 1000)
        defer { manager.stop() }
        let sessionID = manager.getSessionData()?.sessionID

        let purchasesDone = expectation(description: "purchases done")
        DispatchQueue.global().async {
            DispatchQueue.concurrentPerform(iterations: 200) { i in
                manager.deduplicatePurchase(self.purchase("ORDER-\(i)"))
            }
            manager.deduplicatePurchase(self.purchase("ORDER-LAST"))
            purchasesDone.fulfill()
        }
        for i in 1...20 {
            try configRepo.save(remoteConfig(key: "config-\(i)"))
        }
        wait(for: [purchasesDone], timeout: 30)

        let session = manager.getSessionData()
        XCTAssertEqual(session?.sessionID, sessionID)
        XCTAssertEqual(session?.configKey, "config-20")
        XCTAssertEqual(session?.lastPurchaseConfirmation?.orderNumber, "ORDER-LAST")
    }

    private let testSiteID = "session-config-test"

    /// Uses a separate configuration and saved remote config, both removed after the test.
    private func useTestConfiguration() -> BTTConfigurationRepo {
        let original = BlueTriangle.configuration
        let siteID = testSiteID
        addTeardownBlock {
            BlueTriangle.configuration = original
            UserDefaults.standard.removeObject(forKey: siteID)
        }
        BlueTriangle.configuration = BlueTriangleConfiguration()
        BlueTriangle.configuration.siteID = siteID
        UserDefaults.standard.removeObject(forKey: siteID)
        return BTTConfigurationRepo(BTTRemoteConfig.defaultConfig)
    }

    private func remoteConfig(key: String) throws -> BTTRemoteConfig {
        try JSONDecoder().decode(BTTRemoteConfig.self, from: Data(#"{"configKey": "\#(key)"}"#.utf8))
    }

#if os(iOS)
    func testPurchasesDuringAppLifecycleChanges() {
        let manager = sessionManager!
        manager.start(with: 30 * 60 * 1000)
        defer { manager.stop() }
        let sessionID = manager.getSessionData()?.sessionID

        let purchasesDone = expectation(description: "purchases done")
        DispatchQueue.global().async {
            DispatchQueue.concurrentPerform(iterations: 200) { i in
                manager.deduplicatePurchase(self.purchase("ORDER-\(i)"))
                _ = manager.getSessionData()?.ignoreViewControllers.contains("Screen")
            }
            purchasesDone.fulfill()
        }
        for _ in 0..<50 {
            NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
            NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        }
        wait(for: [purchasesDone], timeout: 30)

        XCTAssertEqual(manager.getSessionData()?.sessionID, sessionID)
        XCTAssertEqual(manager.getSessionData()?.isNewSession, false)
        XCTAssertNotNil(manager.getSessionData()?.lastPurchaseConfirmation)
    }
#endif
}
