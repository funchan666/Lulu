import SwiftUI

enum FoldGeometry {
    static func obstacles(_ proxy: GeometryProxy) -> [CGRect] {
        #if LULU_DUO_SDK
        if #available(iOS 27.1, *) {
            let reserved = proxy.reservedRegions(kind: .division, layoutDirectionBehavior: .fixed)
                + proxy.reservedRegions(kind: .occlusion, layoutDirectionBehavior: .fixed)
            return reserved.filter(\.isActive).map(\.frame)
        }
        #endif
        return []
    }

    // Input and output are physical coordinates local to this control strip.
    static func availableBand(_ proxy: GeometryProxy, vertical: Bool = false) -> CGRect {
        let bounds = CGRect(origin: .zero, size: proxy.size)
        var spans = [bounds]
        for obstacle in obstacles(proxy) where bounds.intersects(obstacle) {
            spans = spans.flatMap { span -> [CGRect] in
                let overlap = span.intersection(obstacle)
                guard !overlap.isNull else { return [span] }
                if vertical {
                    return [
                        CGRect(x: 0, y: span.minY, width: bounds.width, height: max(0, overlap.minY - span.minY)),
                        CGRect(x: 0, y: overlap.maxY, width: bounds.width, height: max(0, span.maxY - overlap.maxY))
                    ].filter { $0.height > 0 }
                }
                return [
                    CGRect(x: span.minX, y: 0, width: max(0, overlap.minX - span.minX), height: bounds.height),
                    CGRect(x: overlap.maxX, y: 0, width: max(0, span.maxX - overlap.maxX), height: bounds.height)
                ].filter { $0.width > 0 }
            }
        }
        return spans.max { vertical ? $0.height < $1.height : $0.width < $1.width } ?? bounds
    }
}
