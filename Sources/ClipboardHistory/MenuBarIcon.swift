import AppKit

enum MenuBarIcon {
  static var image: NSImage {
    let size = NSSize(width: 18, height: 18)
    let image = NSImage(size: size, flipped: false) { _ in
      NSColor.black.set()

      // Leave a clear gap between the two slips at menu bar sizes.
      let rear = NSBezierPath()
      rear.move(to: NSPoint(x: 7, y: 15.25))
      rear.line(to: NSPoint(x: 13.25, y: 15.25))
      rear.curve(
        to: NSPoint(x: 15.25, y: 13.25),
        controlPoint1: NSPoint(x: 14.35, y: 15.25),
        controlPoint2: NSPoint(x: 15.25, y: 14.35)
      )
      rear.line(to: NSPoint(x: 15.25, y: 7))
      rear.lineWidth = 1.5
      rear.lineCapStyle = .round
      rear.stroke()

      let front = NSBezierPath(roundedRect: NSRect(x: 2, y: 2, width: 10, height: 10), xRadius: 2.5, yRadius: 2.5)
      front.windingRule = .evenOdd
      front.appendRoundedRect(NSRect(x: 5, y: 8, width: 5, height: 1), xRadius: 0.5, yRadius: 0.5)
      front.appendRoundedRect(NSRect(x: 5, y: 6, width: 3, height: 1), xRadius: 0.5, yRadius: 0.5)
      front.fill()
      return true
    }

    image.isTemplate = true
    return image
  }
}

