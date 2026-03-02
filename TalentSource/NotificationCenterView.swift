// NotificationCenterView.swift
// TalentSource — In-app notification center UI

import SwiftUI

struct NotificationCenterView: View {
    @StateObject private var vm = NotificationCenterViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                if vm.items.isEmpty {
                    emptyState
                } else {
                    notificationList
                }
            }
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }
                if vm.unreadCount > 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Read All") {
                            vm.markAllAsRead()
                        }
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.accent)
                    }
                }
            }
            .task {
                vm.startListener()
            }
            .onDisappear {
                vm.stopListener()
            }
        }
    }

    // MARK: - List

    private var notificationList: some View {
        ScrollView {
            LazyVStack(spacing: TSTheme.Spacing.xs) {
                ForEach(vm.items) { item in
                    notificationRow(item)
                        .onAppear {
                            if !item.isRead {
                                vm.markAsRead(item)
                            }
                        }
                }
            }
            .padding(.horizontal, TSTheme.Spacing.md)
            .padding(.top, TSTheme.Spacing.sm)
        }
    }

    private func notificationRow(_ item: ActivityItem) -> some View {
        HStack(alignment: .top, spacing: TSTheme.Spacing.md) {
            // Icon
            Image(systemName: iconFor(type: item.type))
                .font(.system(size: 16))
                .foregroundColor(colorFor(type: item.type))
                .frame(width: 32, height: 32)
                .background(colorFor(type: item.type).opacity(0.12))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(item.message)
                    .font(TSTheme.Font.body)
                    .foregroundColor(item.isRead ? TSTheme.textSecondary : TSTheme.textPrimary)
                    .lineLimit(2)
                Text(timeAgo(item.createdAt))
                    .font(TSTheme.Font.micro)
                    .foregroundColor(TSTheme.textTertiary)
            }

            Spacer()

            if !item.isRead {
                Circle()
                    .fill(TSTheme.accent)
                    .frame(width: 8, height: 8)
            }
        }
        .padding(TSTheme.Spacing.md)
        .background(item.isRead ? TSTheme.surfacePrimary : TSTheme.accent.opacity(0.04))
        .cornerRadius(TSTheme.Radius.md)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: TSTheme.Spacing.lg) {
            Image(systemName: "bell.slash.fill")
                .font(.system(size: 48))
                .foregroundColor(TSTheme.textTertiary)
            Text("No notifications yet")
                .font(TSTheme.Font.headline)
                .foregroundColor(TSTheme.textPrimary)
            Text("When someone follows you, saves your profile, or updates your application status, you'll see it here.")
                .font(TSTheme.Font.body)
                .foregroundColor(TSTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, TSTheme.Spacing.xxl)
        }
    }

    // MARK: - Helpers

    private func iconFor(type: String) -> String {
        switch type {
        case "follow": return "person.badge.plus"
        case "profile_saved": return "star.fill"
        case "application_status": return "megaphone.fill"
        default: return "bell.fill"
        }
    }

    private func colorFor(type: String) -> Color {
        switch type {
        case "follow": return .blue
        case "profile_saved": return .orange
        case "application_status": return .purple
        default: return TSTheme.accent
        }
    }

    private func timeAgo(_ date: Date) -> String {
        let seconds = Int(Date().timeIntervalSince(date))
        if seconds < 60 { return "Just now" }
        if seconds < 3600 { return "\(seconds / 60)m ago" }
        if seconds < 86400 { return "\(seconds / 3600)h ago" }
        if seconds < 604800 { return "\(seconds / 86400)d ago" }
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        return formatter.string(from: date)
    }
}
