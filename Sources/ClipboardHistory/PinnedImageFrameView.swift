import AppKit

final class PinnedImageFrameView: NSView {
  var onCopy: (() -> Void)?
  var onRecognize: (() -> Void)?
  var onClose: (() -> Void)?

  let imageView: NSImageView = PinnedImageView()
  var ocrAnchor: NSRect { toolbar.frame }

  private let viewport = PinnedImageViewport()
  private let toolbar = NSView()
  private let resizeHandle = PinnedImageResizeHandle()
  private var pointerTracking: NSTrackingArea?
  private var zoom: CGFloat = 1
  // Fractional image coordinates at the center of the viewport, including across window resizes.
  private var imageCenter = NSPoint(x: 0.5, y: 0.5)

  init(image: NSImage) {
    super.init(frame: .zero)
    viewport.wantsLayer = true
    viewport.clipsToBounds = true
    viewport.layer?.cornerRadius = 10
    viewport.layer?.masksToBounds = true
    addSubview(viewport)

    imageView.image = image
    imageView.imageScaling = .scaleProportionallyUpOrDown
    imageView.wantsLayer = true
    imageView.layer?.masksToBounds = true
    imageView.setAccessibilityLabel("置顶截图")
    viewport.addSubview(imageView)
    addSubview(resizeHandle)

    toolbar.wantsLayer = true
    toolbar.layer?.backgroundColor = NSColor(srgbRed: 0.14, green: 0.19, blue: 0.26, alpha: 0.94).cgColor
    toolbar.layer?.cornerRadius = 8
    toolbar.layer?.borderWidth = 0.5
    toolbar.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
    toolbar.isHidden = true
    addSubview(toolbar)

    for (index, tool) in [
      ("square.on.square", "复制图片", #selector(copyImage)),
      ("text.viewfinder", "识别文字", #selector(recognizeText)),
      ("xmark", "关闭置顶", #selector(closePin)),
    ].enumerated() {
      let button = PinnedImageToolButton(frame: NSRect(x: 3 + index * 28, y: 1, width: 26, height: 26))
      button.image = NSImage(systemSymbolName: tool.0, accessibilityDescription: tool.1)?
        .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
      button.imagePosition = .imageOnly
      button.isBordered = false
      button.contentTintColor = .white
      button.toolTip = tool.1
      button.setAccessibilityLabel(tool.1)
      button.target = self
      button.action = tool.2
      toolbar.addSubview(button)
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  override func layout() {
    super.layout()
    let size = Self.fit(imageView.image?.size ?? bounds.size, in: bounds.size)
    viewport.frame = NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                            width: size.width, height: size.height)
    let imageSize = NSSize(width: size.width * zoom, height: size.height * zoom)
    imageView.frame = NSRect(x: viewport.bounds.midX - imageSize.width * imageCenter.x,
                             y: viewport.bounds.midY - imageSize.height * imageCenter.y,
                             width: imageSize.width, height: imageSize.height)
    imageView.layer?.cornerRadius = zoom < 1 ? 10 : 0

    let width: CGFloat = 88
    let height: CGFloat = 28
    toolbar.frame = NSRect(
      x: max(bounds.minX + 6, viewport.frame.maxX - width - 6),
      y: max(bounds.minY + 4, viewport.frame.maxY - height - 6),
      width: width, height: height
    )
    resizeHandle.frame = NSRect(
      x: max(bounds.minX, viewport.frame.maxX - 14), y: viewport.frame.minY, width: 14, height: 14
    )
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let pointerTracking { removeTrackingArea(pointerTracking) }
    let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                              owner: self, userInfo: nil)
    addTrackingArea(area)
    pointerTracking = area
  }

  override func mouseEntered(with event: NSEvent) { toolbar.isHidden = false }
  override func mouseExited(with event: NSEvent) { toolbar.isHidden = true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }

  override func scrollWheel(with event: NSEvent) {
    guard let window, event.momentumPhase.isEmpty,
          event.scrollingDeltaY.isFinite, event.scrollingDeltaY != 0,
          abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX) else { return }
    // Keep upward physical wheel motion mapped to zoom in with either system scroll direction.
    let delta = event.scrollingDeltaY * (event.isDirectionInvertedFromDevice ? -1 : 1)
    let exponent = min(max(delta * (event.hasPreciseScrollingDeltas ? 0.008 : 0.12), -4), 4)
    let nextZoom = min(max(zoom * exp(exponent), 0.25), 4)
    guard nextZoom != zoom else { return }

    layoutSubtreeIfNeeded()
    let frame = viewport.frame
    guard frame.width > 0, frame.height > 0 else { return }
    // AppKit expresses events without an associated window in screen coordinates.
    let windowPoint = event.window == nil ? window.convertPoint(fromScreen: event.locationInWindow)
                                          : event.locationInWindow
    let pointer = convert(windowPoint, from: nil)
    let offsetX = min(max((pointer.x - frame.midX) / frame.width, -0.5), 0.5)
    let offsetY = min(max((pointer.y - frame.midY) / frame.height, -0.5), 0.5)
    let shift = 1 / zoom - 1 / nextZoom
    // Keep the pointer's image point in place while keeping the viewport covered above fit.
    let halfVisible = min(0.5, 0.5 / nextZoom)
    imageCenter = NSPoint(
      x: min(max(imageCenter.x + offsetX * shift, halfVisible), 1 - halfVisible),
      y: min(max(imageCenter.y + offsetY * shift, halfVisible), 1 - halfVisible)
    )
    zoom = nextZoom
    needsLayout = true
  }

  static func fit(_ image: NSSize, in bounds: NSSize) -> NSSize {
    guard image.width > 0, image.height > 0 else { return bounds }
    let scale = min(bounds.width / image.width, bounds.height / image.height)
    return NSSize(width: image.width * scale, height: image.height * scale)
  }

  @objc private func copyImage() { onCopy?() }
  @objc private func recognizeText() { onRecognize?() }
  @objc private func closePin() { onClose?() }
}

private final class PinnedImageViewport: NSView {
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return hit === self ? nil : hit
  }
}

private final class PinnedImageView: NSImageView {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

private final class PinnedImageToolButton: NSButton {
  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class PinnedImageResizeHandle: NSView {
  private var start: (point: NSPoint, frame: NSRect)?

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func resetCursorRects() {
    if #available(macOS 15.0, *) {
      addCursorRect(bounds, cursor: .frameResize(position: .bottomRight, directions: .all))
    } else {
      addCursorRect(bounds, cursor: .crosshair)
    }
  }

  override func mouseDown(with event: NSEvent) {
    guard let window else { return }
    start = (window.convertPoint(toScreen: event.locationInWindow), window.frame)
  }

  override func mouseDragged(with event: NSEvent) {
    guard let window, let start else { return }
    let point = window.convertPoint(toScreen: event.locationInWindow)
    let ratio = start.frame.width / start.frame.height
    let horizontal = point.x - start.point.x
    let vertical = (start.point.y - point.y) * ratio
    let delta = abs(horizontal) > abs(vertical) ? horizontal : vertical
    let width = max(start.frame.width + delta, window.minSize.width, window.minSize.height * ratio)
    let height = width / ratio
    window.setFrame(NSRect(x: start.frame.minX, y: start.frame.maxY - height, width: width, height: height),
                    display: true)
  }

  override func mouseUp(with event: NSEvent) { start = nil }
}
