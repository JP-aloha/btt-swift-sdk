//
//  BTEventEmitter.swift
//  blue-triangle
//
//  Created by Ashok Singh on 19/03/26.
//

#if os(iOS)
#if canImport(SwiftUI)
import SwiftUI
#endif

enum BTEventEmitter {

    static func emitTracked(view: UIView, point: CGPoint, action: String) {
        let (xPosition, yPosition) = normalize(point: point)
        BlueTriangle.collectBreadcrumb(
                UserEvent(
                    targetClass: "",
                    targetId: action,
                    action: Constants.tapAction,
                    xPosition: xPosition,
                    yPosition: yPosition
                )
            )
    }

    static func emit(view: UIView, point: CGPoint) {
        let (xPosition, yPosition) = normalize(point: point)
        let identifier = extractIdentifier(from: view)
        let targetId = "\(Constants.tapAction):\(identifier)"
        
        BlueTriangle.collectBreadcrumb(
               UserEvent(
                   targetClass: String(describing: type(of: view)),
                   targetId: targetId,
                   action: Constants.tapAction,
                   xPosition: xPosition,
                   yPosition: yPosition
               )
           )
    }
    
    static func normalize(point: CGPoint) -> (Float, Float) {
        return (Float(point.x), Float(point.y))
    }

    static func extractIdentifier(from view: UIView) -> String {
        if let id = view.accessibilityIdentifier, !id.isEmpty { return id }
        if let label = view.accessibilityLabel, !label.isEmpty { return label }

        var current = view.superview
        while let ancestor = current {
            if let id = ancestor.accessibilityIdentifier, !id.isEmpty { return id }
            if let label = ancestor.accessibilityLabel, !label.isEmpty { return label }
            current = ancestor.superview
        }

        if let btn = view as? UIButton, let title = btn.currentTitle { return title }
        if let cell = view as? UITableViewCell, let text = cell.textLabel?.text { return text }

        return "unknown"
    }
}
#endif
