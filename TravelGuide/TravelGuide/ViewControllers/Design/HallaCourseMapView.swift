import MapKit

/// 한라산 일정의 방문 장소와 산행 전후의 이동 경로를 표시한다.
final class HallaCourseMapView: MKMapView, MKMapViewDelegate {
    struct Point {
        enum Role {
            case before, trail, after

            var title: String {
                switch self {
                case .before: "산행 전 방문"
                case .trail: "산행 전후 이동 기준점"
                case .after: "하산 후 방문"
                }
            }

            var color: UIColor {
                switch self {
                case .before: UIColor(hex: 0x3049D8)
                case .trail: UIColor(hex: 0xB84A14)
                case .after: UIColor(hex: 0x2F5B29)
                }
            }
        }

        let place: Place
        let number: Int
        let role: Role
    }

    private final class Pin: MKPointAnnotation {
        let point: Point

        init(_ point: Point) {
            self.point = point
            super.init()
            coordinate = point.place.coordinate
            title = point.place.name
            subtitle = point.role.title
        }
    }

    private var fittedSize: CGSize = .zero

    /// 경로 서비스가 도로로 보정한 끝점과 원래 위치 사이의 틈은 미확인 직선 연결로 구분한다.
    static func connectedEntranceLines(_ lines: [MKPolyline], from: CLLocationCoordinate2D,
                                       to: CLLocationCoordinate2D) -> [MKPolyline] {
        guard let first = lines.first, first.pointCount > 0, let last = lines.last, last.pointCount > 0 else { return lines }
        var start = CLLocationCoordinate2D(), end = CLLocationCoordinate2D()
        first.getCoordinates(&start, range: NSRange(location: 0, length: 1))
        last.getCoordinates(&end, range: NSRange(location: last.pointCount - 1, length: 1))
        func reference(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> MKPolyline? {
            let gap = CLLocation(latitude: a.latitude, longitude: a.longitude)
                .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
            guard gap > 1 else { return nil }
            let line = MKPolyline(coordinates: [a, b], count: 2)
            line.subtitle = "직선"
            return line
        }
        return [reference(from, start)].compactMap { $0 } + lines + [reference(end, to)].compactMap { $0 }
    }

    private final class TrailLine: MKPolyline {}
    private final class EntranceLine: MKPolyline {}

    private final class TrailPin: MKPointAnnotation {
        let location: HallaTrailGeometry.Location

        init(_ location: HallaTrailGeometry.Location) {
            self.location = location
            super.init()
            coordinate = location.coordinate
            title = location.title
            switch location.kind {
            case "lineStart": subtitle = "산행 출발·하산 복귀"
            case "lineEnd": subtitle = "산행 목적지 · 같은 탐방로로 하산"
            case "lineFraction": subtitle = "거리 비율 기준 참고 지점"
            default: subtitle = "탐방로 개요 참고 지점"
            }
        }
    }

    func showPoints(_ points: [Point], lines: [MKPolyline] = [], trail: HallaTrailGeometry? = nil,
                    entranceLines: [MKPolyline] = []) {
        delegate = self
        removeAnnotations(annotations)
        removeOverlays(overlays)
        addAnnotations(points.filter {
            CLLocationCoordinate2DIsValid($0.place.coordinate)
        }.map { Pin($0) })
        addAnnotations(lines.compactMap { ($0 as? BusLine)?.transfer })
        addOverlays(lines)
        addOverlays(entranceLines.map { source in
            var coordinates = [CLLocationCoordinate2D](repeating: .init(), count: source.pointCount)
            source.getCoordinates(&coordinates, range: NSRange(location: 0, length: source.pointCount))
            let line = EntranceLine(coordinates: coordinates, count: coordinates.count)
            line.subtitle = source.subtitle
            return line
        })
        if let trail {
            addAnnotations(trail.locations.map { TrailPin($0) })
            addOverlay(TrailLine(coordinates: trail.coordinates, count: trail.coordinates.count))
        }
        recenterOnPlaces(animated: false)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != fittedSize, bounds.width > 0, bounds.height > 0 else { return }
        fittedSize = bounds.size
        recenterOnPlaces(animated: false)
    }

    func recenterOnPlaces(animated: Bool = true) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let pins = annotations.compactMap { $0 as? MKPointAnnotation }
        guard let first = pins.first else { return }
        let routes = overlays.reduce(MKMapRect.null) { $0.union($1.boundingMapRect) }
        let rect = pins.reduce(routes) { rect, pin in
            rect.union(MKMapRect(origin: MKMapPoint(pin.coordinate), size: MKMapSize(width: 1, height: 1)))
        }
        if rect.size.width < 2, rect.size.height < 2 {
            setRegion(MKCoordinateRegion(center: first.coordinate, latitudinalMeters: 1000,
                                         longitudinalMeters: 1000), animated: animated)
        } else {
            setVisibleMapRect(rect, edgePadding: UIEdgeInsets(
                top: min(90, bounds.height * 0.18), left: min(48, bounds.width * 0.15),
                bottom: min(180, bounds.height * 0.24), right: min(48, bounds.width * 0.15)), animated: animated)
        }
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
        if let pin = annotation as? TrailPin {
            let view = (dequeueReusableAnnotationView(withIdentifier: "hallaTrailPoint") as? MKMarkerAnnotationView)
                ?? MKMarkerAnnotationView(annotation: pin, reuseIdentifier: "hallaTrailPoint")
            view.annotation = pin
            view.markerTintColor = UIColor(hex: 0xB84A14)
            view.glyphText = pin.location.kind == "lineStart" ? "출" : (pin.location.kind == "lineEnd" ? "도" : "·")
            // 축소할 때 경유지보다 일정 번호와 출발·도착 지점을 우선한다.
            view.titleVisibility = .adaptive
            view.subtitleVisibility = .hidden
            view.collisionMode = .rectangle
            view.displayPriority = pin.location.kind == "lineFraction" ? .defaultLow : .defaultHigh
            view.canShowCallout = true
            view.accessibilityLabel = "\(pin.location.title), 탐방로 개요 참고 지점"
            return view
        }
        guard let pin = annotation as? Pin else { return nil }
        let identifier = "hallaVisit"
        let view = (dequeueReusableAnnotationView(withIdentifier: identifier) as? MKMarkerAnnotationView)
            ?? MKMarkerAnnotationView(annotation: pin, reuseIdentifier: identifier)
        view.annotation = pin
        view.canShowCallout = true
        view.markerTintColor = pin.point.role.color
        view.glyphText = String(pin.point.number)
        view.displayPriority = .required
        view.titleVisibility = .adaptive
        view.subtitleVisibility = .hidden
        view.accessibilityLabel = "\(pin.point.number)번, \(pin.point.role.title), \(pin.point.place.name)"
        return view
    }

    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        if let entrance = overlay as? EntranceLine {
            let renderer = MKPolylineRenderer(polyline: entrance)
            renderer.strokeColor = UIColor(hex: 0x6E626B)
            renderer.lineWidth = 4
            if entrance.subtitle == "직선" { renderer.lineDashPattern = [3, 4] }
            return renderer
        }
        if let trail = overlay as? TrailLine {
            let renderer = MKPolylineRenderer(polyline: trail)
            renderer.strokeColor = UIColor(hex: 0xB84A14)
            renderer.lineWidth = 4
            renderer.lineDashPattern = [5, 4]
            return renderer
        }
        return CourseMapDelegate.shared.mapView(mapView, rendererFor: overlay)
    }
}
