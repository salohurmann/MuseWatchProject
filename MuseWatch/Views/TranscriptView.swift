import SwiftUI

struct TranscriptView: View {
    let items: [TranscriptItem]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if items.isEmpty {
                    Text("Nenhuma conversa ainda.\nVolte e toque no Muse para falar.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 24)
                } else {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.role == "user" ? "Você" : "Muse")
                                .font(.caption2.bold())
                                .foregroundStyle(item.role == "user" ? .cyan : .purple)
                            Text(item.text)
                                .font(.footnote)
                                .foregroundStyle(.white)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
            .padding(.horizontal, 6)
        }
    }
}
