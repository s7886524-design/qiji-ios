import SwiftUI
import UIKit
import MapboxMaps
import CoreLocation

struct MixedRouteMapPreview: UIViewRepresentable {
    let legs: [MixedModeRouteLeg]

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MapView {
        let center = CLLocationCoordinate2D(latitude: 28.68, longitude: 115.88)
        let camera = CameraOptions(center: center, zoom: 12)
        let mapView = MapView(frame: .zero, mapInitOptions: MapInitOptions(cameraOptions: camera))
        context.coordinator.attach(to: mapView)
        context.coordinator.render(legs)
        return mapView
    }

    func updateUIView(_ mapView: MapView, context: Context) {
        context.coordinator.render(legs)
    }

    final class Coordinator {
        private var lineManager: PolylineAnnotationManager?

        func attach(to mapView: MapView) {
            lineManager = mapView.annotations.makePolylineAnnotationManager()
        }

        func render(_ legs: [MixedModeRouteLeg]) {
            guard let lineManager else { return }
            let annotations = legs.compactMap { leg -> PolylineAnnotation? in
                guard leg.coordinates.count >= 2 else { return nil }
                var line = PolylineAnnotation(lineCoordinates: leg.coordinates)
                line.lineColor = StyleColor(.systemBlue)
                line.lineWidth = 5
                line.lineOpacity = 0.88
                return line
            }
            lineManager.annotations = annotations
        }
    }
}
