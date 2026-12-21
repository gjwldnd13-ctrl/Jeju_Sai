import MapKit

extension Place {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

final class CourseStopPin: MKPointAnnotation {
    let index: Int
    let place: Place
    let warning: OpeningHoursWarning?

    init(index: Int, place: Place, warning: OpeningHoursWarning?) {
        self.index = index
        self.place = place
        self.warning = warning
        super.init()
        coordinate = place.coordinate
        title = place.name
    }
}

final class CourseMapDelegate: NSObject, MKMapViewDelegate {
    static let shared = CourseMapDelegate()

    static func busColor(_ ride: Int) -> UIColor {
        let colors: [UInt32] = [0x1463B8, 0xAC420A, 0x027660, 0x7736B5]
        return UIColor(hex: colors[ride % colors.count])
    }

    func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
        guard let pin = annotation as? CourseStopPin else { return nil }
        if (mapView as? CourseMapView)?.usesNumberPins == true {
            let marker = MKMarkerAnnotationView(annotation: pin, reuseIdentifier: nil)
            marker.glyphText = String(pin.index + 1)
            marker.markerTintColor = UIColor(hex: 0xB84A14)
            marker.titleVisibility = .hidden
            marker.accessibilityLabel = "\(pin.index + 1)번 \(pin.place.name)"
            return marker
        }
        let view = MKAnnotationView(annotation: pin, reuseIdentifier: nil)
        view.frame.size = CGSize(width: 138, height: 38)
        view.centerOffset = CGPoint(x: 0, y: -19)
        view.isAccessibilityElement = true
        view.accessibilityTraits = .button
        let number = "\(pin.index + 1)"
        let alert = pin.warning != nil && pin.warning != .unverified
        view.accessibilityLabel = [number, pin.place.name, pin.warning?.text].compactMap { $0 }.joined(separator: ", ")
        view.backgroundColor = UIColor(light: UIColor(hex: 0xFCF8EE), dark: UIColor(hex: 0x22333E))
        view.layer.cornerRadius = 10
        view.layer.borderWidth = 1.5
        let color = UIColor(hex: alert ? 0xA33822 : 0xB84A14)
        view.layer.borderColor = color.cgColor
        let photo = UIImageView(frame: CGRect(x: 4, y: 4, width: 30, height: 30))
        photo.contentMode = .scaleAspectFill
        photo.layer.cornerRadius = 6
        photo.clipsToBounds = true
        PlacePhoto.show(pin.place, in: photo)
        view.addSubview(photo)
        let label = UILabel(frame: CGRect(x: 39, y: 3, width: 94, height: 32))
        label.font = .systemFont(ofSize: 11, weight: .heavy)
        label.textColor = alert ? UIColor(light: color, dark: UIColor(hex: 0xFFB796)) : FlowPalette.warm.ink
        label.numberOfLines = 2
        label.text = "\(alert ? "⚠ " : "")\(number). \(pin.place.name)"
        view.addSubview(label)
        return view
    }
    func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
        guard let pin = view.annotation as? CourseStopPin, let map = mapView as? CourseMapView else { return }
        map.deselectAnnotation(pin, animated: false)
        map.onStopSelected?(pin.index)
    }

    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        guard let polyline = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
        let renderer = MKPolylineRenderer(polyline: polyline)
        renderer.strokeColor = (polyline as? BusLine).map { Self.busColor($0.ride) } ?? .systemBlue
        renderer.lineWidth = 4
        if polyline.subtitle == "직선" { renderer.lineDashPattern = [6, 5] }
        return renderer
    }
}

extension MKMapView {
    /// 두 코스 지도에 같은 구간별 경로를 표시한다.
    func showCourse(_ places: [Place], origin: SavedCourse.Origin?, lines: [MKPolyline], stopPins: [MKPointAnnotation]? = nil) {
        delegate = CourseMapDelegate.shared
        removeAnnotations(annotations)
        removeOverlays(overlays)
        let pins: [MKPointAnnotation] = stopPins ?? places.enumerated().map { index, place in
            let pin = MKPointAnnotation()
            pin.coordinate = place.coordinate
            pin.title = "\(index + 1). \(place.name)"
            return pin
        }
        addAnnotations(pins)
        if let origin {
            let start = MKPointAnnotation()
            start.coordinate = origin.location.coordinate
            start.title = "출발지"
            addAnnotation(start)
        }
        addAnnotations(lines.compactMap { ($0 as? BusLine)?.transfer })
        addOverlays(lines)
        recenterOnCourse(animated: places.count > 1)
    }

    /// 이름이 붙은 지점을 기본 핀으로 표시하고 순서대로 선을 잇는다.
    func showStops(_ stops: [(title: String, coordinate: CLLocationCoordinate2D)]) {
        delegate = CourseMapDelegate.shared
        removeAnnotations(annotations)
        removeOverlays(overlays)
        addAnnotations(stops.map { stop -> MKPointAnnotation in
            let pin = MKPointAnnotation()
            pin.coordinate = stop.coordinate
            pin.title = stop.title
            return pin
        })
        let coordinates = stops.map(\.coordinate)
        if coordinates.count > 1 {
            addOverlay(MKPolyline(coordinates: coordinates, count: coordinates.count))
        }
        recenterOnCourse()
    }

    /// 경로 전체가 화면에 들어오도록 지도 영역을 맞춘다.
    func recenterOnCourse(animated: Bool = true) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        var rect = overlays.reduce(MKMapRect.null) { $0.union($1.boundingMapRect) }
        guard !rect.isNull else {
            if let pin = annotations.first(where: { $0 is MKPointAnnotation }) {
                setRegion(MKCoordinateRegion(center: pin.coordinate, latitudinalMeters: 1000, longitudinalMeters: 1000), animated: animated)
            }
            return
        }
        for pin in annotations where pin is MKPointAnnotation {
            rect = rect.union(MKMapRect(origin: MKMapPoint(pin.coordinate), size: MKMapSize(width: 1, height: 1)))
        }
        let inset: CGFloat = annotations.contains { $0 is CourseStopPin } ? 76 : 60
        setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 60, left: inset, bottom: 50, right: inset), animated: animated)
    }
}

/// 크기가 정해진 뒤에 경로에 맞춰 영역을 잡는 지도. 레이아웃 전에는 크기가 0이라 영역을 맞출 수 없다.
final class CourseMapView: MKMapView {
    var usesNumberPins = false
    var onStopSelected: ((Int) -> Void)?
    private var fittedSize: CGSize = .zero
    private var busCredit: UILabel?

    /// 지도 하단의 Apple 지도 출처와 중심 이동 버튼을 가리지 않도록 버튼 위에 둔다.
    func showODsayCredit(_ visible: Bool) {
        guard visible else {
            busCredit?.removeFromSuperview()
            busCredit = nil
            return
        }
        guard busCredit == nil else { return }
        let label = JejuUI.label("powered by www.ODsay.com", size: 10, color: .darkGray)
        label.backgroundColor = UIColor.white.withAlphaComponent(0.92)
        label.layer.cornerRadius = 4
        label.clipsToBounds = true
        label.textAlignment = .center
        addSubview(label)
        NSLayoutConstraint.activate([
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -58),
            label.heightAnchor.constraint(equalToConstant: 16),
            label.widthAnchor.constraint(equalToConstant: label.intrinsicContentSize.width + 8)
        ])
        busCredit = label
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != fittedSize, bounds.width > 0 else { return }
        fittedSize = bounds.size
        recenterOnCourse(animated: false)
    }
}
