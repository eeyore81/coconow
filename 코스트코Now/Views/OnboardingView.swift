import SwiftUI

// MARK: - 점포 선택 온보딩
struct OnboardingView: View {
    @ObservedObject var estimator: CrowdEstimator
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var costcoRed: Color {
        Color(red: 227/255, green: 24/255, blue: 55/255)
    }
    private var costcoBlue: Color {
        Color(red: 0/255, green: 93/255, blue: 170/255)
    }

    private var filteredStores: [Store] {
        if searchText.isEmpty { return CostcoStores.all }
        return CostcoStores.all.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            $0.region.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 헤더
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.secondary)
                        .padding(8)
                        .background(Color(.systemGray6))
                        .clipShape(Circle())
                }

                Spacer()

                VStack(spacing: 1) {
                    Text("지점선택")
                        .font(.system(size: 16, weight: .black))
                        .tracking(5)
                        .foregroundColor(costcoBlue)
                }

                Spacer()

                Color.clear.frame(width: 30, height: 30)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            // 검색
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                TextField("점포명 검색", text: $searchText)
                    .font(.system(size: 15))
            }
            .padding(10)
            .background(Color(.systemGray6))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            // 점포 리스트
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filteredStores) { store in
                        Button {
                            estimator.selectedStore = store
                            estimator.refresh()
                            dismiss()
                        } label: {
                            storeRow(store)
                        }

                        if store.id != filteredStores.last?.id {
                            Divider().padding(.leading, 56)
                        }
                    }
                }
                .background(Color(.systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    private func storeRow(_ store: Store) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "cart.fill")
                .font(.system(size: 14))
                .foregroundColor(costcoRed)
                .frame(width: 32, height: 32)
                .background(costcoRed.opacity(0.1))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(store.displayName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                HStack(spacing: 6) {
                    Text(store.address)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                    Text("·")
                        .foregroundColor(.secondary)
                    Text(store.hoursText)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.secondary.opacity(0.4))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}
