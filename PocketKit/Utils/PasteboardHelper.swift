//
//  PasteboardHelper.swift
//  PocketKit
//

import AppKit

enum PasteboardHelper {
    @discardableResult
    static func copy(text: String, pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    @discardableResult
    static func copy(image: NSImage, pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.clearContents()

        let tiffData = image.tiffRepresentation
        let pngData: Data? = {
            if let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                let bitmapRep = NSBitmapImageRep(cgImage: cgImage)
                return bitmapRep.representation(using: .png, properties: [:])
            }
            if let tiffData, let bitmapRep = NSBitmapImageRep(data: tiffData) {
                return bitmapRep.representation(using: .png, properties: [:])
            }
            return nil
        }()

        let item = NSPasteboardItem()
        var wroteRepresentation = false

        if let pngData {
            wroteRepresentation = item.setData(pngData, forType: .png) || wroteRepresentation
        }
        if let tiffData {
            wroteRepresentation = item.setData(tiffData, forType: .tiff) || wroteRepresentation
        }

        if wroteRepresentation {
            return pasteboard.writeObjects([item])
        }
        return pasteboard.writeObjects([image])
    }
}
