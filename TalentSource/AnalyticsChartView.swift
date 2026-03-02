// AnalyticsChartView.swift
// TalentSource — SwiftUI Charts for Daily Analytics

import SwiftUI
import Charts

// MARK: - Chart Data Point

struct ChartDataPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Int
    let label: String
}

// MARK: - Analytics Period

enum AnalyticsPeriod: String, CaseIterable, Identifiable {
    case week = "7D"
    case month = "30D"

    var id: String { rawValue }

    var days: Int {
        switch self {
        case .week: return 7
        case .month: return 30
        }
    }
}

// MARK: - Reusable Line Chart

struct AnalyticsLineChart: View {
    let dataPoints: [ChartDataPoint]
    let color: Color
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.sm) {
            HStack {
                Text(title)
                    .font(TSTheme.Font.callout)
                    .foregroundColor(TSTheme.textSecondary)
                Spacer()
                let total = dataPoints.reduce(0) { $0 + $1.value }
                Text("\(total)")
                    .font(TSTheme.Font.headline)
                    .foregroundColor(TSTheme.textPrimary)
            }

            if dataPoints.isEmpty || dataPoints.allSatisfy({ $0.value == 0 }) {
                emptyState
            } else {
                Chart(dataPoints) { point in
                    LineMark(
                        x: .value("Date", point.date, unit: .day),
                        y: .value(title, point.value)
                    )
                    .foregroundStyle(color)
                    .interpolationMethod(.catmullRom)

                    AreaMark(
                        x: .value("Date", point.date, unit: .day),
                        y: .value(title, point.value)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [color.opacity(0.3), color.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: dataPoints.count > 14 ? 7 : 2)) { _ in
                        AxisGridLine().foregroundStyle(TSTheme.border)
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                            .foregroundStyle(TSTheme.textTertiary)
                    }
                }
                .chartYAxis {
                    AxisMarks { _ in
                        AxisGridLine().foregroundStyle(TSTheme.border.opacity(0.5))
                        AxisValueLabel()
                            .foregroundStyle(TSTheme.textTertiary)
                    }
                }
                .frame(height: 140)
            }
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.lg)
    }

    private var emptyState: some View {
        HStack {
            Spacer()
            VStack(spacing: 6) {
                Image(systemName: "chart.line.downtrend.xyaxis")
                    .font(.system(size: 24))
                    .foregroundColor(TSTheme.textTertiary)
                Text(lz("no_data_yet"))
                    .font(TSTheme.Font.caption)
                    .foregroundColor(TSTheme.textTertiary)
            }
            .padding(.vertical, TSTheme.Spacing.xl)
            Spacer()
        }
    }
}

// MARK: - Talent Analytics Section

struct TalentAnalyticsSection: View {
    @StateObject private var analytics = AnalyticsService.shared
    @State private var period: AnalyticsPeriod = .week

    var body: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            HStack {
                Label(lz("analytics"), systemImage: "chart.line.uptrend.xyaxis")
                    .font(TSTheme.Font.headline)
                    .foregroundColor(TSTheme.accent)
                Spacer()
                Picker("", selection: $period) {
                    ForEach(AnalyticsPeriod.allCases) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 120)
            }

            let filtered = filteredMetrics

            AnalyticsLineChart(
                dataPoints: filtered.map {
                    ChartDataPoint(date: $0.parsedDate, value: $0.profileViews, label: "Views")
                },
                color: TSTheme.info,
                title: lz("profile_views")
            )

            AnalyticsLineChart(
                dataPoints: filtered.map {
                    ChartDataPoint(date: $0.parsedDate, value: $0.saves, label: "Saves")
                },
                color: TSTheme.warning,
                title: lz("saves")
            )

            AnalyticsLineChart(
                dataPoints: filtered.map {
                    ChartDataPoint(date: $0.parsedDate, value: $0.followsGained, label: "Follows")
                },
                color: TSTheme.success,
                title: lz("new_followers")
            )
        }
    }

    private var filteredMetrics: [DailyMetric] {
        let calendar = Calendar.current
        guard let cutoff = calendar.date(byAdding: .day, value: -period.days, to: Date()) else {
            return analytics.metrics
        }
        return analytics.metrics.filter { $0.parsedDate >= cutoff }
    }
}

// MARK: - Producer Analytics Section

struct ProducerAnalyticsSection: View {
    @StateObject private var analytics = AnalyticsService.shared
    @State private var period: AnalyticsPeriod = .week

    var body: some View {
        VStack(alignment: .leading, spacing: TSTheme.Spacing.md) {
            HStack {
                Label(lz("analytics"), systemImage: "chart.line.uptrend.xyaxis")
                    .font(TSTheme.Font.headline)
                    .foregroundColor(TSTheme.accent)
                Spacer()
                Picker("", selection: $period) {
                    ForEach(AnalyticsPeriod.allCases) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 120)
            }

            let filtered = filteredMetrics

            AnalyticsLineChart(
                dataPoints: filtered.map {
                    ChartDataPoint(date: $0.parsedDate, value: $0.discoveryImpressions, label: "Impressions")
                },
                color: TSTheme.info,
                title: lz("discovery_impressions")
            )

            AnalyticsLineChart(
                dataPoints: filtered.map {
                    ChartDataPoint(date: $0.parsedDate, value: $0.castingViews, label: "Casting Views")
                },
                color: TSTheme.warning,
                title: lz("casting_views")
            )

            AnalyticsLineChart(
                dataPoints: filtered.map {
                    ChartDataPoint(date: $0.parsedDate, value: $0.invitesSent, label: "Invites")
                },
                color: TSTheme.success,
                title: lz("invites_sent")
            )
        }
    }

    private var filteredMetrics: [DailyMetric] {
        let calendar = Calendar.current
        guard let cutoff = calendar.date(byAdding: .day, value: -period.days, to: Date()) else {
            return analytics.metrics
        }
        return analytics.metrics.filter { $0.parsedDate >= cutoff }
    }
}
