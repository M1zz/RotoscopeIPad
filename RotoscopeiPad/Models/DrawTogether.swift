import Foundation
import MultipeerConnectivity
import UIKit

// MARK: - 같이 그리기
// 근처의 iPad · iPhone 을 이어 한 작품을 함께 그린다 (인터넷 없이, 블루투스 · 같은 Wi-Fi).
// 작품을 연 기기가 방을 열고(host), 다른 기기는 홈에서 그 방을 찾아 들어간다(guest).
// 들어온 기기는 작품 한 벌을 받아 제 것으로 저장하고, 그다음부터는 바뀐 장만 오간다.

/// 함께 그리는 작품 한 벌 — 방에 들어온 기기가 처음 받는 것.
struct TogetherWork: Codable {
    var presetId: String?
    var pageCount: Int
    var pageSize: CGSize?
    var masks: [Int: FrameMask]
    /// 어른이 깔아 둔 그림 (picture.jpg), 있으면.
    var picture: Data?
    var pictureFaded: Bool?
}

/// 기기 사이를 오가는 것.
enum TogetherMessage: Codable {
    /// 방장 → 새로 들어온 기기: 작품 전체.
    case work(TogetherWork)
    /// 한 장에 획이 더해졌다 (그리기 · 도장).
    case add(page: Int, strokes: [MaskStroke])
    /// 한 장이 통째로 바뀌었다 (지우기 · 옮기기 · 앞 장 베끼기).
    case page(page: Int, mask: FrameMask)
    /// 누군가 지금 긋고 있는 선. nil 이면 손을 뗐다.
    case live(from: String, page: Int, stroke: MaskStroke?)
}

extension TogetherMessage {
    /// What to send after the pages went from `old` to `new`: only the strokes
    /// a page gained, or the whole page when something was wiped or moved.
    static func changes(from old: [Int: FrameMask], to new: [Int: FrameMask]) -> [TogetherMessage] {
        Set(old.keys).union(new.keys).sorted().compactMap { page in
            let before = old[page] ?? FrameMask(), after = new[page] ?? FrameMask()
            guard before != after else { return nil }
            let n = before.strokes.count
            if after.strokes.count > n, Array(after.strokes.prefix(n)) == before.strokes {
                return .add(page: page, strokes: Array(after.strokes.dropFirst(n)))
            }
            return .page(page: page, mask: after)
        }
    }
}

extension FrameMask {
    /// A friend's new strokes on this page; one that already arrived isn't added twice.
    func adding(_ strokes: [MaskStroke]) -> FrameMask {
        let have = Set(self.strokes.map(\.id))
        var out = self
        out.strokes += strokes.filter { !have.contains($0.id) }
        return out
    }
}

/// 근처 기기 찾기 · 잇기 · 주고받기. 그림이 어떻게 바뀌는지는 `RotoProject` 가 안다.
@MainActor
final class DrawTogether: NSObject, ObservableObject {
    enum Role { case host, guest }

    @Published private(set) var role: Role?
    /// 이어진 기기들.
    @Published private(set) var friends: [MCPeerID] = []
    /// 들어오고 싶어 하는 기기 (방장만). 방장이 ⭕ / ❌ 로 답한다.
    @Published private(set) var knocking: MCPeerID?
    /// 근처에 열린 방들 (손님만).
    @Published private(set) var rooms: [MCPeerID] = []
    /// 문을 두드리고 답을 기다리는 방 (손님만).
    @Published private(set) var waitingFor: MCPeerID?

    /// 받은 것. 두 번째 값은 보낸 기기.
    var onMessage: ((TogetherMessage, MCPeerID) -> Void)?
    /// 방장: 새 기기가 이어졌다 — 작품을 보내 줄 때.
    var onFriendJoined: ((MCPeerID) -> Void)?
    /// 같이 그리기가 끝났다.
    var onEnded: (() -> Void)?

    var isOn: Bool { role != nil }
    var isConnected: Bool { !friends.isEmpty }

    /// 이 기기의 이름: 기기 종류 + 설치마다 정해지는 동물 하나 (아이도 어느 기기인지 알아보게).
    let me = MCPeerID(displayName: "\(DrawTogether.animal) \(UIDevice.current.model)")

    private static let service = "palang-draw"
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var pendingAnswer: ((Bool, MCSession?) -> Void)?

    private static var animal: String {
        let key = "together.animal"
        if let saved = UserDefaults.standard.string(forKey: key) { return saved }
        let pick = ["🐰", "🐻", "🐱", "🐶", "🦊", "🐼", "🐨", "🐯", "🦁", "🐸", "🐵", "🐧"].randomElement()!
        UserDefaults.standard.set(pick, forKey: key)
        return pick
    }

