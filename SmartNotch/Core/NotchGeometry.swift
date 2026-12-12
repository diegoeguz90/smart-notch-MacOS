import AppKit
import CoreGraphics

/// Métricas calculadas para el notch físico o píldora virtual en una pantalla dada.
struct NotchMetrics: Equatable, Sendable {
    let hasPhysicalNotch: Bool
    /// Tamaño base del recorte físico (o píldora base en monitor externo).
    let notchSize: CGSize
    /// Ancho extra por lado cuando hay mini-indicadores en estado colapsado.
    let wingWidth: CGFloat
    /// Margen superior (0 en pantallas con notch físico; >0 en monitores externos para efecto píldora).
    let topOffset: CGFloat
    /// Tamaño total de la isla en estado expandido.
    let expandedSize: CGSize
    /// Tamaño del contenedor NSPanel en estado expandido (incluye margen para sombra difusa).
    let panelExpandedSize: CGSize

    static let defaultExpandedSize = CGSize(width: 572, height: 206)
    static let shadowPadding: CGFloat = 24

    /// Tamaño visible de la isla en estado colapsado.
    func collapsedContentSize(hasActiveWings: Bool) -> CGSize {
        let extraWidth: CGFloat = hasActiveWings ? (wingWidth * 2) : 0
        return CGSize(
            width: notchSize.width + extraWidth,
            height: notchSize.height
        )
    }

    /// Calcula las métricas exactas de notch para una `NSScreen`.
    static func measure(screen: NSScreen) -> NotchMetrics {
        let topInset = screen.safeAreaInsets.top
        let hasNotch = topInset > 0

        let notchWidth: CGFloat
        let notchHeight: CGFloat

        if hasNotch {
            if let leftArea = screen.auxiliaryTopLeftArea,
               let rightArea = screen.auxiliaryTopRightArea {
                let computedWidth = rightArea.minX - leftArea.maxX
                notchWidth = computedWidth > 80 ? computedWidth : 185
            } else {
                notchWidth = 185
            }
            notchHeight = topInset
        } else {
            notchWidth = 188
            notchHeight = 32
        }

        let expanded = defaultExpandedSize
        return NotchMetrics(
            hasPhysicalNotch: hasNotch,
            notchSize: CGSize(width: notchWidth, height: notchHeight),
            wingWidth: 42,
            topOffset: hasNotch ? 0 : 6,
            expandedSize: expanded,
            panelExpandedSize: CGSize(
                width: expanded.width + shadowPadding * 2,
                height: expanded.height + shadowPadding
            )
        )
    }

    /// Calcula el frame en coordenadas de pantalla AppKit (origen abajo-izquierda) para el `NSPanel`.
    func panelFrame(for screen: NSScreen, isExpanded: Bool, hasActiveWings: Bool) -> NSRect {
        let screenFrame = screen.frame
        let size: CGSize

        if isExpanded {
            size = panelExpandedSize
        } else {
            let collapsed = collapsedContentSize(hasActiveWings: hasActiveWings)
            // Pequeño margen horizontal para facilitar el hover y el drop sobre el notch.
            size = CGSize(
                width: collapsed.width + 16,
                height: collapsed.height + topOffset + 8
            )
        }

        let originX = screenFrame.midX - (size.width / 2)
        let originY = screenFrame.maxY - size.height
        return NSRect(origin: NSPoint(x: originX, y: originY), size: size)
    }
}
