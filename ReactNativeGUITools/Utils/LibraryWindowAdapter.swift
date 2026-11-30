//
//  LibraryWindowAdapter.swift
//  ReactNativeGUITools
//
//  Focused AppKit adapter bridging SwiftUI's main library Window scene with
//  required macOS window behaviors: hide-on-close (so the status bar menu
//  stays alive) and floating Always-on-Top window level.
//

import AppKit
import SwiftUI

final class LibraryWindowDelegate: NSObject, NSWindowDelegate {
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}

struct LibraryWindowAccessor: NSViewRepresentable {
    let onAttach: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in
            if let window = view?.window {
                onAttach(window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { [weak nsView] in
            if let window = nsView?.window {
                onAttach(window)
            }
        }
    }
}
