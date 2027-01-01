import MediaPlayer
import StarLibrary
import UIKit

/// Lock Screen, Control Center, headphones and car controls.
@MainActor
final class NowPlaying {
    private unowned let player: Player
    private let artwork: ArtworkStore
    private var shownArt: String?

    init(player: Player, artwork: ArtworkStore) {
        self.player = player; self.artwork = artwork
        let c = MPRemoteCommandCenter.shared()
        func on(_ cmd: MPRemoteCommand, _ f: @escaping @MainActor (Player, MPRemoteCommandEvent) -> Bool) {
            cmd.isEnabled = true
            cmd.addTarget { [weak player] e in
                MainActor.assumeIsolated { guard let player, player.current != nil else { return .noActionableNowPlayingItem }; return f(player, e) ? .success : .commandFailed }
            }
        }
        on(c.playCommand) { p, _ in p.play(); return p.isPlaying }
        on(c.pauseCommand) { p, _ in p.pause(); return true }
        on(c.togglePlayPauseCommand) { p, _ in p.toggle(); return true }
        on(c.nextTrackCommand) { p, _ in p.next(); return true }
        on(c.previousTrackCommand) { p, _ in p.previous(); return true }
        on(c.changePlaybackPositionCommand) { p, e in guard let e = e as? MPChangePlaybackPositionCommandEvent else { return false }; p.seek(e.positionTime); return true }
        on(c.changeShuffleModeCommand) { p, e in guard let e = e as? MPChangeShuffleModeCommandEvent else { return false }; p.setShuffle(e.shuffleType != .off); return true }
        on(c.changeRepeatModeCommand) { p, e in
            guard let e = e as? MPChangeRepeatModeCommandEvent else { return false }
            p.repeatMode = e.repeatType == .one ? .one : e.repeatType == .all ? .all : .off; return true
        }
        on(c.likeCommand) { p, _ in if let t = p.current { p.library.toggleFavorite([t.id]) }; return true }
        c.likeCommand.localizedTitle = "Favorite"
    }

    func update() {
        let center = MPNowPlayingInfoCenter.default(), remote = MPRemoteCommandCenter.shared()
        guard let t = player.current else { center.nowPlayingInfo = nil; center.playbackState = .stopped; return }
        var i = center.nowPlayingInfo ?? [:]
        i[MPMediaItemPropertyTitle] = t.title; i[MPMediaItemPropertyArtist] = t.displayArtist; i[MPMediaItemPropertyAlbumTitle] = t.album
        i[MPMediaItemPropertyPlaybackDuration] = player.duration; i[MPNowPlayingInfoPropertyElapsedPlaybackTime] = player.position
        i[MPNowPlayingInfoPropertyPlaybackRate] = player.isPlaying ? player.speed : 0; i[MPNowPlayingInfoPropertyDefaultPlaybackRate] = player.speed
        i[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue
        if let n = player.index { i[MPNowPlayingInfoPropertyPlaybackQueueIndex] = n; i[MPNowPlayingInfoPropertyPlaybackQueueCount] = player.queue.count }
        if shownArt != t.artwork { i[MPMediaItemPropertyArtwork] = nil; shownArt = t.artwork; loadArt(t) }
        center.nowPlayingInfo = i
        center.playbackState = player.isPlaying ? .playing : .paused
        remote.likeCommand.isActive = t.isFavorite
        remote.changeShuffleModeCommand.currentShuffleType = player.shuffle ? .items : .off
        remote.changeRepeatModeCommand.currentRepeatType = player.repeatMode == .one ? .one : player.repeatMode == .all ? .all : .off
    }

    private func loadArt(_ t: Track) {
        guard let name = t.artwork else { return }
        Task {
            guard let img = await artwork.image(name, .card), shownArt == name else { return }
            MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyArtwork] = Self.art(img)
        }
    }
    /// Built outside the main actor: the system asks for the picture on its own queue.
    private nonisolated static func art(_ img: UIImage) -> MPMediaItemArtwork { MPMediaItemArtwork(boundsSize: img.size) { _ in img } }
}