    // MARK: 방 열기 · 찾기 · 끝내기

    /// 작품을 연 기기: 근처에 방을 연다.
    func host() {
        guard role == nil else { return }
        role = .host
        let s = makeSession()
        session = s
        let ad = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: nil, serviceType: Self.service)
        ad.delegate = self
        ad.startAdvertisingPeer()
        advertiser = ad
    }

    /// 홈의 기기: 근처에 열린 방을 찾는다.
    func look() {
        guard role == nil else { return }
        role = .guest
        session = makeSession()
        let b = MCNearbyServiceBrowser(peer: me, serviceType: Self.service)
        b.delegate = self
        b.startBrowsingForPeers()
        browser = b
    }

    /// 손님: 이 방에 들어가고 싶다고 두드린다.
    func knock(_ room: MCPeerID) {
        guard role == .guest, let session, let browser else { return }
        waitingFor = room
        browser.invitePeer(room, to: session, withContext: nil, timeout: 60)
    }

    /// 방장: 두드린 기기를 들일지 답한다.
    func answer(_ letIn: Bool) {
        pendingAnswer?(letIn, letIn ? session : nil)
        pendingAnswer = nil
        knocking = nil
    }

    /// 모두 끊고 처음으로.
    func end() {
        pendingAnswer?(false, nil)
        pendingAnswer = nil
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil
        browser = nil
        session = nil
        role = nil
        friends = []
        rooms = []
        knocking = nil
        waitingFor = nil
        room = nil
        onEnded?()
    }

    // MARK: 보내기

    /// 이어진 기기 모두에게 (또는 `to` 에게만) 보낸다.
    func send(_ message: TogetherMessage, to peers: [MCPeerID]? = nil, except: MCPeerID? = nil) {
        guard let session, let data = try? JSONEncoder().encode(message) else { return }
        let targets = (peers ?? session.connectedPeers).filter { $0 != except }
        guard !targets.isEmpty else { return }
        try? session.send(data, toPeers: targets, with: .reliable)
    }

    private func makeSession() -> MCSession {
        let s = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        return s
    }

    // MARK: 받은 일 처리 (메인 스레드)

    private func changed(_ peer: MCPeerID, to state: MCSessionState) {
        switch state {
        case .connected:
            guard !friends.contains(peer) else { return }
            friends.append(peer)
            switch role {
            case .host:
                onFriendJoined?(peer)
            case .guest:
                // 손님은 한 방에만: 들어갔으면 더 찾지 않는다.
                room = peer
                waitingFor = nil
                browser?.stopBrowsingForPeers()
            case nil:
                break
            }
        case .notConnected:
            friends.removeAll { $0 == peer }
            if waitingFor == peer { waitingFor = nil }   // 거절됐거나 답이 없었다
            // 떠난 기기가 긋던 선은 지운다 — 방장은 남은 손님들에게도 알린다.
            let gone = TogetherMessage.live(from: peer.displayName, page: 0, stroke: nil)
            onMessage?(gone, peer)
            if role == .host { send(gone) }
            // 방장이 떠나면 손님의 같이 그리기도 끝난다.
            if role == .guest, peer == room { end() }
        default:
            break
        }
    }

    /// 손님이 들어간 방.
    private var room: MCPeerID?

    private func received(_ data: Data, from peer: MCPeerID) {
        guard let message = try? JSONDecoder().decode(TogetherMessage.self, from: data) else { return }
        // 방장은 손님끼리도 서로 보이게 받은 것을 다른 손님에게 건넨다.
        if role == .host { send(message, except: peer) }
        onMessage?(message, peer)
    }
}

// MARK: - MultipeerConnectivity 대리자 (아무 스레드에서나 불린다)

extension DrawTogether: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        Task { @MainActor in self.changed(peerID, to: state) }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in self.received(data, from: peerID) }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension DrawTogether: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        Task { @MainActor in
            // 한 번에 한 기기씩 묻는다. 묻는 중이면 다음 기기는 거절 (다시 두드리면 된다).
            guard self.pendingAnswer == nil else { invitationHandler(false, nil); return }
            self.pendingAnswer = invitationHandler
            self.knocking = peerID
        }
    }
}

extension DrawTogether: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor in
            if !self.rooms.contains(peerID) { self.rooms.append(peerID) }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in self.rooms.removeAll { $0 == peerID } }
    }
}
