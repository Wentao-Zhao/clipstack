import AppKit

final class PinnedImageFrameView: NSView {
  var onCopy: (() -> Void)?
  var onRecognize: (() -> Void)?
  var onClose: (() -> Void)?

  let imageView: NSImageView = PinnedImageView()
  var ocrAnchor: NSRect { toolbar.frame }

  private let toolbar = PinnedImageToolbar()
  private let resizeHandle = PinnedImageResizeHandle()
  private var pointerTracking: NSTrackingArea?

  init(image: NSImage) {
    super.init(frame: .zero)
    imageView.image = image
    imageView.imageScaling = .scaleProportionallyUpOrDown
    imageView.wantsLayer = true
    imageView.layer?.cornerRadius = 10
    imageView.layer?.masksToBounds = true
    imageView.setAccessibilityLabel("置顶截图")
    addSubview(imageView)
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
    toolTip = "拖动移动 · 滚轮缩放 · 右下角调整大小"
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
    let imageFrame = NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                            width: size.width, height: size.height)
    imageView.frame = imageFrame
    let width: CGFloat = 88
    let height: CGFloat = 28
    toolbar.frame = NSRect(
      x: max(bounds.minX + 6, imageFrame.maxX - width - 6),
      y: max(bounds.minY + 4, imageFrame.maxY - height - 6),
      width: width, height: height
    )
    resizeHandle.frame = NSRect(
      x: max(bounds.minX, imageFrame.maxX - 14), y: imageFrame.minY, width: 14, height: 14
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
    guard let window, let screen = window.screen, event.momentumPhase.isEmpty,
          event.scrollingDeltaY.isFinite, event.scrollingDeltaY != 0,
          abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX) else { return }
    // Match PinShot: wheel zoom resizes the floating window around the pointer.
    let delta = event.scrollingDeltaY * (event.isDirectionInvertedFromDevice ? -1 : 1)
    let frame = window.frame
    let visible = screen.visibleFrame
    guard frame.width > 0, frame.height > 0, visible.width > 0, visible.height > 0 else { return }
    let anchor = event.window == nil
      ? NSPoint(x: frame.midX, y: frame.midY)
      : window.convertPoint(toScreen: event.locationInWindow)
    let ratio = frame.width / frame.height
    let maximumWidth = min(visible.width, visible.height * ratio)
    let minimumWidth = min(max(window.minSize.width, window.minSize.height * ratio), maximumWidth)
    let exponent = min(max(delta * (event.hasPreciseScrollingDeltas ? 0.008 : 0.12), -4), 4)
    let width = min(max(frame.width * exp(exponent), minimumWidth), maximumWidth)
    let height = width / ratio
    let fractionX = min(max((anchor.x - frame.minX) / frame.width, 0), 1)
    let fractionY = min(max((anchor.y - frame.minY) / frame.height, 0), 1)
    let resizedFrame = NSRect(
      x: min(max(anchor.x - width * fractionX, visible.minX), visible.maxX - width),
      y: min(max(anchor.y - height * fractionY, visible.minY), visible.maxY - height),
      width: width,
      height: height
    )
    window.setFrame(resizedFrame, display: true)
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

private final class PinnedImageView: NSImageView {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
  override func scrollWheel(with event: NSEvent) { superview?.scrollWheel(with: event) }
}

private final class PinnedImageToolbar: NSView {
  override func scrollWheel(with event: NSEvent) { superview?.scrollWheel(with: event) }
}

private final class PinnedImageToolButton: NSButton {
  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func scrollWheel(with event: NSEvent) { superview?.scrollWheel(with: event) }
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
