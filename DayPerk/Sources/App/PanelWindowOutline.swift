import AppKit
import QuartzCore
import SwiftUI

enum PanelWindowOutline {
    @discardableResult static func apply(to frame: NSView, content: NSView, style: BrewVisualStyle) -> Bool {
        let contentRect = content.convert(content.bounds, to: frame)
        guard contentRect.width > 0, contentRect.height > 0 else { return false }
        let path = BrewPanelOutline(style: style).path(in: CGRect(origin: .zero, size: contentRect.size)).cgPath
        var transform = CGAffineTransform(translationX: contentRect.minX,
            y: frame.isFlipped ? contentRect.minY : contentRect.maxY)
            .scaledBy(x: 1, y: frame.isFlipped ? 1 : -1)
        guard let transformedPath = path.copy(using: &transform) else { return false }
        let scale = frame.window?.backingScaleFactor ?? 2
        let existing = frame.layer?.mask as? CAShapeLayer
        if let existing, existing.frame == frame.bounds, existing.path == transformedPath, existing.contentsScale == scale { return false }
        let mask = existing ?? CAShapeLayer()
        if !frame.wantsLayer { frame.wantsLayer = true }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        mask.frame = frame.bounds
        mask.path = transformedPath
        mask.contentsScale = scale
        if frame.layer?.mask !== mask { frame.layer?.mask = mask }
        CATransaction.commit()
        return true
    }
}
