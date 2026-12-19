import Foundation

/// 온보딩 표시 언어. 저장하는 여행 취향과 이동수단 값은 언어 전환에서 제외한다.
enum OnboardingLanguage: String, CaseIterable {
    case korean = "ko"
    case english = "en"
    case japanese = "ja"

    private static let storageKey = "jejusai-lang"

    static var selected: Self {
        get { UserDefaults.standard.string(forKey: storageKey).flatMap(Self.init(rawValue:)) ?? .korean }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }

    var displayName: String {
        switch self {
        case .korean: "한국어"
        case .english: "English"
        case .japanese: "日本語"
        }
    }

    func text(_ korean: String) -> String {
        guard let translation = Self.translations[korean] else { return korean }
        switch self {
        case .korean: return korean
        case .english: return translation.english
        case .japanese: return translation.japanese
        }
    }

    func format(_ key: String, _ values: CVarArg...) -> String {
        String(format: text(key), locale: Locale(identifier: rawValue), arguments: values)
    }

    func tripSummary(_ trip: ClosedRange<Date>) -> String {
        let style = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: Locale(identifier: rawValue), timeZone: OnboardingStore.calendar.timeZone)
        let nights = OnboardingStore.calendar.dateComponents([.day], from: trip.lowerBound, to: trip.upperBound).day ?? 0
        let length = nights == 0 ? text("당일치기") : format("%d박 %d일", nights, nights + 1)
        let start = trip.lowerBound.formatted(style)
        return (nights == 0 ? start : start + " ~ " + trip.upperBound.formatted(style)) + " · " + length
    }

    private static let translations: [String: (english: String, japanese: String)] = [
        "제주에는 언제부터 언제까지 있을 거야?": ("When will you be in Jeju?", "済州にはいつからいつまでいる予定？"),
        "여행 기간 선택": ("Choose trip dates", "旅行期間を選択"),
        "시작일을 선택해 줘": ("Choose your start date", "開始日を選んでね"),
        "종료일 선택 또는 당일치기 확정": ("Choose an end date or confirm a day trip", "終了日を選ぶか日帰りで確定"),
        "종료일 변경": ("Change end date", "終了日を変更"),
        "여행 기간 확정": ("Confirm dates", "旅行期間を確定"),
        "당일치기": ("Day trip", "日帰り"),
        "%d박 %d일": ("%d nights, %d days", "%d泊%d日"),
        "언어": ("Language", "言語"),
        "제주 사는 친구 · 방금": ("A friend in Jeju · Just now", "済州に住む友だち · たった今"),
        "시연 값": ("Sample", "サンプル"),
        "제주사이": ("Jeju Sai", "済州サイ"),
        "귤이 올라간 제주 미니어처 일러스트": ("Miniature Jeju island topped with a tangerine", "みかんがのった済州島のミニチュア"),
        "자세한 여행 취향을 작성해 보세요.": ("Tell us more about how you like to travel.", "旅の好みを詳しく入力してください。"),
        "직접 말하기": ("Type your own answer", "自分の言葉で答える"),
        "보내기": ("Send", "送信"),
        "지도 열기 →": ("Open map →", "地図を開く →"),
        "대화 초기화": ("Restart conversation", "会話をやり直す"),
        "오늘의 제주 날씨 효과": ("Today's Jeju weather effects", "今日の済州の天気エフェクト"),
        "날씨 효과를 다시 보여 줍니다.": ("Replays the weather effects.", "天気エフェクトをもう一度再生します。"),
        "현재 위치": ("Current location", "現在地"),
        "애월": ("Aewol", "涯月"),
        "제주시": ("Jeju City", "済州市"),
        "성산": ("Seongsan", "城山"),
        "서귀포": ("Seogwipo", "西帰浦"),
        "서부 · 애월/한림": ("West · Aewol/Hallim", "西部 · 涯月／翰林"),
        "북부 · 제주시/공항": ("North · Jeju City/Airport", "北部 · 済州市／空港"),
        "동부 · 성산/구좌": ("East · Seongsan/Gujwa", "東部 · 城山／旧左"),
        "남부 · 서귀포/중문": ("South · Seogwipo/Jungmun", "南部 · 西帰浦／中文"),
        "맑음": ("Clear", "晴れ"),
        "구름 조금": ("Partly cloudy", "晴れ時々曇り"),
        "흐림": ("Cloudy", "曇り"),
        "안개": ("Fog", "霧"),
        "비": ("Rain", "雨"),
        "눈": ("Snow", "雪"),
        "바람 잔잔": ("Light wind", "風は穏やか"),
        "바람 약간": ("Breezy", "やや風が強い"),
        "바람 강함": ("Strong wind", "強風"),
        "오늘 %@ 맑아.\n바람이 꽤 불어.": ("It's sunny in %@ today.\nIt's pretty windy.", "今日の%@は晴れ。\n風がかなり強いね。"),
        "오늘 %@ 맑아.\n바람도 잔잔해.": ("It's sunny in %@ today.\nThe wind is calm, too.", "今日の%@は晴れ。\n風も穏やかだね。"),
        "오늘 %@ 날씨를 확인 중이야.": ("I'm checking today's weather in %@.", "今日の%@の天気を確認中だよ。"),
        "오늘 %@ 날씨를 확인하지 못했어.": ("I couldn't check today's weather in %@.", "今日の%@の天気を確認できなかったよ。"),
        "오늘 %@ 구름이 조금 있어.\n그래도 다니기엔 괜찮아.": ("It's partly cloudy in %@ today.\nIt's still a good day to get out.", "今日の%@は少し雲があるよ。\nそれでもお出かけにはいい日だよ。"),
        "오늘 %@ 흐려.\n그래도 다니기엔 괜찮아.": ("It's cloudy in %@ today.\nIt's still a good day to get out.", "今日の%@は雲が多いね。\nそれでもお出かけにはいい日だよ。"),
        "오늘 %@ 안개가 끼었어.\n천천히 움직여 보자.": ("It's foggy in %@ today.\nLet's take it slow.", "今日の%@は霧が出ているよ。\nゆっくり行こう。"),
        "오늘 %@ 비가 와.\n우산은 챙겼지?": ("It's raining in %@ today.\nDid you bring an umbrella?", "今日の%@は雨。\n傘は持った？"),
        "오늘 %@ 눈이 와.\n길이 미끄러울 수 있어.": ("It's snowing in %@ today.\nThe roads might be slippery.", "今日の%@は雪。\n道が滑りやすいかも。"),
        "지난번 취향\n%@\n오늘도 그대로 갈까?": ("Last time you picked:\n%@\nKeep those choices today?", "前回の好みは\n%@\n今日も同じにする？"),
        "그대로 지도 열기": ("Keep choices and open map", "そのまま地図を開く"),
        "다시 답하기": ("Answer again", "もう一度答える"),
        "눈 오는 날에도 갈 곳은 많아.\n오늘은 뭐 하고 싶어?": ("There's plenty to do even in the snow.\nWhat would you like to do today?", "雪の日でも行ける場所はたくさんあるよ。\n今日は何がしたい？"),
        "구름이 많아도 갈 곳은 많아.\n오늘은 뭐 하고 싶어?": ("There are plenty of places to go even on cloudy days.\nWhat would you like to do today?", "曇りの日でも行ける場所はたくさんあるよ。\n今日は何がしたい？"),
        "비 오는 날에도 갈 곳은 많아.\n오늘은 뭐 하고 싶어?": ("There's plenty to do even in the rain.\nWhat would you like to do today?", "雨の日でも行ける場所はたくさんあるよ。\n今日は何がしたい？"),
        "걷고 싶어": ("I want to walk", "歩きたい"),
        "맛있는 거": ("Something tasty", "おいしいもの"),
        "쉬고 싶어": ("I want to relax", "のんびりしたい"),
        "한라산 오르고 싶어": ("I want to hike Hallasan", "漢拏山に登りたい"),
        "트레킹 · 액티비티": ("Hiking and activities", "トレッキング・アクティビティ"),
        "로컬 맛집": ("Local food", "地元グルメ"),
        "힐링 · 웰니스": ("Relaxation and wellness", "リラックス・ウェルネス"),
        "한라산 등반": ("Hallasan hiking", "漢拏山登山"),
        "문화 · 공간": ("Culture and places", "文化・スポット"),
        "좋아, 기억해 둘게.": ("Got it, I'll remember.", "わかった、覚えておくね。"),
        "오늘은 뭐 하고 싶어?": ("What would you like to do today?", "今日は何がしたい？"),
        "오늘도 그대로 갈까?": ("Same as before today?", "今日もそのままでいい？"),
        "차는 있어?": ("Do you have a car?", "車はある？"),
        "있어": ("I have a car", "車があるよ"),
        "자전거 탈 거야": ("I'll ride a bike", "自転車で行くよ"),
        "대중교통을 이용할 거야": ("I'll take public transit", "公共交通機関を使うよ"),
        "없어, 뚜벅이야": ("I'll go on foot", "歩いて行くよ"),
        "다 기억해 둘게.": ("I'll remember your choices.", "選んだものは覚えておくね。"),
        "이제 지도에서 가고 싶은 쪽을 골라 봐.": ("Now open the map and pick where you'd like to go.", "地図を開いて行きたい場所を選んでね。"),
        "알려줘서 고마워! 참고할게.": ("Thanks for telling me! I'll keep it in mind.", "教えてくれてありがとう！参考にするね。"),
    ]
}
