//
//  MusicBarItem.swift
//  MTMR
//
//  Created by Daniel Apatin on 05.05.2018.
//  Copyright © 2018 Anton Palgunov. All rights reserved.
//

import Cocoa
import ScriptingBridge

class MusicBarItem: CustomButtonTouchBarItem {
    private enum Player: String {
        case Music = "com.apple.Music"
        case VOX = "com.coppertino.Vox"
    }

    private let playerBundleIdentifiers = [
        Player.Music,
        Player.VOX,
    ]

    private let interval: TimeInterval
    private let disableMarquee: Bool
    private var songTitle: String?
    private var timer: Timer?
    private let iconSize = NSSize(width: 21, height: 21)

    init(identifier: NSTouchBarItem.Identifier, interval: TimeInterval, disableMarquee: Bool) {
        self.interval = interval
        self.disableMarquee = disableMarquee

        super.init(identifier: identifier, title: "⏳")
        isBordered = false

        actions = [
            ItemAction(trigger: .singleTap) { [weak self] in self?.playPause() },
            ItemAction(trigger: .doubleTap) { [weak self] in self?.previousTrack() },
            ItemAction(trigger: .longTap) { [weak self] in self?.nextTrack() }
        ]

        refreshAndSchedule()
    }

    @objc func marquee() {
        let str = title
        if str.count > 10 {
            let indexFirst = str.index(str.startIndex, offsetBy: 0)
            let indexSecond = str.index(str.startIndex, offsetBy: 1)
            title = String(str.suffix(from: indexSecond)) + String(str[indexFirst])
        }
    }

    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc func playPause() {
        for ident in playerBundleIdentifiers {
            guard let musicPlayer = SBApplication(bundleIdentifier: ident.rawValue), musicPlayer.isRunning else { continue }
            switch ident {
            case .Music:
                (musicPlayer as MusicApplication).playpause?()
            case .VOX:
                (musicPlayer as VoxApplication).playpause?()
            }
            return
        }
    }

    @objc func nextTrack() {
        for ident in playerBundleIdentifiers {
            guard let musicPlayer = SBApplication(bundleIdentifier: ident.rawValue), musicPlayer.isRunning else { continue }
            switch ident {
            case .Music:
                (musicPlayer as MusicApplication).nextTrack?()
            case .VOX:
                (musicPlayer as VoxApplication).next?()
            }
            updatePlayer()
            return
        }
    }

    @objc func previousTrack() {
        for ident in playerBundleIdentifiers {
            guard let musicPlayer = SBApplication(bundleIdentifier: ident.rawValue), musicPlayer.isRunning else { continue }
            switch ident {
            case .Music:
                (musicPlayer as MusicApplication).previousTrack?()
            case .VOX:
                break
            }
            updatePlayer()
            return
        }
    }

    func refreshAndSchedule() {
        DispatchQueue.main.async {
            self.updatePlayer()
            DispatchQueue.main.asyncAfter(deadline: .now() + self.interval) { [weak self] in
                self?.refreshAndSchedule()
            }
        }
    }

    func updatePlayer() {
        var iconUpdated = false
        var titleUpdated = false

        for ident in playerBundleIdentifiers {
            guard let musicPlayer = SBApplication(bundleIdentifier: ident.rawValue), musicPlayer.isRunning else { continue }

            var tempTitle = ""
            switch ident {
            case .Music:
                tempTitle = (musicPlayer as MusicApplication).title
            case .VOX:
                tempTitle = (musicPlayer as VoxApplication).title
            }

            if tempTitle == self.songTitle {
                return
            } else {
                self.songTitle = tempTitle
            }

            if let songTitle = self.songTitle?.ifNotEmpty {
                self.timer?.invalidate()
                self.timer = nil

                if disableMarquee {
                    self.title = " " + songTitle
                } else {
                    self.title = " " + songTitle + "     "
                    self.timer = Timer.scheduledTimer(timeInterval: 0.25, target: self, selector: #selector(self.marquee), userInfo: nil, repeats: true)
                }

                titleUpdated = true
            }
            if let _ = tempTitle.ifNotEmpty,
                let appPath = NSWorkspace.shared.absolutePathForApplication(withBundleIdentifier: ident.rawValue) {
                let image = NSWorkspace.shared.icon(forFile: appPath)
                image.size = self.iconSize
                self.image = image
                iconUpdated = true
            }
            break
        }

        DispatchQueue.main.async {
            if !iconUpdated {
                self.image = nil
            }
            if !titleUpdated {
                self.title = ""
            }
        }
    }
}

@objc protocol MusicApplication {
    @objc optional var currentTrack: MusicTrack { get }
    @objc optional func playpause()
    @objc optional func nextTrack()
    @objc optional func previousTrack()
}

extension SBApplication: MusicApplication {}

@objc protocol MusicTrack {
    @objc optional var artist: String { get }
    @objc optional var name: String { get }
}

extension SBObject: MusicTrack {}

extension MusicApplication {
    var title: String {
        guard let t = currentTrack else { return "" }
        return (t.artist ?? "") + " — " + (t.name ?? "")
    }
}

@objc protocol VoxApplication {
    @objc optional func playpause()
    @objc optional func next()
    @objc optional func previous()
    @objc optional var track: String { get }
    @objc optional var artist: String { get }
}

extension SBApplication: VoxApplication {}

extension VoxApplication {
    var title: String {
        return (artist ?? "") + " — " + (track ?? "")
    }
}

@objc public protocol SBObjectProtocol: NSObjectProtocol {
    func get() -> Any!
}

@objc public protocol SBApplicationProtocol: SBObjectProtocol {
    func activate()
    var delegate: SBApplicationDelegate! { get set }
}
