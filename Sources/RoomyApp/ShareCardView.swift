import SwiftUI
import AppKit
import RoomyCore

public struct ShareCardData {
    public let freedText: String
    public let subtitle: String
    public let beforeFraction: Double
    public let afterFraction: Double
    public let beforeText: String
    public let afterText: String
    public let beforeColor: Color
}

public struct ShareCardView: View {
    public let data: ShareCardData

    public init(data: ShareCardData) {
        self.data = data
    }

    public var body: some View {
        ZStack {
            RoomyTheme.bg
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 16) {
                    LogoMarkView(size: 46)
                    Text("Roomy")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(RoomyTheme.text)
                    Text("for Mac")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(RoomyTheme.muted)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(RoomyTheme.surface2))
                    Spacer()
                }

                Spacer()

                HStack(alignment: .center, spacing: 48) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(S.shareCardHeadline)
                            .font(.system(size: 34, weight: .medium))
                            .foregroundStyle(RoomyTheme.muted)
                        Text(data.freedText)
                            .font(.system(size: 120, weight: .bold))
                            .foregroundStyle(RoomyTheme.accent)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                        Text(data.subtitle)
                            .font(.system(size: 26, weight: .regular))
                            .foregroundStyle(RoomyTheme.muted)
                    }

                    Spacer(minLength: 0)

                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text(S.before)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(RoomyTheme.muted)
                            Spacer()
                            Text(data.beforeText)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(RoomyTheme.muted)
                        }
                        UsageBarView(fraction: data.beforeFraction, fill: data.beforeColor, height: 16)
                            .padding(.bottom, 12)

                        HStack {
                            Text(S.after)
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(RoomyTheme.muted)
                            Spacer()
                            Text(data.afterText)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(RoomyTheme.accent)
                        }
                        UsageBarView(fraction: data.afterFraction, fill: RoomyTheme.accent, height: 16)
                    }
                    .frame(width: 370)
                    .roomyCard(cornerRadius: 24, padding: 28)
                }

                Spacer()

                HStack {
                    Text("github.com/yichensunjoe/roomy")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(RoomyTheme.text)
                    Spacer()
                    Text(S.shareTagline)
                        .font(.system(size: 21, weight: .regular))
                        .foregroundStyle(RoomyTheme.muted)
                }
            }
            .padding(.horizontal, 76)
            .padding(.vertical, 60)
        }
        .frame(width: 1200, height: 630)
    }
}
