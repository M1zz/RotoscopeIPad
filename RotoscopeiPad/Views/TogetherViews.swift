import SwiftUI
import LeeoKit
import MultipeerConnectivity

// MARK: - 같이 그리기 화면
// 그리는 화면의 👥 단추가 방을 열고, 다른 기기의 홈 👥 카드가 그 방에 들어간다.
// 아이가 쓰는 화면이라 글 대신 그림 · ⭕ · ❌ 로 말하고, 어른을 위한 한 줄만 둔다.

/// 그리는 화면의 같이 그리기 단추. 모양은 놓이는 막대가 정한다(`label`, 이어졌으면 true).
struct TogetherHostButton<Label: View>: View {
    @EnvironmentObject var project: RotoProject
    @EnvironmentObject var store: LeeoStore
    @ViewBuilder var label: (_ connected: Bool) -> Label
    @State private var showRoom = false
    @State private var lock: LockReason?

    var body: some View {
        // A video work stays on this device: its pages can't travel.
        if project.canDrawTogether { button }
    }

    private var button: some View {
        TogetherStatus(together: project.together) { together in
            Button {
                // Opening a room needs the pass; a guest's own button only shows the room.
                guard together.isOn || store.gate.allows(FreeTier.togetherKey) else { lock = .together; return }
                together.host()
                showRoom = true
            } label: {
                label(together.isConnected)
            }
            .accessibilityLabel(Text("같이 그리기"))
            .accessibilityValue(together.isConnected ? Text(verbatim: together.friends.map(\.displayName).joined(separator: ", ")) : Text(verbatim: ""))
            // 누가 두드리면 창이 저절로 열려 ⭕ / ❌ 를 묻는다.
            .onChange(of: together.knocking) { _, peer in if peer != nil { showRoom = true } }
        }
        .sheet(isPresented: $showRoom) { TogetherRoomSheet(together: project.together) }
        .sheet(item: $lock) { UnlockSheet(reason: $0) }
    }
}

/// 홈의 같이 그리기 카드: 근처에 열린 방을 찾아 들어간다.
struct TogetherJoinCard<Label: View>: View {
    @EnvironmentObject var project: RotoProject
    /// 작품 칸이 남았는지 (없으면 홈이 잠금 창을 띄운다).
    let canJoin: () -> Bool
    @ViewBuilder var label: () -> Label
    @State private var showRooms = false

    var body: some View {
        Button {
            if canJoin() { showRooms = true }
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("같이 그리기"))
        .sheet(isPresented: $showRooms) { TogetherLookSheet(together: project.together) }
    }
}

/// `DrawTogether` 를 지켜보며 다시 그린다 (RotoProject 안에 있어 따로 지켜봐야 한다).
private struct TogetherStatus<Content: View>: View {
    @ObservedObject var together: DrawTogether
    @ViewBuilder var content: (DrawTogether) -> Content
    var body: some View { content(together) }
}

// MARK: - 방장의 창

/// 방을 연 기기: 누가 이어졌는지, 누가 두드리는지, 그리고 끝내기.
struct TogetherRoomSheet: View {
    @ObservedObject var together: DrawTogether
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 28) {
            if let peer = together.knocking {
                knock(peer)
            } else {
                Image(systemName: "person.2.wave.2.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(Color.accentColor)
                    .symbolEffect(.variableColor.iterative, isActive: !together.isConnected)
                    .accessibilityHidden(true)
                if together.friends.isEmpty {
                    Text("다른 기기에서 팔랑북 홈의 같이 그리기를 누르면 여기에 나타나요.")
                        .font(.title3)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                } else {
                    friends
                }
                HStack(spacing: 20) {
                    // 끝내기: 모두 끊는다.
                    Button {
                        together.end()
                        dismiss()
                    } label: {
                        Image(systemName: "person.2.slash.fill").font(.system(size: 30)).frame(width: 96, height: 64)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .accessibilityLabel(Text("같이 그리기 끝내기"))
                    // 닫기: 방은 열어 둔 채 그리러 간다.
                    Button { dismiss() } label: {
                        Image(systemName: "paintbrush.pointed.fill").font(.system(size: 30)).frame(width: 96, height: 64)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .accessibilityLabel(Text("그리러 가기"))
                }
            }
        }
        .padding(32)
        .frame(maxWidth: 520)
        .presentationDetents([.medium])
    }

    private var friends: some View {
        HStack(spacing: 12) {
            ForEach(together.friends, id: \.self) { peer in
                Text(verbatim: peer.displayName)
                    .font(.title2.weight(.semibold))
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(Capsule().fill(Color.green.opacity(0.18)))
            }
        }
    }

    /// 누가 들어오고 싶어 한다: 큰 ⭕ / ❌.
    private func knock(_ peer: MCPeerID) -> some View {
        VStack(spacing: 28) {
            Text(verbatim: peer.displayName)
                .font(.system(size: 40, weight: .bold))
            HStack(spacing: 28) {
                Button { together.answer(true) } label: {
                    Image(systemName: "circle").font(.system(size: 56, weight: .heavy)).frame(width: 120, height: 96)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .accessibilityLabel(Text("들어오게 하기"))
                Button { together.answer(false) } label: {
                    Image(systemName: "xmark").font(.system(size: 52, weight: .heavy)).frame(width: 120, height: 96)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .accessibilityLabel(Text("거절하기"))
            }
        }
    }
}

// MARK: - 손님의 창

/// 홈의 기기: 근처에 열린 방들. 하나를 누르면 그 방이 ⭕ 를 누를 때까지 기다린다.
struct TogetherLookSheet: View {
    @ObservedObject var together: DrawTogether
    @EnvironmentObject var project: RotoProject
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "person.2.wave.2.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)
                .symbolEffect(.variableColor.iterative, isActive: true)
                .accessibilityHidden(true)
            if together.rooms.isEmpty {
                Text("같이 그릴 그림을 연 기기를 찾고 있어요.")
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                ProgressView().controlSize(.large)
            } else {
                ForEach(together.rooms, id: \.self) { room in
                    Button { together.knock(room) } label: {
                        HStack(spacing: 16) {
                            Text(verbatim: room.displayName).font(.title.weight(.bold))
                            Spacer()
                            if together.waitingFor == room {
                                ProgressView().controlSize(.large)
                            } else {
                                Image(systemName: "arrow.right.circle.fill").font(.system(size: 36))
                            }
                        }
                        .padding(.horizontal, 24)
                        .frame(maxWidth: .infinity, minHeight: 80)
                    }
                    .buttonStyle(.bordered)
                    .disabled(together.waitingFor != nil)
                }
            }
        }
        .padding(32)
        .frame(maxWidth: 520)
        .presentationDetents([.medium, .large])
        .onAppear { together.look() }
        // 들어가지 못하고 닫으면 찾기를 그만둔다. 들어갔으면 그림이 열리며 창이 닫힌다.
        .onDisappear { if !project.isOpen { together.end() } }
        .onChange(of: project.isOpen) { _, open in if open { dismiss() } }
    }
}
