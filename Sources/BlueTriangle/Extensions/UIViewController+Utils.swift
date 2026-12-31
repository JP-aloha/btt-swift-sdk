//
//  UIViewController+Utils.swift
//  blue-triangle
//
//  Created by Ashok Singh on 19/03/26.
//

#if os(iOS)
#if canImport(UIKit)
import UIKit
#endif

#if canImport(SwiftUI)
import SwiftUI
#endif

extension UIViewController {
    func bt_topmostUserFacingViewController() -> UIViewController {
        // Walk ALL presented VCs including SwiftUI internal ones
        if let presented = presentedViewController {
            return presented.bt_topmostUserFacingViewController()
        }
        if let nav = self as? UINavigationController {
            return nav.visibleViewController?.bt_topmostUserFacingViewController() ?? self
        }
        if let tab = self as? UITabBarController {
            return tab.selectedViewController?.bt_topmostUserFacingViewController() ?? self
        }
        return self
    }

    func bt_containsVC(_ viewController: UIViewController) -> Bool {
        for child in children {
            if child === viewController { return true }
            if child.bt_containsVC(viewController) { return true }
        }
        if let presented = presentedViewController {
            if presented === viewController { return true }
            if presented.bt_containsVC(viewController) { return true }
        }
        return false
    }
}

#endif
