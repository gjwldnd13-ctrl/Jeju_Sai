//
//  weatherViewController.swift
//  TravelGuide
//
//  Created by 허지웅 on 12/14/26.
//

import UIKit

/// 홈 지도와 날씨 지도에서 공통으로 쓰는 좌표별 현재 날씨 요청.
enum OpenMeteoWeather {
    private struct Forecast: Decodable {
        let current: CurrentWeather
    }

    static func fetch(latitude: Double, longitude: Double) async throws -> CurrentWeather {
        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = "api.open-meteo.com"
        endpoint.path = "/v1/forecast"
        endpoint.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,wind_gusts_10m,cloud_cover,wind_direction_10m"),
            URLQueryItem(name: "temperature_unit", value: "celsius"),
            URLQueryItem(name: "wind_speed_unit", value: "kmh"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
        ]
        guard let url = endpoint.url else { throw URLError(.badURL) }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(Forecast.self, from: data).current
    }
}

struct CurrentWeather: Decodable, Equatable {
    let time: Date
    let interval: TimeInterval?
    let temperature: Double
    let code: Int
    let gusts: Double
    /// 구름량(%)과 바람이 불어오는 방위(도). 홈 지도의 날씨 카드에서 쓴다.
    let cloudCover: Double?
    let windDirection: Double?

    private enum CodingKeys: String, CodingKey {
        case time
        case interval
        case temperature = "temperature_2m"
        case code = "weather_code"
        case gusts = "wind_gusts_10m"
        case cloudCover = "cloud_cover"
        case windDirection = "wind_direction_10m"
    }

    func nextSampleCheck(after now: Date) -> Date? {
        guard let interval, interval > 0 else { return nil }
        let nextSample = time.addingTimeInterval(interval)
        guard nextSample > now else { return nil }
        return min(nextSample, now.addingTimeInterval(interval))
    }

    var sky: JejuWeatherPreview.Sky {
        // 비와 눈을 우선 표시하고, 강수 효과가 없을 때만 돌풍 효과를 적용한다.
        switch code {
        case 71, 73, 75, 77, 85, 86: return .snow
        case 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82, 95, 96, 99: return .rain
        default: return gusts >= 50 ? .wind : (code == 0 || code == 1 ? .clear : .cloud)
        }
    }

    var conditionName: String {
        switch sky {
        case .clear: code == 0 ? "맑음" : "대체로 맑음"
        case .cloud: code == 45 || code == 48 ? "안개" : "흐림"
        case .rain: code >= 95 ? "뇌우" : "비"
        case .wind: "강풍"
        case .snow: "눈"
        }
    }

    var temperatureText: String {
        "\(temperature.formatted(.number.precision(.fractionLength(1))))°C"
    }

    var detail: String {
        var timeStyle = Date.FormatStyle.dateTime.hour().minute()
        timeStyle.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .gmt
        return "\(time.formatted(timeStyle)) 기준 · 돌풍 \(gusts.formatted(.number.precision(.fractionLength(0))))km/h"
    }
}

/// 스토리보드에서 지도 위에 배치하는 장식용 효과 뷰.
class MapWeatherEffectView: UIView {
    private let atmosphere = CAGradientLayer()
    private var emitter: CAEmitterLayer?
    private var sky: JejuWeatherPreview.Sky?
    /// 화면 전체에 깔리는 색 덮개. 홈 지도처럼 입자만 필요한 곳에서는 끈다.
    var showsAtmosphere = true {
        didSet { atmosphere.isHidden = !showsAtmosphere }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        clipsToBounds = true
        layer.addSublayer(atmosphere)
        NotificationCenter.default.addObserver(
            self, selector: #selector(motionPreferenceDidChange(_:)),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil
        )
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateEmitter()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        atmosphere.frame = bounds
        if let emitter { layoutEmitter(emitter) }
        CATransaction.commit()
    }

