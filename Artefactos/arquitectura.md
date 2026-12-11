# Arquitectura de SmartNotch

## Diagrama de Componentes

```mermaid
flowchart TD
    App["SmartNotchApp (MenuBarExtra + Settings)"] --> VM["NotchViewModel (@MainActor)"]
    App --> WC["NotchWindowController"]
    WC --> Panel["NotchPanel (NSPanel nonactivating)"]
    Panel --> Track["NotchTrackingContainerView (NSTrackingArea + Drag & Drop)"]
    Track --> Host["NSHostingView (NotchContainerView)"]

    VM --> Music["MusicController (AppleScript + DistributedNotificationCenter)"]
    VM --> Shelf["ShelfManager (Temp Storage + QuickLook)"]
    VM --> Cal["CalendarManager (EventKit)"]
    VM --> Timer["TimerManager (Focus Countdown)"]

    Host --> V1["MediaPlayerView"]
    Host --> V2["ShelfView"]
    Host --> V3["CalendarView"]
    Host --> V4["TimerView"]
```

## Ciclo de Expansión y Colapso

1. **Detección**: `NotchTrackingContainerView` recibe `mouseEntered` o `draggingEntered`.
2. **Retardo anti-accidentes**: En hover normal espera `viewModel.hoverDelay` (180 ms por defecto). En Drag & Drop expande al instante y selecciona `.shelf`.
3. **Resize previo del `NSPanel`**: `NotchWindowController` ajusta el frame del `NSPanel` transparente al tamaño expandido (`472×196` + padding de sombra) antes de iniciar la animación SwiftUI.
4. **Animación Spring**: `NotchContainerView` anima tamaño, esquinas (`UnevenRoundedRectangle`) y opacidad con `.spring(response: 0.35, dampingFraction: 0.78)`.
5. **Colapso seguro**: Al salir el cursor (si no está fijado con `isPinned`), SwiftUI colapsa primero y tras `0.36 s` el `NSPanel` vuelve al tamaño del notch para no interceptar clics.
