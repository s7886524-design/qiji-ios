import SwiftUI
import UIKit
import MapLibre
import CoreLocation

struct MixedRouteMapPreview: UIViewRepresentable {
    let legs: [MixedModeRouteLeg]

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MLNMapView {
        let styleURL = Bundle.main.url(forResource: "nanchang-osm-style", withExtension: "json")
        let mapView = MLNMapView(frame: .zero, styleURL: styleURL)
        mapView.delegate = context.coordinator
        mapView.logoView.isHidden = false
        mapView.attributionButton.isHidden = false
        mapView.setCenter(
            CLLocationCoordinate2D(latitude: 28.68, longitude: 115.88),
            zoomLevel: 12,
            animated: false
        )
        return mapView
    }

    func updateUIView(_ mapView: MLNMapView, context: Context) {
        context.coordinator.render(legs, on: mapView)
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        private var renderedSignature = ""

        func render(_ legs: [MixedModeRouteLeg], on mapView: MLNMapView) {
            let signature = legs.map { $0.id.uuidString }.joined(separator: "|")
            guard signature != renderedSignature else { return }
            renderedSignature = signature

            let oldLines = (mapView.annotations ?? []).filter { $0 is MLNPolyline }
            if !oldLines.isEmpty {
                mapView.removeAnnotations(oldLines)
            }

            let validLegs = legs.filter { $0.coordinates.count >= 2 }
            var allCoordinates: [CLLocationCoordinate2D] = []
            var lines: [MLNPolyline] = []

            for leg in validLegs {
                var coordinates = leg.coordinates
                allCoordinates.append(contentsOf: coordinates)
                let line = MLNPolyline(coordinates: &coordinates, count: UInt(coordinates.count))
                lines.append(line)
            }

            if !lines.isEmpty {
                mapView.addAnnotations(lines)
            }
            if allCoordinates.count > 1 {
                mapView.setVisibleCoordinates(
                    &allCoordinates,
                    count: UInt(allCoordinates.count),
                    edgePadding: UIEdgeInsets(top: 24, left: 24, bottom: 24, right: 24),
                    animated: false
                )
            }
        }

        func mapView(_ mapView: MLNMapView, strokeColorForShapeAnnotation annotation: MLNShape) -> UIColor {
            .systemBlue
        }

        func mapView(_ mapView: MLNMapView, lineWidthForPolylineAnnotation annotation: MLNPolyline) -> CGFloat {
            5
        }
    }
}