    func apply(_ sky: JejuWeatherPreview.Sky) {
        self.sky = sky
        let color: UIColor
        let opacity: CGFloat
        switch sky {
        case .clear:
            color = UIColor(red: 1, green: 0.76, blue: 0.35, alpha: 1)
            opacity = 0.28
        case .cloud:
            color = UIColor(red: 0.50, green: 0.55, blue: 0.62, alpha: 1)
            opacity = 0.49
        case .rain:
            color = UIColor(red: 0.10, green: 0.22, blue: 0.42, alpha: 1)
            opacity = 0.48
        case .wind:
            color = UIColor(red: 0.43, green: 0.75, blue: 0.79, alpha: 1)
            opacity = 0.32
        case .snow:
            color = UIColor(red: 0.83, green: 0.93, blue: 1, alpha: 1)
            opacity = 0.48
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        atmosphere.colors = [color.withAlphaComponent(opacity).cgColor,
                             color.withAlphaComponent(opacity * 0.24).cgColor]
        atmosphere.startPoint = CGPoint(x: 0.12, y: 0)
        atmosphere.endPoint = CGPoint(x: 0.85, y: 1)
        CATransaction.commit()
        updateEmitter()
    }

    @objc private func motionPreferenceDidChange(_ notification: Notification) {
        updateEmitter()
    }

    private func updateEmitter() {
        emitter?.removeFromSuperlayer()
        emitter = nil
        guard window != nil, !UIAccessibility.isReduceMotionEnabled,
              let sky, let cell = particle(for: sky) else { return }

        let newEmitter = CAEmitterLayer()
        newEmitter.emitterShape = .rectangle
        newEmitter.emitterMode = .volume
        newEmitter.emitterCells = [cell]
        layoutEmitter(newEmitter)
        layer.addSublayer(newEmitter)
        emitter = newEmitter
    }

    private func layoutEmitter(_ emitter: CAEmitterLayer) {
        emitter.frame = bounds
        if sky == .wind {
            emitter.emitterPosition = CGPoint(x: -64, y: bounds.midY)
            emitter.emitterSize = CGSize(width: 1, height: bounds.height + 80)
        } else {
            emitter.emitterPosition = CGPoint(x: bounds.midX, y: -24)
            emitter.emitterSize = CGSize(width: bounds.width + bounds.height * 0.6, height: 1)
        }
    }

    private func particle(for sky: JejuWeatherPreview.Sky) -> CAEmitterCell? {
        let cell = CAEmitterCell()
        let image: UIImage
        switch sky {
        case .clear, .cloud:
            return nil
        case .rain:
            image = Self.rainDrop
            cell.birthRate = 74
            cell.velocity = 590
            cell.velocityRange = 95
            cell.lifetime = 2.5
            cell.emissionLongitude = .pi / 2 - 0.24
            cell.emissionRange = 0.10
        case .wind:
            image = Self.windStreak
            cell.birthRate = 21
            cell.velocity = 420
            cell.velocityRange = 75
            cell.lifetime = 2.5
            cell.emissionLongitude = -.pi / 14
            cell.emissionRange = 0.16
        case .snow:
            image = Self.snowflake
            cell.birthRate = 30
            cell.velocity = 92
            cell.velocityRange = 24
            cell.lifetime = 16
            cell.emissionLongitude = .pi / 2
            cell.emissionRange = 0.46
        }
        cell.contents = image.cgImage
        cell.contentsScale = image.scale
        cell.scaleRange = 0.25
        cell.alphaRange = 0.2
        return cell
    }

    private static let rainDrop = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 30)).image { _ in
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 3, y: 2))
        path.addLine(to: CGPoint(x: 9, y: 28))
        path.lineWidth = 1.6
        path.lineCapStyle = .round
        UIColor(red: 0.72, green: 0.88, blue: 1, alpha: 0.82).setStroke()
        path.stroke()
    }

    private static let windStreak = UIGraphicsImageRenderer(size: CGSize(width: 62, height: 20)).image { _ in
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 2, y: 16))
        path.addQuadCurve(to: CGPoint(x: 60, y: 3), controlPoint: CGPoint(x: 35, y: 17))
        path.lineWidth = 2
        path.lineCapStyle = .round
        UIColor.white.withAlphaComponent(0.68).setStroke()
        path.stroke()
    }

    private static let snowflake = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { _ in
        UIColor.white.withAlphaComponent(0.9).setFill()
        UIBezierPath(ovalIn: CGRect(x: 0.5, y: 0.5, width: 7, height: 7)).fill()
    }
}
